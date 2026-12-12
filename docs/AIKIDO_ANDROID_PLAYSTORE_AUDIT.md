# Aikido Android & Google Play Store AI Scan Guide

This document guides Aikido **AI Code scans**, **Deep Review**, **AI Pentests**, and **Code Quality** agents reviewing **BeatRealms 3D** (`com.beatrealms3d.app`) for Android bugs, security vulnerabilities, and Google Play Store readiness blockers.

## 1. Scope & Production Surfaces

| Path | Role | Trust Model |
| --- | --- | --- |
| `app/src/main/AndroidManifest.xml` | Play Store app manifest | Production; audited against Play Policy |
| `app/src/main/java/dev/geode/` | Kotlin/Compose UI, playback, billing, Cast, backup, export | Untrusted intents, URIs, SAF providers, media controllers |
| `app/src/main/cpp/` & `core/` | Native C++/JNI audio, DSP, GLB/3D, JSON, tags, Cast server | Untrusted binary/text inputs; memory & CPU bounded |
| `backend/functions/` | Firebase Functions Google Play purchase verification | Public HTTPS; must verify App Check & rate limits |
| `.github/workflows/release.yml` | Signed Play Store `.aab` build | Must isolate `MUZVIZ_UPLOAD_*` signing credentials |

## 2. Priority Android & Play Store Findings to Report

### A. Manifest, Exported Components & Intent/URI Hygiene
- **Exported components:** Report any `activity`, `service`, `receiver`, or `provider` with `android:exported="true"` that lacks explicit permission guards, input validation, or caller verification (including voice-search, deep-link, audio-opener, and widget receivers).
- **Content providers & SAF URIs:** Report missing precise read/write permissions on `<provider>` declarations, unvalidated imported URI references (especially before delete/write operations), and unbounded blocking `ContentResolver` / `DocumentsProvider` queries on shared dispatchers.
- **MediaSession & playback controllers:** Report any path where untrusted third-party media controllers can resume playback, traverse the queue, or read private queue metadata without caller validation.

### B. SSL/TLS, Network Security & Privacy Boundaries
- **Network Security Config:** Report any permissive trust anchors, user-CA trust in release, or cleartext traffic allowed in `app/src/main/AndroidManifest.xml` (and flag if `sideload` config can leak into Play builds).
- **Strict network boundary:** Cast to TV (`dev.geode.cast`, `core/cast/LiveServer.cpp`) is the app's **only** intended direct network feature (local Wi-Fi/LAN). Report any unauthorized outbound network calls, `AD_ID` permission regressions, unauthenticated LAN pairing lockouts, connection-pool exhaustion, or Cast sessions surviving revocation.

### C. Google Play Billing, Entitlements & Backup Safety
- **Backup configuration:** Report `android:allowBackup="true"` without strict `dataExtractionRules` / `fullBackupContent` exclusions, or any path where backup restore leaks Pro entitlements across Play accounts or causes destructive data loss on sparse/malformed archives.
- **Entitlement integrity:** Report client-side Pro bypasses (repackaged APK, wall-clock manipulation, stale dialogs/shader overrides after expiry, preset retention of Pro-only parameters) and backend quota/install-cap abuse in `backend/functions/src/verify.ts` and `store.ts`.
- **Sideload isolation:** Report any path where `FakeBillingRepository` or debug signing keys can be reached in `release` / `bundleRelease`.

### D. Foreground Services & Google Play Policy Compliance
- Declared foreground service types: `mediaPlayback`, `mediaProjection`, `mediaProcessing`, `dataSync`, `microphone`.
- Report any foreground service started without user-initiated action, missing notification disclosure, or fallback audio capture (e.g., Session-0 `Visualizer`) that bypasses Android playback-capture opt-outs.
- Report any undeclared collection or transmission of personal/audio data.

### E. Native C++/JNI & Media/Backup Parser Stability (ANR / Crash / DoS)
- Report unbounded allocations, recursion depth, token/record counts, or CPU loops when parsing untrusted inputs:
  - GLB / Meshopt 3D imports (`core/scene/object/GltfImport.cpp`)
  - M3U playlists (`core/library/Playlist.cpp`) & TagLib/Writer metadata (`Tags.cpp`, `geode_tags_jni.cpp`, `MediaArtwork.kt`)
  - JSON, backup archives, presets, custom shaders, and reaction expressions (`Json.cpp`, `BackupArchive.kt`, `BackupWire.kt`, `EditorProjectJson.kt`, `PresetRepository.kt`, `ReactionText.cpp`)
  - Audio/video DSP & export pipelines (`LayerMix.cpp`, `AacTranscode.cpp`, `DspProcessor.cpp`, `LoopExtend.kt`)
- Report JNI lifetime/threading bugs, uncaught native exceptions, or UI-thread blocking that could cause Play Console crashes or ANRs.

### F. Play Store AAB Release Pipeline Security
- Report signing-key exposure to untrusted Gradle/build code in `.github/workflows/release.yml`, unverified release gates in `merge-release.yml`, persisted git credentials in `actions/checkout`, or missing R8/native-symbol/baseline-profile verification.

## 3. Intended Behaviors (Context to Avoid False Positives)

- **Optional hardware & TV features:** `microphone`, `picture-in-picture`, `leanback`, `touchscreen`, and `faketouch` are intentionally `android:required="false"` so BeatRealms 3D runs on phones, tablets, and Android TV.
- **Partial wake lock & audio settings:** `WAKE_LOCK` (ExoPlayer local wake mode during screen-off playback) and `MODIFY_AUDIO_SETTINGS` (USB bit-perfect mixer selection) are intentional normal permissions.
- **Local LAN Cast server:** `core/cast/LiveServer.cpp` intentionally serves live visuals over the local network while Cast is active; still report auth, revocation, and DoS bugs in it.
