import { getApps, initializeApp } from "firebase-admin/app";
import { getAppCheck } from "firebase-admin/app-check";
import { getFirestore } from "firebase-admin/firestore";
import { onRequest } from "firebase-functions/v2/https";
import { onMessagePublished } from "firebase-functions/v2/pubsub";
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
    };
  }
  return cached;
}

export const verifyPurchase = onRequest(
  {
    region: params.region,
    // Native client only: no browser origin is ever allowed.
    cors: false,
    invoker: "public",
    minInstances: 0,
    maxInstances: 5,
    concurrency: 40,
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  (req, res) => handleVerifyRequest(deps(), req, res),
);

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
