# Purchase verification and sign-in backend

Three Cloud Functions (2nd gen, Node 22) in `functions/`: `verifyPurchase` (HTTPS) asks Google Play
whether a purchase token is still good; `playRtdn` (Pub/Sub) records refunds; `account` (HTTPS) files
a purchase under a signed-in user and deletes accounts (see "Sign-in"). **Nothing is deployed
yet**, and the app has no server address built in: a build without `muzviz.verifyUrl` / `VERIFY_URL`
sends nothing to this backend.

## Status (15 December 2026, checked against the repository again on 25 December)

- Play Console: the app exists (package `com.beatrealms3d.app`, created 15 December 2026 under the
  developer account Bear2Bear Creations). The one-time product `beatrealms3d_pro` is **not created
  yet**; until it exists, Play has no purchase to check and the endpoint can only answer `unknown`.
- Firebase, Firestore, the functions, the Pub/Sub topic and the RTDN setting: not done, as far as
  this repository shows. A Google Cloud project, `beatrealms-3d`, exists since 24 December, but only
  for the Play login of `.github/workflows/play-upload.yml`; nothing here says Firebase was added to it.
- The Play bundle takes `VERIFY_URL` and the five sign-in settings from GitHub repository variables
  (`.github/workflows/release.yml`). Unset, the bundle has no purchase check and no sign-in.
