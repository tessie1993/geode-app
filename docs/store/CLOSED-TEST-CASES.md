# Closed testing: the checks

What has to pass before the closed track opens, and what the owner or a licence tester repeats on each update. It
covers what CI cannot: a bundle signed and delivered by Google Play, real purchases, real phones. What ordinary testers do
is in [TESTER-GUIDE.md](TESTER-GUIDE.md). Screen names are left out where the redesign may still change them.

Run on at least two phones with a build **installed from Google Play**: one recent, one modest (4 GB of memory). One should
run Android 13 (the oldest supported) and one Android 15 or newer. **Gate** = the track does not open while it fails.

#1635 runs part of this on emulators (Android 16, and the release build on 13 and 16): the first run and its notice (A1),
rotation and picture-in-picture (D3), the Pro page's screens, and code size and memory (G). An emulator cannot show smoothness, heat, battery,
a recording with real sound, a purchase or a cast to a real TV, so do those first on the phones.

Write results in a private sheet: case, phone, Android version, app version, pass or fail, note. No tester names here.

## A. Install and update

| ID | Do | Expect | Gate |
|---|---|---|---|
| A1 | Install from the test link on a phone that never had the app; open it | The flashing light notice comes first; no crash; a visual moves within a minute of the first song | yes |
| A2 | Refuse music access, then notifications | The app says what is missing and offers a way to allow it; it does not close or ask in a loop | yes |
| A3 | Make a playlist, save a look, change three settings; install the next version over it | All of it is still there | yes |
| A4 | Uninstall and reinstall with Android backup on | Settings, looks and playlists return; the trial and Pro come only from Google Play | |
| A5 | Settings, About: open the privacy policy | The live page opens and describes this build | yes |
| A6 | Look for an account row in Settings | Absent in a build without sign-in. If present, section F applies | yes |

## B. Buying Pro (licence testers only)

Add the account under Play Console › Settings › Licence testing first. Every payment window must show a **test** card.
If it shows a real one, stop. The test cards are Google's
([billing test guide](https://developer.android.com/google/play/billing/test/one-time), read 2026-12-23).

| ID | Do | Expect | Gate |
|---|---|---|---|
| B1 | Open the Pro page | The price is shown in the phone's currency and matches Play Console | yes |
| B2 | Buy with "always approves" | Everything marked Pro opens at once, without a restart | yes |
| B3 | Wait 10 minutes after B2, then check the order in Play Console | Not refunded. Google refunds a licence tester's purchase after 3 minutes if the app did not acknowledge it | yes |
| B4 | Refund and revoke in Play Console, then buy with "always declines" | Pro stays locked, a clear message, the app still works | yes |
| B5 | Buy with "slow, approves after a few minutes"; close the app meanwhile | Locked while pending, open by itself after approval | yes |
| B6 | Buy with "slow, declines after a few minutes" | Never unlocks | yes |
| B7 | Own Pro, uninstall, reinstall from Play | Pro returns by itself or with Restore | yes |
| B8 | Own Pro, switch on airplane mode, restart the app | Pro still works | yes |
| B9 | Refund **and revoke** in Play Console, reopen the app with internet | Pro locks again; looks made with Pro are not deleted | yes |
| B10 | Start the one-hour trial; change the phone's clock; reinstall | Note what happens. The trial must end; a second trial after reinstalling is worth knowing, not a gate | |

## C. Music

| ID | Do | Expect | Gate |
|---|---|---|---|
| C1 | Play 30 minutes with the screen off | No stop, no gap; lock screen controls work | yes |
| C2 | Take a call, or start a video in another app, then return | Music pauses, and never starts by itself at full volume | yes |
| C3 | Unplug headphones or drop Bluetooth while playing | Music pauses | yes |
| C4 | Play one MP3, FLAC, M4A, OGG and WAV file, and one damaged file | All play; the damaged one is skipped with a message | |
| C5 | Open a library of 5,000 songs or more | Scrolling stays smooth; search answers | |

## D. Visuals, video and casting

| ID | Do | Expect | Gate |
|---|---|---|---|
| D1 | Watch 20 different styles for 20 seconds each | Each draws; none is black, frozen or closes the app | yes |
| D2 | Watch 20 minutes at the default quality on the modest phone | No crash; note heat and stutter | yes |
| D3 | Rotate, split screen, picture-in-picture, lock and unlock while a visual runs | The picture returns each time | yes |
| D4 | Render a video, leave the app while it works | A notification shows progress; the file plays in the gallery with sound | yes |
| D5 | Render the same song twice with Visuals set to "New each time" | Two different videos | |
| D6 | Start a 4K render with little storage left; cancel another halfway | A clear message; no broken file is left | |
| D7 | Record live for a minute | The video has picture and sound in step | yes |
| D8 | Cast to a TV; share to a computer on the same Wi-Fi | Picture and sound arrive; both stop when told to | |
| D9 | Turn on "Remove animations" in Android's settings | The app's own effects calm down | yes |
| D10 | With a Bluetooth keyboard or a TV remote, move to a locked Pro control and press Enter | The Pro page opens; the control does not change | |

## E. What the policies promise

| ID | Do | Expect | Gate |
|---|---|---|---|
| E1 | Fresh install, never touch the microphone or "other apps" options | Android never asks for the microphone | yes |
| E2 | Turn each on, then off | Android's own dialog first, a notification while capture of other apps runs, and the microphone dot disappears after switching off | yes |
| E3 | Play Console › App bundle explorer: permissions of the uploaded bundle | The same list as `tools/release-permissions.txt` | yes |
| E4 | Pre-launch report | No crash, no policy warning; read the accessibility findings | yes |
| E5 | Compare the listing, the privacy policy and [APP-CONTENT.md](APP-CONTENT.md) with the build: accounts, prices, style counts | They agree | yes |
| E6 | Record the foreground service videos ([permissions.md](permissions.md)) from this build | One clear clip for each type | yes |

## F. Sign-in (only in a build that has it)

| ID | Do | Expect | Gate |
|---|---|---|---|
| F1 | Sign in, on a build installed from Play | Works. A failure here but not in a local build means the app signing key's fingerprint is missing in Firebase | yes |
| F2 | Close Google's window without choosing | The app carries on; no error loop | yes |
| F3 | Sign out | Pro and everything on the phone stay | yes |
| F4 | Delete the account in the app | The user is gone in Firebase; the purchase record no longer has the account ID; Pro still works | yes |
| F5 | Open `https://beatrealms3d.pages.dev/delete-account` on a phone without the app | Names the app and says how to ask | yes |
| F6 | Turn on airplane mode, then try to delete the account | Says it failed; the account is not half deleted | |

## G. Numbers to watch during the 14 days

Play Console › Quality › Android vitals. With 12 to 20 testers Play may show too little data to
judge, so read each crash report itself too.

| Measure | Google's limit ([vitals](https://developer.android.com/topic/performance/vitals), read 2026-12-23) |
|---|---|
| Crashes people notice | under 1.09% of daily users, and under 8% on any one phone model |
| App not responding | under 0.47%, and under 8% on any one phone model |
| Long wake locks | under 5% |
| Memory in use, from 15 February 2027 | on 4 GB phones: 2.00 GB on screen, 1.00 GB in the background |
| DEX code over 10 MB, from 15 February 2027 | at least 25% each for optimised, obfuscated and shrunk; App bundle explorer shows it |
