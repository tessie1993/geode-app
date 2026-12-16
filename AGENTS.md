# Repository Guidance for Aikido & AI Security Agents

This repository builds **BeatRealms 3D** (`com.beatrealms3d.app`), an Android music visualizer & media export app with a Kotlin/Jetpack Compose shell (`app/`), a native C++ / OpenGL ES / JNI engine (`core/`), a Firebase Functions purchase-verification backend (`backend/functions/`), and Gradle/GitHub Actions release pipelines (`.github/workflows/`).

## Android & Google Play Store AI Scan Focus

For **AI Code scans**, **Deep Review**, **AI Pentests**, and **Code Quality** reviews, read and apply the detailed Android and Play Store security, bug, and policy rubric in:

- [docs/AIKIDO_ANDROID_PLAYSTORE_AUDIT.md](docs/AIKIDO_ANDROID_PLAYSTORE_AUDIT.md) — **Android & Google Play Store AI Scan Guide** (trust boundaries, Play Policy & manifest rules, billing/entitlement integrity, native C++/JNI parser safety, foreground services, and release AAB signing isolation).

## High-Level Trust Boundaries

- **Production Android app:** `app/src/main/` and `core/` ship in the signed Play Store `.aab` (`bundleRelease`). Treat all imported media files, playlists, backups, presets, GLB/3D models, shaders, deep links, intents, MediaSession controller commands, and LAN Cast peers as **untrusted input**.
- **Purchase verification backend:** `backend/functions/` is internet-facing; enforce Firebase App Check app-binding, rate-limiting, and server-side purchase verification.
- **Release & CI workflows:** `.github/workflows/release.yml` and `.github/workflows/merge-release.yml` handle signing and release gating. Signing secrets (`MUZVIZ_UPLOAD_*`) must be isolated from untrusted repository-controlled build code.
- **Sideload / debug variants:** `app/src/sideload/` and debug builds are non-Play variants. Always report any path where debug keys, cleartext/relaxed SSL config, or fake billing can leak into `release` / `bundleRelease`.
