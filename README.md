# Universal Release Tracker

Cross-platform native release tracker for **Android (APK)** and **Linux Desktop (Arch Linux)** built with Flutter, local SQLite (`v2`), native OS notifications, and zero external server dependencies.

Track **Novels**, **Donghua**, **Anime**, **Manga/Manhwa**, and **Custom websites** in one place.

## Features

- **4-Tier Multi-Platform Provider Engine:**
  1. **Qidian (`novel`)** — `m.qidian.com` SSR JSON (`vite-plugin-ssr_pageContext`) + JSON-LD + OpenGraph extractor.
  2. **MangaDex (`comic`)** — `mangadex.org/title/<uuid>` via MangaDex REST API + `/feed`.
  3. **AniList (`donghua` / `anime` / `comic`)** — `anilist.co/anime/<id>` or `/manga/<id>` via GraphQL (Chinese entries auto-tagged as `donghua`).
  4. **Universal RSS / Atom / WordPress / Custom CSS** — auto-discovers `<link rel="alternate">`, `/feed/`, and `/wp-json/wp/v2/posts`, with optional Custom CSS Selector and JSON-LD / OpenGraph fallback.
- **Persistent SQLite v2:** Safely migrates `v1` Qidian databases without losing tracked series or release history. Pre-seeds `1042108416` (`The Primordial Law`) and `1040765595` (`Night Without Borders`) once on first launch. Dual-key deduplication prevents duplicate alerts.
- **Native Notifications & Background Execution:**
  - Android: `flutter_local_notifications` + `WorkManager` periodic checks every 15 minutes + Battery Optimization shortcut.
  - Linux Desktop: D-Bus notifications + configurable polling interval + system tray minimize (`Quit` exits).
  - Per-series mute toggles, Quiet Hours (`start_hour` → `end_hour`), Share / Copy Link, and **Export / Import `.json` backups**.
- **In-App GitHub Releases Updater:** Checks `OneShadowAK/universal-release-tracker` every 6 hours via `pub_semver`, selects `.apk` (Android) or `.tar.gz`/`.AppImage`/`.pkg.tar.zst` (Linux), sends a one-time OS notification, and displays a dismissible update banner.
- **First-Launch Onboarding & Help (`?`):** 3-step walkthrough accessible anytime from the top bar.

## Build & Test

```bash
flutter pub get
flutter analyze
flutter test

# Linux Desktop release bundle
flutter build linux --release
./build/linux/x64/release/bundle/qidian_tracker_app

# Android release APK
./build_apk.sh
```

## Releases

Push a version tag (e.g. `git tag v1.0.0 && git push origin v1.0.0`) to trigger GitHub Actions, which automatically builds and attaches both:
- `universal-release-tracker-android.apk`
- `universal-release-tracker-linux-x64.tar.gz`
