# Getting BeatRealms 3D onto Google Play

The owner's steps, in order. Package `com.beatrealms3d.app` (permanent once uploaded), one
in-app product `beatrealms3d_pro`.

The other pages: [LISTING.md](LISTING.md) (store page), [APP-CONTENT.md](APP-CONTENT.md) (the
declarations), [permissions.md](permissions.md) (foreground services),
[CLOSED-TESTING.md](CLOSED-TESTING.md) (the 14-day test) and [TESTER-GUIDE.md](TESTER-GUIDE.md) (for testers).

## 1. Before you start

- [x] The privacy policy is live at `https://beatrealms3d.pages.dev/privacy-policy` (Cloudflare
      Pages; read 2026-12-25).
- [ ] That page still has the text of 15 December. [privacy-policy-draft.md](privacy-policy-draft.md) is newer
      (25 December): publish it at the same address, and from then on change both together.
- [ ] Set the `PRIVACY_POLICY_URL` repository variable to that address: the release build links it from
      About and refuses to build without it.
- [x] A Google Play developer account (play.google.com/console, one-time fee, identity
      verification). Note whether it is a **personal** or an **organisation** account: it
      decides step 6.

## 2. Make the upload key (on your own computer, once)

```bash
keytool -genkeypair -v -keystore beatrealms-upload.jks -alias upload \
  -keyalg RSA -keysize 4096 -validity 10000
```

It asks for a keystore password, a key password and a name. Keep the `.jks` and both
passwords in a password manager and a second safe place. **Never commit the file or the
passwords**, never paste them in an issue or chat. If the upload key is lost, Play can reset it
(Play App Signing holds the real signing key), but it takes a support request.

## 3. Create the app in Play Console

- [x] Done on 15 December 2026 (`backend/README.md`). Home › Create app: name "BeatRealms 3D Music Visualizer" (`fastlane/.../title.txt`),
      default language English (United States), App, Free (Pro is an in-app purchase), accept
      the declarations.
- [ ] Monetize with Play › Monetization setup › Licensing: copy the **Base64 RSA public key**.
      The build needs it (step 4) to check purchase signatures.

## 4. The signing environment, its secrets and the variable, then the bundle

The names are the ones `.github/workflows/release.yml` reads (`BEATREALMS_UPLOAD_*` for the
upload keystore and `PLAY_LICENSE_KEY` for Play Billing signature verification).

The two jobs of `release.yml` that read the upload key run in the **`play-release`**
environment, check out nothing and run no code from the repository. Put the four secrets in that
environment, not in the repository: a repository secret can be read by a workflow file that
anyone with write access pushes to any branch, an environment secret only from the branches the
environment allows.

- [ ] Settings › Environments › New environment › `play-release`. Deployment branches and
      tags › Selected branches and tags › add `main` and `release`. Required reviewers: yourself
      (each run then waits for your approval twice: before the key is checked, and before the
      built bundle is signed; a run that sends the bundle to Play waits a third time, since
      `play-upload.yml` names the same environment. That includes the run after every merge to `main`).

```bash
# Piped, so no readable copy of the key is left in a file. macOS: base64 -i beatrealms-upload.jks | gh secret ...
base64 -w0 beatrealms-upload.jks | gh secret set BEATREALMS_UPLOAD_KEYSTORE_BASE64 --env play-release
gh secret set BEATREALMS_UPLOAD_STORE_PASSWORD --env play-release    # prompts; paste the keystore password
gh secret set BEATREALMS_UPLOAD_KEY_ALIAS --env play-release --body upload
gh secret set BEATREALMS_UPLOAD_KEY_PASSWORD --env play-release      # prompts; paste the key password
gh secret set PLAY_LICENSE_KEY --body '<the Base64 key from step 3>'
```

- [ ] Settings › Rules › Rulesets: protect `main` and `release`, requiring a pull request and the checks **Build and lint**
      and **R8 smoke build**. The environment trusts whatever those branches hold, and on 2026-12-23 GitHub reported `main` as
      unprotected, so anyone with write access could push a workflow there that reads the key.

(Or in the browser: the four **Secrets** on the environment's page; `PLAY_LICENSE_KEY` is a
repository **Secret** — or repository **Variable** — under Settings › Secrets and variables ›
Actions, stored as a secret so GitHub masks it in workflow logs. If the four upload-key secrets
already exist as repository secrets, delete them there once the environment has them.)

- [ ] Build: Actions › **Play release bundle** › Run workflow on `main` or `release`, or
      `gh workflow run release.yml --ref main`. A push to the `release` branch starts it too. The
      run repeats the pull-request gate (Build and lint, R8 smoke build) on the commit, builds
      the bundle unsigned, then signs it with `jarsigner` in a job of its own.
- [ ] Download the artifact `beatrealms-3d-release-<version>`: `BeatRealms3D-<version>.aab`,
      `mapping-<version>.txt`, the native symbols and `SHA256SUMS` (`gh run download <run id>`).
      The run's summary shows the upload certificate's SHA-256; it must be the one Play Console
      shows under Test and release › App integrity › Upload key certificate.

