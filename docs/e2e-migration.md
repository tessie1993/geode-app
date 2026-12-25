# Whole-App E2E Migration

## Goal

Migrate the complete instrumented/journey suite from a Compose-only `MainActivity` assumption to `GeodeGameActivity : GameActivity`, its direct native callback host, the single StageThread game/render loop, and the Compose sibling overlay. Tests must prove user-visible behavior and native surface/input/window contracts, not merely that Compose semantics exist.

Status: the first half is done. Every instrumented test that opens the app launches `GeodeGameActivity`, and the journey tests run on it. The second half is mostly not written: there are no native probes and no lifecycle, input, window-mode, second-display, deep-link, export-pipeline, or Cast device tests. The Migration sequence below marks each step.

## Current baseline

- The instrumented suite lives under `app/src/androidTest`.
- Its test classes that open the app use `createAndroidComposeRule<GeodeGameActivity>()`; none references `MainActivity`. The component tests in `ui/` use `createComposeRule()`, and `CustomizeBrowserTest` a bare `ComponentActivity`.
- `UiTour`/store rules use concrete `ActivityScenarioRule<GeodeGameActivity>` aliases.
- Strong Compose/navigation/control coverage; weak native surface, input, recreation, multi-window, second-display, export, and Cast coverage.
- One host test exists: `GeodeGameActivityHostTest` (`app/src/androidTest/java/dev/geode/host/`) asserts one `InputEnabledSurfaceView` at index 0 with one `ComposeView` sibling at index 1, before and after `recreate()`.
- PR CI (`build-lint.yml`) runs the JVM tests and only compiles the instrumented suite. The instrumented suite runs on an emulator in the `Device check` workflow (`device-check.yml`), by hand or on a pull request that changes that check.

## New test layers

### JVM/Robolectric

Keep host-independent tests local:

- Compose components and state mapping.
- `LiveStageRetainTest` generic retention contract.
- Cast/link/deep-link route mapping.
- Theme, glass contrast, app state, widget/presentation state.

Do not force GameActivity/SurfaceView through Robolectric.

### Compose overlay semantics

Use the real migrated Activity for:

- App launch smoke.
- Shell tabs and navigation.
- Player/library journeys.
- Visuals journey.
- Paywall.
- Export reachability.

These are `AppLaunchSmokeTest`, `ShellTabsTest`, `PlayerJourneyTest`, `VisualsJourneyTest`, `PaywallJourneyTest`, and `ExportJourneyTest` in `app/src/androidTest/java/dev/geode/journey/`.

Semantic selectors remain the primary assertions. These tests do not prove native input delivery.

### Native surface/input integration

Harness. Only the first item exists:

- `GameActivityHostRule` (`host/GameActivityHostRule.kt`, with `awaitHostProbe` for polling) — ActivityScenario/Compose setup and deterministic teardown. No test uses it yet; `GeodeGameActivityHostTest` builds its own rule chain.
- `GameActivityHostProbe` — direct callback installation, Activity/window generation, pending-window replay, synchronous destroy acknowledgement, the later redraw answer, and Swappy attach/detach ownership.
- `StageProbe` — the one StageThread identity, native window attached, size, display ID, first frame, and input acknowledgement.
- `WindowProbe` — bounds/location/insets/orientation/PiP/multi-window/display ID.
- `DeviceShell` — checked commands, captured/restored device settings. Today shell commands go through `TourDevice.shell`, which never throws, and the tour puts back fixed defaults (`restoreDeviceConfig`).

Required production debug-only hooks. None exists yet:

- Direct native host generation/state snapshot.
- Pending window replay count.
- Native window attached/detached acknowledgement.
- Redraw answers: each `drawingFinished` exactly once.
- First-frame-presented event.
- Input sequence acknowledgement.
- StageThread identity token across recreation.
- Proof that no glue thread/`android_main` or second StageThread exists.

Hooks must be debug-only and must not add per-frame JNI in release.

### Device/window/service lane

Add focused tests. None of these classes exists yet:

- `GameActivityLifecycleTest`: cold/warm launch, direct callback installation, background/foreground, recreation, process death, surface reattachment, retained Stage/StageThread identity, the synchronous window-destroy callback and the asynchronous redraw answer.
- `GameActivityInputTest`: touch, multi-touch, key, D-pad, IME, overlay-vs-native routing, no duplicate/lost events.
- `WindowModeTest`: runtime rotation, PiP enter/exit/auto-enter/actions, split-screen, free-form resize, rapid resize, focus loss.
- `SecondDisplayTest`: display add/remove/change, Presentation/fallback, same View restoration.
- `DeepLinkJourneyTest`: cold and `onNewIntent`, confirmation/cancel, malformed links, audio URI grants. Voice search is not an Activity intent; it is a media-session request to `PlaybackService` and is tested on the JVM (`VoiceSearchTest`).
- `ExportPipelineTest`: short real export, output validation, rotation/background/recreate, cancellation/failure.
- `CastJourneyTest`: no-route/locked UI on emulator; real receiver on physical hardware.

### Physical-device lane

Remain user-controlled:

