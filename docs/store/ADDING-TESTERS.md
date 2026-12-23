# Adding testers, step by step

The exact clicks. About half an hour, once; after that people add themselves. Menu names are from Google's help pages read on
2026-12-23 ([test tracks](https://support.google.com/googleplay/android-developer/answer/9845334),
[countries](https://support.google.com/googleplay/android-developer/answer/9874837),
[groups](https://support.google.com/groups/answer/2464926),
[licence testing](https://support.google.com/googleplay/android-developer/answer/6062777)). The Console was not open while this was
written, so a name may differ slightly.

**Never write testers' names or addresses in this repository. It is public.**

## 1. Make the Google Group

People join it themselves, there is no size limit, and you never have to type an address into Play Console.

1. Open [groups.google.com](https://groups.google.com) with the Google account of your Play Console and click **Create group**.
2. Group name: `BeatRealms 3D testers`. Group email: any free name; the address becomes `yourname@googlegroups.com`.
3. Description: "Testers of the Android app BeatRealms 3D. The visuals are bright and can flash: please don't join if you are sensitive
   to flashing light."
4. Set these, at creation or later under **Group settings** › **General**, and save:
   - **Who can join group**: *Anyone on the web can join* (at creation it is called *Anyone can join*).
   - **Who can view members**: owners and managers only. This keeps your testers' addresses private from each other.
   - **Who can view conversations**: group members.
   - **Who can post**: owners and managers only.
5. The group's own page is the **[group link]** in the invitations.

## 2. Make the feedback form

1. Open [forms.new](https://forms.new) and copy in the ten questions from [CLOSED-TESTING.md](CLOSED-TESTING.md), section 5.
2. In the form's settings, leave collecting email addresses off, so answers stay anonymous.
3. Click **Send** and copy the link. This is the **[form link]**.

## 3. Add the group to the closed test

Before this, the "Set up your app" tasks on the Dashboard have to be done ([APP-CONTENT.md](APP-CONTENT.md)), and a signed
bundle has to have passed the internal test ([UPLOAD.md](UPLOAD.md)).

1. [Play Console](https://play.google.com/console) › BeatRealms 3D › **Test and release** › **Testing** › **Closed testing**.
2. Click **Manage track** on the ready-made track.
3. Tab **Countries / regions** › **Edit countries / regions** (click **Unsync** first if the track follows production): choose every
   country a tester's Play account is in. All countries is simplest.
4. Tab **Testers** › choose **Google Groups** and enter the group's address.
5. **Feedback URL or email address**: paste the form link. Testers see it on the page where they join.
6. Click **Save changes**.
7. Create the release on this track, choose the tested bundle, and send it for review.
8. Once the app's status is **Published**, go back to the **Testers** tab and copy the shareable link. This is the **[opt-in link]**.
   It can take several hours before it works.

*Rather use an email list?* In step 4 choose **Email** › **Create email list**, give it a name, add the addresses separated by commas,
then **Save changes** and **Create**. A CSV file needs one address on each line without commas, and uploading one replaces what the list held.
Use the address of each person's Play Store account.

## 4. Two or three people who test buying

Everyone else would pay real money, so add these people first.

1. Play Console, outside the app: **Settings** › **License testing** (Google's page puts it under Manage account › Play apps
   settings › Monetization settings).
2. Choose **Email lists** › **Create list**, add their Play addresses, tick the list and click **Save changes**.
3. They also join the group and the test like everybody else.

## 5. Check it yourself before inviting anyone

- [ ] On a phone, with an account that is **not** in the internal test: join the group, open the opt-in link, accept, install.
      Someone in the internal test has to leave that one first.
- [ ] The feedback link opens the form.
- [ ] The group's members page does not show addresses when you look with that second account.

Then send the first invitations from [FINDING-TESTERS.md](FINDING-TESTERS.md). Google counts 14 days in a row for each tester, so
write down the date the twelfth one joined.
