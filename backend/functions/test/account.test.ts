import { describe, expect, it } from "vitest";
import { handleAccountRequest } from "../src/account";
import { USER_LIMIT } from "../src/config";
import { handleNotification } from "../src/rtdn";
import { sha256 } from "../src/store";
import { authError, PACKAGE, PRODUCT, purchased, rtdn, setup, TOKEN } from "./helpers";

const ANN = "id-token-of-ann-0001";
const BOB = "id-token-of-bob-0001";
const DOC = `purchases/${sha256(TOKEN)}`;

function accounts(config: Parameters<typeof setup>[0] = {}) {
  const s = setup(config);
  const call = (method: string, idToken: string | null, body: unknown, headers: Record<string, string> = {}) =>
    s.post(
      body,
      {
        method,
        headers: {
          "content-type": "application/json",
          "x-forwarded-for": "198.51.100.7",
          ...(idToken === null ? {} : { authorization: `Bearer ${idToken}` }),
          ...headers,
        },
      },
      handleAccountRequest,
    );
  const link = (idToken: string | null, over: Record<string, unknown> = {}, headers?: Record<string, string>) =>
    call("POST", idToken, { packageName: PACKAGE, productId: PRODUCT, purchaseToken: TOKEN, ...over }, headers);
  const remove = (idToken: string | null) => call("DELETE", idToken, {});
  return { ...s, call, link, remove };
}

describe("linking a purchase", () => {
  it("files a purchase Play confirms under the signed-in user, without the token itself", async () => {
    const { link, db, clock } = accounts();
    const res = await link(ANN);
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ linked: true, state: "purchased" });
    expect(db.docs.get(DOC)).toMatchObject({ uid: "uid-ann", linkedAt: new Date(clock.ms), state: "purchased" });
    expect(JSON.stringify([...db.docs])).not.toContain(TOKEN);
  });

  it("answers the same for the same user again", async () => {
    const { link } = accounts();
    await link(ANN);
    expect((await link(ANN)).body).toMatchObject({ linked: true });
  });

  it("leaves a purchase with the account that has it", async () => {
    const { link, db } = accounts();
    await link(ANN);
    const res = await link(BOB);
    expect(res.status).toBe(409);
    expect(res.body).toEqual({ error: "linked_to_another_account" });
    expect(db.docs.get(DOC)).toMatchObject({ uid: "uid-ann" });
  });

  it.each(["pending", "refunded"] as const)("does not link a %s purchase", async (state) => {
    const { link, play, db } = accounts();
    play.getPurchase.mockResolvedValue(purchased({ state }));
    expect((await link(ANN)).body).toEqual({ linked: false, state });
    expect(db.docs.get(DOC)?.uid).toBeUndefined();
  });

  it("does not link a token Play does not know", async () => {
    const { link, play, db } = accounts();
    play.getPurchase.mockResolvedValue(null);
    expect((await link(ANN)).body).toEqual({ linked: false, state: "unknown" });
    expect(db.purchases()).toHaveLength(0);
  });

  it("keeps the link through later checks and a refund", async () => {
    const { link, verify, deps, db, clock } = accounts();
    await link(ANN);
    clock.ms += 13 * 3_600_000;
    await verify();
    expect(db.docs.get(DOC)).toMatchObject({ uid: "uid-ann" });
    await handleNotification(
      deps,
      rtdn({ packageName: PACKAGE, voidedPurchaseNotification: { purchaseToken: TOKEN, productType: 2, refundType: 1 } }),
    );
    expect(db.docs.get(DOC)).toMatchObject({ uid: "uid-ann", voided: true });
    expect((await link(ANN)).body).toEqual({ linked: false, state: "refunded" });
  });

  it.each([
    ["another package", { packageName: "com.other.app" }],
    ["another product", { productId: "other" }],
    ["a bad token", { purchaseToken: "abc" }],
  ])("rejects %s without calling Play", async (_name, over) => {
    const { link, play } = accounts();
    expect((await link(ANN, over)).status).toBe(400);
    expect(play.getPurchase).not.toHaveBeenCalled();
  });
});

