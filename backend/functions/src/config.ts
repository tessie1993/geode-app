import { defineBoolean, defineInt, defineString } from "firebase-functions/params";

export const params = {
  packageName: defineString("PACKAGE_NAME", { default: "com.beatrealms3d.app" }),
  productId: defineString("PRODUCT_ID", { default: "beatrealms3d_pro" }),
  rtdnTopic: defineString("RTDN_TOPIC", { default: "play-rtdn" }),
  // Not FUNCTION_REGION: the Firebase CLI keeps that name for itself and refuses to deploy with it.
  region: defineString("DEPLOY_REGION", { default: "us-central1" }),
  // Requires the Firebase App Check SDK (Play Integrity provider) in the Android app, which must
  // then send its token in the X-Firebase-AppCheck header. Turning this on before the app ships
  // that makes every request fail with 401.
  enforceAppCheck: defineBoolean("ENFORCE_APP_CHECK", { default: false }),
  // The Android app's Firebase App ID (1:<project number>:android:<hex>, Firebase console > Project
  // settings), not its package name. Needed with ENFORCE_APP_CHECK: a token issued to any other app
  // registered in the project is refused, and while this is empty every request gets 503.
  appCheckAppId: defineString("APP_CHECK_APP_ID", { default: "" }),
  // 0 = record distinct installs per purchase but never refuse. N > 0 = refuse a new install while N
  // others were seen in the last 90 days; requests must then prove an install key (see verify.ts).
  maxInstallsPerToken: defineInt("MAX_INSTALLS_PER_TOKEN", { default: 0 }),
  positiveCacheMinutes: defineInt("POSITIVE_CACHE_MINUTES", { default: 720 }),
};

export interface Config {
  packageName: string;
  productId: string;
  enforceAppCheck: boolean;
  appCheckAppId: string;
  maxInstallsPerToken: number;
  positiveCacheMs: number;
}

export function runtimeConfig(): Config {
  return {
    packageName: params.packageName.value(),
    productId: params.productId.value(),
    enforceAppCheck: params.enforceAppCheck.value(),
    appCheckAppId: params.appCheckAppId.value().trim(),
    // Only MAX_RECORDED_INSTALLS installs are remembered, so a higher cap could never be reached.
    maxInstallsPerToken: Math.min(params.maxInstallsPerToken.value(), MAX_RECORDED_INSTALLS),
    positiveCacheMs: params.positiveCacheMinutes.value() * 60_000,
  };
}

export const MAX_BODY_BYTES = 4096;
// Generous per IP because mobile carriers put many users behind one address.
export const IP_LIMIT = { limit: 120, windowSec: 600 };
// Never-seen tokens that Play did not confirm, per IP: a buyer's token is confirmed, made-up ones are not.
export const UNCONFIRMED_IP_LIMIT = { limit: 5, windowSec: 600 };
// The same across all callers, so that a flood from many addresses cannot use up the Play API quota.
export const NEW_TOKEN_LIMIT = { limit: 300, windowSec: 600 };
// Requests to the account endpoint by one signed-in user.
export const USER_LIMIT = { limit: 30, windowSec: 3600 };
export const TOKEN_LIMIT = { limit: 12, windowSec: 3600 };
export const MAX_RECORDED_INSTALLS = 50;
// An install not seen for this long gives its slot back, so the cap counts installs in recent use.
export const INSTALL_ACTIVE_MS = 90 * 86_400_000;
// How stale an install's last-seen time may get before a cached answer costs a write to refresh it.
export const INSTALL_TOUCH_MS = 86_400_000;
// How far an install proof's signing time may be from ours, either way.
export const INSTALL_PROOF_MAX_SKEW_MS = 600_000;
export const PLAY_TIMEOUT_MS = 10_000;
