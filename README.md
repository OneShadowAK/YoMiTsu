<div align="center">
  <img src="assets/yomitsu_mascot.png" width="132" height="132" alt="YoMiTsu (ヨミツ) Fox Mascot" />
  <h1>YoMiTsu (ヨミツ)</h1>
  <h3><em>Read • Watch • Track</em></h3>
  <p>
    <strong>Cross-platform tracker, catalog browser, and built-in reader &amp; media player for Novels, Comics (Manga / Manhwa / Manhua), Donghua, Anime, Drama, Audiobooks &amp; Creator Feeds.</strong>
  </p>
  <p>
    <a href="https://github.com/OneShadowAK/universal-release-tracker/releases/latest">
      <img src="https://img.shields.io/github/v/release/OneShadowAK/universal-release-tracker?style=flat-square&color=00E5FF" alt="Latest Release" />
    </a>
    <img src="https://img.shields.io/badge/Platforms-Android%20%7C%20Linux%20%7C%20Windows%20%7C%20macOS%20%7C%20iOS-FFB300?style=flat-square" alt="Platforms" />
    <img src="https://img.shields.io/badge/SQLite-v4%20Local%20Storage-10B981?style=flat-square" alt="SQLite v4" />
  </p>
</div>

---

## Brand Identity &amp; Mascot

<p align="center">
  <img src="docs/branding/yomitsu_logo_sheet.png" width="820" alt="YoMiTsu (ヨミツ) Official Fox Mascot Logo Sheet" />
</p>

## Entry Animation

<p align="center">
  <img src="docs/branding/yomitsu_launch_storyboard.png" width="820" alt="YoMiTsu (ヨミツ) 6-Step Launch Animation Storyboard" />
</p>

> **Upgrade Friendly:** Package ID (`applicationId`), permanent Android release signing keystore, and local SQLite database filenames remain untouched so installing `v1.4.1` updates smoothly over previous releases with zero data loss.

---

## UI Screenshots

| Sources (5 Categorized Hubs &amp; Halftone Banners) | Library (Poster Grid &amp; Badges) |
| :---: | :---: |
| ![YoMiTsu Sources Hub](docs/screenshots/sources.png) | ![YoMiTsu Library Grid](docs/screenshots/library.png) |

| History (Continue Reading &amp; Watching) | Detail, Built-In Readers &amp; Player |
| :---: | :---: |
| ![YoMiTsu History Tab](docs/screenshots/history.png) | ![YoMiTsu Reader and Player](docs/screenshots/detail_reader.png) |

---

## Core Capabilities

### Track
- Automated background polling across **Novels**, **Comics**, **Donghua**, **Anime**, **Drama**, **YouTube / Dailymotion audiobooks**, and **Patreon / Buy Me a Coffee / Ko-fi** creator feeds.
- Android `WorkManager` periodic checks (15-min minimum) with Battery Optimization shortcut; Linux / desktop system tray minimize (`Quit` exits).
- Per-series mute toggles, Quiet Hours (`start_hour` → `end_hour`), check interval presets (`10m`–`3h`), and native OS notifications.

### Read
- **Built-in Novel Reader** (inspired by `QuickNovel`) with cached **Qidian Chinese → English auto-translation**, Bilingual mode, font size (`14px`–`28px`), Serif/Sans/Mono fonts, line height, 4 themes (`Midnight`, `AMOLED`, `Sepia`, `Daylight`), chapter drawer, and scroll-progress history tracking.
- **Built-in Comic Reader** (inspired by `Kotatsu-Redo`) with **Vertical Webtoon Scroll** and **Paged** modes, pinch-to-zoom, MangaDex `@home` API image loading, and chapter navigation.

### Watch
- **Built-in Donghua, Drama &amp; Video/Audiobook Player** extracting direct `MP4` / `HLS (.m3u8)` streams and iframe embeds, featuring a **Server Switcher**, **Episode / Chapter Drawer**, **Auto-Play Next**, and mobile embedded WebView support (plus external HD playback on desktop).

### Organize
- **5-Tab Primary Navigation:** `History` → `Library` → `Sources` → `Updates` → `Settings`.
- Chronological **`History`** tab (`Today`, `Yesterday`, `Earlier This Week`, `Older`) with one-tap **Read / Watch** resume.
- **29 bespoke `800×250` dark-slate halftone illustrated source banners** across **5 categories**:
  - **Novels:** `Qidian (起点中文网 • Auto-EN)`, `WTR-Lab`, `Royal Road`, `NovelBuddy`, `NovelHall`, `FreeWebNovel`, `ScribbleHub`
  - **Comics:** `AsuraScans`, `MangaDex`, `MangaFire`, `Weeb Central`, `MangaKatana`, `Manhwatop`
  - **Donghua &amp; Anime:** `AnimeXin`, `DonghuaStream`, `DonghuaWorld`, `AnimeKhor`, `AniList Donghua`, `AniList Anime`
  - **Drama:** `KissKH`, `MyAsianTV`, `iQIYI`, `WeTV`
  - **Video &amp; Membership:** `YouTube`, `Dailymotion`, `Bilibili`, `Patreon`, `Buy Me a Coffee`, `Ko-fi`
- **Full `.json` Backup &amp; Restore:** Exports and merges Library, Reading History, and Pinned Sources without duplicates.

### Self-Update
- Built-in GitHub Releases downloader with streaming **percentage (`0%`–`100%`) &amp; MB progress**, partial-download cleanup, `> 1 MB` integrity guard, and one-tap **Upgrade &amp; Restart Now** (Android `FileProvider` APK installer / Linux, Windows &amp; macOS detached updater scripts).
- In-app **What's New / Changelog** modal with online release history and offline `CHANGELOG.md` fallback.

---

## Downloads &amp; Installation

Get the latest release from [**GitHub Releases**](https://github.com/OneShadowAK/universal-release-tracker/releases/latest):

| Platform | Release Asset | Installation |
| :--- | :--- | :--- |
| **Android** | `universal-release-tracker-android.apk` | Tap to install (updates seamlessly over older versions). Set Battery to **Unrestricted** under App Info for timely alerts. |
| **Arch / Linux (x64)** | `universal-release-tracker-linux-x64.tar.gz` | `tar -xzf universal-release-tracker-linux-x64.tar.gz && ./bundle/qidian_tracker_app`. Closing minimizes to the system tray. |
| **Windows (x64)** | `universal-release-tracker-windows-x64.zip` | Unzip and launch `qidian_tracker_app.exe`. |
| **macOS (Universal)** | `universal-release-tracker-macos-universal.zip` | Unzip and drag the `.app` bundle into `/Applications`. |
| **iOS (Unsigned)** | `universal-release-tracker-ios-unsigned.ipa` | Sideload using AltStore, SideStore, or Sideloadly. |

---

## Build &amp; Test From Source

```bash
flutter pub get
flutter analyze
flutter test

# Generate halftone source banners (Python 3 + Pillow + NumPy)
python3 scripts/generate_source_banners.py

# Linux Desktop release bundle
flutter build linux --release
./build/linux/x64/release/bundle/qidian_tracker_app

# Android release APK (signed if android/key.properties is present)
./build_apk.sh
```

---

## Credits

Inspired by **Kotatsu-Redo**, **QuickNovel**, and **EverythingMoe**.
