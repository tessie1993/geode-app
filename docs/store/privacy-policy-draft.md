# BeatRealms 3D — Privacy Policy

Last updated: 25 December 2026

BeatRealms 3D ("BeatRealms", "the app") is a music player, music visualizer and music video studio for Android, made by Bear2Bear Creations ("we", "the developer"). This policy describes what the app does with your information. The short version: **the app works without an account, has no ads and no analytics of its own, and never sells your data. It sends something to our server in two cases only: to check a BeatRealms Pro purchase, if you have bought Pro, and to look after your account, if you choose to sign in with Google in a version that offers it.** The purchase check sends Google Play's purchase token for your purchase and a few technical details, described under *Buying BeatRealms Pro* below; signing in is described under *Signing in with Google*. Nothing else goes to us: not your music, your listening history, your microphone or your settings. Two other things involve Google: Google Play, which handles the payment, and Google's Cast component, which sends Google anonymous usage logs (see *Cast to TV* below). The optional *Cast to TV* and *Show on a computer* stream only on your own network.

## Information the app does not collect

Apart from the Pro purchase check and the optional Google sign-in, BeatRealms does **not** collect, transmit, sell or share personal information. The app has:

- no account you need to make: everything works without signing in;
- no analytics, crash-reporting or advertising SDKs of ours (Google's Cast component logs its own use, see *Cast to TV*);
- no advertising identifier;
- no internet use except *Cast to TV* and *Show on a computer*, which talk only to Google Cast, the TV and the computer on your own Wi-Fi; the Pro purchase check, which talks to our server; and the optional sign-in, which talks to Google and our server (see below).

## Information the app uses on your device

To do its job BeatRealms reads data that never leaves your device:

| What | Why | Where it goes |
|---|---|---|
| Audio files and their tags (title, artist, album, genre, year, duration, artwork) | To list, play and analyse your music | Read from device storage; stays on the device |
| Audio waveform data | Levels, spectrum, drum hits, note onsets and melody that drive the visuals | Analysed in memory while it plays. For *Auto Director* the app also keeps a small map of each analysed song (such as its beats and sections, not the sound itself) in its private storage, left out of Android's cloud backup |
| Microphone audio — only while the optional *Live input* feature is on | So the visuals can react to the room | Analysed in memory only; never transmitted, and not stored unless you record a video while it is on (see *Record and screenshots*) |
| Audio other apps are playing — only while the optional *Visualize other apps* feature is on | So the visuals can react to music from another app | Analysed in memory only; never transmitted, and not stored unless you record a video while it is on (see *Record and screenshots*) |
| The name of the app and track playing elsewhere — only with the optional notification access | To label what the visuals are reacting to | Shown on screen; not stored or transmitted |
| Folders you pick | Optional music folders and preset folders | Granted by you through the Android file picker; revocable at any time |
| Your presets, playlists, projects, track edits and settings | To remember your setup | The app's private storage |
| Your listening history (which tracks you played, when, how often and for how long) | To show what you played recently and how often | The app's private storage |
| Whether you own BeatRealms Pro, and when your free trial started | To unlock Pro features, including offline | The app's private storage, left out of Android's backup (see *Backups*). The purchase itself is also checked with our server (see *Buying BeatRealms Pro*) |
| Motion sensors (accelerometer, gyroscope) — no permission needed | A shake on the visual saves a screenshot, and tilting the phone can turn the camera | Read while that screen shows; nothing is stored or transmitted |
| Crash details | The in-app "last crash" report you can read and copy yourself | A file in the app's private storage; nothing is sent |

## Buying BeatRealms Pro (Google Play)

BeatRealms Pro is a one-time in-app purchase made through **Google Play Billing**. When you buy it, Google Play handles the whole payment: your payment method, billing address and the order are processed by Google under the [Google Payments privacy notice](https://payments.google.com/payments/apis-secure/get_legal_document?ldo=0&ldt=privacynotice) and the [Google Privacy Policy](https://policies.google.com/privacy). BeatRealms never sees your payment details.

To unlock Pro, the app asks the Google Play Store app on your device which purchases your Google account owns. Play returns a purchase record (product, purchase time, order ID and a purchase token). The app checks its signature on the device and confirms ("acknowledges") the purchase back to Google Play, as Google Play requires. It keeps that signed purchase record on the device, with the time it last checked, so Pro keeps working when the Play Store can't be reached; it is removed when Play reports the purchase is no longer owned. This record is kept out of Android's device backup (see *Backups*). This exchange goes between BeatRealms and the Play Store app on your device.

### The purchase check with our server

Once Google Play has told the app that you own Pro, the app also asks our server to check the purchase with Google Play, as Google recommends for in-app purchases. It does this in the background after Pro is already unlocked, so Pro never waits for it. The app asks again at most once each time it is started, and again later if the server could not be reached. If you have not bought Pro, nothing is sent. The free trial sends nothing either.

**What the app sends**, over an encrypted HTTPS connection:

- the app's package name (`com.beatrealms3d.app`) and the product ID of Pro;
- the Google Play purchase token of your purchase;
- a public key that the app generated on your device the first time it needed one (the matching private key stays in the Android Keystore and cannot be exported), and a signature made with that private key over the package name, the purchase token and the current time. This lets the server count how many installs use one purchase. It is not tied to your name, account or hardware.

This check carries no name, email address, Google account, advertising ID, device model or list of your music. Like any internet request, the request reaches the server together with your IP address.

**Where it goes.** The server is run by us on Google Cloud (Firebase: Cloud Functions and the Firestore database), in the `us-central1` region (Iowa, United States). Google Cloud is our hosting provider. Because your IP address and the purchase check pass through it, they are processed in the United States.

**What the server does with it.** It asks the Google Play Developer API whether the purchase token is a valid, completed purchase of Pro, and acknowledges the purchase with Google Play if the app has not already done so. Google Play also tells the server when a purchase is refunded or cancelled, so that Pro can be taken away from that purchase. It answers the app with the purchase state, and the app takes Pro away only if the answer says the purchase was refunded.

**What the server keeps.**

- *Per purchase:* one record, filed under a hash (SHA-256) of the purchase token, not under the token. It holds the Google Play order ID, the purchase state (purchased, pending or refunded), whether it was acknowledged, when the purchase was first seen and last checked, whether and when it was refunded, and hashes of the install keys that have used the purchase, with the time each last checked in (up to 50 are kept). It does not hold the purchase token, the public key itself, your IP address, your name or your email address. **These records have no automatic expiry.** We keep them for as long as we need them to confirm the purchase and to detect refunds and misuse, and we delete them when you ask (see *Deleting your data*).
- *If you are signed in:* the record also holds your account's ID and when the purchase was filed under it (see *Signing in with Google*).
- *For rate limiting:* to stop someone from flooding the server, it counts requests per IP address, per purchase token and, for a signed-in user, per account. The counters are filed under a one-way hash (a shortened SHA-256) of the IP address (for IPv6, of its first 64 bits), of the purchase token or of the account ID, together with a count. Each counter is valid for a 10-minute window (for the purchase token and the account, one hour) and is then set to expire; Firestore deletes expired entries automatically, usually within about a day after they expire. A hash of an IP address can still, in principle, be matched back to it, so we treat it as personal data.
- *Google Cloud's own logs:* Google Cloud may also write its standard request logs for the server, which can include the IP address, and keeps them under its default log retention. Our code adds no IP address or purchase token to its own log lines.

**Why.** Only to confirm with Google Play that a Pro purchase is real, to detect refunds, and to detect misuse such as one purchase being shared across many installs. We do not use it for advertising or analytics, we do not sell it, and we share it with no one except Google Play, which receives the purchase token to validate the purchase, and Google Cloud, which hosts the server. The database is closed to the public; only the server's own code can read or write it.

A build of the app that has no server address set sends nothing to any server of ours.

The free one-hour trial of Pro runs entirely on your device: the app stores when it started, and nothing else.

## Signing in with Google (optional)

Some versions of the app show **Sign in with Google** at the top of Settings. If yours does not, this section does not apply to you. Signing in is never needed and unlocks nothing: Pro belongs to the Google Play account that bought it, signed in or not. Its one purpose is to keep your Pro purchase on record under your account.

**What is collected when you sign in.** Google asks you which account to use and gives the sign-in to **Firebase Authentication**, a Google service that keeps our user accounts for us. It holds your name, your email address, the web address of your Google profile picture, your Google account ID, an ID it makes for your BeatRealms account, and when you signed up and last signed in. We never receive your Google password. For security and to prevent abuse, Firebase Authentication also logs the IP address and technical details of the app that signs in, and [Google says](https://firebase.google.com/support/privacy) it keeps those IP addresses for a few weeks. It runs in the United States.

**What our server does with it.** If you are signed in and own Pro, the app sends our server the purchase token together with proof of who is signed in. The server checks the purchase as described above and adds your BeatRealms account ID, and the time, to the purchase record. The record does not hold your name or email address.

**Signing out** keeps the account. **Deleting the account** is described under *Deleting your data*. We do not use your account for advertising, we send no newsletters to it, and we share it with no one except Google, which runs the service for us.

## Cast to TV (Google Cast, Pro)

If you cast to a TV, your phone draws the visuals and streams them, with the sound, to the TV over your own Wi-Fi. The stream goes from your phone straight to the TV on your local network; it is never sent to BeatRealms or stored anywhere. Google's own Cast receiver plays it on the TV. Only the music BeatRealms plays goes to the TV: while *Live input* or *Visualize other apps* drives the visuals, the TV gets the picture but not that sound.

To find and connect to the TV the app uses the **Google Cast SDK**. Google says the SDK logs how it is used (discovery and session events, device and app information) and sends that to Google, aggregated, without identifiers that trace back to you, encrypted in transit and kept for a short time, to improve Cast ([Google's Cast SDK disclosure](https://developers.google.com/cast/docs/android_sender/data_disclosure)). Neither you nor BeatRealms can turn that logging off or delete it. The SDK starts when you open the app, so that the Cast button and Android's own output switcher can find your TV, and it looks for TVs on your network while the Cast button is on screen.

The stream is plain HTTP on your local network, with a random secret in its address, because Google's Cast receiver cannot play a stream from a phone over HTTPS. Anyone on the same Wi-Fi who learns that address while you cast could watch the stream. The app listens only on your Wi-Fi address, accepts short requests only, and stops when you stop casting.

### Show on a computer (Pro)

*Show on a computer* streams the same picture and sound to a web browser on a computer on the same Wi-Fi, without a Chromecast. The app shows an address and a QR code; the browser plays the stream straight from your phone, and the page it opens loads nothing from the internet. Where the browser supports it, the picture and sound travel over WebRTC, encrypted between your phone and that browser (DTLS-SRTP), with no server in between and nothing asked of the internet. The page, the address and the messages that set that connection up are plain HTTP on your local network with a random secret in the address (no browser can trust a certificate for a phone's local address), and a browser that cannot use WebRTC gets the stream unencrypted, so anyone on the same Wi-Fi who learns that address could watch. The address shows your phone's Wi-Fi address written as one number; that hides it from a glance, not from your network. The app answers only on your Wi-Fi address, and stops serving the moment you stop sharing, the Wi-Fi changes or Pro ends.

## Permissions

- **`READ_MEDIA_AUDIO`**: to find and play the music on your device.
- **`RECORD_AUDIO`**: only for the optional *Live input* and *Visualize other apps* features (Android requires it for its playback-capture and audio-visualizer APIs). Requested when you turn one of them on, never at launch.
- **`POST_NOTIFICATIONS`** (Android 13+): playback controls, and the ongoing notifications Android requires while *Visualize other apps* or a video render runs.
- **`FOREGROUND_SERVICE`** with the media-playback, media-projection, media-processing and data-sync types: lets playback, casting, capture and video rendering continue while the app is not on screen, always with a visible notification. With the microphone type, only while you cast to a TV or show on a computer with *Live input* on: the microphone keeps driving those visuals with the app in the background, analysed in memory as above.
- **`com.android.vending.BILLING`**: lets the app talk to the Google Play Store app to sell and restore BeatRealms Pro.
- **`INTERNET`** and **`ACCESS_NETWORK_STATE`**: for *Cast to TV* and *Show on a computer*: to find the TV, talk to Google Cast and stream to the TV or the computer on your Wi-Fi; for the Pro purchase check with our server (see *Buying BeatRealms Pro*); and for signing in, if you choose to. The app uses the internet for nothing else.
- **`MODIFY_AUDIO_SETTINGS`**: for bit-perfect USB audio output to an external DAC.
- **`VIBRATE`**: haptic feedback for the app's controls.
- **`WAKE_LOCK`**: keeps the music playing while the screen is off, and keeps a video render, a cast or *Show on a computer* running then.
- **`RECEIVE_BOOT_COMPLETED`**: comes with the Android component that updates the home-screen widget, so pending updates continue after a restart. BeatRealms does not start by itself.
- **`READ_GSERVICES`**: comes with Google's sign-in component, to read the settings of Google Play services on the phone. BeatRealms' own code does not use it.

BeatRealms requests no camera, contacts or location permission.

## Visualize other apps (playback capture)

If you turn this on, Android shows its own consent dialog first and an ongoing notification for as long as it runs. The device's audio output is read only to animate the visuals. It passes through an in-memory buffer and is never sent anywhere. It is saved only if you record a video while it is on (see *Record and screenshots*).

## Now playing (notification access)

Optionally, you can give BeatRealms *notification access* so it can show which app and track is playing elsewhere. It reads only the media sessions Android exposes through that access; notification contents are not read, stored or sent. You can revoke it in system settings at any time.

## Lyrics search

*Search the web* in Settings › Library › Lyrics opens your browser or search app with the playing track's title and artist followed by "lyrics". BeatRealms does not make that search itself; what you search for goes to the browser and search engine you use, under their policies, and only when you tap the button.

## Video export

Exported videos are MP4 files saved where you choose. They stay on your device unless *you* share them; the app you share to handles them under its own policy. Making videos needs Pro; exports made during the free trial are limited to one minute and carry a "BeatRealms 3D" watermark.

## Record and screenshots

*Record* (Pro) makes a live video of the visual and the sound the visual is reacting to, from when you start it until you stop it. That sound is the music BeatRealms plays and, only if you have turned them on, the microphone (*Live input*) or the other app's audio (*Visualize other apps*). So a recording made with *Live input* on contains what the microphone heard. The video is an MP4 file saved on your device, where you choose. Nothing is recorded unless you start it.

A screenshot of the visual is a PNG picture saved to *Pictures/BeatRealms* on your device.

Recordings and screenshots stay on your device unless *you* share them.

## Backups

If Android backup is on, your BeatRealms settings, presets, playlists and listening history may be included in your Google account backup, handled by Google. **The Pro purchase record, your free-trial start time and the paywall's counters are excluded**, both from the cloud backup and from a phone-to-phone transfer, because a backup can be restored under another Google account; Google Play hands your purchase back to you when you start the app. The crash file is excluded too; recordings are saved as videos, like exports, outside the backup. The key used in the purchase check (see above) stays in the Android Keystore and is never part of a backup, so a restored or reinstalled app makes a new one. You can turn backup off in your device settings.

Settings › Backup, help & about can also save one zip file, only when you ask it to, to a place you choose with the system file picker. It holds your settings, presets, palettes, templates, editor projects, playlists, favourites, library list and listening history. BeatRealms never sends it anywhere; restoring reads it back from where you saved it.

## Children

BeatRealms is not directed at children under 13. It contains no ads, no chat and no content from other users, and it needs no personal information. It sends something to our server only for the Pro purchase check, after a purchase, and for the optional sign-in, both described above.

## Deleting your data

**On your device.** Everything the app stores on your device lives in its private storage. Uninstalling the app, or *Settings → Apps → BeatRealms 3D → Storage → Clear data*, removes it, including the cached purchase record, the trial start time and the key used for the purchase check. Your Pro purchase itself stays with your Google account and is restored automatically after reinstalling. Exported videos, recordings and screenshots are ordinary files and are deleted like any other file.

**Your account, if you signed in.** In the app, open Settings › Account › Delete account. This deletes your account, with its name and email address, and takes your account ID off your purchase record. If you no longer have the app, ask by email from the address you signed in with; the steps are at [beatrealms3d.pages.dev/delete-account](https://beatrealms3d.pages.dev/delete-account). Google says it removes a deleted Firebase account from its live and backup systems within 180 days. The purchase record itself stays, without your account on it, to recognise refunds, until you ask us to delete it too.

**The purchase record on our server.** Deleting the app does not delete the purchase-check record about your purchase. To have it deleted, email [tt.i.bogers@gmail.com](mailto:tt.i.bogers@gmail.com) and include the Google Play order ID from your purchase receipt (it looks like `GPA.1234-5678-9012-34567`); we can find the record by the order ID. The record holds no name or email address, so the order ID is how we match it to you. After deletion, Pro keeps working on your device from Google Play's own record. The short-lived rate-limit counters need no request: they delete themselves (see above). Your payment and order are held by Google, not by us; to delete or ask about those, use your Google account.

## Third-party components

BeatRealms bundles open-source libraries (including Oboe, TagLib, PFFFT, libdatachannel, Mbed TLS, AndroidX/Jetpack and Media3), the Google Play Billing Library, the Google Cast SDK and, for the optional sign-in, Firebase Authentication and Android's Credential Manager. None of them collects or transmits data in this app to anyone but Google, and only for the purchase exchange with Google Play, the Cast logging and the sign-in described above. The purchase check with our server is made by the app's own code, not by a library, and our server uses the Google Play Developer API to validate the purchase, under Google's terms. The open-source notices are in the app under Settings.

## Changes to this policy

If this policy changes, the new version is published at the same address as before and the date above changes.

## Contact

BeatRealms 3D is published by Bear2Bear Creations. Questions about this policy, or requests to delete an account or a purchase-check record: [tt.i.bogers@gmail.com](mailto:tt.i.bogers@gmail.com)
