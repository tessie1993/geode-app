# Play Console › App content: the answers

One page for Policy and programs › App content, matched to `main` on 2026-12-22. Paste, then read the live form:
where a question differs, the "Why" column is the fact to answer from. If sign-in, analytics
or any new SDK is added, **Data safety, the privacy policy and the listing's "No account" line must change
before that build is uploaded.**

| Declaration | Answer | Why |
|---|---|---|
| Privacy policy | `https://beatrealms3d.pages.dev/privacy-policy` | Live; its text is [privacy-policy-draft.md](privacy-policy-draft.md) |
| Ads | No | No ads SDK |
| App access | All functionality is available without special access. Instructions: "No login. Pro features: open any style or control marked PRO, then tap Try everything free for 1 hour." | No accounts in the app |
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
- Users can ask for deletion: **Yes**, by email, as the privacy policy describes

| Data type | Collected | Shared | Optional | Purpose | Source |
|---|---|---|---|---|---|
| Financial info › Purchase history | Yes | No | No | App functionality; fraud prevention, security and compliance | The Pro purchase check, `backend/README.md` |
| Device or other IDs | Yes | No | No | The same two | The install key and hashed IP address of that check |
| App activity › App interactions | Yes | No | No | Analytics | Google's Cast SDK, which starts with the app |
| App info and performance › Diagnostics | Yes | No | No | Analytics | The same SDK |

Everything else is not collected: music, microphone sound, listening history and crash reports stay on the phone.

**Check these two against what is already saved in the Console:**

1. `backend/README.md` lists only the first two rows and says no app activity or diagnostics are
   collected. That leaves out the Cast SDK, whose
   [own disclosure](https://developers.google.com/cast/docs/android_sender/data_disclosure) says it logs usage.
   Play counts what an SDK sends as the app's own, so all four rows are the safer answer.
2. The purchase check only runs in a build given a `VERIFY_URL`, and that server is not deployed yet. Declaring the first two rows
   early is harmless; shipping the check without them is not.

## If Google sign-in is switched on (#1614, a draft on 2026-12-22)

Sign-in is optional, off by default, and not in the first test builds. Before uploading a build that has it on:

- [ ] Data safety: add Personal info › **Name**, **Email address** and **User IDs**: collected, not shared,
      optional, for account management. Check whether the stored profile photo address needs declaring too.
- [ ] Account creation: change "none" to the Google sign-in option, and give the web page for deletion requests. **That page
      does not exist yet**; Play requires one that names the app, beside the deletion inside the app.
- [ ] Rewrite "no user accounts" in the privacy policy, "No account" in the full description (twice), and
      "No account" in the app's About text.
- [ ] App access stays "without special access", because sign-in unlocks nothing.
- [ ] Add a sign in, sign out and delete account journey to [TESTER-GUIDE.md](TESTER-GUIDE.md).
