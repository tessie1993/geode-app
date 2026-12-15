# Purchase verification backend

Two Cloud Functions (2nd gen, Node 22) in `functions/`: `verifyPurchase` (HTTPS) asks Google Play
whether a purchase token is still good; `playRtdn` (Pub/Sub) records refunds. Nothing is deployed.

## Setup, in order

1. Play Console: create the app (`com.beatrealms3d.app`) and the one-time product `beatrealms3d_pro`.
2. Firebase console: create a project, switch it to the **Blaze** plan (2nd gen functions and
   outbound calls need it), create a Firestore database (Native mode).
3. `cp .firebaserc.example .firebaserc`, put the project id in it. Optional settings (region,
   switches): `cp functions/.env.example functions/.env.<project-id>`.
4. Google Cloud console, same project: enable **Google Play Android Developer API**.
5. Play Console > Users and permissions > Invite new users: add the functions' service account
   `<project-number>-compute@developer.gserviceaccount.com` with **View financial data, orders,
   and cancellation survey responses** and **Manage orders and subscriptions**. No project linking.
6. `gcloud pubsub topics create play-rtdn --project <project-id>`; on that topic grant **Pub/Sub
   Publisher** to `google-play-developer-notifications@system.gserviceaccount.com`.
7. `cd functions && npm ci && npm test && cd .. && npx firebase-tools@15 deploy` (functions,
   deny-all Firestore rules, and the TTL policy on `rateLimits.expireAt`).
8. Play Console > Monetize > Monetization setup > Real-time developer notifications: topic
   `projects/<project-id>/topics/play-rtdn`, choose **Get all notifications for subscriptions and
   one-time products**, press **Send test message** (the `playRtdn` log shows "test notification").
9. Put the `verifyPurchase` URL that the deploy prints into the app build: `-Pmuzviz.verifyUrl=<url>`
   or the `VERIFY_URL` environment variable (HTTPS only). Without it the app sends nothing.

## Client contract

`POST <url>`, `Content-Type: application/json`, body at most 4 KB:

```json
{"packageName": "com.beatrealms3d.app", "productId": "beatrealms3d_pro",
 "purchaseToken": "<Purchase.getPurchaseToken()>", "installId": "<optional, 16-64 chars of A-Z a-z 0-9 _ ->",
 "installKey": "<base64>", "installSignedAt": 1796212800000, "installSignature": "<base64>"}
```

The three `install*` fields go together and are optional until `MAX_INSTALLS_PER_TOKEN` is set. They
prove the install holds a key, which is then its identity: `installKey` is the DER
SubjectPublicKeyInfo (`PublicKey.getEncoded()`) of an EC P-256 key that the app generates once in
the Android Keystore; `installSignature` is its `SHA256withECDSA` signature over the UTF-8 text
`install-proof-v1\n<packageName>\n<purchaseToken>\n<installSignedAt>`, with `installSignedAt` the
current epoch ms. A signing time more than 10 min from the server's gets `400`
`{"error": "stale_install_proof", "serverTime": <epoch ms>}`: sign again with `serverTime`.

`200`: `{"entitled": true, "state": "purchased", "acknowledged": true, "checkedAt": 1796212800000}`

- `state`: `purchased`, `pending`, `refunded`, or `unknown` (not a purchase of this product).
  `checkedAt`: epoch ms of the Play check behind the answer. `entitled` needs `purchased`.
- Revoke Pro only on a `200` with `state: "refunded"`.
- Anything else is `{"error": "..."}` and must leave the cached entitlement alone: `400`
  invalid request, `401` App Check failed or its token is another app's, `429` rate limited and `503` Play or the backend is
  unavailable (both carry `Retry-After` seconds), likewise timeouts and no network.
- Keep acknowledging on the device; the server does too. Debug builds (`.debug` package) get `400`.

## Behaviour worth knowing

- A purchased, acknowledged answer is reused for 12 h (`POSITIVE_CACHE_MINUTES`) to save Play
  quota; a void notification overrides it at once. Limits: 120 requests per IP per 10 min and 12
  per token per hour, not counting `503` answers (`functions/src/config.ts`). A token seen for the
  first time that Play does not confirm also counts against its IP (5 per 10 min, then `429`) and a
  shared ceiling (300 per 10 min, then `503` for first-time tokens); confirmed purchases count against neither.
- `ENFORCE_APP_CHECK=true` needs the App Check SDK (Play Integrity) in the app, sending the header
  `X-Firebase-AppCheck`, and `APP_CHECK_APP_ID` set to the Android app's Firebase App ID: tokens of
  any other app in the project get `401`, and while it is unset every request gets `503`.
- `MAX_INSTALLS_PER_TOKEN=N` (at most 50) refuses a new install while N others checked in during
  the last 90 days and makes the install proof mandatory; an `installId` alone is then a `400`. At
  0 (default) installs are only counted (`installCount`). The proof shows possession of a key, not
  that the key lives in hardware: use the cap together with `ENFORCE_APP_CHECK`, so that the key
  was made by the genuine app.
- The app has no Firebase SDK and no App Check provider, and sends no `X-Firebase-AppCheck`
  header: leave `ENFORCE_APP_CHECK` off until it ships one, or every request gets `401`. Until
  then the install proof is possession of a key only, with no attestation that the genuine app on
  a real device made it, so a modified client can mint a new key per request.
- The app (`billing/HttpServerVerifier.kt`) sends the install proof and no `installId`, asks after
  Pro is granted from Play's signature, and takes Pro away only on `state: "refunded"`; an answer
  refused by the install cap (`entitled: false`, `state: "purchased"`) changes nothing on the device.
- Stored per purchase, keyed by the token's SHA-256: orderId, state, timestamps, hashed install ids
  and install keys.

## Play Data safety form

Declare **Financial info > Purchase history**: collected, not shared, encrypted in transit, for
app functionality and fraud prevention; for the install key (an identifier of the installation) and
any `installId`, also **Device or other IDs**. A hash of
the IP address is kept for rate limiting until the TTL policy deletes it (about a day).
