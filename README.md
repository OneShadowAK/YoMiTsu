<div align="center">
  <img src="assets/yomitsu_mascot.png" width="132" height="132" alt="YoMiTsu (ヨミツ) Fox Mascot" />
  <h1>YoMiTsu (ヨミツ)</h1>
  <h3><em>Read • Watch • Track</em></h3>
  <p>
    <strong>Cross-platform tracker, live-verified catalog browser, and native reader &amp; multi-server episode player for Novels, Comics (Manga / Manhwa / Manhua), Donghua, Anime, Drama, Audiobooks &amp; Creator Feeds.</strong>
  </p>
  <p>
    <a href="https://github.com/OneShadowAK/YoMiTsu/releases/latest">
      <img src="https://img.shields.io/github/v/release/OneShadowAK/YoMiTsu?style=flat-square&color=00E5FF" alt="Latest Release" />
    </a>
    <img src="https://img.shields.io/badge/Platforms-Android%20%7C%20Linux%20%7C%20Windows%20%7C%20macOS%20%7C%20iOS-FFB300?style=flat-square" alt="Platforms" />
    <img src="https://img.shields.io/badge/Verified%20Sources-36%20Active-10B981?style=flat-square" alt="36 Active Sources" />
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

> **Upgrade Friendly:** Package ID (`applicationId`), permanent Android release signing keystore, and local SQLite database filename (`qidian_tracker.db`) remain untouched so installing `v1.5.0` updates smoothly over previous releases with zero data loss.

---

## UI Screenshots

| Sources (36 Active Verified Hubs &amp; Halftone Banners) | Library (Poster Grid &amp; Badges) |
| :---: | :---: |
| ![YoMiTsu Sources Hub](docs/screenshots/sources.png) | ![YoMiTsu Library Grid](docs/screenshots/library.png) |

| History (`Cards` / `Grid` / `Compact` View Switcher) | Detail, Built-In Readers &amp; Player |
| :---: | :---: |
| ![YoMiTsu History Tab](docs/screenshots/history.png) | ![YoMiTsu Reader and Player](docs/screenshots/detail_reader.png) |

---

## Core Capabilities

### Track
- Automated background polling across **Novels**, **Comics**, **Donghua**, **Anime**, **Drama**, **YouTube / Dailymotion audiobooks**, and **Patreon / Buy Me a Coffee / Ko-fi** creator feeds.
- Android `WorkManager` periodic checks (15-min minimum) with Battery Optimization shortcut; Linux / desktop system tray minimize (`Quit` exits).
- Per-series mute toggles, Quiet Hours (`start_hour` → `end_hour`), check interval presets (`10m`–`3h`), and native OS notifications.

### Read
- **100% Native Novel Reader** (QuickNovel-inspired engines) with AJAX full chapter archive loading, cached **Qidian Chinese → English auto-translation**, Bilingual mode, font size (`14px`–`28px`), Serif/Sans/Mono fonts, line height, 4 themes (`Midnight`, `AMOLED`, `Sepia`, `Daylight`), chapter drawer, and scroll-progress history tracking.
- **100% Native Comic Reader** (Kotatsu-Redo-inspired engines) with **Vertical Webtoon Scroll** and **Paged** modes, pinch-to-zoom, `RefererAwareNetworkImage` hotlink protection, `ts_reader.run` / `thzq` / HTMX / JSON API page extraction, and chapter navigation.

### Watch
- **Multi-Server Episode Player (`EpisodePlayerPage`)** for Donghua, Anime, Drama &amp; Video/Audiobooks:
  - Decodes WordPress AnimeStream `select.mirror option` base64 `<iframe>` embeds and `.server-item` / `data-video` attributes into selectable server chips (`Dailymotion`, `Ok.ru`, `StreamWish`, `Filemoon`, etc.).
  - Direct `MP4` / `HLS (.m3u8)` playback plus dark popup-blocked iframe isolation on mobile (and one-tap external HD playback on desktop).
  - Episode drawer, Prev/Next navigation, Auto-Play Next, and automatic `History` logging.

### Organize
- **5-Tab Primary Navigation:** `History` → `Library` → `Sources` → `Updates` → `Settings`.
- **`History` Tab 3-Mode View Switcher:** Persisted toggle (`Cards` | `Grid` | `Compact`) directly under category filter chips (`All`, `Novels`, `Comics`, `Donghua`).
- **Mobile Header Fit:** `YoMiTsu` title stays fully visible on narrow `360dp–412dp` phones without truncation.
- **Full `.json` Backup &amp; Restore:** Exports and merges Library, Reading History, and Pinned Sources without duplicates.

