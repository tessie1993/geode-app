import { getApps, initializeApp } from "firebase-admin/app";
import { getAppCheck } from "firebase-admin/app-check";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { onRequest } from "firebase-functions/v2/https";
import { onMessagePublished } from "firebase-functions/v2/pubsub";
import { handleAccountRequest } from "./account";
import { params, runtimeConfig } from "./config";
import { createPlayApi } from "./play";
import { handleNotification } from "./rtdn";
import { type Deps, handleVerifyRequest } from "./verify";

let cached: Deps | undefined;

function deps(): Deps {
  if (!cached) {
    if (getApps().length === 0) initializeApp();
    cached = {
      config: runtimeConfig(),
      db: getFirestore(),
      play: createPlayApi(),
      now: Date.now,
      verifyAppCheck: (token) => getAppCheck().verifyToken(token),
      auth: {
        verifyIdToken: (token) => getAuth().verifyIdToken(token, true),
        issuedTo: (token) => getAuth().verifyIdToken(token),
        deleteUser: (uid) => getAuth().deleteUser(uid),
      },
    };
  }
  return cached;
}

const endpoint = {
  region: params.region,
  // Native client only: no browser origin is ever allowed.
  cors: false,
  invoker: "public",
  minInstances: 0,
  maxInstances: 5,
  concurrency: 40,
  memory: "256MiB",
  timeoutSeconds: 30,
} as const;

export const verifyPurchase = onRequest(endpoint, (req, res) => handleVerifyRequest(deps(), req, res));

export const account = onRequest(endpoint, (req, res) => handleAccountRequest(deps(), req, res));

export const playRtdn = onMessagePublished(
  {
    topic: params.rtdnTopic,
    region: params.region,
    minInstances: 0,
    maxInstances: 2,
    memory: "256MiB",
    timeoutSeconds: 60,
    retry: true,
  },
  async (event) => {
    await handleNotification(deps(), event.data.message.data);
  },
);
