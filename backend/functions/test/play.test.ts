import { beforeEach, describe, expect, it, vi } from "vitest";

const api = vi.hoisted(() => ({ get: vi.fn(), acknowledge: vi.fn(), accessToken: vi.fn() }));

vi.mock("@googleapis/androidpublisher", () => ({
  auth: { GoogleAuth: class { getAccessToken = api.accessToken; } },
  androidpublisher: () => ({
    purchases: { productsv2: { getproductpurchasev2: api.get }, products: { acknowledge: api.acknowledge } },
  }),
}));

import { createPlayApi, PlayUnavailableError } from "../src/play";

const PACKAGE = "com.beatrealms3d.app";
const PRODUCT = "beatrealms3d_pro";
const v2 = (purchaseState: string, acknowledgementState: string, productId = PRODUCT) => ({
  data: {
    kind: "androidpublisher#productPurchaseV2",
    productLineItem: [{ productId, productOfferDetails: { quantity: 1 } }],
    purchaseStateContext: { purchaseState },
    acknowledgementState,
    orderId: "GPA.1",
  },
});

describe("Play Developer API client", () => {
  beforeEach(() => vi.resetAllMocks());

  it("maps a ProductPurchaseV2 response", async () => {
    const play = createPlayApi();
    api.get.mockResolvedValue(v2("PURCHASED", "ACKNOWLEDGEMENT_STATE_PENDING"));
    expect(await play.getPurchase(PACKAGE, PRODUCT, "tok")).toEqual({ state: "purchased", acknowledged: false, orderId: "GPA.1" });
    expect(api.get).toHaveBeenCalledWith({ packageName: PACKAGE, token: "tok" });

    api.get.mockResolvedValue(v2("PENDING", "ACKNOWLEDGEMENT_STATE_PENDING"));
    expect((await play.getPurchase(PACKAGE, PRODUCT, "tok"))?.state).toBe("pending");
    api.get.mockResolvedValue(v2("CANCELLED", "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED"));
    expect(await play.getPurchase(PACKAGE, PRODUCT, "tok")).toMatchObject({ state: "refunded", acknowledged: true });
    api.get.mockResolvedValue(v2("PURCHASE_STATE_UNSPECIFIED", "ACKNOWLEDGEMENT_STATE_UNSPECIFIED"));
    expect((await play.getPurchase(PACKAGE, PRODUCT, "tok"))?.state).toBe("unknown");
  });

  it("treats a token for another product as not a purchase", async () => {
    api.get.mockResolvedValue(v2("PURCHASED", "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED", "something_else"));
    expect(await createPlayApi().getPurchase(PACKAGE, PRODUCT, "tok")).toBeNull();
  });

  it.each([400, 404, 410])("returns null when Play answers %i", async (status) => {
    api.get.mockRejectedValue(Object.assign(new Error("x"), { response: { status } }));
    expect(await createPlayApi().getPurchase(PACKAGE, PRODUCT, "tok")).toBeNull();
  });

  it.each([401, 403, 429, 500, 503])("throws PlayUnavailableError when Play answers %i", async (status) => {
    api.get.mockRejectedValue(Object.assign(new Error("x"), { status }));
    await expect(createPlayApi().getPurchase(PACKAGE, PRODUCT, "tok")).rejects.toBeInstanceOf(PlayUnavailableError);
  });

  it("throws PlayUnavailableError on a network failure", async () => {
    api.get.mockRejectedValue(Object.assign(new Error("socket hang up"), { code: "ECONNRESET" }));
    await expect(createPlayApi().getPurchase(PACKAGE, PRODUCT, "tok")).rejects.toBeInstanceOf(PlayUnavailableError);
  });

  it("throws PlayUnavailableError when the credential server answers 404", async () => {
    api.accessToken.mockRejectedValue(Object.assign(new Error("x"), { status: 404, response: { status: 404 } }));
    await expect(createPlayApi().getPurchase(PACKAGE, PRODUCT, "tok")).rejects.toBeInstanceOf(PlayUnavailableError);
    expect(api.get).not.toHaveBeenCalled();
  });

  it("acknowledges through purchases.products.acknowledge", async () => {
    api.acknowledge.mockResolvedValue({});
    await createPlayApi().acknowledge(PACKAGE, PRODUCT, "tok");
    expect(api.acknowledge).toHaveBeenCalledWith({ packageName: PACKAGE, productId: PRODUCT, token: "tok", requestBody: {} });
  });
});