describe("who is asking", () => {
  it("refuses a request without an ID token or with a forged one, before Play", async () => {
    const { link, play } = accounts();
    expect((await link(null)).status).toBe(401);
    expect((await link("a-forged-token-00001")).status).toBe(401);
    expect(play.getPurchase).not.toHaveBeenCalled();
  });

  it.each(["auth/id-token-expired", "auth/id-token-revoked", "auth/user-disabled", "auth/user-not-found"])(
    "answers 401 for %s",
    async (code) => {
      const { link, deps } = accounts();
      deps.auth.verifyIdToken = () => Promise.reject(authError(code));
      expect((await link(ANN)).status).toBe(401);
    },
  );

  it.each([
    ["the Auth API is down", authError("auth/internal-error")],
    ["Google's keys cannot be fetched", authError("auth/argument-error", "Error fetching public keys for Google certs")],
  ])("answers 503, not 401, when %s", async (_name, err) => {
    const { link, deps } = accounts();
    deps.auth.verifyIdToken = () => Promise.reject(err);
    const res = await link(ANN);
    expect(res.status).toBe(503);
    expect(res.headers["Retry-After"]).toBe("60");
  });

  it("limits one user's requests", async () => {
    const { link } = accounts();
    for (let i = 0; i < USER_LIMIT.limit; i++) expect((await link(ANN)).status).toBe(200);
    expect((await link(ANN)).status).toBe(429);
  });

  it("holds the endpoint to App Check when that is enforced", async () => {
    const { link } = accounts({ enforceAppCheck: true });
    expect((await link(ANN)).status).toBe(401);
    expect((await link(ANN, {}, { "x-firebase-appcheck": "good-app-check" })).status).toBe(200);
  });

  it("takes only POST and DELETE", async () => {
    const { call } = accounts();
    expect((await call("GET", ANN, {})).status).toBe(405);
  });
});

describe("deleting the account", () => {
  it("removes the user from their purchases, then the user, and keeps the purchase record", async () => {
    const { link, remove, deps, db } = accounts();
    await link(ANN);
    const res = await remove(ANN);
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ deleted: true });
    expect(deps.auth.deleteUser).toHaveBeenCalledWith("uid-ann");
    expect(db.docs.get(DOC)).toMatchObject({ state: "purchased", orderId: "GPA.1234-5678-9012-34567" });
    expect(db.docs.get(DOC)).not.toHaveProperty("uid");
    expect(db.docs.get(DOC)).not.toHaveProperty("linkedAt");
    expect((await link(BOB)).body).toMatchObject({ linked: true });
  });

  it("does not touch another user's purchase", async () => {
    const { link, remove, db } = accounts();
    await link(ANN);
    await remove(BOB);
    expect(db.docs.get(DOC)).toMatchObject({ uid: "uid-ann" });
  });

  it("answers deleted when an earlier try already did it", async () => {
    const { remove, deps } = accounts();
    deps.auth.verifyIdToken = () => Promise.reject(authError("auth/user-not-found"));
    expect((await remove(ANN)).body).toEqual({ deleted: true });
  });

  it("keeps no link made while the account was being deleted", async () => {
    const { link, remove, deps, db } = accounts();
    deps.auth.deleteUser = async () => void (await link(ANN));
    expect((await remove(ANN)).status).toBe(200);
    expect(db.docs.get(DOC)).toMatchObject({ state: "purchased" });
    expect(db.docs.get(DOC)).not.toHaveProperty("uid");
  });

  it("keeps no link made after the account was deleted", async () => {
    const { link, remove, deps, play, db } = accounts();
    const signedIn = deps.auth.verifyIdToken;
    play.getPurchase.mockImplementation(async () => {
      expect((await remove(ANN)).status).toBe(200);
      deps.auth.verifyIdToken = () => Promise.reject(authError("auth/user-not-found"));
      return purchased();
    });
    expect((await link(ANN)).status).toBe(401);
    expect(db.docs.get(DOC)).toMatchObject({ state: "purchased" });
    expect(db.docs.get(DOC)).not.toHaveProperty("uid");
    deps.auth.verifyIdToken = signedIn;
    play.getPurchase.mockResolvedValue(purchased());
    expect((await link(BOB)).body).toMatchObject({ linked: true });
  });

  it("finishes the cleanup on a retry after the user is gone", async () => {
    const { link, remove, deps, db } = accounts();
    await link(ANN);
    deps.auth.verifyIdToken = () => Promise.reject(authError("auth/user-not-found"));
    expect((await remove(ANN)).body).toEqual({ deleted: true });
    expect(db.docs.get(DOC)).not.toHaveProperty("uid");
  });

  it("asks to try again when the user could not be deleted", async () => {
    const { remove, deps } = accounts();
    deps.auth.deleteUser = () => Promise.reject(authError("auth/internal-error"));
    expect((await remove(ANN)).status).toBe(503);
  });

  it("needs a signed-in user", async () => {
    const { remove, deps } = accounts();
    expect((await remove(null)).status).toBe(401);
    expect(deps.auth.deleteUser).not.toHaveBeenCalled();
  });
});
