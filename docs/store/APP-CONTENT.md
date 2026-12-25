# Play Console › App content: the answers

One page for Policy and programs › App content, matched to `main` on 2026-12-25. Paste, then read the live form:
where a question differs, the "Why" column is the fact to answer from. If sign-in, analytics
or any new SDK is added, **Data safety, the privacy policy and the listing's "No account" line must change
before that build is uploaded.**

| Declaration | Answer | Why |
|---|---|---|
| Privacy policy | `https://beatrealms3d.pages.dev/privacy-policy` | Live, with the text of 15 December (read 2026-12-25). That text names libprojectM and MilkDrop presets, which the app does not have. [privacy-policy-draft.md](privacy-policy-draft.md) is the 25 December text, which corrects that and also covers the optional sign-in; publish it at the same address |
| Ads | No | No ads SDK |
| App access | All functionality is available without special access. Instructions: "No login. Pro features: open any style or control marked with a crown or PRO, then tap Try everything free for 1 hour." | No accounts in the app |
| Content rating | Category: utility, productivity, communication or other. No to violence, sexual content, profanity, drugs, gambling, fear, user interaction and location sharing. **Yes** to digital purchases | Abstract visuals; one in-app product. One style family is called "Acid"; it shows no drug use |
| Target audience | **13-15, 16-17, 18 and over**. Not appealing to children | Owner's decision, 2026-11-11. Nothing under 13, so the Families policy stays out |
| Advertising ID | No | No `AD_ID` permission; `tools/check-manifest.sh` fails if one appears |
| Health apps | No health features | The photosensitivity warning is a safety notice |
| News, Government, Financial features | No / no / none | |
| Foreground service permissions | [permissions.md](permissions.md) | Needs one video per type |
| Data safety | Below | |

## Data safety

- Collects or shares required data types: **Yes**
- Encrypted in transit: **Yes**
- Account creation: **the app has none**
- Users can ask for deletion: **Yes**. By email, as the privacy policy describes; once it is live, give
  `https://beatrealms3d.pages.dev/delete-account` (text: [delete-account.md](delete-account.md))
- The form is required for the closed track too; only an app on internal testing alone may skip it
  ([answer/10787469](https://support.google.com/googleplay/android-developer/answer/10787469), read 2026-12-23)

| Data type | Collected | Shared | Optional | Purpose | Source |
|---|---|---|---|---|---|
| Financial info › Purchase history | Yes | No | No | App functionality; fraud prevention, security and compliance | The Pro purchase check, `backend/README.md` |
| Device or other IDs | Yes | No | No | The same two | The install key and hashed IP address of that check |
| App activity › App interactions | Yes | No | No | Analytics | Google's Cast SDK, which starts with the app |
| App info and performance › Diagnostics | Yes | No | No | Analytics | The same SDK |

Everything else is not collected: music, microphone sound, listening history and crash reports stay on the phone.

**Check these two against what is already saved in the Console:**

1. `backend/README.md` covers only the purchase check, so it lists only the first two rows. The
   other two are for the Cast SDK, whose
   [own disclosure](https://developers.google.com/cast/docs/android_sender/data_disclosure) says it logs usage.
   Play counts what an SDK sends as the app's own, so all four rows are the safer answer.
2. The purchase check only runs in a build given a `VERIFY_URL`, and that server is not deployed yet. Declaring the first two rows
   early is harmless; shipping the check without them is not.

## If Google sign-in is switched on

The code is in `main` (#1614) and off unless the build gets all five Firebase settings (`backend/README.md`, "Sign-in"). Before uploading a build that has it on:

- [ ] Data safety: add Personal info › **Name**, **Email address** and **User IDs**: collected, not shared,
      optional (Google's own example: data collected only when a user signs in to an app that works without it), for
      account management. Check whether the stored profile photo address needs declaring too.
- [ ] Data safety: Firebase Authentication also logs the IP address and app details for security
      ([Firebase's disclosure](https://firebase.google.com/docs/android/play-data-disclosure)). "Device or other IDs" is
      already declared; add "account management" to its purposes.
- [ ] Account creation: change "none" to the Google sign-in option, and give
      `https://beatrealms3d.pages.dev/delete-account`. **The page is written ([delete-account.md](delete-account.md)) but not
      live yet** (the address answered 404 on 2026-12-25); Play requires a working page that names the app, beside the deletion inside the app.
- [ ] Publish the 25 December privacy policy, and rewrite "No account" in the full description (twice). The
      app's About text needs no change: a build with sign-in shows its other wording by itself (`about_blurb_account`).
- [ ] App access stays "without special access", because sign-in unlocks nothing.
- [ ] Add a sign in, sign out and delete account journey to [TESTER-GUIDE.md](TESTER-GUIDE.md).

## Play rules with a date

| Rule | Date | Here |
|---|---|---|
| New apps and updates target Android 16, API level 36 ([answer/11926878](https://support.google.com/googleplay/android-developer/answer/11926878)) | in force since 31 August 2026 | Met: `targetSdk = 36`, and `tools/check-manifest.sh` fails below it |
| Apps are registered under developer verification ([July 2026 announcement](https://support.google.com/googleplay/android-developer/answer/17134731)) | in force | **Owner:** the Play Console home page says if `com.beatrealms3d.app` still needs registering. Google says most were registered automatically |
| Memory limits by phone size, and at least 25% optimised, obfuscated and shrunk code for apps over 10 MB of DEX ([December 2026 announcement](https://support.google.com/googleplay/android-developer/answer/19029379)) | 15 February 2027 | Release builds use R8. The real figures show in App bundle explorer and Android vitals after the first upload |

Read 2026-12-23.
