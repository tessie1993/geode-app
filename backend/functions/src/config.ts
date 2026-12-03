import { defineBoolean, defineInt, defineString } from "firebase-functions/params";

export const params = {
  packageName: defineString("PACKAGE_NAME", { default: "com.beatrealms3d.app" }),
  productId: defineString("PRODUCT_ID", { default: "beatrealms3d_pro" }),
  rtdnTopic: defineString("RTDN_TOPIC", { default: "play-rtdn" }),
  region: defineString("FUNCTION_REGION", { default: "us-central1" }),
  // Requires the Firebase App Check SDK (Play Integrity provider) in the Android app, which must
  // then send its token in the X-Firebase-AppCheck header. Turning this on before the app ships
  // that makes every request fail with 401.
  enforceAppCheck: defineBoolean("ENFORCE_APP_CHECK", { default: false }),
  // 0 = record distinct installs per purchase but never refuse. N > 0 = refuse a new install while N
  // others were seen in the last 90 days.
  maxInstallsPerToken: defineInt("MAX_INSTALLS_PER_TOKEN", { default: 0 }),
  positiveCacheMinutes: defineInt("POSITIVE_CACHE_MINUTES", { default: 720 }),
};

export interface Config {
  packageName: string;
  productId: string;
  enforceAppCheck: boolean;
  maxInstallsPerToken: number;
  positiveCacheMs: number;
}

export function runtimeConfig(): Config {
  return {
    packageName: params.packageName.value(),
    productId: params.productId.value(),
    enforceAppCheck: params.enforceAppCheck.value(),
    // Only MAX_RECORDED_INSTALLS installs are remembered, so a higher cap could never be reached.
    maxInstallsPerToken: Math.min(params.maxInstallsPerToken.value(), MAX_RECORDED_INSTALLS),
    positiveCacheMs: params.positiveCacheMinutes.value() * 60_000,
  };
}

export const MAX_BODY_BYTES = 4096;
// Generous per IP because mobile carriers put many users behind one address.
export const IP_LIMIT = { limit: 120, windowSec: 600 };
// Across all callers: real first-time checks are as rare as purchases, made-up tokens are not.
export const NEW_TOKEN_LIMIT = { limit: 300, windowSec: 600 };
export const TOKEN_LIMIT = { limit: 12, windowSec: 3600 };
export const MAX_RECORDED_INSTALLS = 50;
// An install not seen for this long gives its slot back, so the cap counts installs in recent use.
export const INSTALL_ACTIVE_MS = 90 * 86_400_000;
// How stale an install's last-seen time may get before a cached answer costs a write to refresh it.
export const INSTALL_TOUCH_MS = 86_400_000;
export const PLAY_TIMEOUT_MS = 10_000;