- Real Cast receiver/network changes.
- HDMI/USB-C/wireless display and removal.
- Foldable posture/rotation.
- Real GPU/SurfaceFlinger screenshots and gesture edges.
- Long export/thermal stability.
- Bluetooth/USB audio, Android Auto/TV.
- Final visual golden review.

## Migration sequence

Steps 2 and 7 are done. Steps 1, 3, 5, 6, 10, and 12 are partly done. Steps 4, 8, 9, and 11 are not done.

1. Partly done. Add host/probe/checked-shell harness: `GameActivityHostRule` and `awaitHostProbe` exist; the probes and `DeviceShell` do not.
2. Done. Add GameActivity/native packaging smoke: `tools/native-packaging-gate.sh` (run by `build-lint.yml`) and `GeodeGameActivityHostTest`.
3. Partly done. Keep deterministic audio fixtures (`TestTrack.kt`, `DemoGroove.kt`, `SyntheticGroove.kt`); add `awaitStageReady`, which does not exist.
4. Not done. Replace direct font/rotation mutation with capture-and-restore rules: `UiTourSetup.kt` still sets `font_scale` and the rotation directly and puts back fixed defaults, not the values it found.
5. Partly done. `TourRule` is still a concrete alias, now on `GeodeGameActivity`. No `MainActivity` restart remains: `ensureForeground` relaunches `GeodeGameActivity`. The tour measures the window (`measureWindow`). It waits for the first screen's Compose node (`requireShell`), not for a native first frame.
6. Partly done. `UiTourTouch` injects real touches in screen pixels and reads the window's origin from `WindowInspector`. Native input acknowledgement does not exist.
7. Done. Migrate app launch, shell tabs, player, visuals, paywall, and export reachability tests.
8. Not done. Make critical UiTour steps assertive or separate audit/artifact mode: the tour is an opt-in audit (`-e uitour 1`) whose steps are best-effort; only `requireShell` can fail a case.
9. Not done. Move host-independent Compose tests to JVM: the ten Compose component tests in `app/src/androidTest/java/dev/geode/ui/` still run on a device.
10. Partly done. Migrate store/thumbnail fixtures and validate artifacts: the store rules launch `GeodeGameActivity` (`StoreRule`); the captures stay opt-in (`storeshots`, `storereel`, `storeframes`, `thumbs`).
11. Not done. Add lifecycle/input/window/second-display/deep-link/export/Cast tests. Nearby coverage today: `GeodeGameActivityHostTest` (recreation), `SystemUiE2eTest` (Home and back), `SearchKeyboardJourneyTest` (keyboard and Back), the PiP step of `UiTourTest`, and on the JVM `SharedLinkRouteTest`, `SharedLinkReadsTest`, and `PipAspectTest`.
12. Partly done. Add emulator CI lane and physical-device matrix: `device-check.yml` is the emulator lane; there is no physical-device matrix.

## Assertions

A device test asserts only the one surface and the Compose sibling above it today (`GeodeGameActivityHostTest`). The rest wait for the tests of step 11.

- Exactly one GameActivity visual surface and one StageThread game/render loop.
- Compose is a sibling above it.
- The direct GameActivity callback table is installed; no glue thread or `android_main` exists.
- Native window state received before Stage attach replays once through the direct host.
- `onNativeWindowDestroyed` returns only after StageThread acknowledgement; a redraw request returns at once and is answered after its frame.
- Stale Activity/window generations cannot clear the new surface.
- Recreation retains Stage/StageThread identity and replaces only the native host/controller/surface.
- PiP continues rendering while Activity is paused and stops on stop.
- Visible split-screen keeps rendering; hidden/alpha-zero does not.
- Presentation moves the same View and restores it on every exit path.
- Touch/key/D-pad/IME reach exactly one owner.
- Predictive Back uses the Compose/AndroidX dispatcher.
- Export produces a decodable file with expected duration/orientation.
- Cast teardown does not race Recomposer cancellation.

## CI

- Existing build/lint workflow (`build-lint.yml`) remains the fast PR gate. It compiles the instrumented tests and does not run them.
- The connected instrumented emulator job exists: `device-check.yml` ("Device check"). Its `journeys` part runs `tools/connected-tests.sh` in four shards on an API 36 emulator, its `tour` part runs `UiTourTest`, and its `release` part measures the R8 APK with `tools/device_speed.py` on API 33 and 36. It runs by hand (`workflow_dispatch`) and on a pull request that changes the check itself, not on every pull request. The host/lifecycle/input/window/deep-link/short-export tests it should run are still to be written.
- Keep long UiTour/store capture opt-in. Store capture has its own workflow, `store-assets.yml`.
- Upload screenshots, recordings, logs, and device metadata as artifacts. `device-check.yml` uploads `ci-artifacts/` and the test results.
- Do not treat permissive artifact generators as regression gates without assertions.

## References

- `kb://android/guide/components/activities/testing`
- `kb://android/training/testing/different-screens/tools`
- `kb://android/training/testing/other-components/ui-automator`
- `kb://android/develop/ui/compose/testing/interoperability`
- `kb://android/develop/adaptive-apps/guides/support-multi-window-mode`
- `kb://android/develop/ui/views/picture-in-picture`
- `kb://android/training/testing/local-tests/robolectric`
