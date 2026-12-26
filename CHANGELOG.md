# Changelog

## [3.5.5] - 2026-12-26

- **Google & GitHub OAuth PKCE + Deep-Link Fix:** Added RFC 7636 PKCE (`S256` `code_challenge` / `code_verifier`), `state` verification, instant provider `error`/`error_description` diagnostics, Android `yomitsu://auth` intent filter & `onAuthCallback` / `getInitialAuthCallback` MethodChannel relay, and `GITHUB_OAUTH_EXCHANGE_URL` code-exchange support in `SocialAuthService` (persisting tokens in `SecureVault`).
- **Infinite Reply-After-Reply Nested Threads (`A → B → C → D`):** Added `parentId`, `replyToAuthor`, `rootThreadId`, and `parentQuote` to `DiscussionMessage` and `SeriesComment` (plus `yomitsu-discussion/schema/discussion_schema.json`). Every nested reply now has `Reply`, recursive voting, `@ParentAuthor` pills + quote preview, depth-capped guide lines (max indent depth 4), and collapsible `View N replies` / `Hide replies` toggles.
- **Kotatsu-Redo Floating Drawer & Full Detail Metadata:** Upgraded `KotatsuDetailScaffold` and `KotatsuChapterBottomBar` to a rounded `DraggableScrollableSheet` (`top radius 26`, `surfaceContainerHigh`, `1px` top border, `36×4` drag pill, snap points `[0.11, 0.55, 0.92]`, tap-to-expand + drag, `Asc`/`Desc` sort, and chapter search/jump). Detail info cards now always display `Source`, `Author`/`Studio`, `Translation`/`Subtitle`, 5-star `Rating` + numeric value, `State`, Kotatsu read/watch time estimates (`Chapter X of Y (14 h 11 m)` / `Episode X of Y (Xh Ym)`), and live progress bar.
- **ANR Elimination (Comic Reader, 5,000-Chapter Novels & Video Player):** Capped global `imageCache` (`120 MB` / `80` items), added clamped `cacheWidth` (`720..1440`) on comic pages, downsampled aspect-ratio probes (`ResizeImage width: 256`), evicted decoded bitmaps for distant chapters, reduced `scrollCacheExtent` (`960`) and lookahead (`2` ch / `3` panels), added `prepareChapterListAsync` & `parseSubtitlesAsync` `compute()` isolates (`>150` items) with `SliverFixedExtentList(itemExtent: 64)`, converted `NovelReaderPage` body to virtualized `ListView.builder`, and debounced video playback position writes to every 5 seconds with swap-generation guarding.
- **Immersive Auto-Hide Reader HUD, Current-Chapter `%` & Smooth Scrubber:** Readers now engage `SystemUiMode.immersiveSticky` (restoring `edgeToEdge` on exit), toggle animated `200ms` fade/slide overlays on center tap, auto-dismiss on scroll, compute current-chapter-only `%` (`Ch. 37/42 Pg. 1/10 → 10%`), and scrub smoothly via `ValueNotifier` preview on `onChanged` with animated jumps on `onChangeEnd`.
- **App-Wide Illustrated Glowing Pills:** Added shared `IllustratedPill` and `IllustratedSortBar` widgets matching the AnimeXin catalog aesthetic and rolled them out across `SourceCatalogPage`, `KotatsuDetailScaffold`, `KotatsuChapterBottomBar`, `HistoryTab`, `LibraryTab`, and `ReleasesTab`.
- **Telegram Community Invite Sync:** Replaced all remaining rotated `+ayCxpz7ovjQ0NWRl` invite links with `https://t.me/+QL-ESawMITQ0M2I1`.

## [3.5.4] - 2026-12-26

### Added & Fixed
- **Kotatsu-Grade Comic Reader (`comic_reader_page.dart`, `kotatsu_reader_widgets.dart`, `reader_temp_cache_manager.dart`):**
  - Persistent uninterrupted top status HUD (`ReaderInfoBar`) always visible during reading: `Ch. X/Total Pg. Y/Z  %` on the left + live battery icon/`%` (`battery_plus`) and clock (`h:mm a`) on the right.
  - Replaced circular purple spinners with Kotatsu's compact dark rounded-rectangle **`Loading...` / `6%` / `43%`** pill and dedicated **`Network error`** card (pink exclamation circle icon, **`Try again`** pill button, expandable **`Details`** trace).
  - Removed interstitial chapter divider pill for **zero-gap edge-to-edge chapter stitching** in Webtoon mode, fixed backward-scrolling / Chapter-1 snap-back lock, and synced bottom slider & `Previous` / `Next` buttons accurately to the active chapter's viewport page.
  - Added **`ReaderTempCacheManager`**: 6-panel / 5-chapter continuous lookahead, background compression of already-read pages behind the user inside `<tempDir>/yomitsu_reader_cache/<sessionId>/`, automatic session purge on `dispose()`, and stale-cache purge on cold startup.
  - Added real-time **`Comic Quality Enhancer`** (`Off` / `Crisp HD` / `Ultra Sharpen`) in Reader Settings using `FilterQuality.high` + contrast/ink clarity filtering.
- **Per-Panel Default History, Detail-First Navigation & Floating-Only Chapter Sheet:**
  - Removed redundant `Home` / `Feed` tabs inside individual media panels (`MediaWorldShell`); every panel now lands directly on scoped **Panel History** (`History | Sources | [Portal] | Stats | Settings`).
  - Updated **both** Main Panel `HistoryTab` and Per-Panel History cards to display synced progress bars and always open the **Series Detail Page** (`Continue • Ch. X` / `Watch • Ep. X`) instead of jumping straight into the viewer.
  - Removed the duplicate inline `Chapters (N)` grid from `KotatsuDetailScaffold`, keeping **only** the clean floating bottom-up chapter/episode banner & expandable sheet.
- **Pending Check Fix, Real-Time Comic Sort & Deduplicated `Updates` Feed:**
  - Persisted exact parsed chapter/episode counts in SQLite (`local_database_service.dart`) and eliminated `Pending check` in `KotatsuDetailScaffold`.
  - Added **`CatalogSort.oldest`** across `SourceCatalogPage`, `CatalogService`, and `MangaDexProvider` with real website sort params + deterministic fallback.
  - Deduplicated Main Panel `UpdatesPage` to **one series card per title** (`Latest: ...`) with glowing **`NEW`** badges that clear on open and route straight to `SeriesDetailPage`.
- **Fluxer Monorepo in `YoMitsuApp/yomitsu-discussion` & One-Tap Google/OAuth + Discord-Style Profile:**
  - Cloned full `fluxerapp/fluxer` architecture (AGPL-3.0) into `YoMitsuApp/yomitsu-discussion` with YoMiTsu branding and optional self-hosted Fluxer Server URL bridge.
  - Replaced manual token/username forms in Discussion with native **`google_sign_in`**, **GitHub OAuth**, and a full **Discord-Style Profile & Account Card** (`image_picker` custom gallery avatar, display name, `@handle`, presence status `Online`/`Idle`/`Do Not Disturb`/`Invisible`, and About Me / Bio).

## [3.5.3] - 2026-12-26

