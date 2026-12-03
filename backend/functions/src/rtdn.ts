import { logger } from "firebase-functions";
import { writePurchase } from "./store";
import { checkWithPlay, type Deps } from "./verify";

// https://developer.android.com/google/play/billing/rtdn-reference
interface DeveloperNotification {
  version?: string;
  packageName?: string;
  eventTimeMillis?: string | number;
  oneTimeProductNotification?: {
    version?: string;
    /** 1 = ONE_TIME_PRODUCT_PURCHASED, 2 = ONE_TIME_PRODUCT_CANCELED */
    notificationType?: number;
    purchaseToken?: string;
    sku?: string;
  };
  voidedPurchaseNotification?: {
    purchaseToken?: string;
    orderId?: string;
    /** 1 = subscription, 2 = one-time */
    productType?: number;
    /** 1 = full refund, 2 = quantity-based partial refund */
    refundType?: number;
  };
  subscriptionNotification?: unknown;
  pendingRefundReviewNotification?: unknown;
  testNotification?: { version?: string };
}

const PRODUCT_TYPE_SUBSCRIPTION = 1;
const REFUND_TYPE_PARTIAL = 2;

export type RtdnOutcome = "ignored" | "test" | "voided" | "refreshed";

export function decodeNotification(base64Data: string): DeveloperNotification | null {
  try {
    const parsed: unknown = JSON.parse(Buffer.from(base64Data, "base64").toString("utf8"));
    return typeof parsed === "object" && parsed !== null ? (parsed as DeveloperNotification) : null;
  } catch {
    return null;
  }
}

/** Throws only when Play or Firestore is unavailable, so that Pub/Sub delivers the message again. */
export async function handleNotification(deps: Deps, base64Data: string): Promise<RtdnOutcome> {
  const notification = decodeNotification(base64Data);
  if (!notification || notification.packageName !== deps.config.packageName) return "ignored";
  if (notification.testNotification) {
    logger.info("RTDN test notification received");
    return "test";
  }

  const voided = notification.voidedPurchaseNotification;
  if (voided) {
    if (typeof voided.purchaseToken !== "string" || voided.purchaseToken === "") return "ignored";
    if (voided.productType === PRODUCT_TYPE_SUBSCRIPTION || voided.refundType === REFUND_TYPE_PARTIAL) return "ignored";
    const eventMs = Number(notification.eventTimeMillis);
    await writePurchase(deps.db, voided.purchaseToken, deps.now(), {
      voidedAtMs: Number.isFinite(eventMs) && eventMs > 0 ? eventMs : deps.now(),
      orderId: typeof voided.orderId === "string" ? voided.orderId : undefined,
    });
    return "voided";
  }

  const oneTime = notification.oneTimeProductNotification;
  if (oneTime) {
    if (typeof oneTime.purchaseToken !== "string" || oneTime.sku !== deps.config.productId) return "ignored";
    // The notification only says that something changed; Play holds the state.
    const update = await checkWithPlay(deps, oneTime.purchaseToken);
    if (!update) return "ignored";
    await writePurchase(deps.db, oneTime.purchaseToken, deps.now(), update);
    return "refreshed";
  }

  return "ignored";
}
