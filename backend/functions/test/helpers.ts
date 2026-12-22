import { generateKeyPairSync, type KeyObject, sign } from "node:crypto";
import type { Firestore } from "firebase-admin/firestore";
import { vi } from "vitest";
import type { Config } from "../src/config";
import type { PlayApi, PlayPurchase } from "../src/play";
import { type AuthApi, type Deps, handleVerifyRequest, type HttpRequest, installProofMessage } from "../src/verify";

/** The few Firestore calls the functions make, over a Map. */
export class FakeFirestore {
  readonly docs = new Map<string, Record<string, unknown>>();

  collection(name: string) {
    return {
      where: (field: string, _op: "==", value: unknown) => ({
        get: async () => ({
          docs: [...this.docs]
            .filter(([path, data]) => path.startsWith(`${name}/`) && data[field] === value)
            .map(([path]) => ({ ref: this.collection(name).doc(path.slice(name.length + 1)) })),
        }),
      }),
      doc: (id: string) => {
        const path = `${name}/${id}`;
        return {
          path,
          get: async () => {
            const data = this.docs.get(path);
            return { exists: data !== undefined, data: () => (data ? structuredClone(data) : undefined) };
          },
        };
      },
    };
  }

  private tail: Promise<unknown> = Promise.resolve();

  // One at a time, as Firestore's retry on contention makes transactions on one document behave.
  async runTransaction<T>(fn: (tx: unknown) => Promise<T>): Promise<T> {
    const run = this.tail.then(() =>
      fn({
        get: (ref: { get: () => Promise<unknown> }) => ref.get(),
        set: (ref: { path: string }, data: Record<string, unknown>) => this.docs.set(ref.path, structuredClone(data)),
      }),
    );
    this.tail = run.catch(() => undefined);
    return run;
  }

  purchases() {
    return [...this.docs].filter(([path]) => path.startsWith("purchases/")).map(([, data]) => data);
  }
}

export const PACKAGE = "com.beatrealms3d.app";
export const PRODUCT = "beatrealms3d_pro";
export const TOKEN = "abcdefghijklmnop.AO-J1Oz_example-purchase-token_0123456789";
export const APP_ID = "1:1234567890:android:0a1b2c3d4e5f67890";
export const APP_CHECK_TOKENS: Record<string, string> = {
  "good-app-check": APP_ID,
  "other-app-check": "1:1234567890:web:fedcba9876543210",
};

export const ID_TOKENS: Record<string, string> = {
  "id-token-of-ann-0001": "uid-ann",
  "id-token-of-bob-0001": "uid-bob",
};
export const authError = (code: string, message = code) => Object.assign(new Error(message), { code });

/** An install as the app would hold it: a key pair, and the request fields proving it. */
export function newInstall(curve = "prime256v1") {
  const { publicKey, privateKey } = generateKeyPairSync("ec", { namedCurve: curve });
  const installKey = publicKey.export({ format: "der", type: "spki" }).toString("base64");
  const fields = (signedAtMs: number, purchaseToken = TOKEN, signer: KeyObject = privateKey) => ({
    installKey,
    installSignedAt: signedAtMs,
    installSignature: sign("sha256", installProofMessage(PACKAGE, purchaseToken, signedAtMs), signer).toString("base64"),
  });
  return { publicKey, privateKey, installKey, fields };
}

export const purchased = (over: Partial<PlayPurchase> = {}): PlayPurchase => ({
  state: "purchased",
  acknowledged: false,
  orderId: "GPA.1234-5678-9012-34567",
  ...over,
});

export function setup(configOver: Partial<Config> = {}) {
  const db = new FakeFirestore();
  const play = {
    getPurchase: vi.fn<PlayApi["getPurchase"]>().mockResolvedValue(purchased()),
    acknowledge: vi.fn<PlayApi["acknowledge"]>().mockResolvedValue(undefined),
  };
  const clock = { ms: Date.UTC(2026, 11, 2, 12) };
  const deps: Deps = {
    config: {
      packageName: PACKAGE,
      productId: PRODUCT,
      enforceAppCheck: false,
      appCheckAppId: APP_ID,
      maxInstallsPerToken: 0,
      positiveCacheMs: 12 * 3_600_000,
      ...configOver,
    },
    db: db as unknown as Firestore,
    play,
    now: () => clock.ms,
    verifyAppCheck: vi.fn(async (token: string) => {
      const appId = APP_CHECK_TOKENS[token];
      if (!appId) throw Object.assign(new Error("bad token"), { code: "app-check/invalid-argument" });
      return { appId };
    }),
    auth: {
      verifyIdToken: vi.fn<AuthApi["verifyIdToken"]>(async (token) => {
        const uid = ID_TOKENS[token];
        if (!uid) throw authError("auth/argument-error");
        return { uid };
      }),
      issuedTo: async (token) => ({ uid: ID_TOKENS[token] }),
      deleteUser: vi.fn<AuthApi["deleteUser"]>().mockResolvedValue(undefined),
    },
  };

  async function post(body: unknown, over: Partial<HttpRequest> = {}, handler = handleVerifyRequest) {
    const raw = Buffer.from(typeof body === "string" ? body : JSON.stringify(body));
    const req: HttpRequest = {
      method: "POST",
      headers: { "content-type": "application/json", "x-forwarded-for": "198.51.100.7" },
      rawBody: raw,
      body,
      ...over,
    };
    const out = { status: 0, body: undefined as unknown as Record<string, unknown>, headers: {} as Record<string, string> };
    const res = {
      status: (code: number) => ((out.status = code), res),
      set: (name: string, value: string) => ((out.headers[name] = value), res),
      json: (value: unknown) => (out.body = value as Record<string, unknown>),
    };
    await handler(deps, req, res);
    return out;
  }

  const verify = (over: Record<string, unknown> = {}, reqOver: Partial<HttpRequest> = {}) =>
    post({ packageName: PACKAGE, productId: PRODUCT, purchaseToken: TOKEN, ...over }, reqOver);

  return { db, play, clock, deps, post, verify };
}

export const rtdn = (payload: unknown) => Buffer.from(JSON.stringify(payload)).toString("base64");