### Fixed & Added
- **History Deduplication (SQLite v6):** Changed `reading_history` unique index from `(series_key, item_url)` to `(media_type, series_key)` with an automatic `_migrateV5ToV6` migration collapsing duplicate chapters/episodes into **one card per series** (preserving latest timestamp & highest progress) while keeping full Detail Page navigation across `Cards`, `Grid`, and `Compact`.
- **Kotatsu-Redo Native Per-App Language & 28 Locales:** Added `android/app/src/main/res/xml/locales_config.xml`, `android:localeConfig="@xml/locales_config"`, `MainActivity.kt` `Settings.ACTION_APP_LOCALE_SETTINGS` bridge (`SystemBridge.openSystemAppLanguageSettings`), searchable `AppLanguageSheet`, and expanded bundled `.arb` locales from 16 to **28** (`en`, `hi`, `ne`, `bn`, `pa`, `gu`, `or`, `ta`, `ml`, `id`, `es`, `pt`, `ru`, `ar`, `zh`, `ja`, `ko`, `fr`, `de`, `tr`, `vi`, `th`, `it`, `ca`, `cs`, `et`, `hr`, `fil`).
- **Kotatsu-Redo Comic Reader Fixes:** Replaced unbounded scroll proportion jumps with debounced `±1`-segment guarded RenderBox viewport tracking (fixing `Ch. 1 → Ch. 8` jump) and upgraded sequential preloading (`current -> +1 -> +2 -> +3 -> -1`) with **3x exponential retry backoff** without permanently blacklisting failed URLs.
- **Main Panel `Updates` Feed & Qidian Live Inspector:** Replaced `Discussion` on the Main Panel bottom bar with **`UpdatesPage`** aggregating tracked releases across all panels + an **Add / Inspect Qidian URL** bar (auto-tracking *The Primordial Law* `1042108416` & *Night Without Borders* `1040765595`).
- **Dedicated Fluxer-Style `YoMiTsu Discussion` Panel & Repo:** Created `YoMitsuApp/yomitsu-discussion`, moved Discussion into its own standalone `YoMiTsuDiscussionPanelPage` reachable from the header/drawer, and fixed custom server channel isolation (zero `YoMiTsu APP` channel leakage).
- **Automatic Startup Update Card & Persistent Header Update Icon:** Added global `AppUpdateController` auto-checking on launch & resume to pop up `InAppUpdateCard`, plus a persistent glowing `HeaderUpdateButton` with unread dot badge & circular `%` progress ring in top headers across the app.
- **12-Hour Telegram Source Health Monitor:** Added `scripts/report_source_health.py`, `.github/workflows/source-health-12h.yml` (`cron: '0 */12 * * *'`), and `scripts/install_local_health_cron.sh` posting live health metrics directly to `# Source Health & Requests` in `-1005685072238`.

## [3.5.2] - 2026-12-26

### Added & Improved
- **Telegram Community Forum Topics & Automated Release Broadcaster:** Added `scripts/setup_telegram_community.py` (created & pinned 5 forum topics in **YoMiTsu Community** `-1005685072238`: *Releases & Changelogs*, *Source Health & Requests*, *Support & Bug Reports*, *Donghua & Novels*, *Comics & Drama* plus `# General`), exported permanent invite link `https://t.me/+QL-ESawMITQ0M2I1`, saved thread IDs in `config/telegram_topics.json`, wired `scripts/notify_telegram.py` into GitHub Actions `release.yml`, and linked YoMiTsu Community across Settings, Discussion sidebar, `PanelStatusNoticeCard`, and READMEs.
- **Device-Aware `App Language` Selector (`flutter_localizations` + 16 `.arb` Locales + Auto-Cache):** Configured `l10n.yaml` + `generate: true` with 16 localized `.arb` files (`en`, `hi`, `id`, `es`, `pt`, `ru`, `ar`, `zh`, `ja`, `ko`, `fr`, `de`, `tr`, `vi`, `th`, `bn`), RTL layout support (`EdgeInsetsDirectional`), reactive `LocaleController` (`Follow Device Language (Auto)` + instant zero-restart switching), `DynamicUiLocaleCache` for unbundled device locales, and the **Settings → App Language** bottom sheet.
- **Version Polish:** Bumped app metadata, `altstore-source.json`, and repository badges to **`v3.5.2`** (`3.5.2+17`).

## [3.5.1] - 2026-12-26

### Added & Improved
- **GPL-3.0 Open-Source Licensing & Repo Polish:** Added standard GNU GPL v3.0 `LICENSE` to both `YoMitsuApp/YoMiTsu` and `YoMitsuApp/yomitsu-parsers`, added the GPLv3 badge to `README.md`, bumped org badges to `v3.5.1`, and enabled GitHub vulnerability alerts and private vulnerability reporting.
- **Per-Panel One-Time Illustrated Status Cards (`PanelStatusNoticeCard`):** Added custom illustrated dark celestial status cards for every individual panel (`YoMiTsu One Novel`, `Novel`, `Comic`, `Anime`, `Donghua`, `Drama`, `Tracker`, `Wiki`, `Discussion`) backed by real audited source telemetry, strictly shown once per panel per version (`panel_status_seen_${appVersion}_${panelId}`) with a manual `(i)` header pill to reopen anytime.
- **In-App GitHub Issue & Screenshot Reporter (`GitHubFeedbackReporterPage`):** Added a full feedback form in Main Panel → Settings (and quick report entry points) supporting report types, affected panel/source selection, device screenshot attachment via `image_picker`, optional auto-diagnostics, direct GitHub REST API submission + `.github/issue-attachments/` embedding when authenticated, and automatic pre-filled GitHub `issues/new` URL fallback.
- **True In-App OTA Download, Install & Auto-Restart (`InAppUpdateCard`):** Eliminated external browser redirects on update notifications and update prompts, added an illustrated fox-and-portal update card with streaming `MB/s` download progress and scrollable release notes, upgraded Android `MainActivity.kt` to `PackageInstaller` sessions with a `MY_PACKAGE_REPLACED` `BroadcastReceiver` auto-relaunch, and retained detached desktop update-and-restart scripts.
- **Drama & Captcha Flow Verification:** Re-verified `sources_bundle.json` matrix (`verify_all_sources.py`), `DramaScraperPlugin` URL inspector + separated `Download` pills, and Kotatsu-Redo two-tier `Verify & Unlock Source` 500ms auto-return polling.

## [3.5.0] - 2026-12-26

### Added & Fixed
- **Org Logo & Clean READMEs:** Hosted the YoMiTsu mascot logo at `YoMitsuApp/.github/assets/yomitsu_logo.png` (raw GitHub URL) fixing the broken org profile image, and removed outdated `v3.0.0` hero/onboarding cards from both the organization and main repository READMEs.
- **Dedicated `DramaScraperPlugin` & Universal URL Inspector:** Added `yomitsu-parsers/drama_scraper_plugin.py` and native Dart `lib/features/drama/drama_scraper_plugin.dart` with full Drama metadata/episode inspection, auto-detection of pasted URLs in Drama search, and updated live Drama source configs (`asianc`, `asianload`, `dramacool`, `dramanice`, `kissasia`, `kissbae`, `onlykdrama`, `kshow123`, `myasiantv.here`, `dramadex`).
- **Direct `Download` Pills:** Added styled `DramaDownloadPill` badges (quality `4K`/`1080P`/`720P`/`480P`, format `MKV`/`MP4`, and host labels) across inspected Drama series pages, episode rows, and `EpisodePlayerPage` action bar + download sheet.
- **Kotatsu-Redo Two-Tier Captcha / `Verify & Unlock Source` Auto-Return Flow:** Upgraded `VerificationWebViewDialog` with 500ms `cf_clearance` / DDoS-Guard cookie + DOM clearance polling, dark status guidance pill, `CaptchaSessionCoordinator` cooldown guard, automatic close + `YoMiTsuToast` (`"Source verified! Loading content..."`), and instant reload resume inside the app.

## [3.4.0] - 2026-12-26

