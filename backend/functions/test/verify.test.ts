import { describe, expect, it, vi } from "vitest";
import { PlayUnavailableError } from "../src/play";
import type { Firestore } from "firebase-admin/firestore";
import { provenInstallHash, sha256, writePurchase } from "../src/store";
import { ipBucket } from "../src/verify";
import { newInstall, purchased, setup, TOKEN } from "./helpers";

describe("verifyPurchase", () => {
  it("grants a purchased token, acknowledges it and stores it under the token's hash", async () => {
    const { verify, play, db, clock } = setup();
    const res = await verify();
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ entitled: true, state: "purchased", acknowledged: true, checkedAt: clock.ms });
    expect(play.acknowledge).toHaveBeenCalledTimes(1);
    const doc = db.docs.get(`purchases/${sha256(TOKEN)}`);
    expect(doc).toMatchObject({ state: "purchased", acknowledged: true, orderId: "GPA.1234-5678-9012-34567" });
    expect(doc?.firstSeenAt).toEqual(new Date(clock.ms));
    expect(doc?.lastCheckedAt).toEqual(new Date(clock.ms));
    expect(JSON.stringify([...db.docs])).not.toContain(TOKEN);
    expect(JSON.stringify([...db.docs])).not.toContain("198.51.100.7");
  });

  it("does not grant or acknowledge a pending purchase", async () => {
    const { verify, play } = setup();
    play.getPurchase.mockResolvedValue(purchased({ state: "pending" }));
    const res = await verify();
    expect(res.body).toMatchObject({ entitled: false, state: "pending", acknowledged: false });
    expect(play.acknowledge).not.toHaveBeenCalled();
  });

  it("reports a purchase Play has cancelled as refunded", async () => {
    const { verify, play } = setup();
    play.getPurchase.mockResolvedValue(purchased({ state: "refunded", acknowledged: true }));
    expect((await verify()).body).toMatchObject({ entitled: false, state: "refunded" });
  });

  it("answers unknown, and stores nothing, for a token Play does not know", async () => {
    const { verify, play, db } = setup();
    play.getPurchase.mockResolvedValue(null);
    const res = await verify();
    expect(res.status).toBe(200);
    expect(res.body).toMatchObject({ entitled: false, state: "unknown" });
    expect(db.purchases()).toHaveLength(0);
  });

  it.each([
    ["wrong package", { packageName: "com.other.app" }],
    ["wrong product", { productId: "other_product" }],
    ["short token", { purchaseToken: "abc" }],
    ["token with illegal characters", { purchaseToken: "a".repeat(30) + " <script>" }],
    ["non-string token", { purchaseToken: { $ne: "" } }],
    ["oversized token", { purchaseToken: "a".repeat(2001) }],
    ["bad install id", { installId: "x" }],
    ["install key without a signature", { installKey: newInstall().installKey }],
    ["non-integer signing time", { ...newInstall().fields(0), installSignedAt: "now" }],
  ])("rejects %s without calling Play", async (_name, over) => {
    const { verify, play, db } = setup();
    const res = await verify(over);
    expect(res.status).toBe(400);
    expect(res.body).toEqual({ error: "invalid_request" });
    expect(play.getPurchase).not.toHaveBeenCalled();
    expect(db.docs.size).toBe(0);
  });

  it("rejects non-POST, non-JSON, non-object and oversized requests", async () => {
    const { verify, post, play } = setup();
    expect((await verify({}, { method: "GET" })).status).toBe(405);
    expect((await verify({}, { headers: { "content-type": "text/plain" } })).status).toBe(400);
    expect((await post("not json")).status).toBe(400);
    expect((await post([1, 2])).status).toBe(400);
    expect((await verify({}, { rawBody: Buffer.alloc(4097) })).status).toBe(413);
    expect(play.getPurchase).not.toHaveBeenCalled();
  });

  it("limits requests per token", async () => {
    const { verify, play } = setup();
    for (let i = 0; i < 12; i++) expect((await verify()).status).toBe(200);
    const res = await verify({}, { headers: { "content-type": "application/json", "x-forwarded-for": "203.0.113.9" } });
    expect(res.status).toBe(429);
    expect(res.body).toEqual({ error: "rate_limited" });
    expect(Number(res.headers["Retry-After"])).toBeGreaterThan(0);
    expect(play.getPurchase).toHaveBeenCalledTimes(1);
  });

  it("does not spend the per-token limit on 'try again' answers, only the per-IP one", async () => {
    const { verify, play } = setup();
    play.getPurchase.mockRejectedValue(new PlayUnavailableError("productsv2.get failed: 503"));
    for (let i = 0; i < 20; i++) expect((await verify()).status).toBe(503);
    play.getPurchase.mockResolvedValue(purchased());
    expect((await verify()).status).toBe(200);

    play.getPurchase.mockRejectedValue(new PlayUnavailableError("productsv2.get failed: 503"));
    for (let i = 0; i < 99; i++) expect((await verify({ purchaseToken: `${TOKEN}${i}` })).status).toBe(503);
    expect((await verify({ purchaseToken: `${TOKEN}x` })).status).toBe(429);
  });

  it("limits requests per IP, using the address Google appended, and recovers in the next window", async () => {
    const { verify, clock } = setup();
    const from = (spoofed: string) => ({ headers: { "content-type": "application/json", "x-forwarded-for": `${spoofed}, 198.51.100.7` } });
    for (let i = 0; i < 120; i++) {
      expect((await verify({ purchaseToken: `${TOKEN}${i}` }, from(`10.0.0.${i}`))).status).toBe(200);
    }
    expect((await verify({ purchaseToken: `${TOKEN}x` }, from("10.9.9.9"))).status).toBe(429);
    clock.ms += 600_000;
    expect((await verify({ purchaseToken: `${TOKEN}x` }, from("10.9.9.9"))).status).toBe(200);
  });

  it("keys IPv6 callers by their /64, however the address is written", () => {
    expect(ipBucket("2600:1f18::dead:beef")).toBe("2600:1f18:0:0");
    expect(ipBucket("2600:1F18:0:0:1:2:3:4")).toBe("2600:1f18:0:0");
    expect(ipBucket("2001:db8:1:2::9")).toBe("2001:db8:1:2");
    expect(ipBucket("::1")).toBe("0:0:0:0");
    expect(ipBucket("::ffff:198.51.100.7")).toBe("198.51.100.7");
    expect(ipBucket("198.51.100.7")).toBe("198.51.100.7");
  });

  const from = (i: number) => ({ headers: { "content-type": "application/json", "x-forwarded-for": `10.${i >> 8}.${i & 255}.1` } });

  it("answers 'try again' once the shared ceiling for tokens Play did not confirm is spent", async () => {
    const { verify, play } = setup();
    play.getPurchase.mockResolvedValue(null);
    for (let i = 0; i < 300; i++) expect((await verify({ purchaseToken: `${TOKEN}${i}` }, from(i))).status).toBe(200);
    expect((await verify({ purchaseToken: `${TOKEN}x` }, from(999))).status).toBe(503);
    expect(play.getPurchase).toHaveBeenCalledTimes(300);
  });

  it("does not let made-up tokens use up a buyer's first verification", async () => {
    const { verify, play } = setup();
    play.getPurchase.mockImplementation(async (_pkg, _product, token) => (token === TOKEN ? purchased() : null));
    // Three addresses at the full per-IP rate: 360 lookups, more than the whole shared ceiling of 300.
    const answers: number[] = [];
    for (let i = 0; i < 360; i++) answers.push((await verify({ purchaseToken: `${TOKEN}fake${i}` }, from(i % 3))).status);
    expect(answers.filter((status) => status === 200)).toHaveLength(15);
    expect(answers.filter((status) => status === 429)).toHaveLength(345);
    expect(play.getPurchase).toHaveBeenCalledTimes(15);

    const buyer = await verify({}, from(7));
    expect(buyer.status).toBe(200);
    expect(buyer.body).toMatchObject({ entitled: true, state: "purchased" });
  });

  it("refuses an address more never-seen tokens once Play has rejected five from it, with Retry-After", async () => {
    const { verify, play, clock } = setup();
    play.getPurchase.mockResolvedValue(null);
    for (let i = 0; i < 5; i++) expect((await verify({ purchaseToken: `${TOKEN}${i}` })).body).toMatchObject({ state: "unknown" });
    const res = await verify({ purchaseToken: `${TOKEN}x` });
    expect(res.status).toBe(429);
    expect(res.body).toEqual({ error: "rate_limited" });
    expect(Number(res.headers["Retry-After"])).toBeGreaterThan(0);
    expect(play.getPurchase).toHaveBeenCalledTimes(5);
    clock.ms += 600_000;
    expect((await verify({ purchaseToken: `${TOKEN}x` })).status).toBe(200);
  });

  it("charges neither budget for a first verification that Play confirms, or that Play could not answer", async () => {
    const { verify, play, db } = setup();
    // More confirmed first-time checks than the shared ceiling, from few enough addresses to pass the per-IP limit.
    for (let i = 0; i < 320; i++) expect((await verify({ purchaseToken: `${TOKEN}${i}` }, from(i % 4))).status).toBe(200);
    play.getPurchase.mockRejectedValue(new PlayUnavailableError("productsv2.get failed: 503"));
    for (let i = 0; i < 20; i++) expect((await verify({ purchaseToken: `${TOKEN}down${i}` }, from(9))).status).toBe(503);
    const counters = [...db.docs].filter(([path]) => /^rateLimits\/(miss|new)_/.test(path));
    expect(counters.length).toBeGreaterThan(0);
    expect(counters.every(([, data]) => data.count === 0)).toBe(true);
  });

  it("drops a Play answer that is older than the stored check", async () => {
    const { db } = setup();
    const write = (state: "purchased" | "refunded", startedAtMs: number, checkedAtMs: number) =>
      writePurchase(db as unknown as Firestore, TOKEN, checkedAtMs, { state, acknowledged: true, startedAtMs, checkedAtMs });
    await write("refunded", 20, 30);
    expect((await write("purchased", 10, 40)).state).toBe("refunded");
    expect((await write("purchased", 35, 45)).state).toBe("purchased");
  });

  it("acknowledges once: skips it when Play or the cache already says acknowledged", async () => {
    const { verify, play, clock } = setup();
    play.getPurchase.mockResolvedValue(purchased({ acknowledged: true }));
    expect((await verify()).body).toMatchObject({ entitled: true, acknowledged: true });
    expect(play.acknowledge).not.toHaveBeenCalled();

    clock.ms += 60_000;
    const again = await verify();
    expect(again.body).toMatchObject({ entitled: true, acknowledged: true, checkedAt: clock.ms - 60_000 });
    expect(play.getPurchase).toHaveBeenCalledTimes(1);
  });

  it("still grants when acknowledging fails, and tries again on the next check", async () => {
    const { verify, play } = setup();
    play.acknowledge.mockRejectedValueOnce(new Error("409"));
    expect((await verify()).body).toMatchObject({ entitled: true, acknowledged: false });
    expect((await verify()).body).toMatchObject({ entitled: true, acknowledged: true });
    expect(play.acknowledge).toHaveBeenCalledTimes(2);
  });

  it("asks Play again once the cached result is older than the cache window", async () => {
    const { verify, play, clock } = setup();
    await verify();
    clock.ms += 12 * 3_600_000 + 1;
    play.getPurchase.mockResolvedValue(purchased({ state: "refunded", acknowledged: true }));
    expect((await verify()).body).toMatchObject({ entitled: false, state: "refunded" });
  });

  it("answers 503, never entitled:false, when Play is down, and keeps the stored state", async () => {
    const { verify, play, db, clock } = setup();
    await verify();
    clock.ms += 13 * 3_600_000;
    play.getPurchase.mockRejectedValue(new PlayUnavailableError("productsv2.get failed: 503"));
    const res = await verify();
    expect(res.status).toBe(503);
    expect(res.body).toEqual({ error: "unavailable" });
    expect(res.headers["Retry-After"]).toBe("60");
    expect(db.docs.get(`purchases/${sha256(TOKEN)}`)).toMatchObject({ state: "purchased" });
  });

  it("answers 503 when Firestore fails", async () => {
    const { verify, db } = setup();
    db.runTransaction = async () => {
      throw new Error("deadline exceeded: secret internal detail");
    };
    const res = await verify();
    expect(res.status).toBe(503);
    expect(JSON.stringify(res.body)).not.toContain("secret");
  });

  it("counts distinct installs without refusing any while the cap is off", async () => {
    const { verify, db } = setup();
    for (const id of ["install-aaaaaaaaaaaa", "install-bbbbbbbbbbbb", "install-aaaaaaaaaaaa"]) {
      expect((await verify({ installId: id })).body).toMatchObject({ entitled: true });
    }
    const doc = db.docs.get(`purchases/${sha256(TOKEN)}`);
    expect(doc?.installCount).toBe(2);
    expect(JSON.stringify(doc)).not.toContain("install-a");
  });

  it("refuses installs beyond the cap when one is configured", async () => {
    const { verify, clock } = setup({ maxInstallsPerToken: 1 });
    const [a, b] = [newInstall(), newInstall()];
    expect((await verify(a.fields(clock.ms))).body).toMatchObject({ entitled: true });
    expect((await verify(b.fields(clock.ms))).body).toMatchObject({ entitled: false, state: "purchased" });
    expect((await verify(a.fields(clock.ms))).body).toMatchObject({ entitled: true });
    expect((await verify()).status).toBe(400);
  });

  it("holds the cap against proven install keys only, whatever installId is sent", async () => {
    const { verify, clock, db, play } = setup({ maxInstallsPerToken: 1 });
    const [a, b] = [newInstall(), newInstall()];
    expect((await verify(a.fields(clock.ms))).body).toMatchObject({ entitled: true });

    // A second device cannot get in by naming an id, the first device's or any other: under a cap an id alone is not an identity.
    for (const installId of ["install-aaaaaaaaaaaa", "install-bbbbbbbbbbbb"]) {
      expect((await verify({ installId })).status).toBe(400);
      expect((await verify({ ...b.fields(clock.ms), installId })).body).toMatchObject({ entitled: false, state: "purchased" });
    }
    // Nor with the first device's key: it cannot sign for it.
    for (const forged of [
      { ...b.fields(clock.ms), installKey: a.installKey },
      a.fields(clock.ms, TOKEN, b.privateKey),
      a.fields(clock.ms, `${TOKEN}other`),
      { ...a.fields(clock.ms), installSignedAt: clock.ms + 1 },
    ]) {
      const res = await verify(forged);
      expect(res.status).toBe(400);
      expect(res.body).toEqual({ error: "invalid_request" });
    }
    expect((await verify(newInstall("secp384r1").fields(clock.ms))).status).toBe(400);
    expect(db.docs.get(`purchases/${sha256(TOKEN)}`)).toMatchObject({ installCount: 1 });
    expect(play.getPurchase).toHaveBeenCalledTimes(1);
  });

  it("accepts the install proof the Android app builds", async () => {
    // Built by the app's HttpServerVerifier with a software P-256 key; HttpServerVerifierTest.kt holds the same text.
    const fromTheApp =
      '{"packageName":"com.beatrealms3d.app","productId":"beatrealms3d_pro",' +
      '"purchaseToken":"abcdefghijklmnop.AO-J1Oz_example-purchase-token_0123456789",' +
      '"installKey":"MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE8a1vn9506lTB/kopFihiHjJ2W965qDROnOTeZJg+PTkEb/UmL2yo1RkpMXttN0YcNM3RJvAev29ltFylalLV7w==",' +
      '"installSignedAt":1796212800000,' +
      '"installSignature":"MEUCIQCkqEPtYZNWJw3V1UJiM9GjGpozWYyOoHnkIYVHfc9PEgIgSLyzSLKme/hdkRHuLNpRDHJqfZoZUM7tb/a43h0SFoI="}';
    const { post, clock, db } = setup({ maxInstallsPerToken: 1 });
    expect(JSON.parse(fromTheApp).installSignedAt).toBe(clock.ms);
    const res = await post(JSON.parse(fromTheApp), { rawBody: Buffer.from(fromTheApp) });
    expect(res.status).toBe(200);
    expect(res.body).toMatchObject({ entitled: true, state: "purchased" });
    expect(db.docs.get(`purchases/${sha256(TOKEN)}`)).toMatchObject({ installCount: 1 });
    const tampered = fromTheApp.replace("MEUCIQCk", "MEUCIQCl");
    expect((await post(JSON.parse(tampered))).status).toBe(400);
  });

  it("does not count installs recorded from a bare installId towards a cap turned on later", async () => {
    const { verify, clock, deps, db } = setup();
    for (const installId of ["install-aaaaaaaaaaaa", "install-bbbbbbbbbbbb"]) await verify({ installId });
    expect(db.docs.get(`purchases/${sha256(TOKEN)}`)).toMatchObject({ installCount: 2 });
    deps.config.maxInstallsPerToken = 1;
    const [a, b] = [newInstall(), newInstall()];
    expect((await verify(a.fields(clock.ms))).body).toMatchObject({ entitled: true });
    expect((await verify(b.fields(clock.ms))).body).toMatchObject({ entitled: false });
    const write = (installHash: string) =>
      writePurchase(db as unknown as Firestore, TOKEN, clock.ms, { installHash, installCap: 5 });
    expect((await write(sha256("install:install-cccccccccccc").slice(0, 32))).installRefused).toBe(true);
  });

  it("answers an install proof signed too long ago, or by a clock that is off, with the server's time", async () => {
    const { verify, clock, play } = setup({ maxInstallsPerToken: 1 });
    const a = newInstall();
    for (const signedAt of [clock.ms - 600_001, clock.ms + 600_001]) {
      const res = await verify(a.fields(signedAt));
      expect(res.status).toBe(400);
      expect(res.body).toEqual({ error: "stale_install_proof", serverTime: clock.ms });
    }
    expect(play.getPurchase).not.toHaveBeenCalled();
    expect((await verify(a.fields(clock.ms - 600_000))).body).toMatchObject({ entitled: true });
  });

  it("frees a capped slot once its install has not been seen for 90 days", async () => {
    const { verify, clock } = setup({ maxInstallsPerToken: 1 });
    const day = 86_400_000;
    const [a, b] = [newInstall(), newInstall()];
    expect((await verify(a.fields(clock.ms))).body).toMatchObject({ entitled: true });
    clock.ms += 89 * day;
    expect((await verify(b.fields(clock.ms))).body).toMatchObject({ entitled: false, state: "purchased" });
    clock.ms += 2 * day;
    expect((await verify(b.fields(clock.ms))).body).toMatchObject({ entitled: true });
    expect((await verify(a.fields(clock.ms))).body).toMatchObject({ entitled: false, state: "purchased" });
  });

  it("keeps the slot of an install that still checks in, even from the cache", async () => {
    const { verify, clock, play } = setup({ maxInstallsPerToken: 1, positiveCacheMs: 1000 * 86_400_000 });
    const [a, b] = [newInstall(), newInstall()];
    for (let i = 0; i < 5; i++) {
      expect((await verify(a.fields(clock.ms))).body).toMatchObject({ entitled: true });
      clock.ms += 40 * 86_400_000;
    }
    expect((await verify(b.fields(clock.ms))).body).toMatchObject({ entitled: false });
    expect(play.getPurchase).toHaveBeenCalledTimes(1);
  });

  it("reads installs stored before they carried a last-seen time, dating them from the last check", async () => {
    const { verify, clock, db } = setup({ maxInstallsPerToken: 1 });
    const [a, b] = [newInstall(), newInstall()];
    const old = provenInstallHash(a.publicKey.export({ format: "der", type: "spki" }));
    db.docs.set(`purchases/${sha256(TOKEN)}`, {
      state: "purchased",
      acknowledged: true,
      orderId: null,
      firstSeenAt: new Date(clock.ms - 400 * 86_400_000),
      lastCheckedAt: new Date(clock.ms - 3_600_000),
      installs: [old],
      installCount: 1,
    });
    expect((await verify(b.fields(clock.ms))).body).toMatchObject({ entitled: false });
    expect((await verify(a.fields(clock.ms))).body).toMatchObject({ entitled: true });
    clock.ms += 91 * 86_400_000;
    expect((await verify(b.fields(clock.ms))).body).toMatchObject({ entitled: true });
    expect(db.docs.get(`purchases/${sha256(TOKEN)}`)).toMatchObject({ installCount: 1 });
  });

  it("decides the cap from the stored installs, not from what the caller read earlier", async () => {
    const { db } = setup();
    const write = (installHash: string) =>
      writePurchase(db as unknown as Firestore, TOKEN, 1, { state: "purchased", installHash, installCap: 1 });
    // Both callers read an empty record before either wrote.
    const [first, second] = await Promise.all([newInstall(), newInstall()].map((i) => write(provenInstallHash(i.publicKey.export({ format: "der", type: "spki" })))));
    expect([first.installRefused, second.installRefused]).toEqual([false, true]);
    expect(second.installCount).toBe(1);
  });

  it("requires a valid App Check token only when enforcement is on", async () => {
    const { verify } = setup({ enforceAppCheck: true });
    const headers = { "content-type": "application/json" };
    expect((await verify({}, { headers })).status).toBe(401);
    expect((await verify({}, { headers: { ...headers, "x-firebase-appcheck": "forged" } })).status).toBe(401);
    expect((await verify({}, { headers: { ...headers, "x-firebase-appcheck": "good-app-check" } })).status).toBe(200);
  });

  it("refuses a valid App Check token that was issued to another app of the project", async () => {
    const { verify, play, deps } = setup({ enforceAppCheck: true });
    const send = (token: string) => verify({}, { headers: { "content-type": "application/json", "x-firebase-appcheck": token } });
    const res = await send("other-app-check");
    expect(res.status).toBe(401);
    expect(res.body).toEqual({ error: "unauthorized" });
    expect(deps.verifyAppCheck).toHaveBeenCalledWith("other-app-check");
    expect(play.getPurchase).not.toHaveBeenCalled();
    expect((await send("good-app-check")).status).toBe(200);
  });

  it("answers 503 to everyone while App Check is enforced without an expected App ID", async () => {
    const { verify, play } = setup({ enforceAppCheck: true, appCheckAppId: "" });
    const res = await verify({}, { headers: { "content-type": "application/json", "x-firebase-appcheck": "good-app-check" } });
    expect(res.status).toBe(503);
    expect(play.getPurchase).not.toHaveBeenCalled();
  });

  it("answers 503, not 401, when the App Check verifier itself fails", async () => {
    const { verify, deps, play } = setup({ enforceAppCheck: true });
    const check = vi.mocked(deps.verifyAppCheck);
    const send = () => verify({}, { headers: { "content-type": "application/json", "x-firebase-appcheck": "good-app-check" } });
    const appCheckError = (code: string, cause?: unknown) => Object.assign(new Error("secret detail"), { code: `app-check/${code}`, cause });

    // firebase-admin wraps a failed public key fetch as invalid-argument; only the cause differs.
    for (const outage of [
      appCheckError("invalid-argument", { code: "key-fetch-error" }),
      appCheckError("invalid-credential"),
      appCheckError("internal-error"),
      new Error("getaddrinfo EAI_AGAIN"),
    ]) {
      check.mockRejectedValueOnce(outage);
      const res = await send();
      expect(res.status).toBe(503);
      expect(res.body).toEqual({ error: "unavailable" });
      expect(res.headers["Retry-After"]).toBe("60");
    }
    for (const invalid of [
      appCheckError("app-check-token-expired", { code: "token-expired" }),
      appCheckError("invalid-argument", { code: "invalid-token" }),
      appCheckError("invalid-argument", { code: "no-matching-kid-error" }),
      appCheckError("invalid-argument"),
    ]) {
      check.mockRejectedValueOnce(invalid);
      expect((await send()).status).toBe(401);
    }
    expect(play.getPurchase).not.toHaveBeenCalled();
  });
});
