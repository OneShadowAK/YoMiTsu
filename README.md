<div align="center">
  <img src="assets/app_icon.png" width="96" height="96" alt="Universal Release Tracker Logo" />
  <h1>Universal Release Tracker</h1>
  <p>
    <strong>Cross-platform tracker, catalog browser, and built-in reader/player for Novels, Comics (Manga/Manhwa/Manhua), Donghua, Anime, Drama, Video & Membership feeds.</strong>
  </p>
  <p>
    <a href="https://github.com/OneShadowAK/universal-release-tracker/releases/latest">
      <img src="https://img.shields.io/github/v/release/OneShadowAK/universal-release-tracker?style=flat-square&color=6366F1" alt="Latest Release" />
    </a>
    <img src="https://img.shields.io/badge/Platforms-Android%20%7C%20Linux%20%7C%20Windows%20%7C%20macOS%20%7C%20iOS-F59E0B?style=flat-square" alt="Platforms" />
    <img src="https://img.shields.io/badge/SQLite-v4%20Local%20Persistence-10B981?style=flat-square" alt="SQLite v4" />
  </p>
</div>

---

## Screenshots

| Sources (5 Categorized Hubs & Halftone Banners) | Library (Poster Grid & Badges) |
| :---: | :---: |
| ![Sources Hub](docs/screenshots/sources.png) | ![Library Grid](docs/screenshots/library.png) |

| History (Continue Reading & Watching) | Built-In Readers & Media Player |
| :---: | :---: |
| ![History Tab](docs/screenshots/history.png) | ![Built-In Reader and Player](docs/screenshots/reader_player.png) |

---

## Key Features (v1.3.0)

- **In-App Self-Updater with Progress & Auto-Restart**
  - Checks `OneShadowAK/universal-release-tracker` automatically (toggleable in Settings) and streams updates directly inside the app with live percentage (`0%`–`100%`) and MB progress.
  - **Android:** Launches the system package installer via `FileProvider` (`REQUEST_INSTALL_PACKAGES`) over the existing permanently signed APK.
  - **Linux / Windows / macOS:** Extracts `.tar.gz` / `.zip` securely (with path-traversal protection), runs a detached updater script waiting for the current PID, swaps files in place, and relaunches automatically.
- **5-Tab Primary Navigation:** `History` → `Library` → `Sources` → `Updates` → `Settings` (responsive `NavigationRail` on desktop, `NavigationBar` on mobile).
- **New `History` Tab (SQLite v4 `reading_history`)**
  - Chronologically grouped (`Today`, `Yesterday`, `Earlier This Week`, `Older`) with cover thumbnails, progress %, category filter chips (`All`, `Novels`, `Comics`, `Donghua`, `Video`), search, delete, and one-tap **Read / Watch** resume directly inside built-in viewers.
- **5 Categorized `Sources` Hubs (29 Bespoke `800×250` Halftone Banners)**
  - **Novels:** `Qidian (起点中文网 • Auto-EN)`, `WTR-Lab`, `Royal Road`, `NovelBuddy`, `NovelHall`, `FreeWebNovel`, `ScribbleHub`
  - **Comics:** `AsuraScans`, `MangaDex`, `MangaFire`, `Weeb Central`, `MangaKatana`, `Manhwatop`
  - **Donghua & Anime:** `AnimeXin`, `DonghuaStream`, `DonghuaWorld`, `AnimeKhor`, `AniList Donghua`, `AniList Anime`
  - **Drama:** `KissKH`, `MyAsianTV`, `iQIYI`, `WeTV`
  - **Video & Membership:** `YouTube (Audiobooks & Channels)`, `Dailymotion`, `Bilibili`, `Patreon`, `Buy Me a Coffee`, `Ko-fi`
- **Kotatsu / QuickNovel-Style Catalog Browser & Built-In Viewers**
  - In-app `SourceCatalogPage` with **Popular / Latest** tabs, live search, genre filters, cover grids, and an interactive **In-App WebView** fallback (`+ Track Current Page`).
  - **Novel Reader:** CN→EN auto-translation (cached in SQLite), Bilingual toggle, font size/family/line height controls, 4 themes (`Midnight`, `AMOLED`, `Sepia`, `Daylight`), chapter drawer, and scroll progress logging.
  - **Comic Reader:** Vertical Webtoon Scroll & Paged modes, pinch-to-zoom, MangaDex `@home` API pages, and chapter navigation.
  - **Donghua / Drama / Video & Audiobook Player:** Direct MP4/HLS (`.m3u8`) playback, embedded mobile WebView players, server switcher, episode drawer, and Auto-Play Next.
- **Expanded Settings & Backups**
  - App Updates & Changelog (online GitHub Releases + offline `CHANGELOG.md` fallback), Reader & Player defaults, Tracking intervals (`10m`–`3h`), Quiet Hours, Android Battery Optimization shortcut, Cache/History cleanup, and **Full Backup Export/Import (`.json`)** including Library, History, and Pinned Sources.

---

## Downloads & Installation

Grab the latest binaries from [**GitHub Releases**](https://github.com/OneShadowAK/universal-release-tracker/releases/latest):

| Platform | Asset | Install Notes |
| :--- | :--- | :--- |
| **Android** | `universal-release-tracker-android.apk` | Permanently signed APK — installs cleanly over older versions. Set Battery to **Unrestricted** for timely background checks. |
| **Linux (x64)** | `universal-release-tracker-linux-x64.tar.gz` | Extract (`tar -xzf ...`) and run `./bundle/qidian_tracker_app`. Closing minimizes to the system tray (`Quit` exits). |
| **Windows (x64)** | `universal-release-tracker-windows-x64.zip` | Extract and run `qidian_tracker_app.exe`. |
| **macOS (Universal)** | `universal-release-tracker-macos-universal.zip` | Unzip and move the `.app` bundle into `/Applications`. |
| **iOS (Unsigned)** | `universal-release-tracker-ios-unsigned.ipa` | Sideload using AltStore, SideStore, or Sideloadly. |

---

## Build & Test From Source

```bash
flutter pub get
flutter analyze
flutter test

# Regenerate halftone source banners (requires Python 3 + Pillow + NumPy)
python3 scripts/generate_source_banners.py

# Linux desktop release bundle
flutter build linux --release
./build/linux/x64/release/bundle/qidian_tracker_app

# Android release APK
./build_apk.sh
```

---

## Credits

Inspired by **Kotatsu-Redo**, **QuickNovel**, and **EverythingMoe**.
