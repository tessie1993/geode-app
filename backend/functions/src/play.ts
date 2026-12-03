import { androidpublisher, auth } from "@googleapis/androidpublisher";
import { PLAY_TIMEOUT_MS } from "./config";

export type PurchaseState = "purchased" | "pending" | "refunded" | "unknown";

export interface PlayPurchase {
  state: PurchaseState;
  acknowledged: boolean;
  orderId: string | null;
}

export interface PlayApi {
  /** Resolves to null when Play does not know the token. Throws on anything that may be transient. */
  getPurchase(packageName: string, productId: string, token: string): Promise<PlayPurchase | null>;
  acknowledge(packageName: string, productId: string, token: string): Promise<void>;
}

/** Play could not answer. Callers must report "try again", never "not entitled". */
export class PlayUnavailableError extends Error {}

function httpStatus(err: unknown): number | undefined {
  const e = err as { status?: unknown; code?: unknown; response?: { status?: unknown } };
  const status = e?.response?.status ?? e?.status ?? e?.code;
  const n = typeof status === "string" ? Number(status) : status;
  return typeof n === "number" && Number.isInteger(n) ? n : undefined;
}

// Only these mean "this token is not a purchase of this app". 401/403 are our own misconfiguration
// and 429/5xx are Play's trouble; neither may turn a paying user into a non-owner.
const NOT_A_PURCHASE = new Set([400, 404, 410]);

export function createPlayApi(): PlayApi {
  const googleAuth = new auth.GoogleAuth({ scopes: ["https://www.googleapis.com/auth/androidpublisher"] });
  const client = androidpublisher({
    version: "v3",
    auth: googleAuth,
    timeout: PLAY_TIMEOUT_MS,
  });

  return {
    async getPurchase(packageName, productId, token) {
      // Fetched separately: a 404 from the credential server must not read as Play's "no such purchase".
      try {
        await googleAuth.getAccessToken();
      } catch {
        throw new PlayUnavailableError("no access token");
      }
      let data;
      try {
        ({ data } = await client.purchases.productsv2.getproductpurchasev2({ packageName, token }));
      } catch (err) {
        const status = httpStatus(err);
        if (status !== undefined && NOT_A_PURCHASE.has(status)) return null;
        throw new PlayUnavailableError(`productsv2.get failed: ${status ?? "no status"}`);
      }
      if (!data.productLineItem?.some((item) => item.productId === productId)) return null;
      return {
        state: mapState(data.purchaseStateContext?.purchaseState),
        acknowledged: data.acknowledgementState === "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED",
        orderId: data.orderId ?? null,
      };
    },

    async acknowledge(packageName, productId, token) {
      await client.purchases.products.acknowledge({ packageName, productId, token, requestBody: {} });
    },
  };
}

export function mapState(purchaseState: string | null | undefined): PurchaseState {
  switch (purchaseState) {
    case "PURCHASED":
      return "purchased";
    case "PENDING":
      return "pending";
    case "CANCELLED":
      return "refunded";
    default:
      return "unknown";
  }
}
