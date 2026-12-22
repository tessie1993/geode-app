import { createPublicKey, verify as verifySignature } from "node:crypto";
import type { Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import {
  type Config,
  INSTALL_PROOF_MAX_SKEW_MS,
  INSTALL_TOUCH_MS,
  IP_LIMIT,
  MAX_BODY_BYTES,
  NEW_TOKEN_LIMIT,
  TOKEN_LIMIT,
  UNCONFIRMED_IP_LIMIT,
} from "./config";
import type { PlayApi, PurchaseState } from "./play";
import { hitRateLimits, type Limit, refundRateLimits } from "./rateLimit";
import { provenInstallHash, type PurchaseUpdate, readPurchase, sha256, writePurchase } from "./store";

export interface Deps {
  config: Config;
  db: Firestore;
  play: PlayApi;
  now: () => number;
  /** firebase-admin's verifyToken: rejects for a bad token and when the check itself could not run. */
  verifyAppCheck: (token: string) => Promise<{ appId: string }>;
  auth: AuthApi;
}

/** The Firebase Authentication calls the account endpoint makes. */
export interface AuthApi {
  /** firebase-admin's verifyIdToken with its revocation check: also rejects a disabled or deleted user. */
  verifyIdToken: (token: string) => Promise<{ uid: string }>;
  /** The same without that check: who a genuine, unexpired token was issued to, even if since deleted. */
  issuedTo: (token: string) => Promise<{ uid: string }>;
  deleteUser: (uid: string) => Promise<void>;
}

/** The caller's own limit is spent, as opposed to the backend being unable to answer. */
export class RateLimitedError extends Error {
  constructor(readonly retryAfterSec: number) {
    super("rate limited");
  }
}

export interface VerifyResult {
  entitled: boolean;
  state: PurchaseState;
  acknowledged: boolean;
  checkedAt: number;
}

export const TOKEN_PATTERN = /^[A-Za-z0-9._~=+/-]{16,2000}$/;
const INSTALL_ID_PATTERN = /^[A-Za-z0-9_-]{16,64}$/;
const BASE64_PATTERN = /^[A-Za-z0-9+/]{16,256}={0,2}$/;

export async function checkWithPlay(deps: Deps, purchaseToken: string): Promise<PurchaseUpdate | null> {
  const { config, play } = deps;
  const startedAtMs = deps.now();
  const purchase = await play.getPurchase(config.packageName, config.productId, purchaseToken);
  if (!purchase) return null;
  let acknowledged = purchase.acknowledged;
  if (purchase.state === "purchased" && !acknowledged) {
    try {
      await play.acknowledge(config.packageName, config.productId, purchaseToken);
      acknowledged = true;
    } catch {
      // The app acknowledges too, and the next uncached check tries again.
      logger.warn("acknowledge failed");
    }
  }
  return { state: purchase.state, acknowledged, orderId: purchase.orderId, startedAtMs, checkedAtMs: deps.now() };
}

/** `installHash`: `provenInstallHash` of a key the caller holds, or the hash of an installId it merely sent. */
export async function verifyPurchase(
  deps: Deps,
  purchaseToken: string,
  ip: string,
  installHash?: string,
): Promise<VerifyResult> {
  const { config, db } = deps;
  const now = deps.now();
  const record = await readPurchase(db, purchaseToken);

  let update: PurchaseUpdate | null = null;
  const cached =
    record !== null &&
    (record.voided ||
      (record.state === "purchased" && record.acknowledged && now - record.lastCheckedAtMs < config.positiveCacheMs));
  if (!cached) {
    // A token nobody has stored costs a Play call every time. The call is held against its caller
    // and a shared ceiling, and given back once Play confirms the token: made-up tokens use up
    // their sender's allowance, never a buyer's first check.
    const unconfirmed: Limit[] =
      record === null
        ? [
            { name: "miss", key: ip, ...UNCONFIRMED_IP_LIMIT },
            { name: "new", key: "all", ...NEW_TOKEN_LIMIT },
          ]
        : [];
    const giveBack = async () => {
      if (unconfirmed.length > 0) await refundRateLimits(db, now, unconfirmed).catch(() => undefined);
    };
    const spent = unconfirmed.length > 0 ? await hitRateLimits(db, now, unconfirmed) : null;
    if (spent?.name === "miss") throw new RateLimitedError(spent.retryAfterSec);
    if (spent) throw new Error("new-token budget spent");
    try {
      update = await checkWithPlay(deps, purchaseToken);
    } catch (err) {
      // Play being down is not the caller's doing.
      await giveBack();
      throw err;
    }
    if (!update) return { entitled: false, state: "unknown", acknowledged: false, checkedAt: now };
    await giveBack();
  }

  if (installHash !== undefined) {
    const seenAtMs = record?.installSeenAtMs[installHash];
    // A cached answer still writes when the install is new or its last-seen time is getting old.
    if (update !== null || seenAtMs === undefined || now - seenAtMs >= INSTALL_TOUCH_MS) {
      update = { ...update, installHash, installCap: config.maxInstallsPerToken };
    }
  }

  const written = update ? await writePurchase(db, purchaseToken, now, update) : null;
  const current = written ?? record!;
  return {
    entitled: current.state === "purchased" && !written?.installRefused,
    state: current.state,
    acknowledged: current.acknowledged,
    checkedAt: current.lastCheckedAtMs || now,
  };
}

export interface HttpRequest {
  method: string;
  headers: Record<string, string | string[] | undefined>;
  rawBody?: Buffer;
  body: unknown;
  ip?: string;
}

export interface HttpResponse {
  status(code: number): HttpResponse;
  set(name: string, value: string): HttpResponse;
  json(body: unknown): unknown;
}

export function header(req: HttpRequest, name: string): string | undefined {
  const value = req.headers[name];
  return Array.isArray(value) ? value[0] : value;
}

// Google's front end appends the address it saw to X-Forwarded-For, so only the last entry is
// trustworthy; earlier ones are whatever the caller sent.
export function clientIp(req: HttpRequest): string {
  const forwarded = header(req, "x-forwarded-for")?.split(",").pop()?.trim();
  return ipBucket(forwarded || req.ip || "unknown");
}

// One IPv6 customer usually holds a whole /64, so the key is the expanded first four groups.
export function ipBucket(ip: string): string {
  if (!ip.includes(":")) return ip;
  const mapped = /^::ffff:(\d+\.\d+\.\d+\.\d+)$/i.exec(ip);
  if (mapped) return mapped[1];
  const [head, tail] = ip.split("%")[0].split("::");
  const before = head ? head.split(":") : [];
  const after = tail ? tail.split(":") : [];
  const groups =
    tail === undefined ? before : [...before, ...Array(Math.max(0, 8 - before.length - after.length)).fill("0"), ...after];
  return groups
    .slice(0, 4)
    .map((g) => g.replace(/^0+(?=.)/, "").toLowerCase())
    .join(":");
}

export interface InstallProof {
  /** Base64 of the DER SubjectPublicKeyInfo of an EC P-256 key. */
  key: string;
  signedAtMs: number;
  /** Base64 of the DER ECDSA-SHA256 signature over `installProofMessage`. */
  signature: string;
}

interface VerifyInput {
  purchaseToken: string;
  installId?: string;
  installProof?: InstallProof;
}

function parseBody(config: Config, body: unknown): VerifyInput | null {
  if (typeof body !== "object" || body === null || Array.isArray(body)) return null;
  const { packageName, productId, purchaseToken, installId, installKey, installSignedAt, installSignature } =
    body as Record<string, unknown>;
  if (packageName !== config.packageName || productId !== config.productId) return null;
  if (typeof purchaseToken !== "string" || !TOKEN_PATTERN.test(purchaseToken)) return null;
  if (installId !== undefined && (typeof installId !== "string" || !INSTALL_ID_PATTERN.test(installId))) return null;
  let installProof: InstallProof | undefined;
  if (installKey !== undefined || installSignedAt !== undefined || installSignature !== undefined) {
    if (typeof installKey !== "string" || !BASE64_PATTERN.test(installKey)) return null;
    if (typeof installSignature !== "string" || !BASE64_PATTERN.test(installSignature)) return null;
    if (!Number.isSafeInteger(installSignedAt)) return null;
    installProof = { key: installKey, signedAtMs: installSignedAt as number, signature: installSignature };
  }
  // An installId is whatever the caller says it is, so a cap can only be held against a proven key.
  if (installProof === undefined && config.maxInstallsPerToken > 0) return null;
  return { purchaseToken, installId, installProof };
}

/** What an install signs with its key. The purchase token and time keep a signature from serving elsewhere or later. */
export function installProofMessage(packageName: string, purchaseToken: string, signedAtMs: number): Buffer {
  return Buffer.from(`install-proof-v1\n${packageName}\n${purchaseToken}\n${signedAtMs}`);
}

/** The DER public key when `proof` was signed for this purchase by the key it names, else null. */
function provenInstallKey(config: Config, purchaseToken: string, proof: InstallProof): Buffer | null {
  try {
    const key = createPublicKey({ key: Buffer.from(proof.key, "base64"), format: "der", type: "spki" });
    if (key.asymmetricKeyType !== "ec" || key.asymmetricKeyDetails?.namedCurve !== "prime256v1") return null;
    const message = installProofMessage(config.packageName, purchaseToken, proof.signedAtMs);
    if (!verifySignature("sha256", message, key, Buffer.from(proof.signature, "base64"))) return null;
    // Re-encoded, so one key written two ways is still one install.
    return key.export({ format: "der", type: "spki" });
  } catch {
    return null;
  }
}

// firebase-admin reports a failed public key fetch as invalid-argument, like a forged token; only
// the wrapped JWT error tells them apart. Anything unrecognised counts as our failure, not the caller's.
function appCheckTokenRejected(err: unknown): boolean {
  const { code, cause } = (err ?? {}) as { code?: unknown; cause?: { code?: unknown } };
  if (code === "app-check/app-check-token-expired") return true;
  return code === "app-check/invalid-argument" && cause?.code !== "key-fetch-error";
}

/** The status to refuse `req` with when App Check is enforced and not satisfied, else null. */
export async function appCheckRefusal(deps: Deps, req: HttpRequest): Promise<401 | 503 | null> {
  if (!deps.config.enforceAppCheck) return null;
  const appCheckToken = header(req, "x-firebase-appcheck");
  if (!appCheckToken) return 401;
  // Our misconfiguration, not the caller's: without the expected app there is nothing to hold a token to.
  if (!deps.config.appCheckAppId) {
    logger.error("ENFORCE_APP_CHECK is on but APP_CHECK_APP_ID is not set");
    return 503;
  }
  let appId: string;
  try {
    ({ appId } = await deps.verifyAppCheck(appCheckToken));
  } catch (err) {
    if (appCheckTokenRejected(err)) return 401;
    logger.error("App Check unavailable", { code: (err as { code?: unknown } | null)?.code ?? "unknown" });
    return 503;
  }
  // A valid token only says "some app registered in this project"; these endpoints serve one of them.
  return appId === deps.config.appCheckAppId ? null : 401;
}

export async function handleVerifyRequest(deps: Deps, req: HttpRequest, res: HttpResponse): Promise<void> {
  res.set("Cache-Control", "no-store");
  const fail = (status: number, error: string) => void res.status(status).json({ error });
  const unavailable = () => {
    res.set("Retry-After", "60");
    fail(503, "unavailable");
  };

  if (req.method !== "POST") return fail(405, "method_not_allowed");
  if ((req.rawBody?.length ?? 0) > MAX_BODY_BYTES) return fail(413, "invalid_request");
  if (!header(req, "content-type")?.toLowerCase().startsWith("application/json")) return fail(400, "invalid_request");

  const refused = await appCheckRefusal(deps, req);
  if (refused === 401) return fail(401, "unauthorized");
  if (refused === 503) return unavailable();

  const input = parseBody(deps.config, req.body);
  if (!input) return fail(400, "invalid_request");

  const now = deps.now();
  let installHash = input.installId ? sha256(`install:${input.installId}`).slice(0, 32) : undefined;
  if (input.installProof) {
    const key = provenInstallKey(deps.config, input.purchaseToken, input.installProof);
    if (!key) return fail(400, "invalid_request");
    // Carries our time, so a device whose clock is off can sign again with it.
    if (Math.abs(now - input.installProof.signedAtMs) > INSTALL_PROOF_MAX_SKEW_MS) {
      return void res.status(400).json({ error: "stale_install_proof", serverTime: now });
    }
    installHash = provenInstallHash(key);
  }

  // Every failure from here on is reported as retryable: an outage of Firestore or Play, or our
  // own misconfiguration, must never read as "this user does not own Pro".
  const tokenLimit: Limit = { name: "token", key: input.purchaseToken, ...TOKEN_LIMIT };
  let charged = false;
  try {
    const ip = clientIp(req);
    const spent = await hitRateLimits(deps.db, now, [{ name: "ip", key: ip, ...IP_LIMIT }, tokenLimit]);
    if (spent) {
      res.set("Retry-After", String(spent.retryAfterSec));
      return fail(429, "rate_limited");
    }
    charged = true;
    res.status(200).json(await verifyPurchase(deps, input.purchaseToken, ip, installHash));
  } catch (err) {
    if (err instanceof RateLimitedError) {
      res.set("Retry-After", String(err.retryAfterSec));
      return fail(429, "rate_limited");
    }
    logger.error("verifyPurchase failed", { reason: err instanceof Error ? err.message : "unknown" });
    // "Try again" must not use up the buyer's tries for the hour; the per-IP limit still counts it.
    if (charged) await refundRateLimits(deps.db, now, [tokenLimit]).catch(() => undefined);
    unavailable();
  }
}