- Before step 7: Firebase lists `FUNCTION_REGION` among the keys that must not be used in `.env` files
  (https://firebase.google.com/docs/functions/config-env, read 25 December 2026). The region
  parameter (`functions/src/config.ts`) and `functions/.env.example` use that name, so expect the
  deploy to refuse it until it is renamed; draft #1653 does that.
- The app side is finished on `main`: `app/.../billing/HttpServerVerifier.kt`. Its build property is
  still named `muzviz.verifyUrl` (the code reads exactly that name; `app/build.gradle.kts`), with the
  environment variable `VERIFY_URL` as the alternative. Do not rename it in documentation.

## Setup, in order

1. Play Console: create the one-time product `beatrealms3d_pro` (Monetize > Products > In-app
   products), activate it, and set its price. The app itself already exists.
2. Firebase console: create a project, switch it to the **Blaze** plan (2nd gen functions and
   outbound calls need it), create a Firestore database (Native mode). Pick the Firestore location
   deliberately: it cannot be changed later, and the privacy policy names the region
   (`us-central1` for the functions by default; see "Region" below).
3. `cp .firebaserc.example .firebaserc`, put the project id in it. Optional settings (region,
   switches): `cp functions/.env.example functions/.env.<project-id>`.
4. Google Cloud console, same project: enable **Google Play Android Developer API**.
5. Play Console > Users and permissions > Invite new users: add the functions' service account
   with **View financial data, orders, and cancellation survey responses** and **Manage orders and
   subscriptions**. No project linking. The functions run as the project's default compute service
   account, `<project-number>-compute@developer.gserviceaccount.com`; this is Firebase's default
   and is not set anywhere in this repository, so confirm the account in the Cloud console (Cloud
   Run > the function > Security) before inviting it.
6. `gcloud pubsub topics create play-rtdn --project <project-id>`; on that topic grant **Pub/Sub
   Publisher** to `google-play-developer-notifications@system.gserviceaccount.com`.
7. `cd functions && npm ci && npm test && cd .. && npx firebase-tools@15 deploy` (functions,
   deny-all Firestore rules, and the TTL policy on `rateLimits.expireAt`).
8. Play Console > Monetize > Monetization setup > Real-time developer notifications: topic
   `projects/<project-id>/topics/play-rtdn`, choose **Get all notifications for subscriptions and
   one-time products**, press **Send test message** (the `playRtdn` log shows "test notification").
9. Put the `verifyPurchase` URL that the deploy prints into the app build: `-Pmuzviz.verifyUrl=<url>`
   or the `VERIFY_URL` environment variable. It must be a plain `https://` URL; the build fails on
   anything else, and the app sends nothing for a URL that is empty or not HTTPS.
10. Before the first release that carries the URL: read the "Play Data safety form" section and the
    published privacy policy against what is actually deployed (region, retention).

## Sign-in

Optional, and off in a build that is not given its settings: such a build shows nothing about accounts
and starts no Firebase. Signing in is with Google, through Credential Manager and Firebase
Authentication (`app/.../account/`). It unlocks nothing: Pro still comes from Google Play, signed in or
not. What it adds is that the backend knows which user a purchase belongs to.

After the setup above:

1. Firebase console > Authentication > Get started > Sign-in method: enable **Google**, and give the
   public-facing name and support email it asks for.
2. Firebase console > Project settings > Your apps: add an **Android** app with package
   `com.beatrealms3d.app`, and add the **SHA-1 and SHA-256** of the app signing key (Play Console >
   App integrity > App signing). Play re-signs what testers install, so the upload key's fingerprints
   alone make sign-in fail for them; add those too only to test a locally signed release build.
3. Give the functions' service account (step 5 above) the **Firebase Authentication Admin** role in
   Google Cloud > IAM, if it does not already hold it or Editor: `account` looks users up and deletes them.
4. Deploy again. The deploy prints the URL of `account`.
5. Give the build all five values, as Gradle properties, environment variables, or (for the Play
   bundle) GitHub repository **variables** of the same names as the environment variables. They are
   public identifiers, not secrets. Some but not all of them fails the build.

| Property | Environment / repository variable | Where it is |
|---|---|---|
| `muzviz.firebaseApiKey` | `FIREBASE_API_KEY` | `google-services.json`: `current_key` |
| `muzviz.firebaseAppId` | `FIREBASE_APP_ID` | `google-services.json`: `mobilesdk_app_id` |
| `muzviz.firebaseProjectId` | `FIREBASE_PROJECT_ID` | `google-services.json`: `project_id` |
| `muzviz.googleWebClientId` | `GOOGLE_WEB_CLIENT_ID` | `google-services.json`: the `client_id` with `client_type` 3 (the *Web* client, not the Android one) |
| `muzviz.accountUrl` | `ACCOUNT_URL` | printed by the deploy |

**Before the first build with sign-in goes to any Play track**, the privacy policy, the store listing
("No account") and the Data safety form must change with it. The form then also declares **Name**,
**Email address** and **User IDs** as collected (optional, for account management), and Play's account
deletion rule applies: an in-app path (Settings > Account > Delete account) **and** a web page that
names the app and says how to ask for deletion, whose address goes in the form
(https://support.google.com/googleplay/android-developer/answer/13327111). That page does not exist yet.

To delete an account on request: find the user by email under Authentication > Users and note the
User UID; in Firestore remove `uid` and `linkedAt` from `purchases` documents with that `uid`; then
delete the user. Deleting the user alone leaves the `uid` behind.

### Account contract

Both calls carry `Authorization: Bearer <Firebase ID token>`. Same limits per IP as `verifyPurchase`,
and 30 requests per user per hour.

- `POST <url>` with `{"packageName", "productId", "purchaseToken"}` checks the purchase as
  `verifyPurchase` does and files it under the user. `200`
  `{"linked": true, "state": "purchased"}`, or `{"linked": false, "state": ...}` for a purchase that is
  not a paid one. `409` `linked_to_another_account`: a purchase belongs to one account at a time, the
  first to link it, until that account is deleted.
- `DELETE <url>` takes the user off their purchases, then deletes the Firebase user. `200`
  `{"deleted": true}`, also when it was already gone. The purchase record stays, without the user, to
  recognise refunds.
- `401`: no ID token, or one that is forged, expired, revoked or of a disabled user. `400`, `405`, `413`,
  `429` and `503` as below.

The app links once per process for each user and purchase, when somebody is signed in and Pro is owned.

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
the Android Keystore (alias `geode-install-proof`, not exportable, not part of any backup);
`installSignature` is its `SHA256withECDSA` signature over the UTF-8 text
`install-proof-v1\n<packageName>\n<purchaseToken>\n<installSignedAt>`, with `installSignedAt` the
current epoch ms. A signing time more than 10 min from the server's gets `400`
`{"error": "stale_install_proof", "serverTime": <epoch ms>}`: sign again with `serverTime` (the app
does, once). The shipped app sends the proof and **no** `installId`; if the Keystore cannot sign,
it sends the request without the `install*` fields.

`200`: `{"entitled": true, "state": "purchased", "acknowledged": true, "checkedAt": 1796212800000}`

- `state`: `purchased`, `pending`, `refunded`, or `unknown` (not a purchase of this product).
  `checkedAt`: epoch ms of the Play check behind the answer. `entitled` needs `purchased`.
- Revoke Pro only on a `200` with `state: "refunded"`.
- Anything else is `{"error": "..."}` and must leave the cached entitlement alone: `400`
  invalid request, `401` App Check failed or its token is another app's, `405` not a POST, `413`
  body over 4 KB, `429` rate limited and `503` Play or the backend is unavailable (both carry
  `Retry-After` seconds), likewise timeouts and no network.
- Keep acknowledging on the device; the server does too. Debug builds (`.debug` package) get `400`
  because the package name is checked against `PACKAGE_NAME`.

## When the app calls it

`PlayBillingRepository.askServer` (`billing/PlayBillingRepository.kt`) runs only for a purchase of
`beatrealms3d_pro` that Play lists as `PURCHASED` and whose signature checks on the device. Pro is
granted from Play's signed purchase first; the backend is asked afterwards, in the background, once
per app process per token (again on a later refresh after a failed attempt). No Pro purchase, no
request. The free trial sends nothing. Timeouts: 10 s connect, 10 s read, 25 s in total.

## Behaviour worth knowing

- A purchased, acknowledged answer is reused for 12 h (`POSITIVE_CACHE_MINUTES`) to save Play
  quota; a void notification overrides it at once. Limits (`functions/src/config.ts`): 120 requests
  per IP per 10 min and 12 per token per hour. A request that ends in `503` is given back to the
  token's allowance only; **it still counts against the IP limit** (`verify.ts`, `refundRateLimits`
  on `tokenLimit` alone). A token seen for the first time that Play does not confirm also counts
  against its IP (5 per 10 min, then `429`) and a shared ceiling (300 per 10 min, then `503` for
  first-time tokens); confirmed purchases, and calls that fail because Play is unavailable, are
  given back to both.
- `ENFORCE_APP_CHECK=true` needs the App Check SDK (Play Integrity) in the app, sending the header
  `X-Firebase-AppCheck`, and `APP_CHECK_APP_ID` set to the Android app's Firebase App ID: tokens of
  any other app in the project get `401`, and while it is unset every request gets `503`.
- `MAX_INSTALLS_PER_TOKEN=N` (at most 50) refuses a new install while N others checked in during
  the last 90 days and makes the install proof mandatory; an `installId` alone is then a `400`. At
  0 (default) installs are only counted (`installCount`). The proof shows possession of a key, not
  that the key lives in hardware: use the cap together with `ENFORCE_APP_CHECK`, so that the key
  was made by the genuine app.
- The app has no App Check provider, and sends no `X-Firebase-AppCheck`
  header: leave `ENFORCE_APP_CHECK` off until it ships one, or every request gets `401`. Until
  then the install proof is possession of a key only, with no attestation that the genuine app on
  a real device made it, so a modified client can mint a new key per request.
- The app (`billing/HttpServerVerifier.kt`) sends the install proof and no `installId`, asks after
  Pro is granted from Play's signature, and takes Pro away only on `state: "refunded"`; an answer
  refused by the install cap (`entitled: false`, `state: "purchased"`) changes nothing on the device.
- `CANCELLED` in Play's purchase state is reported as `refunded` (`play.ts`, `mapState`).
- A void notification (`voidedPurchaseNotification`) is final for that token: the record is marked
  `voided`, Play is not asked again, and every later check answers `refunded`. Subscription and
  partial-refund voids are ignored.
- The functions run in `FUNCTION_REGION` (default `us-central1`), `maxInstances` 5 for
  `verifyPurchase` and 2 for `playRtdn`, no minimum instances. The endpoint is public (`invoker:
  "public"`), has no CORS, and answers `Cache-Control: no-store`.

## What is stored

Firestore is closed to everyone but the functions (`firestore.rules` denies all client access).

| Collection | Document id | Holds | Expiry |
|---|---|---|---|
| `purchases` | SHA-256 of the purchase token | `state`, `acknowledged`, `orderId`, `firstSeenAt`, `lastCheckedAt`, `voided`/`voidedAt`, `installs` (hashes of install keys, `k` + 32 hex chars; at most 50), `installSeenAt` (when each last checked in), `installCount`; for a linked purchase also `uid` (the Firebase user) and `linkedAt` | **None.** No TTL policy, no code that deletes. Kept until deleted by hand |
| `rateLimits` | `<name>_<first 32 hex of SHA-256 of the key>_<window number>` where the key is the IP (IPv6 reduced to its first 4 groups), the purchase token, the Firebase user id, or the constant `all` | `count`, `expireAt` | TTL policy on `expireAt` (`firestore.indexes.json`): `expireAt` is the end of the window (10 min for `ip`, `miss`, `new`; 1 h for `token`, `user`). Firestore removes expired documents in the background, usually within about 24 h after `expireAt` |

Firebase Authentication itself holds each user's name, email address, photo URL, Google account id and
sign-in times, until the account is deleted.

The purchase token, the install public key, the raw IP address and the `installId` are never
written to Firestore by this code; only the hashes above are. The function's own log lines carry
no IP and no token (`logger` calls in `verify.ts` and `rtdn.ts` log reasons and codes). Google Cloud
writes its own request logs for the functions; whether they hold the caller's IP and for how long
is Cloud Logging's default (not set in this repository), which is why the privacy policy says so.

To delete a buyer's record on request: find the `purchases` document by its `orderId` field (Firestore
console, or a query on `orderId`) and delete it. To delete by token, the document id is the SHA-256
of the token. The `rateLimits` entries need no action. Note that deleting a record also forgets a
refund that was recorded there; a later void notification writes a new one.