- [ ] Let GitHub send every merge to Play's internal testing. Once: in Play Console ›
      Users and permissions invite `play-release@beatrealms-3d.iam.gserviceaccount.com` for this app only, with
      **View app information** and **Release apps to testing tracks**. There is no key: Google accepts that account
      only from this repository's `play-release` environment on `main` or `release` (workload identity pool `github`
      in the Google Cloud project "BeatRealms 3D"). The app's very first bundle has to go in by hand (step 5;
      [Google's rule](https://developers.google.com/android-publisher/edits)).

      From then on, a merge to `main` whose checks pass is built, signed and rolled out to the internal testers,
      about an hour and a quarter later. Merges close together end in one build of the newest `main`. Until the
      app's first release is live, Play takes only a draft, which you roll out in Play Console. Closed testing
      and production are never touched: promote a release there yourself.

      Actions › **Play upload** does one step by hand: `check` lists what Play has, `upload` sends the bundle of
      an earlier release run (`release_run` = its run id). Tried on 2026-12-24 (the run after a merge, 51671342219):
      Google accepted the login, then Play refused the first request with HTTP 403, "The caller does not have
      permission". Nothing has reached Play yet. The invitation above and the first upload by hand (step 5) are both needed first.

## 5. Internal testing (first upload)

- [ ] Test and release › Testing › Internal testing › Create new release. Accept **Play App
      Signing** (Google holds the app signing key; your key is the upload key). Upload the AAB,
      paste the notes from `fastlane/metadata/android/en-US/changelogs/default.txt`, and upload
      `mapping-<version>.txt` under the bundle's App bundle explorer › Downloads, so crash traces read.
- [ ] Add testers (an email list), roll out, install from the opt-in link.
- [ ] Monetize with Play › Products › One-time products (needs a bundle with the billing
      permission uploaded, which this is): create product ID **`beatrealms3d_pro`**, name
      "BeatRealms 3D Pro", a description, a buy option at your price, then **Activate**.
- [ ] Settings › License testing: add your testers' Google accounts, so they can buy Pro
      without being charged. Check that buying, restoring after reinstall and the one-hour
      trial all work.

## 6. Closed testing

- [ ] Follow [CLOSED-TESTING.md](CLOSED-TESTING.md): the track, the testers, the invitation, the 14 days and
      the production application. Fill the store page and App content (step 7) **first**: closed testing
      needs the app's setup finished.
- [ ] **Personal accounts created after 13 November 2023:** Play requires a closed test with
      **at least 12 testers opted in for at least 14 days in a row** before you can apply for
      production; a tester who leaves restarts their count
      ([answer/14151465](https://support.google.com/googleplay/android-developer/answer/14151465),
      read 2026-12-22). Then Dashboard › Apply for production and answer the questions about
      the test. Organisation accounts skip this rule (a closed test is still wise).

## 7. Fill the store page and App content (before the closed test)

| Console page | Fill from |
|---|---|
| Grow users › Store presence › Main store listing: name, short and full description | `fastlane/metadata/android/en-US/title.txt`, `short_description.txt`, `full_description.txt` |
| Same page › Graphics: icon, feature graphic (with alt text), screenshots | `fastlane/metadata/android/en-US/images/icon.png`, `fastlane/metadata/android/en-US/images/featureGraphic.png`; screenshots in `phoneScreenshots`, `sevenInchScreenshots` and `tenInchScreenshots` beside them, order and alt text in [LISTING.md](LISTING.md) |
| Store settings: category, tags, contact email, website | [LISTING.md](LISTING.md) › Play Console fields |
| App content › everything, Data safety included | [APP-CONTENT.md](APP-CONTENT.md) |
| App content › Foreground service permissions (one video per type, unlisted on YouTube) | [permissions.md](permissions.md) |
| Monetize › the Pro product's price and countries | yours |

Before pasting, run `bash tools/store-check.sh` and `bash tools/store-stats.sh`.

## 8. Production

- [ ] Once production access is granted: Production › Create new release, promote the tested
      release (or a newer bundle from step 4), choose countries, roll out. A first review can
      take several days; the Target audience form alone may take up to 7.
- [ ] Every later release: a new bundle from step 4 (its version code comes from the release
      number, so it is always higher), new notes in `changelogs/`, and re-check
      [permissions.md](permissions.md) if the manifest changed.

## 9. Rollback

Play cannot downgrade an installed app: a rollback is a halt, then a new release of older code
under a higher version code.

Roll out in steps so there is something to halt: internal track, closed test (step 6), then
production at 5-10%, 50%, 100%. Hold each step 24 to 48 hours and watch Quality › Android vitals
(crash and ANR rate; the bundle carries native symbols, and `mapping-<version>.txt` reads the
Kotlin frames) and the pre-launch report.

1. **Halt.** Play Console › Test and release › Production › the release › **Halt rollout**. New
   installs and updates stop at once; people who already have the release keep it.
2. **Revert in git.** `git revert` the bad change (or changes) in a pull request to `main`, and
   to `release` when the bundle came from there. Wait for Build and lint and R8 smoke build to
   pass, then merge. Do not rewrite history and do not check out an old commit to build from:
   the fix is a new commit on top.
3. **Build a new bundle.** Run **Play release bundle** (step 4) on the reverted branch. Every
   run reserves a new release number `N`, and the version code is `geode.versionCodeBase + N`
   (`gradle.properties`), so it is always above every bundle built before, the halted one
   included. Each code is recorded as a `play-vc-<code>` tag and is never used twice. Never
   upload a bundle a second time, and never lower `geode.versionCodeBase`.
4. **Release it.** Upload the new `.aab` and its `mapping-<version>.txt` to the track that was
   halted and roll out in the same steps. The halted release is replaced; nobody is moved back
   to the old binary, they move forward to the reverted code.
5. **Write it down.** In the release notes of the new bundle, record the last good `N` and the
   `N` that was halted.

If the damage is in data the bad release wrote (preferences, the library database), a revert of
the code does not undo it: the new release has to read what the bad one left.

Testers can fall back sooner than Play reviews a bundle: every merge to `main` publishes a
minified, non-debuggable `sideload` APK (signed with the debug key) as a GitHub pre-release
(`apk-v<base>.N`, `merge-release.yml`). It has the
application id `com.beatrealms3d.app.debug`, installs beside the Play copy and shares no data
with it, so it is a way to check a revert, not a replacement for the store release.
