import { logger } from "firebase-functions";
import { type Config, IP_LIMIT, MAX_BODY_BYTES, USER_LIMIT } from "./config";
import { hitRateLimits } from "./rateLimit";
import { linkPurchase, unlinkPurchases } from "./store";
import {
  appCheckRefusal,
  clientIp,
  type Deps,
  header,
  type HttpRequest,
  type HttpResponse,
  RateLimitedError,
  TOKEN_PATTERN,
  verifyPurchase,
} from "./verify";

const BEARER = /^Bearer ([A-Za-z0-9._-]{16,4096})$/;

const REJECTED = new Set([
  "auth/argument-error",
  "auth/id-token-expired",
  "auth/id-token-revoked",
  "auth/user-disabled",
  "auth/user-not-found",
]);

function errorCode(err: unknown): string {
  const code = (err as { code?: unknown } | null)?.code;
  return typeof code === "string" ? code : "unknown";
}

// firebase-admin gives a failed fetch of Google's public keys the same code as a forged token; only
// the message differs. That one is our trouble, not the caller's.
function idTokenRejected(err: unknown): boolean {
  if (err instanceof Error && /fetching public keys/i.test(err.message)) return false;
  return REJECTED.has(errorCode(err));
}

function purchaseTokenOf(config: Config, body: unknown): string | null {
  if (typeof body !== "object" || body === null || Array.isArray(body)) return null;
  const { packageName, productId, purchaseToken } = body as Record<string, unknown>;
  if (packageName !== config.packageName || productId !== config.productId) return null;
  return typeof purchaseToken === "string" && TOKEN_PATTERN.test(purchaseToken) ? purchaseToken : null;
}

/**
 * The signed-in user's own endpoint; the caller is whoever the Firebase ID token in `Authorization`
 * says. `POST` files a purchase under that user once Play confirms it, `DELETE` deletes the account.
 * Neither answer grants or takes away Pro: that stays with Play and `verifyPurchase`.
 */
export async function handleAccountRequest(deps: Deps, req: HttpRequest, res: HttpResponse): Promise<void> {
  res.set("Cache-Control", "no-store");
  const fail = (status: number, error: string) => void res.status(status).json({ error });
  const limited = (retryAfterSec: number) => {
    res.set("Retry-After", String(retryAfterSec));
    fail(429, "rate_limited");
  };
  const unavailable = () => {
    res.set("Retry-After", "60");
    fail(503, "unavailable");
  };

  const deleting = req.method === "DELETE";
  if (!deleting && req.method !== "POST") return fail(405, "method_not_allowed");
  if ((req.rawBody?.length ?? 0) > MAX_BODY_BYTES) return fail(413, "invalid_request");

  const refused = await appCheckRefusal(deps, req);
  if (refused === 401) return fail(401, "unauthorized");
  if (refused === 503) return unavailable();

  const idToken = BEARER.exec(header(req, "authorization") ?? "")?.[1];
  if (!idToken) return fail(401, "unauthorized");
  const purchaseToken = deleting ? null : purchaseTokenOf(deps.config, req.body);
  if (!deleting && purchaseToken === null) return fail(400, "invalid_request");

  const now = deps.now();
  const ip = clientIp(req);
  try {
    const byIp = await hitRateLimits(deps.db, now, [{ name: "ip", key: ip, ...IP_LIMIT }]);
    if (byIp) return limited(byIp.retryAfterSec);

    let uid: string;
    try {
      ({ uid } = await deps.auth.verifyIdToken(idToken));
    } catch (err) {
      // An earlier try deleted the account, but its answer was lost or its last cleanup failed.
      if (deleting && errorCode(err) === "auth/user-not-found") {
        await unlinkPurchases(deps.db, (await deps.auth.issuedTo(idToken)).uid);
        return void res.status(200).json({ deleted: true });
      }
      if (idTokenRejected(err)) return fail(401, "unauthorized");
      throw err;
    }
    const byUser = await hitRateLimits(deps.db, now, [{ name: "user", key: uid, ...USER_LIMIT }]);
    if (byUser) return limited(byUser.retryAfterSec);

    if (purchaseToken === null) {
      // The user goes last: if this stops halfway, the same request still signs in and finishes it.
      await unlinkPurchases(deps.db, uid);
      await deps.auth.deleteUser(uid).catch((err: unknown) => {
        if (errorCode(err) !== "auth/user-not-found") throw err;
      });
      // A purchase linked after the first pass, while the user still existed.
      await unlinkPurchases(deps.db, uid);
      return void res.status(200).json({ deleted: true });
    }

    const { state } = await verifyPurchase(deps, purchaseToken, ip);
    if (state !== "purchased") return void res.status(200).json({ linked: false, state });
    if (!(await linkPurchase(deps.db, purchaseToken, uid, now))) return fail(409, "linked_to_another_account");
    try {
      // Play's answer took time. A user deleted meanwhile must not keep the purchase.
      await deps.auth.verifyIdToken(idToken);
    } catch (err) {
      if (errorCode(err) === "auth/user-not-found") await unlinkPurchases(deps.db, uid);
      if (idTokenRejected(err)) return fail(401, "unauthorized");
      throw err;
    }
    res.status(200).json({ linked: true, state });
  } catch (err) {
    if (err instanceof RateLimitedError) return limited(err.retryAfterSec);
    // The code or class only: messages from the Auth API can name the user.
    logger.error("account request failed", { code: errorCode(err), kind: err instanceof Error ? err.name : "unknown" });
    unavailable();
  }
}