### Added & Changed
- **Kotatsu-Redo Reference Comic Reader (#9):** Rebuilt `ComicReaderPage` following upstream `Kotatsu-Redo` (`PageLoader.kt`, `WebtoonHolder.kt`, `ChaptersLoader.kt`, `ReaderViewModel.kt`) with an ordered priority preload queue across all loaded segments, dark `#07090F` aspect-preserving placeholders (no white flash gaps), `ScrollCacheExtent.pixels(2600)`, sleek inline non-exiting chapter transition pills, and live two-way slider/title/HistoryRepository sync.
- **All 14/14 Donghua Sources Verified Live (#10):** Upgraded `DonghuaWorld` to its live public JSON API (`/api/series/latest-updates`, `/api/search`, `/api/series/{slug}/episodes`, `/api/series/{slug}/episode/{ep_slug}` with playable `servers`), added `DonghuaNation` `.anime-card` / `.sidebar-ep-grid` / inline Dailymotion JSON extraction, `MyDonghua` & `WowTopix` `.episode-list .ep-block` + `data-embed`/`data-server` + `defaultEmbed` + parent `All Episodes` hop, fixed `Anime4i` `?page=p` typo, `DonghuaStream` 404 search URL, `LMAnime` nav filtering, and silent CF bypass for `ChikiAnimation`.
- **Authentic Discord Mobile Discussion UI & Social OAuth (#11):** Complete redesign with far-left vertical server/group rail, collapsible channel drawer (`YoMiTsu APP`, `INFORMATION`, `SERIES CHANNELS`) + sticky bottom profile bar, flat cardless Discord message stream, and `+` expandable tool tray (`Photos`, `Poll`, `Thread`, `@Series`, `Files`). Added real platform-aware **Google**, **Discord OAuth2** (loopback callback), and **Telegram** (`getMe` token check / `@username`) authentication persisted across Discussion, Comments, Wiki, and Reply Alerts.
- **YoMiTsu Tracker Portal Header & Hamburger Drawer (#12):** Replaced the oversized sticky top panel with the exact main `YoMiTsu` portal top bar (fox mascot + `Global search...` + `☰`), moved `← Back to Portal`, `Sync All`, all 7 tracker source toggles, filters, and sort/view controls into the right-hand slide-over hamburger drawer, and fixed KPI label truncation with a clean 2x2 mobile layout.
- **Unified Dark Toast Cards App-Wide (#12):** Replaced every `ScaffoldMessenger.showSnackBar` and `MaterialBanner` across the entire app (18+ files) with floating dark `#161923` rounded `YoMiTsuToast` cards with tinted status badges and dark `snackBarTheme` defense-in-depth.

## [3.3.0] - 2026-12-26
### 🔧 Donghua & Drama Sources + Silent Cloudflare Bypass (Fixes #1, Fixes #2)
- **Strict Tiered Episode Extraction:** Stopped merging `.eplister` with global `a[href*="episode"]` selectors and added series-slug filtering + `isSocialOrNonEpisodeLink` so **ChikiAnimation**, **Donghua4K**, **LmAnime**, **WowTopix**, **MyDonghua**, **DonghuaNation**, **AnimeKhor**, and **OnlyKDrama** never pull cross-series episodes, social share buttons (`Facebook`, `Twitter`, `WhatsApp`, `Telegram`), or standalone `Download` links.
- **KissKH Direct Stream Resolution:** Resolved actual `.m3u8`/`.mp4` video URLs via `https://kisskh.is/api/DramaList/Episode/<epId>.png` instead of passing the drama detail page URL to the player.
- **Updated Verified Drama Mirrors:** Switched `AsianLoad` to `https://asianload.org/` (fixes `ClientException`), `DramaCool` to `https://wxx.dramacool.com.tr/drama-list/`, `KissKH` to `https://kisskh.is/`, and `GoPlay` to KissKH/AsianLoad mirrors (preventing ad redirect hijacks).
- **Silent Background Cloudflare/JS Bypass (`HeadlessWebViewBridge`):** Automatically solves Cloudflare/JS challenges and SPA shells (`DonghuaWorld`, `DramaDay`, `DramaHQ`, `OneTouchTV`) silently without forcing manual `"Verify in App"` dialogs.

### 🧭 Database Stability, Panel Isolation, Favorites, Related Series & Source Tags (Fixes #3)
- **Fixed `DatabaseException(database_closed 2)`:** Passed `singleInstance: false` inside Android `background_worker.dart` so headless WorkManager cleanup never closes the foreground UI's SQLite connection.
- **Strict Panel-Scoped History & Feed:** Added `worldScope` filtering to `HistoryTab` and `ReleasesTab` inside `MediaWorldShell`; combined cross-world history stays exclusively in YoMiTsu Main History.
- **Home Cards, Stats, Favorites, Related & Tags:**
  - World Home cards always fall back cleanly to `CatalogSeriesDetailPage` when not yet tracked.
  - Wrapped `ReadingStatistics` loading in `try/catch` + `8s` timeout so it can never spin forever.
  - Wired `Favourite this` directly to persistent `GlobalBookmarksStore` across all detail views.
  - Replaced placeholder `Related Pick 1 / 2` cards with real source-scraped related series (`extractRelatedSeriesFromDoc`).
  - Wired `Popular`/`Latest` sort order (`order=popular`/`order=update`) and replaced hardcoded tags with live website-scraped illustrated gradient tag pills (`extractSourceGenresFromHtml`).

### 📖 Sequential Reader, TTS Headphone Drawer & Translation (Fixes #4)
- **Strict Sequential Comic Preloading & Live Sync:** Replaced parallel `precacheImage` calls with a sequential `await` preload queue (`Page 1 -> Page 2 -> Page 3...`), added real-time Webtoon scroll-to-page slider sync + throttled History recording, and synced scrubber jumps cleanly in Webtoon mode.
- **Headphone TTS Settings Sheet (`YoMiTsu-TTS`):** Tapping the headphone icon opens a dedicated sheet with **System TTS / Sherpa-ONNX** engine toggle, voice picker, speed/pitch sliders, and live word-by-word highlighting controls.
- **Chunked Novel Translation:** Removed the 60-paragraph cap and added batched 15-paragraph translation with automatic `TranslationService` fallback.

### 📊 Tracker v2, Community Wiki & Discord-Style Discussion (Fixes #5, Fixes #6, Fixes #7)
- **Tracker v2 API Fixes & Redesign:** Fixed **ComicK HTTP 400** (`comic_types` repeated params), increased **AniList** timeout to `22s` with retry, added **Shikimori mirror fallback** for **MyAnimeList/Jikan**, added `Accept: application/vnd.api+json` for **Kitsu**, updated **Shikimori** to `shikimori.io`, rebuilt `YoMiTsu Tracker` with **Home | Updates | [Portal] | Sources (`AL/MAL/KT/SH/CK/MB/HC`) | Settings**, and added a global **`+YoMiTsu Track`** button across all detail pages.
- **Wiki Grids, Full Dossier Cards & Community Wiki Creator:** Added categorized multi-wiki sections, styled dossier cards for `Biography`/`Abilities`/`Relations`, clickable full-text modals for truncated infobox fields (`Age`/`Debut`), and the **`+ Add/Start a Wiki`** creator publishing to **Community Wikis** with **26 modular creation pills**.
- **Discord Discussion & External Comment Blocker:** Stripped Disqus/OneSignal/web-push comment widgets and blocked redirects in `HeadlessWebViewBridge` & `EpisodePlayerPage`; added recursive multi-level nested replies (`reply on a reply`) with in-app reply notifications, Discord-style `Photos`/`GIF`/`@Series` composer bar, **1 custom Discussion Group per user** (`Public`/`Private`), and **Google / Discord / Telegram** OAuth sign-in.

### 🤖 Automated Discord CI Webhooks
- Added `assets/branding/github_logo.png`, `scripts/notify_discord.py`, `.github/workflows/discord-commits.yml`, and the `notify-discord` job in `.github/workflows/release.yml` posting branded embeds (`#commits`, `#release`, `#changelog`) with the GitHub Octocat avatar and YoMiTsu icon thumbnail.

## [3.2.0] - 2026-12-26
### 🔧 Live Source Inspection & Verification Gate (`yomitsu-parsers` v3.2.0)
- **Real DOM & Playwright Chromium Inspection:** Audited all **243 sources** live via `scripts/live_inspect_sources.py` and `scripts/verify_all_sources.py` — **175 live**, **1 slow**, **36 CF/verify**, **31 offline** (recovered 4 JS-rendered portals via Playwright: `animecube`, `chikarimoe`, `comicomoe`, `coolmic`; **0 offline drama sources**).
- **Strict Numeric Chapter/Episode Sorting (`ChapterNumberParser`):** Eliminated scrambled/mixed chapter lists (`Ch. 652, 542.1, 1300, 2, 3`) across detail pages, bottom sheets, and comic reader drawers, with deterministic DOM fallback for unnumbered specials.

### 🎨 UI Overhaul, Comic Reader & Instant Translation
- **Zero-Popup Instant Comic Auto-Translate (`文A`):** Completely removed the blocking Koharu setup `AlertDialog` in `ComicReaderPage`. Tapping `文A` toggles a non-blocking Chrome-style floating HUD pill with target-language dropdown, auto-translate all pages toggle, and hold-to-peek translated overlays (using keyless free Google Translate immediately; optional Koharu/MangaTranslator server remains available via gear icon).
- **Comic Reader Polish:** Added real byte-level percentage radial progress rings (`0% → 100%`) with Retry buttons on image errors, synced bottom scrubber page readout (`X/Y`), strict **4-col Grid Pill / Compact List Chapter Drawer** with status colors & search, fixed the `Settings` row bug so it never launches the source website URL, and lowered seamless bidirectional auto-next to **`80%`**.
- **Full RPG Tactical Command Drawer (`RpgCommandDrawer`):** Replaced the bare 3-item drawer across **Home and ALL 7 worlds** with a full-height RPG drawer featuring an illustrated world hero card, tracked/streak/live-src pills, 2-column Instant World Switcher, Library & Activity with live offline badge, World Tools, Quick Tactical Toggles, and footer `Panel Settings` + `v3.2.0` update chip.
- **Kotatsu-Grade Panel Settings Across ALL Worlds:** Replaced the flat 4-row `ListTile` list in `MediaWorldShell` with full glowing RPG HUD settings cards where every single row opens a working dialog, sheet, or screen (Typography, TTS, EPUB, Comic Translator, 3×3 Tap-Zones, Hidden Images, Preload, E-Ink, Shields, Playback Speed, Resolution, External Player, Appearance & 25 Themes, 18 Ambient FX, 18+ Vault, Bookmarks, Downloads, Trackers & Backup, and `CheckForUpdatesPage`).
- **World Home Navigation:** Fixed `Continue Reading`, `Latest Updates`, `Trending Across Sources`, and `Recently Bookmarked` horizontal cards to open `SeriesDetailPage` cleanly on tap.
- **Kotatsu Detail Ratings, Comments & Related Series:** Interactive star rating dialog persisted per series (`v32_rating_*`), threaded `Comments` sheet (`Top`/`New`, thumbs up/down, nested replies, spoiler eye toggle, `Add a comment`), horizontal `Related series` strip, and draggable 5-col Kotatsu chapter pill sheet.

### 🧭 Wiki Dossier, Rich Discussion & 4-Tab YoMiTsu Tracker
- **Game-Style Wiki Character Dossier:** Upgraded `WikiBrowserTab` to parse MediaWiki infobox portraits, rarity/status badges, and stat grids into a tabbed `Biography / Abilities / Relations / Gallery` dossier reader.
- **Discord-Style Rich Discussion Hub:** Multi-line composer (`minLines: 2, maxLines: 8`), `||spoiler||` tap-to-reveal inline blocks, upvote/downvote counters, emoji reaction pills (`🔥 ❤️ 😂 ⚔️ 👑`), nested replies, and edit/delete actions.
- **4-Tab `YoMiTsu Tracker` Hub:** Added live tabs for **`Portal`**, **`ComicK`** (`api.comick.dev`), **`AniList`** (`graphql.anilist.co`), and **`MyAnimeList`** (Jikan v4) with 1-tap **`+ Track`**.

## [3.1.0] - 2026-12-26
### ✨ New Features & Architecture
- **Illustrated 7-World RPG Portal Cards:** Replaced flat icon cards with full-bleed character artwork (`assets/images/portals/portal_*.png`, optimized 94% smaller) featuring pointer parallax, glowing world rims, vignette contrast, live source/tracker badges, and spring-physics swiping.
- **Open-Source Parser Runtimes (`yomitsu-parsers` v3.1.0):**
  - Synced **328 active EN/multi Kotatsu-Redo comic sources** split strictly into **`General` (249)** and **`18+` (79)**.
  - Indexed **177 English LNReader / HnDK0 novel plugins** backed by a headless **QuickJS (`flutter_js`)** plugin sandbox.
  - Live-inspected Drama, Donghua & Anime domains (`KissKH`, `OneTouchTV`, `DramaNice`, `AsianLoad`, `DramaCool`, `MyAsianTV`, `AnimeXin`, `DonghuaStream`, `AnimeKhor`, `NarulDonghua`, `DonghuaWorld`, `ChikiAnimation`, `AniList`).
  - **Strict Stream vs. Download Separation:** Playable HLS/MP4/embed servers (`streamServers`) stay isolated from download mirrors (`downloadLinks`).
  - Enforced chronological Latest-first ordering everywhere.
- **Smart World Home Feeds (`WorldHomeFeedService`):** Populates `Continue Reading / Watching`, `Latest Updates (Newest First)`, `Trending Across Sources`, and `Recently Bookmarked` across all worlds.
- **Seamless Multi-Chapter Readers & Kotatsu Bottom Sheet:** Added `ChapterStreamController` (`Asc`/`Desc`-safe chronological progression + `85%` auto-next trigger), `N+5` lookahead comic image pre-decoding, and `KotatsuChapterBottomBar` (`[ < Prev | Ch. X / Total ▼ | Next > ]`).
- **3 New Dedicated Companion Repos (`YoMitsuApp`):**
  - [`YoMiTsu-ComicTranslator`](https://github.com/YoMitsuApp/YoMiTsu-ComicTranslator) (Koharu & MangaTranslator bridge + keyless fallback)
  - [`YoMiTsu-NovelTranslator`](https://github.com/YoMitsuApp/YoMiTsu-NovelTranslator) (HTML-preserving free Google Translate + PUA glossary shielding + LLM lanes)
  - [`YoMiTsu-TTS`](https://github.com/YoMitsuApp/YoMiTsu-TTS) (native `flutter_tts` + Linux `espeak-ng`/`spd-say` voice picker, rate/pitch, paragraph sync, auto-advance)
- **RPG Tactical HUD Settings, Global Bookmarks, Offline Downloads, Live Telemetry & MediaWiki API:** Redesigned Settings into categorized HUD cards, wired real Global Bookmarks with folders, added Offline Downloads queue & Storage Manager, connected live Statistics telemetry, upgraded Fandom/MediaWiki to `opensearch` + `parse` with offline bookmarking, and upgraded **YoMiTsu Tracker** with circular progress rings and OAuth/Token setup cards.
- **CI/CD Hardening:** Upgraded GitHub Actions (`checkout`/`upload-artifact`/`download-artifact` to `@v5`), defaulted `build-apple` to `macos-15-intel` with Xcode 16.4 `workmanager_apple` patch, and automated full 5-platform `SHA256SUMS.txt`.

All notable changes to **YoMiTsu (ヨミツ)** (*Read • Watch • Track*) are documented in this file.

## v3.0.0 — 2026-12-25

### 🏗️ Hybrid Flutter + Rust Architecture & Companion Repositories
- **Decoupled Companion Repos (`yomitsu-parsers`, `yomitsu-originals`):** Migrated all **243 audited sources** into hot-updatable OTA `sources_bundle.json` (148 live, 40 slow, 32 verify/challenge, 23 offline, **11 repaired via automatic mirror failover**) and initialized `yomitsu-originals` for `YoMiTsu One Novel` and the hidden Creator CMS.
- **Rust Core Engine (`rust/` / `yomitsu_core`):** Implemented and verified via `cargo test` (7/7 passing):
  - `net/`: Standard `reqwest` (`rustls-tls`) client with DoH, HTTP/SOCKS5 proxy, image proxy template, opt-in SSL override, mirror failover, and clean challenge detection.
  - `adblock/`: Brave `adblock-rust` engine compiling EasyList/EasyPrivacy/uBlock/Streaming rules into binary `.dat` snapshots, `$redirect` `noop.js` surrogates, `##+js` scriptlets, cosmetic CSS hiding, and Apple `WKContentRuleList` JSON.
  - `scraper/`: OTA `sources_bundle.json` loader, semantic detail infobox extractor, and accordion (`<details>`, `display: none`) + AJAX TOC parser.
  - `translator/`: 100+ language Google Translate client with token-shielded glossary protection + 4-stage `koharu`/`MangaTranslator` comic translation pipeline (with optional external server endpoint).
  - `media/`: Strict integer percentage-only (`0%–100%`) streaming loader (capping at `99%` / asymptotic `95%` without `Content-Length`), JPEG/PNG/WebP/GIF + JPEG XL (`jxl-oxide`) decoding, auto border-cropping, and native `.cbz`/`.epub` builders.
  - `crypto_sync/`: Anonymous 256-bit Device Key generator and ChaCha20-Poly1305 encrypted backup vault.
- **Hybrid Bridge (`YoMiTsuBridge`):** Added `flutter_rust_bridge.yaml` config plus runtime `dart:ffi` loader with exact-parity pure-Dart fallback so all platforms build and test cleanly.

### 🧭 1 Central Hub + 6 Isolated Media Worlds
- **YoMiTsu Home (`YoMiTsuHomeShell`):** Cold-start hub with `History`, `Wiki` (MediaWiki `api.php` browser), center **Animated Circular Portal**, `Discussion` (Discord-style channels + cryptographic identity key vault), and Global `Settings` (no `Sources` tab on Home).
- **Animated 6-Card Portal Carousel (`AnimatedPortalCarouselPage`):** Ambient morphing carousel launching strictly isolated worlds (`YoMiTsu One Novel`, `Novel`, `Comic`, `Anime`, `Donghua`, `Drama`) with a `YoMiTsu Home` return pill.
- **Isolated Media World Shell (`MediaWorldShell`):** Zero cross-contamination, smart cross-source title deduplication on `Home`, `Card`/`Compact Grid`/`List` layout switcher + column slider, live OTA telemetry badges on `Sources`, and `General`/`18+` Comic sub-tabs.

### 🎨 Readers, Shields, Privacy, Trackers & Hidden 7-Tap CMS
- **Comic Reader Add-ons:** `PercentageOnlyLoaderBadge` (`%`-only, never KB/MB), `LruPagesCache` (ephemeral temporary pages cache), **3×3 Tap-Zone Editor**, **Hidden Images Manager** (Thumb Erase), and **Live `文A` Comic Translator HUD**.
- **Novel Translator & Glossary Sheet:** 100+ Google Translate target languages, bilingual mode, and token-shielded glossary manager.
- **Brave/Floorp Shields UI (`ShieldsSettingsPage`):** `Off`/`Standard`/`Aggressive` levels, pop-up lock, `##+js` scriptlet toggle, cosmetic hiding, Filter Lists Manager, and live blocked counters.
- **Universal 18+ Gatekeeper & Auto-Incognito (`SecurityGatekeeper`):** Master `Hide 18+ Content` toggle (filters sources, search & existing 18+ History entries) and `Auto-Incognito for 18+` (default ON).
- **Unified Appearance & 7 External Trackers:** `Totoro`, `Dynamic`, `Expressive`, `Miku`, `Crimson Fox` + AMOLED Pure Black, live Settings search bar, Device Key sync, Discord RPC, and 7 trackers (`AniList`, `Kitsu`, `MAL`, `Shikimori`, `ComicK`, `MangaBaka`, `Hardcover`).
- **Hidden 7-Tap Creator CMS (`CreatorCmsDashboard`):** Zero default UI footprint; 7 taps on Settings → About version opens the encrypted Creator Key Vault to publish directly to `yomitsu-originals`.
- **GitHub Standards:** Added `.github/ISSUE_TEMPLATE/{bug_report.yml,source_issue.yml,feature_request.yml}` and `.github/workflows/rust_ci.yml`.

## v2.0.0 — 2026-12-24

### ✨ New Features & Performance Overhaul
- **Zero-Lag Isolate Parsing (`IsolateParserRunner`) & Virtualized Lists:** Offloads heavy HTML/JSON parsing (`>= 24 KB`) to background isolates (`Isolate.run`), tunes `ChapterEpisodeListView` with `itemExtent: 64` + `cacheExtent: 600`, and caps thumbnail decode widths (`cacheWidth: 420`) in `RefererAwareNetworkImage` to prevent mobile RAM spikes and ANRs.
- **Default `History` Tab & Instant GitHub Update Badge:** Cold start always opens `History`, removes the 6-hour update check cooldown (`Cache-Control: no-cache`), checks on launch & `AppLifecycleState.resumed`, and displays a glowing **`Update` badge button beside `?`** opening the AI-textured Update Dialog (with iOS SideStore/AltStore/Releases sheet).
- **Fixed Qidian & Drama Sources + Eliminated "Pending Check":** Added `QidianApiAndSsrParser` (`_csrfToken` handshake, `/majax/rank/hotsales`, `/majax/category/list`, `/majax/search/list`, `/majax/book/category`, `bookcover.yuewen.com`), `KissKH` mirror failover (`kisskh.co` / `kisskh.is` / `kisskh.org`), `DramaCool`/`AsianLoad`/`GoPlay` mirror hubs, and automatic live fetch on opening any unchecked series.
- **Automatic Headless Challenge Solver (`AntiBotHttpClient`):** Pure-Dart `Sucuri` base64 cookie decoder + hidden `HeadlessInAppWebView` (up to 8s) for non-interactive JS cookies before ever surfacing `VerificationWebViewDialog` for interactive human checks.
- **Upgraded 3-Layer Video Ad Blocker (`AdBlockService`):** Expanded to **140+ ad/pop-under/VAST/preroll/tracker domains**, regex URL filters, `onLoadResource` + `yomitsuAdBlocked` live counter, and continuous DOM `MutationObserver` shield injected at `AT_DOCUMENT_START` & `AT_DOCUMENT_END`.
- **243 Active Sources & Category Hub Drill-Down:** Added `SourceCategories.hentaiReading` (36 hubs) and `SourceCategories.hentaiStreaming` (51 hubs) alongside **87+ Comics**, **29 Novels**, **17 Donghua & Anime**, **17 Drama**, and **6 Video & Creators** hubs with mirror failover, **`CategorySourcesPage`** cross-source search, and a one-tap **Hide Adult (18+) Sources** toggle + **Manage Sources** manager.
- **Seamless Comic Auto-Next Chapter & Offline EPUB/CBZ Downloader (`OfflineDownloadService`):** Webtoon mode seamlessly preloads and appends the next chapter with an inline divider (`End of Ch. X • Continuing to Ch. X+1`), and `SeriesDetailPage` exports valid uncompressed-`mimetype` `.epub` eBooks (Novels) and offline image caches / `.cbz` archives (Comics).

### 🎨 Branding & Animation
- **Kotatsu-Style Grouped Settings & Appearance Engine:** Clean grouped `Settings` (`Reading`, `Finding series`, `Your data`, `App`) with live search, dedicated sub-pages, 4 Theme Modes (`System`, `Light`, `Dark`, **`AMOLED Black`**), 5 Accent Presets (`Crimson Fox`, `Cyber Cyan`, `Royal Violet`, `Emerald Jade`, `Amber Gold`), Card Styles (`Rounded`, `Sharp`, `Glass`), and UI Font Scale (`85%–125%`).
- **Game-Like Statistics & 2026 Reading Wrap (`StatisticsWrappedPage`):** SQLite `v5` (`reading_sessions` table), `Day | Week | Month | Year | All time` switcher, vibrant bento KPI tiles, 7-day bar chart with `Peak` pill, RPG Rank/Level card backed by AI artwork (`assets/ui_backgrounds/stats_bg.png`), and full-screen story-style **2026 Reading Wrap** with **Download Card (PNG)**.
- **Upgraded `Updates` Tab & AI UI Textures:** Added `Cards | Grid | Compact` modes + rich release detail sheet, plus AI-generated backdrops for Stats, Update banner, Changelog banner, and Welcome guide.

### 📚 Documentation & Repository
- Configured macOS sandbox entitlements (`files.user-selected.read-write`, `NSAllowsArbitraryLoads`) and iOS `Info.plist` (`UIFileSharingEnabled`, `UIBackgroundModes: [fetch]`).
- Added `--update-altstore` auto-sync to `scripts/generate_release_notes.py`, optional `macos_runner` dispatch input in `.github/workflows/release.yml`, and full GitHub community files (`SECURITY.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, Issue & PR templates).

## v1.6.0 — 2026-12-24

### ✨ New Features & Source Expansion (77 Total Active Sources)
- Added **`AntiBotHttpClient`** (`lib/data/services/anti_bot_http_client.dart`) centralizing realistic Chrome `User-Agent`, `Sec-CH-UA`, `Sec-CH-UA-Platform`, `Accept-Language`, per-source `Referer`, and persistent per-domain cookies (`cf_clearance`) across catalogs, readers, and `RefererAwareNetworkImage`.
- Added **`VerificationWebViewDialog`** (`lib/ui/core/verification_webview_dialog.dart`) powered by `flutter_inappwebview`: when a site presents Cloudflare/Turnstile verification, users can complete the check once in-app and automatically save `cf_clearance` + `navigator.userAgent` for seamless retry.
- **Fixed Existing Sources:**
  - `AnimeXin` (`animexin.dev`) pagination fixed from `/anime/page/{p}/` to `/anime/?page={p}&order=popular|update`.
  - `DonghuaStream` (`donghuastream.org`) pagination fixed from `/pagg/{p}/` to `/anime/?page={p}&order=popular|update`.
  - `AniList Anime` & `AniList Donghua` fixed with paginated GraphQL `Page(page: $page, perPage: 30)` queries (`country: "CN"` / `"JP"`, `sort: POPULARITY_DESC`), **plus automatic playable episode linking** from working AnimeStream providers (`AnimeXin`, `DonghuaStream`, `NarulDonghua`, `LMAnime`, `Anime4i`).
  - `Wuxia.click` fixed to extract full catalog cards & CDN cover posters (`cdn.wuxiaworld.eu`) directly from Next.js `__NEXT_DATA__` payloads.
- **Added 42 New Requested Sources** (total **77** with custom `800×250` dark halftone banners):
  - **Novels (29 total):** Added `NovelBuddy`, `LNMTL`, `Fenrir Realm`, `Novelpia`, `IndoWebNovel`, `LibRead`, `MeioNovels`, `MTLBooks`, `PawRead`, `ReadOnlineFreeBook`, `Royal Road`, `SakuraNovel`, `ScribbleHub`, `SkyNovels`, and `WTR-Lab`.
  - **Donghua & Anime (17 total):** Added `NarulDonghua`, `ChikiAnimation`, `DonghuaWorld`, `Donghua4K`, `WowTopix`, `MyDonghua`, `Anime4i`, `LuciferDonghua`, `AnimeKill`, `DonghuaNation`, `AnimeCube`, `LMAnime`, and `AnimeKhor`.
  - **Drama (14 total):** Added `DramaHQ`, `KissAsia`, `KissBae`, `AsianC`, `KShow123`, `DramaNice`, `Anime-Loads AsiaLive`, `MyAsianTV`, `OnlyKDrama`, `MKVDrama`, `DramaDay`, `OneTouchTV`, and `DramaDex`. *(Excluded `goplay.su` returning HTTP 404.)*

### 🛡️ 3-Layer Video Ad Blocker & Player UX
- Added **`AdBlockService`** (`lib/data/services/ad_block_service.dart`), enabled by default with a live blocked-count shield badge in `EpisodePlayerPage` and toggle in Settings:
  1. Network & `ContentBlocker` filter blocking 37 ad/pop-under/tracker domains + CSS hiding rules.
  2. Popup & redirect hijack lock (`onCreateWindow` deny + off-host navigation blocking).
  3. `AT_DOCUMENT_START` shield JS neutralizing `window.open`, invisible high-`z-index` click traps, `beforeunload` dialogs, and anti-adblock modals.
- Replaced the multi-row server button grid in `EpisodePlayerPage` with a compact full-width **Server Dropdown Selector** (`HD`/`SUB` icon, active title, server count pill).
- Added reusable **`ChapterEpisodeListView`** (`Asc`/`Desc` sort toggle + `List` | `Grid` | `Icon` view modes, persisted via `SharedPreferences`) across all media types.

### 🎨 Kotatsu-Style Detail Page & Reader Settings
- Rebuilt `SeriesDetailPage` and `CatalogSeriesDetailPage` around **`KotatsuDetailScaffold`**: blurred cover backdrop, split `Favourite this | ▼` pill, rating pill, structured metadata card (`Source`, `Author`/`Studio`, `Translation`/`Subtitle`, 5-star `Rating`, `State`, `Chapters`/`Episodes`, `Progress %`), expandable description, genre chips, and docked `Continue` bar.
- Upgraded **`ComicReaderPage`** with a tap-to-toggle translucent HUD, M3 page scrubber bar, and full **Comic Reading Settings** sheet (`Save page`, `Add bookmark`, `Standard | Right-to-left | Vertical | Webtoon`, two-page landscape toggle, lock rotation, smooth auto-scroll, and live brightness/contrast/warmth/grayscale/invert color correction).
- Upgraded **`NovelReaderPage`** with a tap-to-toggle HUD and full **Novel Reading Settings** sheet (`5 Aa swatches`, `Book's own | Serif | Sans-serif | My font`, `Size %`, `Line spacing`, `First-line indent`, `Justify text`, `Margins dp`, `Paragraphs dp`, `Text direction`, `Scroll | Pages`, info bar, and seamless next chapter).

### 🍎 macOS DMG, iOS IPA & AltStore/SideStore Feed
- Upgraded `build-apple` CI on `macos-14` (`timeout-minutes: 45`) to ad-hoc sign `YoMiTsu.app` and package compressed **`yomitsu-macos.dmg`** alongside **`yomitsu-ios-unsigned.ipa`**, plus `workflow_dispatch` inputs (`target_tag`, `apple_only`) for targeted Apple rebuilds.
- Added **`altstore-source.json`** for one-tap SideStore/AltStore installation & updates and updated macOS self-updater scripts to mount/install `.dmg` bundles automatically (`xattr -cr`).

## v1.5.0 — 2026-12-24

### 🔌 Verified Sources & Parser Engines (QuickNovel + Kotatsu-Redo)
- Audited **71+ candidate Novel, Comic, Donghua/Anime, and Drama domains** live end-to-end (`scripts/verify_sources.py`: Catalog + Detail/TOC + Chapter/Page/Embed content) and shipped **only the 36 verified active sources** with matching `800×250` dark-slate halftone banners (`assets/source_banners/`):
  - **14 Live-Verified Novel Sources:** Qidian (`m.qidian.com` SSR + Auto-EN), AllNovel, NovelFull, ReadNovelFull (`ajax-chapter-option` / `ajax/chapter-archive`), NovelNice, FreeWebNovel (`api/chapterlist.php`), FanMTL, WuxiaBox, MTLNovel (`ajax/chapters/?slug=`), Hiraeth Translation, SonicMTL (Madara AJAX), Light Novels Translations, NoBadNovel, WuxiaClick.
  - **11 Live-Verified Comic Sources (Kotatsu-Redo):** AsuraScans (`api.asurascans.com/api` JSON API — bypasses HTML challenge cleanly), Weeb Central (HTMX `/full-chapter-list` + long-strip `/images`), FlameComics (`/api/series` + `__NEXT_DATA__`), MangaKatana (`thzq` array), MangaHere, MangaRead, Manhwatop, Toonily (Madara AJAX), ArenaScan, ThunderScans, Kiryuu (`v8.kiryuu.to`).
  - **4 Live-Verified Donghua & Anime Sources:** AnimeXin, DonghuaStream (base64 `select.mirror` decoder), AniList Donghua, AniList Anime.
  - **1 Live-Verified Drama Source:** KissKH (`kisskh.is/api/DramaList/List`).
  - **6 Confirmed Video & Membership Portals:** YouTube (RSS), Dailymotion (API), Bilibili, Patreon, Buy Me a Coffee, Ko-fi.
- Excluded dead, SSL-broken, or Cloudflare Turnstile-blocked domains (`mangadex`, `royalroad`, `scribblehub`, `mangakakalot`, `manganato`, `rizzfables`, `animekhor`, `novelbin`, `novelfire`, `wtrlab`, etc.) from active catalog discovery while preserving backward-compatible trackers for previously added books.
- Added reusable Dart parser engines (`lib/data/services/parsers/verified_parsers.dart`) supporting paginated `Popular` / `Latest` browsing, server-side search, AJAX chapter archives, `ts_reader.run`, `thzq`, and WordPress AnimeStream base64 `select.mirror option` / `.server-item` / `data-video` server decoding.

### 🎨 UI & Design
- **Fixed Mobile Header `YoMiTsu` Truncation:** Wrapped the top app bar title in `Flexible` + `FittedBox(scaleDown)` with compact mobile spacing (`< 420dp`) so **`YoMiTsu`** always displays in full on `360dp–412dp` phones without clipping to `YoM...`.
- **3-Mode `History` View Switcher (`Cards` | `Grid` | `Compact`):** Added a segmented pill bar below category filter chips persisted via `SharedPreferences` (`history_view_mode`, defaulting to `Cards`).
- **Paginated `SourceCatalogPage` & Native `CatalogSeriesDetailPage`:** Added infinite scroll (`page=1, 2, 3...` + Load More button) and unified full-TOC detail pages opening directly into native readers/players.
- **Global Markdown Formatting:** Added `stripMarkdown()` for the compact top update banner and `FormattedMarkdownView` for rich headings, bullets, **bold**, *italic*, `code` badges, and clickable links in the Update Dialog, "What's New" modal, and Settings Changelog viewer (zero raw `#` or `*` markers).

### 🐛 Bug Fixes & Repository Rename
- **Renamed GitHub Repository to [`OneShadowAK/YoMiTsu`](https://github.com/OneShadowAK/YoMiTsu)** and updated CI release artifacts to `yomitsu-android.apk`, `yomitsu-linux-x64.tar.gz`, `yomitsu-windows-x64.zip`, `yomitsu-macos-universal.zip`, and `yomitsu-ios-unsigned.ipa`.
- **True In-App Self-Updater (Zero Chrome Redirect):** Removed browser redirects from update buttons, added live **Cancel** support during streaming downloads, added Android `canRequestPackageInstalls()` check (`MainActivity.kt`), and auto-launched the native APK installer at `100%`.
- **Fixed Missing Thumbnails Globally:** Added `HtmlImageExtractor` (`data-src`, `data-lazy-src`, `data-original`, `data-cfsrc`, highest-res `srcset`, `src`; filtering 1×1/blank data URIs) and `RefererAwareNetworkImage` (sending `User-Agent` + `Referer: <origin>/`) across catalog grids, library cards, history views, detail headers, and `ComicReaderPage`.
- Upgraded `EpisodePlayerPage` with selectable server chips (`Dailymotion`, `Ok.ru`, `StreamWish`, `Filemoon`, etc.), dark popup-blocked iframe isolation, episode drawer, and Prev/Next controls.

## v1.4.1 — 2026-12-24

### 🎨 Branding & Animation
- Replaced placeholder mascot artwork with the **exact official YoMiTsu (ヨミツ) fox mascot** extracted directly from `docs/branding/yomitsu_logo_sheet.png` via `scripts/extract_yomitsu_icons.py` (border-seeded flood-fill, color-distance alpha matting, `1.5px` edge feathering, and disconnected grid-speck removal):
  - `assets/yomitsu_mascot.png` (`1024×1024` transparent full-color fox reading the glowing open book)
  - `assets/app_icon_monochrome.png` (pure `#FFFFFF` line-art silhouette extracted from the logo sheet @ 68%)
  - `assets/app_icon.png` (full-bleed `#0F111A` @ 84%), `assets/app_icon_foreground.png` (adaptive @ 68%), rounded `assets/tray_icon.png` (`128×128`), and multi-size `windows/runner/resources/app_icon.ico`.
- Updated the in-app top bar (`TrackerHomePage`) to render `assets/yomitsu_mascot.png` at `38×38` inside a `#0F111A` rounded badge (`borderRadius: 10`).
- Upgraded `YoMiTsuLaunchScreen` to render the real extracted `assets/yomitsu_mascot.png` matching the exact 6-step storyboard (`docs/branding/yomitsu_launch_storyboard.png`): radar pulse → unfolding book & fox ears peeking → spring bounce with cyan visor/antenna glow → `YoMiTsu` wordmark with signature orange-red dot on `i` → smooth cross-fade & slide into the 5-tab dashboard.

### 🐛 Bug Fixes
- Consolidated `build-macos` and `build-ios` into a single `build-apple` job on `macos-15` (`continue-on-error: true`) so Apple runner slot contention drops by 50% and never blocks Android, Linux, or Windows releases.
- Decoupled `publish-release` to depend on `[build-android, build-linux, build-windows]`, with a follow-up `attach-apple-release` job uploading `.zip`/`.ipa` via `gh release upload --clobber` whenever `build-apple` succeeds.

### 📚 Documentation & Repository
- Embedded the official `docs/branding/yomitsu_logo_sheet.png` and `docs/branding/yomitsu_launch_storyboard.png` sheets directly in `README.md` alongside refreshed screenshots.

## v1.4.0 — 2026-12-23

### 🎨 Branding & Animation
- Rebranded **Universal Release Tracker** to **YoMiTsu (ヨミツ)** (*Read • Watch • Track*) across Android (`YoMiTsu`), Linux (`YoMiTsu (ヨミツ)`), Windows (`YoMiTsu`), macOS (`YoMiTsu`), iOS (`YoMiTsu`), system tray tooltips, notification channels, and the top app bar (with cyan `ヨミツ` badge).
- Kept existing Android `applicationId`, permanent signing keystore, and SQLite database filename unchanged so upgrades from `v1.3.0` preserve all user data seamlessly.
- Created bespoke **YoMiTsu orange-red kitsune fox mascot** icons reading a glowing book with cyan play-button visor eyes and amber radar antenna (`docs/branding/yomitsu_logo_sheet.png`, `docs/branding/yomitsu_launch_storyboard.png`):
  - Full-bleed `#0F111A` `1024×1024` `app_icon.png` (84% fill)
  - Transparent adaptive foreground `app_icon_foreground.png` (68% safe zone)
  - Pure white `app_icon_monochrome.png` for Android 13+ themed icons
  - Multi-size `16/32/48/256` Windows `.ico` and crisp `128×128` tray icon
- Added **`YoMiTsuLaunchScreen`** — a 60fps 5-phase hardware-accelerated entry animation (~2.2s, or ~0.85s with **Fast Launch Animation** in Settings) plus a **Replay Entry Animation** button.

### ✨ New Features
- Added `CoverNetworkImage` helper with hotlink-safe `User-Agent` and `Referer` headers for Qidian (`qpic.cn`), AsuraScans, AnimeXin, DonghuaStream, DonghuaWorld, AnimeKhor, and MangaDex, plus media-type styled fallback cover cards.
- Added `fastLaunchAnimation` setting persisted in SQLite `app_meta`.

### 🐛 Bug Fixes
- Hardened `AppUpdateService` to delete partial/corrupt temp downloads on interruption, enforce a `> 1 MB` minimum package size check before triggering Android installer or desktop restart scripts, and report clear retry errors.
- Guarded `CatalogService` (`fetchNovelChapter`, `fetchComicPages`, `fetchVideoStreams`) against malformed relative URLs and offline/network timeouts so readers and players never throw uncaught exceptions.
- Removed unused fallback widgets across `LibraryTab`, `HistoryTab`, and `SeriesDetailPage` in favor of `CoverNetworkImage`.

### 📚 Documentation & Repository
- Rewrote `README.md` with the **YoMiTsu (ヨミツ) — Read • Watch • Track** hero header, branding storyboard, refreshed screenshots (`docs/screenshots/library.png`, `sources.png`, `history.png`, `detail_reader.png`), and 5-platform installation guides.
- Upgraded `scripts/generate_release_notes.py` categories to `🎨 Branding & Animation`, `✨ New Features`, `🐛 Bug Fixes`, and `📚 Documentation & Repository`, and backfilled rich release notes across `v1.0.0`–`v1.4.0`.
- Updated GitHub repository metadata description and topics.

## v1.3.0 — 2026-12-23

### ✨ New Features
- Added a true **in-app self-updater** with streaming HTTP download, live percentage progress (`0%`–`100%` + MB transferred), and one-tap **Upgrade & Restart Now**:
  - Android: `REQUEST_INSTALL_PACKAGES` + `FileProvider` package installer handoff over the existing signed APK.
  - Linux / Windows / macOS: safe archive extraction (`.tar.gz` / `.zip` with zip-slip protection) and detached `.sh`/`.bat` updater script that waits for the current PID, swaps bundle files, and relaunches automatically.
- Upgraded SQLite schema from `v3` to `v4` with the new **`reading_history`** table (`UNIQUE (series_key, item_url)`), full backups including Library + History + Pinned Sources, and expanded Settings persistence.
- Added the new **`History`** primary tab (before **`Library`**): chronologically grouped (`Today`, `Yesterday`, `Earlier This Week`, `Older`) with cover thumbnails, progress %, category filter chips (`All`, `Novels`, `Comics`, `Donghua`, `Video`), search, delete, and one-tap resume inside the built-in reader/player.
- Added a built-in **Novel Reader** (inspired by `QuickNovel`) with CN→EN auto-translation, Bilingual mode, font size/family/line height controls, 4 themes (`Midnight`, `AMOLED`, `Sepia`, `Daylight`), chapter drawer, and scroll-progress history tracking.
- Added a built-in **Comic Reader** (inspired by `Kotatsu-Redo`) with Vertical Webtoon Scroll and Paged modes, pinch-to-zoom, MangaDex at-home support, and chapter navigation.
- Added a built-in **Donghua / Drama / Video & Audiobook Player** with direct MP4/HLS (`.m3u8`) playback, embedded WebView player support on mobile, server switcher, episode drawer, and Auto-Play Next.
- Expanded **Settings** with 5 sections: App Updates & Changelog, Reader & Player defaults, Tracking & Notifications (`10m`–`3h`), Storage/Cache/Backup controls, and About & Guide.

### 🎨 UI & Design
- Reordered navigation to **5 tabs**: `History` → `Library` → `Sources` → `Updates` → `Settings`.
- Generated **29 bespoke `800×250` dark-slate manga/halftone illustrated source banners** (`assets/source_banners/`) with slanted uppercase condensed titles and glowing accent underline bars.
- Added app showcase screenshots (`docs/screenshots/`) and redesigned `README.md`.

### 🔌 Sources & Scrapers
- Organized **Sources** into **5 distinct categories** with collapsible sections and pinned favorites: **Novels** (`Qidian`, `WTR-Lab`, `Royal Road`, `NovelBuddy`, `NovelHall`, `FreeWebNovel`, `ScribbleHub`), **Comics** (`AsuraScans`, `MangaDex`, `MangaFire`, `Weeb Central`, `MangaKatana`, `Manhwatop`), **Donghua & Anime** (`AnimeXin`, `DonghuaStream`, `DonghuaWorld`, `AnimeKhor`, `AniList Donghua`, `AniList Anime`), **Drama** (`KissKH`, `MyAsianTV`, `iQIYI`, `WeTV`), and **Video & Membership** (`YouTube`, `Dailymotion`, `Bilibili`, `Patreon`, `Buy Me a Coffee`, `Ko-fi`).
- Upgraded `SourceCatalogPage` with **Popular / Latest** tabs, live search, genre filter chips, cover-poster grids, and an interactive **In-App WebView** fallback with `+ Track Current Page`.

## v1.2.0 — 2026-12-23

### ✨ New Features
- Added a **Series Detail** page with a blurred cover hero header, genre chips, publication status badge, expandable synopsis, quick actions, and a searchable/sortable full chapter list.
- Added **automatic Chinese-to-English translation** cached permanently in SQLite v3 for Qidian titles, synopses, and chapter names (with `English (Auto)`, `Bilingual`, and `Original 中文` toggle + manual re-translate).
- Added a **What's New / Changelog** viewer dialog that automatically appears after app updates and can be reopened anytime from Settings (with offline fallback to the bundled `CHANGELOG.md`).
- Upgraded SQLite schema from `v2` to `v3` with rich metadata (`description`, `translated_description`, `translated_title`, `genres_json`, `status_text`) and up-to-30 chapter history backfill per series (marking older backfilled items as baseline).
- Added automated `RELEASE_NOTES.md` generation synced between git history, `CHANGELOG.md`, and GitHub Releases.

### 🎨 UI & Design
- Overhauled the UI with a Kotatsu-inspired dark-indigo Material 3 theme and 4 primary tabs: **Library**, **Sources**, **Updates**, and **Settings**.
- Upgraded **Library** to a responsive 2:3 cover-art poster grid with list toggle, search bar, sort selector (`Recently Updated`, `Most Pending`, `A–Z`), source pills, and pending chapter badges.
- Regenerated **full-scale custom app logos and launcher icons** for Android (adaptive + monochrome themed icon), iOS, macOS, Windows (multi-size `.ico`), Linux, system tray, and enlarged in-app headers (`38×38` top bar, `80×80` dialogs).

### 🔌 Sources & Scrapers
- Added the **Sources** discovery hub with pinnable favorites (`Qidian`, `AsuraScans`, `MangaDex`, `AniList Donghua`, `AniList Anime`, `Royal Road`, `NovelUpdates RSS`, and Universal Web).
- Added live catalog search and trending browsing for MangaDex and AniList (with one-tap `+ Track`).
- Upgraded Qidian, MangaDex, AniList, RSS, and SmartWeb providers to extract synopses, genres, statuses, and up to 30 recent chapters/episodes.

### 🐛 Fixes & Improvements
- Expanded GitHub Actions release builds to all 5 platforms: Android (`.apk`, permanently signed), Linux (`.tar.gz`), Windows (`.zip`), macOS (`.zip`), and iOS unsigned (`.ipa`).
- Updated `AppUpdateService` to match downloadable assets across all 5 platforms and fetch `/releases?per_page=10` for release history.
- Guarded desktop window/tray initialization cleanly across Linux, Windows, macOS, and mobile targets.
- Enabled macOS network client entitlement (`com.apple.security.network.client`) for Debug and Release builds.

## v1.1.0 — 2026-12-23

### ✨ New Features
- Added permanent Android release APK signing loaded from `android/key.properties` locally and GitHub Actions Secrets in CI so updates install cleanly over previous versions.
- Added quick platform preset chips (`Qidian`, `AsuraScans`, `MangaDex`, `AniList`, `RSS / Blog`, `Any Website`) inside the Add Series dialog.

### 🎨 UI & Design
- Replaced the default Flutter icon with a custom dark-indigo open-book + media-play + amber notification radar emblem across Android, Linux window, tray, and in-app header.

### 🔌 Sources & Scrapers
- Added `SmartWebProvider` supporting Next.js `__NEXT_DATA__` and App Router `self.__next_f.push(...)` payloads (e.g., AsuraScans `asuracomic.net`) without manual CSS selectors.
- Added zero-config HTML chapter/episode link ranking (`Chapter`, `Ch.`, `Episode`, `Ep.`, `第X章`) with relative URL resolution and poster cover fallbacks.

## v1.0.0 — 2026-12-23

### ✨ New Features
- Released the initial cross-platform **Universal Release Tracker** for Android and Linux with local SQLite v2 persistence (migrating v1 databases cleanly).
- Added first-launch 3-step onboarding walkthrough (`?` help button to reopen), category filter chips (`All`, `Novels`, `Donghua`, `Anime`, `Comics`, `Custom`), per-series notification mute toggles, configurable Quiet Hours, and `.json` backup export/import merge.
- Added Android Battery Optimization tip card with direct App Info / Battery settings shortcuts and clickable release cards with Share / Copy Link.
- Added in-app GitHub Releases update checker (`AppUpdateService`) with 6-hour throttling and one-time update notifications.

### 🔌 Sources & Scrapers
- Built the 4-tier provider engine supporting Qidian (`m.qidian.com` SSR JSON + JSON-LD + OpenGraph), MangaDex API, AniList GraphQL (auto-tagging `CN` entries as Donghua), Universal RSS / Atom / WordPress REST feeds, and optional custom CSS selectors.

### 🐛 Fixes & Improvements
- Configured GitHub Actions CI release pipeline for Android APK and Linux x64 `.tar.gz` bundles on `v*` tags.
- Fixed Android CI `sdkmanager` package ID to `platforms;android-37.0`.
