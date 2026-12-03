import type { Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import { type Config, INSTALL_TOUCH_MS, IP_LIMIT, MAX_BODY_BYTES, NEW_TOKEN_LIMIT, TOKEN_LIMIT } from "./config";
import type { PlayApi, PurchaseState } from "./play";
import { hitRateLimits, type Limit, refundRateLimits } from "./rateLimit";
import { type PurchaseUpdate, readPurchase, sha256, writePurchase } from "./store";

export interface Deps {
  config: Config;
  db: Firestore;
  play: PlayApi;
  now: () => number;
  /** firebase-admin's verifyToken: rejects for a bad token and when the check itself could not run. */
  verifyAppCheck: (token: string) => Promise<unknown>;
}

export interface VerifyResult {
  entitled: boolean;
  state: PurchaseState;
  acknowledged: boolean;
  checkedAt: number;
}

const TOKEN_PATTERN = /^[A-Za-z0-9._~=+/-]{16,2000}$/;
const INSTALL_ID_PATTERN = /^[A-Za-z0-9_-]{16,64}$/;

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

export async function verifyPurchase(deps: Deps, purchaseToken: string, installId?: string): Promise<VerifyResult> {
  const { config, db } = deps;
  const now = deps.now();
  const record = await readPurchase(db, purchaseToken);

  let update: PurchaseUpdate | null = null;
  const cached =
    record !== null &&
    (record.voided ||
      (record.state === "purchased" && record.acknowledged && now - record.lastCheckedAtMs < config.positiveCacheMs));
  if (!cached) {
    // A token nobody has stored costs a Play call every time, so all such lookups share one budget.
    if (record === null && (await hitRateLimits(db, now, [{ name: "new", key: "all", ...NEW_TOKEN_LIMIT }])) !== null) {
      throw new Error("new-token budget spent");
    }
    update = await checkWithPlay(deps, purchaseToken);
    if (!update) return { entitled: false, state: "unknown", acknowledged: false, checkedAt: now };
  }

  const installHash = installId ? sha256(`install:${installId}`).slice(0, 32) : undefined;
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

function header(req: HttpRequest, name: string): string | undefined {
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

function parseBody(config: Config, body: unknown): { purchaseToken: string; installId?: string } | null {
  if (typeof body !== "object" || body === null || Array.isArray(body)) return null;
  const { packageName, productId, purchaseToken, installId } = body as Record<string, unknown>;
  if (packageName !== config.packageName || productId !== config.productId) return null;
  if (typeof purchaseToken !== "string" || !TOKEN_PATTERN.test(purchaseToken)) return null;
  if (installId !== undefined && (typeof installId !== "string" || !INSTALL_ID_PATTERN.test(installId))) return null;
  if (installId === undefined && config.maxInstallsPerToken > 0) return null;
  return { purchaseToken, installId };
}

// firebase-admin reports a failed public key fetch as invalid-argument, like a forged token; only
// the wrapped JWT error tells them apart. Anything unrecognised counts as our failure, not the caller's.
function appCheckTokenRejected(err: unknown): boolean {
  const { code, cause } = (err ?? {}) as { code?: unknown; cause?: { code?: unknown } };
  if (code === "app-check/app-check-token-expired") return true;
  return code === "app-check/invalid-argument" && cause?.code !== "key-fetch-error";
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

  if (deps.config.enforceAppCheck) {
    const appCheckToken = header(req, "x-firebase-appcheck");
    if (!appCheckToken) return fail(401, "unauthorized");
    try {
      await deps.verifyAppCheck(appCheckToken);
    } catch (err) {
      if (appCheckTokenRejected(err)) return fail(401, "unauthorized");
      logger.error("App Check unavailable", { code: (err as { code?: unknown } | null)?.code ?? "unknown" });
      return unavailable();
    }
  }

  const input = parseBody(deps.config, req.body);
  if (!input) return fail(400, "invalid_request");

  // Every failure from here on is reported as retryable: an outage of Firestore or Play, or our
  // own misconfiguration, must never read as "this user does not own Pro".
  const now = deps.now();
  const tokenLimit: Limit = { name: "token", key: input.purchaseToken, ...TOKEN_LIMIT };
  let charged = false;
  try {
    const retryAfter = await hitRateLimits(deps.db, now, [{ name: "ip", key: clientIp(req), ...IP_LIMIT }, tokenLimit]);
    if (retryAfter !== null) {
      res.set("Retry-After", String(retryAfter));
      return fail(429, "rate_limited");
    }
    charged = true;
    res.status(200).json(await verifyPurchase(deps, input.purchaseToken, input.installId));
  } catch (err) {
    logger.error("verifyPurchase failed", { reason: err instanceof Error ? err.message : "unknown" });
    // "Try again" must not use up the buyer's tries for the hour; the per-IP limit still counts it.
    if (charged) await refundRateLimits(deps.db, now, [tokenLimit]).catch(() => undefined);
    unavailable();
  }
}
