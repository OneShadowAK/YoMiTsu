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
    <img src="https://img.shields.io/badge/Sources-243%20Configured%20(232%20DNS%20Live)-10B981?style=flat-square" alt="243 Sources" />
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

> **Upgrade Friendly:** Package ID (`applicationId`), permanent Android release signing keystore, and local SQLite database filename (`qidian_tracker.db`) remain untouched so installing `v2.0.0` updates smoothly over previous releases with zero data loss.

### New in v3.0.0 (Hybrid Flutter + Rust Architecture)
- **Companion Repos:** [`OneShadowAK/komitsu-parsers`](https://github.com/OneShadowAK/komitsu-parsers) (OTA `sources_bundle.json` with 243 audited sources & live telemetry: 148 live, 40 slow, 32 verify, 23 offline, 11 auto-repaired via mirror failover) and [`OneShadowAK/yomitsu-originals`](https://github.com/OneShadowAK/yomitsu-originals) (cloud catalog for `YoMiTsu One Novel` & Creator CMS).
- **Rust Core (`rust/` / `komitsu_core`):** Standard `reqwest` (`rustls-tls`) DoH/proxy/failover client, Brave `adblock-rust` (`.dat` snapshot, `$redirect` surrogates, scriptlets, `WKContentRuleList` JSON), semantic detail & accordion/AJAX TOC scraper, 100+ language Google Translate with token-shielded glossary + 4-stage `koharu`/`MangaTranslator` comic translation pipeline, percentage-only (`0%–100%`) streaming loader + `jxl-oxide` + `.epub`/`.cbz`, and ChaCha20-Poly1305 encrypted backup vault.
- **1 Central Hub + 6 Isolated Media Worlds:** `YoMiTsu Home` (`History`, `Wiki`, `[Animated Circular Portal]`, `Discussion`, `Settings`) launching strictly isolated `YoMiTsu One Novel`, `Novel`, `Comic` (`General`/`18+`), `Anime`, `Donghua`, and `Drama` worlds with cross-source deduplication & live source telemetry.
- **Privacy, Shields, Trackers & Hidden 7-Tap CMS:** Universal `Hide 18+ Content` + `Auto-Incognito for 18+` (default ON), 5 themes (`Totoro`, `Dynamic`, `Expressive`, `Miku`, `Crimson Fox`) + AMOLED Pure Black, Brave/Floorp Shields UI, 7 trackers (`AniList`, `Kitsu`, `MAL`, `Shikimori`, `ComicK`, `MangaBaka`, `Hardcover`) + Discord RPC, and hidden 7-tap Creator CMS unlock in Settings → About.

### New in v2.0.0 (Highlights)
- **Zero-Lag Isolate Parsing** + virtualized `itemExtent` lists + `cacheWidth: 420` thumbnail memory cap.
- **Default `History` tab** + instant zero-cooldown GitHub **Update** badge right beside `?`.
- **Qidian `_csrfToken` majax API & full TOC**, **KissKH 3-mirror failover**, and automatic live fetch on open (eliminates static "Pending check").
- **Automatic Headless Challenge Solver** (Sucuri pure-Dart decoder + 8s background `HeadlessInAppWebView`) and **upgraded 3-Layer Video Ad Blocker** (140+ domains, VAST/preroll regex, `MutationObserver` shield).
- **243 Sources across 7 Category Hubs** (`Novels: 29`, `Comics: 87`, `Donghua & Anime: 17`, `Drama: 17`, `Video & Creators: 6`, `Hentai Reading: 36`, `Hentai Streaming: 51`) with mirror failover, cross-source search, and **Hide Adult (18+) Sources** toggle.
- **Seamless Comic Auto-Next Chapter** + **Offline `.epub` & `.cbz` Downloader**.
- **Kotatsu-Style Grouped Settings**, **Appearance Themes (`AMOLED Black`, 5 Accents, Card Styles)**, and **Game-Like Statistics & 2026 Reading Wrap** (PNG export!).
- **macOS `.dmg` (`xattr -cr /Applications/YoMiTsu.app`)** & **iOS AltStore/SideStore Feed:** `https://raw.githubusercontent.com/OneShadowAK/YoMiTsu/main/altstore-source.json`
- Community & Security files: [SECURITY.md](SECURITY.md) • [CONTRIBUTING.md](CONTRIBUTING.md) • [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)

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
- **Multi-Server Episode Player (`EpisodePlayerPage`)** with **3-Layer Video Ad Blocker (`AdBlockService`)** enabled by default:
  1. Network & `ContentBlocker` filter blocking 37 ad/pop-under/tracker domains + CSS hiding rules.
  2. Popup & redirect hijack lock (`onCreateWindow` deny + off-host navigation blocking).
  3. `AT_DOCUMENT_START` shield JS neutralizing `window.open`, invisible click-trap overlays, `beforeunload` dialogs, and anti-adblock modals.
- Compact full-width **Server Dropdown Selector** (`HD`/`SUB` badge + total count pill) right below the video player so `Auto-Play Next`, `Previous`/`Next`, and `Episodes` stay visible above the fold.
- WordPress AnimeStream `select.mirror option` base64 `<iframe>` decoding, direct `MP4`/`HLS (.m3u8)` playback, and automatic playable episode resolution for `AniList` entries.

### Anti-Bot & Verification Layer
- **`AntiBotHttpClient`** persists per-domain cookies (`cf_clearance`), Chrome `Sec-CH-UA` headers, and learned `User-Agent` strings across restarts and image loads (`RefererAwareNetworkImage`).
- **`VerificationWebViewDialog`** opens an interactive in-app WebView when a source requires Cloudflare/Turnstile verification, automatically capturing `cf_clearance` cookies and retrying seamlessly.

### Kotatsu-Style Detail Pages & Reader Settings
- Shared **`KotatsuDetailScaffold`** across Comics, Novels, Donghua, Anime, and Drama with blurred backdrop, split `Favourite this | ▼` pill, structured metadata card, expandable description, genre chips, and universal **`ChapterEpisodeListView`** (`Asc`/`Desc` + `List` | `Grid` | `Icon`).
- **`ComicReaderPage` Reading Settings Sheet:** `Save page`, `Add bookmark`, `Standard | Right-to-left | Vertical | Webtoon`, two-page landscape toggle, lock rotation, smooth auto-scroll, and live color correction.
- **`NovelReaderPage` Reading Settings Sheet:** 5 circular `Aa` swatches (`Follow app`, `Light`, `Sepia`, `Dark`, `Black`), font family selector, `Size %`, `Line spacing`, `First-line indent`, `Justify text`, `Margins dp`, `Paragraphs dp`, `Text direction`, `Scroll | Pages`, info bar, and seamless next chapter.

### Organize
- **5-Tab Primary Navigation:** `History` → `Library` → `Sources` → `Updates` → `Settings`.
- **`History` Tab 3-Mode View Switcher:** Persisted toggle (`Cards` | `Grid` | `Compact`) directly under category filter chips (`All`, `Novels`, `Comics`, `Donghua`).
- **Mobile Header Fit:** `YoMiTsu` title stays fully visible on narrow `360dp–412dp` phones without truncation.
- **Full `.json` Backup &amp; Restore:** Exports and merges Library, Reading History, and Pinned Sources without duplicates.

### Self-Update
- **True In-App Self-Updater (Zero Chrome Redirect):** Streams release assets directly inside the app with live **percentage (`0%`–`100%`) &amp; MB progress**, a **Cancel** button, partial-file cleanup, `> 1 MB` integrity guard, Android `canRequestPackageInstalls()` check + automatic APK installer handoff at `100%`, and detached PID-wait desktop restart scripts.
- **Clean Markdown Formatting:** Compact banner uses `stripMarkdown()`; Update Dialog, post-update "What's New" modal, and Settings Changelog viewer render headings, bullets, **bold**, *italic*, `code` badges, and clickable links via `FormattedMarkdownView` (no raw `#` or `*` characters).

---

## Active Sources (77 Total — Illustrated Halftone Banners)

| Category | Active Sources (77 Total) |
| :--- | :--- |
| **Novels (29)** | `Qidian (起点中文网 • Auto-EN)`, `Wuxia.click`, `Royal Road`*, `ScribbleHub`*, `WTR-Lab`*, `NovelBuddy`, `AllNovel`, `NovelFull`, `ReadNovelFull`, `NovelNice`, `FreeWebNovel`, `LibRead`, `FanMTL`, `WuxiaBox`, `MTLNovel.me`, `MTLBooks`, `LNMTL`, `Fenrir Realm`, `Novelpia`, `IndoWebNovel`, `PawRead`, `ReadOnlineFreeBook`, `SkyNovels`, `Hiraeth Translation`, `SonicMTL`, `Light Novels Translations`, `NoBadNovel`, `MeioNovels`*, `SakuraNovel`* |
| **Comics (11)** | `AsuraScans (JSON API)`, `Weeb Central (HTMX)`, `FlameComics (JSON API)`, `MangaKatana`, `MangaHere`, `MangaRead`, `Manhwatop`, `Toonily`, `ArenaScan`, `ThunderScans`, `Kiryuu (v8)` |
| **Donghua &amp; Anime (17)** | `AnimeXin`, `DonghuaStream`, `AniList Donghua` (auto-linked streams), `AniList Anime` (auto-linked streams), `NarulDonghua`, `ChikiAnimation`, `Donghua4K`, `Anime4i`, `LuciferDonghua`, `LMAnime`, `WowTopix`, `MyDonghua`, `AnimeKill`, `DonghuaNation`, `AnimeCube`, `DonghuaWorld`*, `AnimeKhor`* |
| **Drama (14)** | `KissKH (kisskh.is / .org)`, `DramaHQ`, `KissAsia`, `KissBae`, `AsianC`, `KShow123`, `DramaNice`, `Anime-Loads AsiaLive`, `MyAsianTV`, `OnlyKDrama`, `MKVDrama`, `DramaDay`*, `OneTouchTV`, `DramaDex` |
| **Video &amp; Membership (6)** | `YouTube (RSS)`, `Dailymotion (API)`, `Bilibili`, `Patreon`, `Buy Me a Coffee`, `Ko-fi` |

_\* Supports interactive **Verify in App** (`VerificationWebViewDialog`) when Cloudflare challenges are active. Excluded dead/404 host: `goplay.su`._

---

## Downloads &amp; Installation

Get the latest release from [**GitHub Releases**](https://github.com/OneShadowAK/YoMiTsu/releases/latest):

| Platform | Release Asset | Installation |
| :--- | :--- | :--- |
| **Android** | `yomitsu-android.apk` | Tap to install (updates seamlessly over older versions). Set Battery to **Unrestricted** under App Info for timely alerts. |
| **Arch / Linux (x64)** | `yomitsu-linux-x64.tar.gz` | `tar -xzf yomitsu-linux-x64.tar.gz && ./bundle/qidian_tracker_app`. Closing minimizes to the system tray. |
| **Windows (x64)** | `yomitsu-windows-x64.zip` | Unzip and launch `qidian_tracker_app.exe`. |
| **macOS (Universal DMG)** | `yomitsu-macos.dmg` | Mount and drag `YoMiTsu.app` into `/Applications`. If Gatekeeper warns on ad-hoc signing, run `xattr -cr /Applications/YoMiTsu.app`. |
| **iOS / iPadOS (AltStore / SideStore / Sideloadly)** | `yomitsu-ios-unsigned.ipa` | Add one-tap source feed `https://raw.githubusercontent.com/OneShadowAK/YoMiTsu/main/altstore-source.json` in **AltStore / SideStore**, or sideload the `.ipa` with **Sideloadly / TrollStore**. |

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
