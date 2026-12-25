# Permissions: what each is for, and the foreground service declaration

Checked against `app/src/main/AndroidManifest.xml` on 2026-12-25: 14 `<uses-permission>`
entries that ask for a permission, and two that take one out which a library brings
(`USE_BIOMETRIC` and `USE_FINGERPRINT`, `tools:node="remove"`). The merged release manifest may
carry 18 names: those 14 and four from libraries, below (`READ_GSERVICES` is the newest).
Permissions and components are given by name, not by line; code paths are under
`app/src/main/java/dev/geode/`. The released list is pinned in `tools/release-permissions.txt`,
and `tools/check-manifest.sh release` fails the bundle (`release.yml`) on a name that is not there.

## Permissions the store page will list

| Permission | Why | Asked | Evidence |
|---|---|---|---|
| `READ_MEDIA_AUDIO` | Find and play the music on the device | The first time Library opens, after a rationale | `ui/LibraryScreen.kt`, `data/DeviceTrackQuery.kt` |
| `RECORD_AUDIO` | Optional: visuals follow the microphone (Live input), another app's audio (Visualize other apps). Samples are analysed in memory and never sent; they reach a file only when the user records a video with Record while one of these is on (the MP4 on the device holds what the visual heard, `ui/RecordController.kt`) | Only when the user turns one of those on | `ui/AudioSettings.kt`, `ui/ExternalCaptureLauncher.kt`, `ui/PlayerScreen.kt`, `ui/LibraryEmpty.kt`; `core/audio/ingest/MicInput.cpp`; paused in the background by `ui/CaptureController.kt` `onBackground`, unless a cast holds the microphone type |
| `POST_NOTIFICATIONS` | Playback controls; the ongoing notification while capturing, rendering or casting | In context: with the first render (`ui/ExportHost.kt`) and with capture (`ui/ExternalCaptureLauncher.kt`) | those two files |
| `FOREGROUND_SERVICE` and its five types: `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `FOREGROUND_SERVICE_MEDIA_PROJECTION`, `FOREGROUND_SERVICE_MEDIA_PROCESSING`, `FOREGROUND_SERVICE_DATA_SYNC`, `FOREGROUND_SERVICE_MICROPHONE` (a cast or Show on a computer with Live input) | Keep playback, casting, capture and a render running off screen, each with a visible notification | Not a runtime permission | see the declaration below |
| `INTERNET`, `ACCESS_NETWORK_STATE` | Cast to TV and Show on a computer: find the TV, talk to Google Cast, stream on the local Wi-Fi to the TV or a browser. In a build given a `VERIFY_URL`, also one HTTPS request to the developer's server when a Pro purchase is checked (`billing/HttpServerVerifier.kt`) | Not runtime | the one server socket is native, `core/cast/LiveServer.cpp`, started from `cast/CastStream.kt`; Show on a computer reuses it (`cast/ComputerLink.kt`); what each shipped native library links and imports from the network is pinned in `tools/native-network-manifest.txt` |
| `MODIFY_AUDIO_SETTINGS` | Bit-perfect USB output to an external DAC | Not runtime | `playback/BitPerfectOutput.kt` |
| `VIBRATE` | Haptic feedback | Not runtime | `ui/theme/StoneHapticCue.kt`, `ui/VisualGestures.kt` |
| `WAKE_LOCK` | Music keeps playing with the screen off; a render, a cast or Show on a computer keeps running then | Not runtime | Media3 playback (`playback/PlaybackEngine.kt`, `setWakeMode`); `ServiceWakeLock.kt`, held by `export/ExportService.kt` and `cast/CastService.kt`, which also holds a Wi-Fi lock |
| `com.android.vending.BILLING` | Sell and restore Pro through the Play Store app | Not runtime; merged from the Billing Library | `billing/PlayBillingRepository.kt` |
| `com.google.android.providers.gsf.permission.READ_GSERVICES` | Lets Google's reCAPTCHA library, which Firebase Authentication brings, read Google Play services' settings. The app's own code does not use it | Not runtime; merged from Firebase Authentication, also in a build with sign-in off | reported by the security review, 2026-12-23; `tools/release-permissions.txt` lists it |
| `RECEIVE_BOOT_COMPLETED` | WorkManager (brought by Glance for the home-screen widget) puts pending work back after a restart; the app has no boot receiver of its own | Not runtime; merged from WorkManager | `tools/release-permissions.txt` header |

The merged manifest also carries `com.beatrealms3d.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`,
androidx.core's own signature permission for its unexported receivers. It reaches nothing
outside the app and the store page does not list it.

Not requested: camera, location, contacts, phone, SMS, storage beyond audio, exact alarms,
all-files access, query-all-packages, advertising ID, body sensors or activity recognition. The
motion sensors the app reads (accelerometer for the shake screenshot, `ui/EasterEggs.kt`;
game rotation vector, `stage/StageSurfaceController.kt`) need no permission.
Screenshots and recordings are written through MediaStore rows the app inserts itself
(`data/StillFiles.kt`, `data/RecordFiles.kt`), which needs no storage permission on Android 13+. None of the permissions above is on
Play's restricted list that needs a Permissions Declaration Form.

Two special accesses the user grants in system settings, both optional:

- **Notification access** (the `audio.GeodeNotificationListener` service, declared in
  `audio/NowPlayingBridge.kt`, guarded by `BIND_NOTIFICATION_LISTENER_SERVICE`): names the
  app and track playing elsewhere. Only media sessions are read.
- **Screen and audio capture consent** (MediaProjection): Android's own dialog, each time
  Visualize other apps is started.

## Microphone: what to say if Play asks

`RECORD_AUDIO` is opt-in, tied to a feature the user can see, explained before the system
dialog (`ui/PermissionRequest.kt`), and the audio never leaves the device. It stays in memory
unless the user also starts Record (Pro), whose video holds the sound the visual heard, the
microphone included when Live input is on; that file is the user's own, on their device. The
privacy policy says the same (› Record and screenshots).

## Foreground service declaration

Play Console › App content › Foreground service permissions. For each type Play asks for a
description, what happens if the task is interrupted, a use case from its list and a video
link ([answer/13392821](https://support.google.com/googleplay/android-developer/answer/13392821),
read 2026-11-11). The video is the owner's: an unlisted YouTube clip per type, or one clip with
the five parts (six with the microphone), each showing the user starting the task and its notification.

| Type | Service | Use case to pick | Description to paste | If interrupted | Video shows |
|---|---|---|---|---|---|
| `mediaPlayback` | `playback.PlaybackService`, `cast.CastService` | Media playback | Plays the user's music after they press play and keeps it playing when the app is in the background or the screen is off, with the media notification and its controls. While the user casts to a TV or shows the visual on a computer, the same type keeps that stream running. | The music or the cast stops as soon as the user leaves the app. | Press play, go to the home screen, pull down the shade: the playback notification. Then start Cast and do the same. |
| `microphone` | `cast.CastService`, only while casting to a TV or showing on a computer with Live input on (`cast/CastService.kt` `startInForeground`) | **Background Audio Access** (the page's one listed microphone use case; say in the description that it is live input to the visual, not voice recording) | While the user casts the visuals to a TV, or shows them in a browser on a computer on the same Wi-Fi, with Live input (microphone) turned on, keeps the microphone driving those visuals when the phone's screen is off or the app is in the background. Taken only while the app is on screen, dropped when Live input or the cast stops. The audio is analysed in memory and is not recorded or sent by this service. The cast notification shows throughout. | The visuals on the TV or the computer stop reacting to the room until the user reopens the app. | Turn on Live input, start Cast, go to the home screen: the cast notification and the TV still moving with the room's sound. |
| `mediaProjection` | `audio.PlaybackCaptureService` | Media projection | After the user turns on "Visualize other apps" and accepts Android's capture dialog, reads the audio another app is playing so the visuals can move with it. The audio is analysed in memory and never sent; it is saved only if the user records a video of the visual with Record. An ongoing notification shows for as long as it runs. | Android stops the capture and the visuals stop following the other app's music. | Turn on Visualize other apps, accept the system dialog, play music in another app, show the notification. |
| `mediaProcessing` | `export.ExportService` on Android 15 and newer | Media transcoding | After the user taps Render, draws the visual frame by frame and encodes it with the song into an MP4 file on the device. A notification shows progress and lets the user stop. | The render is killed partway and the video file is lost. | Studio › Render, tap Render, leave the app, show the progress notification, come back to the finished file. |
| `dataSync` | `export.ExportService` below Android 15, where `mediaProcessing` does not exist; Android checks the type only from Android 14, so in practice Android 14 only | **Local processing: Other** (a direct, user-started local task; "Import or export" is for moving files, which this is not) | The same render as above on Android 14, which has no media-processing type. Nothing is uploaded or downloaded; the task writes one local MP4 file. | The render is killed partway and the video file is lost. | The same clip as mediaProcessing, recorded on Android 14 if Play asks. |

**`mediaProjection` is the weakest fit.** Play's one listed use case for it is projecting media to
other displays with the MediaProjection API, and its video rule speaks of "capturing, recording, or
streaming of the device screen to an external display"
([answer/13392821](https://support.google.com/googleplay/android-developer/answer/13392821), read again 2026-12-23). The app uses MediaProjection only for
Android's audio playback capture (the API Android requires to hear another app's sound), with
no screen capture. The same page calls its list non-exhaustive and lets you enter your own use case, so if
the form offers that, enter "Audio playback capture for an on-screen music visual, no screen capture"; otherwise
pick the listed one. Either way, say plainly in the description that it captures audio
only, for an on-screen visual, and show the system consent dialog in the video. If a reviewer
rejects it, the fallback is to drop "Visualize other apps" from the store build, not to
reword it.

`dataSync` is the type Play looks at hardest. The honest answer is that it is a fallback for
two Android versions and does no network transfer; say so in the description, as above.
