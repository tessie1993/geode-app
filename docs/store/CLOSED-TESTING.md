# Closed testing: the owner's plan

From the first signed bundle to the production application. What testers do is in
[TESTER-GUIDE.md](TESTER-GUIDE.md); the forms to fill first are in [APP-CONTENT.md](APP-CONTENT.md).

Google's rules here are from
[answer/14151465](https://support.google.com/googleplay/android-developer/answer/14151465) (the
12-tester rule), [answer/9845334](https://support.google.com/googleplay/android-developer/answer/9845334)
(test tracks) and
[answer/6062777](https://support.google.com/googleplay/android-developer/answer/6062777) (licence
testing), read 2026-12-22. Lines marked *judgement* are advice, not Google's rule.

## Does the 12-tester rule apply?

It applies to **personal** developer accounts created after 13 November 2023. An organisation
account skips it. Check Play Console › Settings › Developer account. If it applies:

- at least **12 testers** must be opted in when you apply, and each must have been opted in
  **continuously for the 14 days before**;
- a tester who opts out and returns starts again at zero;
- Google can ask for more testing if there are too few testers **or they hardly use the app**. Twelve
  names on a list are not enough.

*Judgement:* recruit **20**, so that losing a few does not cost another two weeks. Where to find them, and the
texts to send, are in [FINDING-TESTERS.md](FINDING-TESTERS.md).

## 1. Before the track opens

- [ ] A signed bundle from [UPLOAD.md](UPLOAD.md) step 4 has run on the internal track, on a real phone, and the
      gates in [CLOSED-TEST-CASES.md](CLOSED-TEST-CASES.md) pass.
- [ ] The Play dashboard's "Set up your app" tasks are done. Closed testing needs them; internal
      testing does not.
- [ ] The product `beatrealms3d_pro` is active, or journeys 5 and 6 show no price.
- [ ] A feedback channel exists: a Google Form with the questions below, or an email address.
- [ ] A tester list exists: a Google Group (testers join themselves; no size limit) or an email list in Play
      Console (up to 2,000 addresses). Use the Google account each tester's Play Store uses. **Never put
      names or addresses in this repository. It is public.**
- [ ] Settings › Licence testing: add the two or three people who do journey 6. Everyone else would
      be charged real money, so they get the free trial only.

**Testers install from Google Play only.** Never send them an APK from this repository's Releases page: those are signed with
`app/debug.keystore`, which is public, so anyone could make an "update" the phone would accept.

## 2. Open the track

Every click is in [ADDING-TESTERS.md](ADDING-TESTERS.md).

- [ ] Test and release › Testing › Closed testing › **Manage track** on the ready-made track.
- [ ] Countries: include every country a tester's Play account is in.
- [ ] Testers: choose the group or list, and enter the feedback form or address. It shows on the opt-in page.
- [ ] Create a release, choose the bundle that passed internal testing, and add the notes from
      `fastlane/metadata/android/en-US/changelogs/default.txt`. Send it for review.
- [ ] The opt-in link appears only once the status is **Published**, and can take several hours to work.
- [ ] Anyone in the internal test must **leave it first**: Play gives an internal tester no closed release.

## 3. Invitation to send

> Hi! I'm testing my Android app, BeatRealms 3D: a music player with 3D visuals that move to your
> songs. I need people to use it for at least 14 days in a row, a few minutes at a time. You need
> Android 13 or newer and some songs saved on your phone.
>
> Please note: the visuals are bright and can flash. Don't join if you or someone near you is sensitive to
> flashing light.
>
> 1. Join the group: [group link]
> 2. Accept the test and install: [opt-in link]
> 3. What to try: [link to the tester guide]
> 4. Tell me what you think: [form link]
>
> Please stay in the test until I say it's finished. If you leave early, the 14 days start again for you.

## 4. The run

The clock is per tester. Day 0 is the day the **12th** tester opts in, not the day the track opens.

| Day | You | Testers |
|---|---|---|
| Before 0 | Send the invitation; help people who cannot join | Join, install, journey 1 |
| 0 | Write the date down. Check the opted-in count in Play Console | |
| 2 | Look at Android vitals and the pre-launch report; answer the first feedback | Journeys 2 and 3 |
| 5 | Message: "Which style is your favourite, and what confused you?" | Journey 4 |
| 7 | **Ship an update** that fixes something they reported, and say what changed | Journey 8 |
| 9 | Message: "This is the evening for the Pro hour" | Journeys 5 and 6 |
| 12 | Ask everyone to fill in the form; second update if needed | Journey 7, the form |
| 14 | Recount the testers opted in for 14 days in a row. 12 or more: apply | Stay in |
| After | Keep the test running until production access is granted | Stay in |

Google's review "usually takes seven days or less". The answer goes to the account owner's email.

**Stop and fix before going on** if there is a crash on first start, lost playlists or presets after
an update, music that stops in the background, a real charge to a licence tester, or anyone reporting that they felt
unwell from the visuals.

## 5. Feedback form

1. Phone model and Android version
2. App version (⋮ › Settings › Backup, help & about › About)
3. On how many days did you use the app? (1 / 2 to 4 / 5 to 9 / 10 or more)
4. Which parts did you use? (Player / Library / Up next / Sound / Looks / Customize / Presets / Pro trial / Render /
   Record / Cast or computer / Widget or tile / Microphone or other apps)
5. Could you get from the first start to a moving visual without help? (Yes / With some trouble / No)
6. Did anything crash, freeze, stutter or make the phone hot? What were you doing?
7. What was confusing?
8. What did you like most? Which style and which theme did you keep?
9. Would you use this instead of, or next to, your usual music app? Why?
10. Would you pay once for Pro? For which part?

Do not collect names, and say in the form what the answers are for.

## 6. What to write down for the application

Google asks for a summary of the feedback and for what you changed because of it. Keep this table during the
test (in a private sheet, not here):

| Date | Journey | Phone | What they said | What we did | Version with the fix |
|---|---|---|---|---|---|

Dashboard › **Apply for production** has three parts. Google's page describes the questions but does not print
their exact wording. Fill in the brackets from the table, and only with what really happened.

| It asks about | Start from |
|---|---|
| How easy it was to recruit testers | Your honest choice |
| Whether testers used all the features, and whether they used the app as real users would | "[n] testers used the app for [n] days. They followed eight journeys covering playback, library, visuals, customizing, presets, the Pro trial, video rendering and system features. [Features few people tried] were used least, because [reason]." |
| Feedback, and how it was collected | "Through a form, private feedback on Google Play and [channel]: [n] responses. The main themes were [three themes]." |
| Who the app is for | "People aged 13 and over who keep music files on their Android phone and want visuals that react to it, and creators who make music videos for their own songs." |
| How it gives value | "It plays local music without an account or ads and draws visuals from the sound itself. Pro, a single purchase, adds every style, video rendering, recording and casting." |
| Expected installs in the first year | Your estimate |
| What you changed because of the test | "[Problem], reported by [n] testers, fixed in version [x]." One line for each real change |
| How you decided it is ready | "[n] testers for 14 days, crash rate [x]% and ANR rate [x]% in Android vitals, no open blocking reports, and purchase and restore checked with licence testers." |

If Google asks for more testing, keep the same track and testers, fix what it names, ship an update and apply again after the period it
gives.
