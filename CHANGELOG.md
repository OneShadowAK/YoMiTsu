# Changelog

All notable changes to **Universal Release Tracker** are documented in this file.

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
