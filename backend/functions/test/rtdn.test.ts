import { describe, expect, it } from "vitest";
import { PlayUnavailableError } from "../src/play";
import { decodeNotification, handleNotification } from "../src/rtdn";
import { sha256 } from "../src/store";
import { PACKAGE, PRODUCT, purchased, rtdn, setup, TOKEN } from "./helpers";

const envelope = (body: Record<string, unknown>) =>
  rtdn({ version: "1.0", packageName: PACKAGE, eventTimeMillis: "1503349566168", ...body });
const voided = (over: Record<string, unknown> = {}) =>
  envelope({ voidedPurchaseNotification: { purchaseToken: TOKEN, orderId: "GPA.1", productType: 2, refundType: 1, ...over } });
const oneTime = (notificationType: number, sku = PRODUCT) =>
  envelope({ oneTimeProductNotification: { version: "1.0", notificationType, purchaseToken: TOKEN, sku } });

describe("Play real-time developer notifications", () => {
  it("decodes the documented envelope", () => {
    // The sample `data` value from the RTDN reference.
    const sample =
      "eyAidmVyc2lvbiI6IHN0cmluZywgInBhY2thZ2VOYW1lIjogc3RyaW5nLCAiZXZlbnRUaW1lTWlsbGlzIjogbG9uZywgIm9uZVRpbWVQcm9kdWN0Tm90aWZpY2F0aW9uIjogT25lVGltZVByb2R1Y3ROb3RpZmljYXRpb24sICJzdWJzY3JpcHRpb25Ob3RpZmljYXRpb24iOiBTdWJzY3JpcHRpb25Ob3RpZmljYXRpb24sICJ0ZXN0Tm90aWZpY2F0aW9uIjogVGVzdE5vdGlmaWNhdGlvbiB9";
    expect(decodeNotification(sample)).toBeNull();
    expect(decodeNotification(oneTime(1))?.oneTimeProductNotification).toMatchObject({ notificationType: 1, sku: PRODUCT });
  });

  it("revokes after a voided-purchase notification without asking Play again", async () => {
    const { verify, deps, play, db } = setup();
    expect((await verify()).body).toMatchObject({ entitled: true });
    expect(await handleNotification(deps, voided())).toBe("voided");

    const res = await verify();
    expect(res.status).toBe(200);
    expect(res.body).toMatchObject({ entitled: false, state: "refunded" });
    expect(play.getPurchase).toHaveBeenCalledTimes(1);
    expect(db.docs.get(`purchases/${sha256(TOKEN)}`)).toMatchObject({ voided: true, voidedAt: new Date(1503349566168) });
  });

  it("records a void for a token it has never seen, and stays refunded when delivered twice", async () => {
    const { verify, deps, play, db } = setup();
    await handleNotification(deps, voided());
    await handleNotification(deps, voided());
    expect(db.purchases()).toHaveLength(1);
    expect((await verify()).body).toMatchObject({ entitled: false, state: "refunded" });
    expect(play.getPurchase).not.toHaveBeenCalled();
  });

  it("ignores subscription voids and partial refunds", async () => {
    const { deps, db } = setup();
    expect(await handleNotification(deps, voided({ productType: 1 }))).toBe("ignored");
    expect(await handleNotification(deps, voided({ refundType: 2 }))).toBe("ignored");
    expect(db.docs.size).toBe(0);
  });

  it("refreshes from Play and acknowledges on ONE_TIME_PRODUCT_PURCHASED", async () => {
    const { deps, play, db } = setup();
    expect(await handleNotification(deps, oneTime(1))).toBe("refreshed");
    expect(play.acknowledge).toHaveBeenCalledTimes(1);
    expect(db.docs.get(`purchases/${sha256(TOKEN)}`)).toMatchObject({ state: "purchased", acknowledged: true });
  });

  it("marks the purchase refunded on ONE_TIME_PRODUCT_CANCELED once Play confirms", async () => {
    const { verify, deps, play } = setup();
    await verify();
    play.getPurchase.mockResolvedValue(purchased({ state: "refunded", acknowledged: true }));
    expect(await handleNotification(deps, oneTime(2))).toBe("refreshed");
    expect((await verify()).body).toMatchObject({ entitled: false, state: "refunded" });
  });

  it("throws when Play is down so Pub/Sub redelivers", async () => {
    const { deps, play } = setup();
    play.getPurchase.mockRejectedValue(new PlayUnavailableError("503"));
    await expect(handleNotification(deps, oneTime(1))).rejects.toBeInstanceOf(PlayUnavailableError);
  });

  it("ignores test messages, other packages, other products, subscriptions and garbage", async () => {
    const { deps, play, db } = setup();
    expect(await handleNotification(deps, envelope({ testNotification: { version: "1.0" } }))).toBe("test");
    expect(await handleNotification(deps, rtdn({ packageName: "com.other.app", voidedPurchaseNotification: { purchaseToken: TOKEN } }))).toBe("ignored");
    expect(await handleNotification(deps, oneTime(1, "other_sku"))).toBe("ignored");
    expect(await handleNotification(deps, envelope({ subscriptionNotification: { notificationType: 4, purchaseToken: TOKEN } }))).toBe("ignored");
    expect(await handleNotification(deps, "%%% not base64 json")).toBe("ignored");
    expect(play.getPurchase).not.toHaveBeenCalled();
    expect(db.docs.size).toBe(0);
  });
});