### Self-Update
- **True In-App Self-Updater (Zero Chrome Redirect):** Streams release assets directly inside the app with live **percentage (`0%`–`100%`) &amp; MB progress**, a **Cancel** button, partial-file cleanup, `> 1 MB` integrity guard, Android `canRequestPackageInstalls()` check + automatic APK installer handoff at `100%`, and detached PID-wait desktop restart scripts.
- **Clean Markdown Formatting:** Compact banner uses `stripMarkdown()`; Update Dialog, post-update "What's New" modal, and Settings Changelog viewer render headings, bullets, **bold**, *italic*, `code` badges, and clickable links via `FormattedMarkdownView` (no raw `#` or `*` characters).

---

## Live-Verified Active Sources (`scripts/verify_sources.py`)

Every catalog source below passed live end-to-end verification (Check 1: Catalog ≥ 5 items + covers, Check 2: Detail + ≥ 1 chapter/episode, Check 3: Readable prose ≥ 200 chars / ≥ 1 comic image / playable video embeds):

| Category | Active Verified Sources (36 Total) |
| :--- | :--- |
| **Novels (14)** | `Qidian (起点中文网 • Auto-EN)`, `AllNovel`, `NovelFull`, `ReadNovelFull`, `NovelNice`, `FreeWebNovel`, `FanMTL`, `WuxiaBox`, `MTLNovel`, `Hiraeth Translation`, `SonicMTL`, `Light Novels Translations`, `NoBadNovel`, `WuxiaClick` |
| **Comics (11)** | `AsuraScans (JSON API)`, `Weeb Central (HTMX)`, `FlameComics (JSON API)`, `MangaKatana`, `MangaHere`, `MangaRead`, `Manhwatop`, `Toonily`, `ArenaScan`, `ThunderScans`, `Kiryuu (v8)` |
| **Donghua &amp; Anime (4)** | `AnimeXin`, `DonghuaStream`, `AniList Donghua`, `AniList Anime` |
| **Drama (1)** | `KissKH (kisskh.is API)` |
| **Video &amp; Membership (6)** | `YouTube (RSS)`, `Dailymotion (API)`, `Bilibili`, `Patreon`, `Buy Me a Coffee`, `Ko-fi` |

<details>
<summary>Excluded / Dead / Cloudflare Turnstile-Blocked Domains (Not Shown in Active Catalog)</summary>

- **Cloudflare / Turnstile / Edge Challenged:** `mangadex.org` (API edge challenge), `royalroad.com`, `scribblehub.com`, `mangakakalot.gg`, `natomanga.com`, `rizzfables.com`, `animekhor.org`, `meionovels.com`, `sakuranovel.id`
- **Dead / DNS / SSL / HTTP Error / Incomplete Content:** `annas-archive.org`, `bestlightnovel.com`, `chrysanthemumgarden.com`, `fenrirealm.com`, `fucknovelpia.com`, `graycity.net`, `indowebnovel.id`, `free.kolnovel.com`, `libread.com`, `lightnovelworld.org`, `lnmtl.com`, `novelbin.com`, `novelbuddy.com`, `novelfire.net`, `novelsonline.org`, `novlove.com`, `pawread.com`, `readfrom.net`, `readonlinefreebook.com`, `rewayat.club`, `risenovel.com`, `skynovels.net`, `wtr-lab.com`, `batoto (xbato.co.uk)`, `comick.live`, `demonicscans.org`, `hivetoon.com`, `mangafire.to`, `mangaread.co`, `reset-scans.org`, `vortexscans.org`, `donghuaworld.com`, `myasiantv.ac`, `iqiyi`, `wetv`

*(Existing series already added by users from `mangadex.org` or `royalroad.com` retain backward-compatible tracker support.)*
</details>

---

## Downloads &amp; Installation

Get the latest release from [**GitHub Releases**](https://github.com/OneShadowAK/YoMiTsu/releases/latest):

| Platform | Release Asset | Installation |
| :--- | :--- | :--- |
| **Android** | `yomitsu-android.apk` | Tap to install (updates seamlessly over older versions). Set Battery to **Unrestricted** under App Info for timely alerts. |
| **Arch / Linux (x64)** | `yomitsu-linux-x64.tar.gz` | `tar -xzf yomitsu-linux-x64.tar.gz && ./bundle/qidian_tracker_app`. Closing minimizes to the system tray. |
| **Windows (x64)** | `yomitsu-windows-x64.zip` | Unzip and launch `qidian_tracker_app.exe`. |
| **macOS (Universal)** | `yomitsu-macos-universal.zip` | Unzip and drag the `.app` bundle into `/Applications`. |
| **iOS (Unsigned)** | `yomitsu-ios-unsigned.ipa` | Sideload using AltStore, SideStore, or Sideloadly. |

---

## Build &amp; Test From Source

```bash
flutter pub get
flutter analyze
flutter test

# Live end-to-end source verifier (Python 3 stdlib only)
python3 scripts/verify_sources.py

# Generate 36 halftone source banners (Python 3 + Pillow + NumPy)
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