## Play Data safety form

Answers that follow from the code and the privacy policy (15 December 2026), for the purchase check
alone, in a build that has a `VERIFY_URL`. The page to paste from is `docs/store/APP-CONTENT.md`: it
has these answers and also declares App interactions and Diagnostics for the in-app Cast SDK
(Google's Cast SDK data disclosure).

- **Does the app collect or share required data types?** Yes, it collects.
- **Financial info > Purchase history**: collected, **not shared**. Purpose: **App functionality**
  (confirm and restore Pro) and **Fraud prevention, security, and compliance** (detect refunds
  and misuse). Not optional. The server holds the order id, the purchase state and timestamps, filed
  under a hash of the purchase token.
- **Device or other IDs**: collected, **not shared**. Covers the install key (a public key the app
  makes for itself; the server keeps hashes of it) and the hashed IP address kept for rate limiting.
  Same two purposes. This is a conservative reading: Google's text does not list IP addresses
  explicitly, and a hash held for 10 min to 1 h is not "ephemeral" in Google's sense, so declare it.
- **Is all data encrypted in transit?** Yes (HTTPS only; the app refuses a non-HTTPS URL). Cast to a
  TV over the local network is plain HTTP, but that stream is not data sent to the developer or to a
  third party and never leaves the user's network; see Google's guidance and decide whether to
  mention it in the form's description, and see the policy's Cast section.
- **Can users request that data be deleted?** Yes: by email to tt.i.bogers@gmail.com, quoting the
  Google Play order id. Provide the same address and the policy URL in the form.
- **Not collected by the purchase check** (in a build without sign-in; see "Sign-in" for one with it): personal info (name, email, address), location, contacts, photos and videos,
  audio files, microphone audio (analysed on the device only; not sent), app activity, web browsing,
  health, messages, calendar, files and docs, crash logs and diagnostics (the crash report stays on
  the device).
- **Why "not shared":** the purchase token goes to Google Play to validate the purchase and the
  record sits on Google Cloud, which processes it for us as a hosting provider. Google's form says
  transfers to a service provider acting on the developer's behalf are not "sharing". The owner
  should confirm that reading before submitting.
- **Data retention shown in the privacy policy:** purchase records have no automatic expiry; they
  are kept while needed to confirm the purchase and detect refunds and misuse, and deleted on
  request. If a fixed period is wanted (say, delete records of voided purchases after N months), it
  needs code or a scheduled job; there is none today.

## How this maps to Google's Play Billing guidance

Google's guidance for one-time products: verify the purchase on a backend with the Google Play
Developer API, treat the purchase token as the primary key, grant the entitlement only for a
completed purchase, handle pending purchases, acknowledge within three days, and revoke on voided
purchases using real-time developer notifications.

| Guidance | Here |
|---|---|
| Verify the `purchaseToken` server-side with the Developer API | `play.ts` calls `purchases.productsv2.getproductpurchasev2` (the current endpoint for one-time products; the older `purchases.products.get` is not used). It rejects a token whose line items do not include `beatrealms3d_pro` (`unknown`) |
| Purchase token as primary key | The `purchases` document id is the SHA-256 of the token (`store.ts`, `purchaseRef`); the token itself is not stored. Order id is stored alongside, not as the key |
| Grant only on `PURCHASED` | `entitled` is true only for state `purchased` and an install not refused by the cap (`verify.ts`). The app grants Pro from Play's own signed `PURCHASED` purchase and uses the server only to take Pro away on `refunded` |
| Handle `PENDING` | `mapState` gives `pending`; `entitled` stays false and nothing is acknowledged. The app treats pending as not owned and picks the purchase up when Play lists it as `PURCHASED` |
| Acknowledge within 3 days | Both sides try: the app acknowledges with backoff and on every refresh (`PlayBillingRepository`), and the server acknowledges a `purchased`, unacknowledged purchase during a check (`checkWithPlay`) and when a one-time-product RTDN arrives. Play refunds an unacknowledged purchase after 3 days |
| Revoke on voided purchases | `voidedPurchaseNotification` (RTDN) marks the record `voided` and `refunded`, final for that token (`rtdn.ts`, `store.ts`). `playRtdn` retries on failure (`retry: true`). Play's `CANCELLED` state is also reported as `refunded` |
| Real-time developer notifications | Pub/Sub topic `play-rtdn`, steps 6 and 8 above. A one-time-product notification makes the server ask Play for the current state; Play, not the notification, is the source of truth |
| Do not rely only on the client | Pro is granted from Play's signature on the device so it works offline; the server is a second opinion that can revoke. A modified app can ignore it (`ServerVerifier.kt` says so) |
| Purchases by user | `account` files a purchase under the signed-in Firebase user (`store.ts`, `linkPurchase`) |
| Not done | A voided-purchases API poll as a backstop if RTDN messages are missed; App Check / Play Integrity on the request (see `ENFORCE_APP_CHECK`) |

## Differences found in the previous README

- It said the IP hash is deleted "about a day" after the request. The counters expire at the end of
  their 10 min (IP) or 1 h (token) window, and Firestore deletes expired documents usually within
  about 24 h after that.
- It said 503 answers are not counted against the IP and token limits. Only the token's allowance
  is given back; the IP count stays (`verify.ts`).
- Its first setup step said to create the app; the app now exists and the product does not.
- It did not say that `purchases` records have no expiry; they have none.
- Its Data safety paragraph omitted the order id, the purpose split, deletion on request and the
  hashed IP being the only IP-derived data stored.
- The service-account address in step 5 is Firebase's default and is not verifiable from this repo.
