<div align="center">
  <img src="assets/images/yomitsu_v3_banner.png" width="100%" alt="YoMiTsu v3.0.0 — The Ultimate Unified Media Adventure" />
  <br />
  <br />
  <img src="assets/yomitsu_mascot.png" width="112" height="112" alt="YoMiTsu (ヨミツ) Mascot" />
  <h1>YoMiTsu (ヨミツ) v3.0.0</h1>
  <h3><em>READ • WATCH • TRANSLATE • TRACK • CREATE</em></h3>
  <p>
    <strong>A hybrid Flutter + Rust cross-platform universe for Novels, Comics, Anime, Donghua, and Asian Live-Action Drama — featuring 6 isolated media worlds, Brave <code>adblock-rust</code> Shields, 100+ language live translation, Wiki &amp; Guild chat, 7 external trackers, and a hidden 7-tap Creator CMS.</strong>
  </p>
  <p>
    <a href="https://github.com/YoMiTsuApp"><img src="https://img.shields.io/badge/Org-YoMiTsuApp-E8C068?style=for-the-badge&logo=github" alt="YoMiTsuApp Org" /></a>
    <a href="https://github.com/YoMiTsuApp/YoMiTsu/releases/latest"><img src="https://img.shields.io/github/v/release/YoMiTsuApp/YoMiTsu?style=for-the-badge&color=22D3EE" alt="Latest Release" /></a>
    <img src="https://img.shields.io/badge/Core-Rust%20%2B%20Flutter-F97316?style=for-the-badge&logo=rust" alt="Rust + Flutter Core" />
    <img src="https://img.shields.io/badge/Shields-adblock--rust-4ADE80?style=for-the-badge" alt="Brave Shields Active" />
  </p>
  <p>
    <img src="https://img.shields.io/badge/Android-APK-3DDC84?style=flat-square&logo=android&logoColor=white" alt="Android" />
    <img src="https://img.shields.io/badge/Linux-tar.gz-FCC624?style=flat-square&logo=linux&logoColor=black" alt="Linux" />
    <img src="https://img.shields.io/badge/Windows-x64%20ZIP-0078D6?style=flat-square&logo=windows&logoColor=white" alt="Windows" />
    <img src="https://img.shields.io/badge/macOS-DMG-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS" />
    <img src="https://img.shields.io/badge/iOS-IPA-007AFF?style=flat-square&logo=apple&logoColor=white" alt="iOS" />
  </p>
</div>

---

## 🎮 First-Install Onboarding & Portal Experience

<p align="center">
  <img src="assets/images/yomitsu_onboarding_banner.jpg" width="100%" alt="YoMiTsu v3.0.0 First-Install RPG Onboarding Portal" />
</p>

On first launch (`isFirstRun == true`), YoMiTsu greets players with an ornate celestial **Starting World Selector** — pick your nickname (`Shadow` default), toggle **Brave Shields**, **Auto-Incognito for 18+**, and **Live Translation**, and step straight through the portal into your chosen world or **YoMiTsu Home**. Upgrading from older versions launches the **What's New in v3.0.0** RPG HUD showcase automatically.

---

## ⚔️ The 6 Isolated Media Worlds

Reach any world anytime via the **Animated Circular Portal** at the center of the bottom navigation bar — zero cross-clutter between panels, each with its own `Home`, `Sources`, `History`, `Feed`, `Statistics`, and `Settings`:

| World | Focus |
| :--- | :--- |
| **YoMiTsu One Novel** | Curated creator originals & official translations backed by [`YoMiTsuApp/yomitsu-originals`](https://github.com/YoMiTsuApp/yomitsu-originals) |
| **Novel** | Web novels & cultivation epics with 100+ lang Google Translate, custom glossaries, TTS & EPUB export |
| **Comic** | Manga, Manhwa & Manhua (`General` / `18+` tabs), Kotatsu modes, Thumb Erase, `%`-only LRU cache & live bubble translation |
| **Anime** | Japanese animation tracking, ad-shielded streaming, subtitles & direct storage downloads |
| **Donghua** | Chinese 3D/2D animation with mirror failover, episode extraction & Shields |
| **Drama** | Asian live-action dramas (`KissKH` / mirrors) with direct `.mp4`/`.m3u8` save pills |

**YoMiTsu Home** hosts your unified cross-media **History**, built-in **Wiki Archive** (`api.php` MediaWiki / Fandom browser), Discord-style **Community Hub**, and **Global Settings**.

---

## ⚡ Core Engine: Rust + Flutter

Inside [`rust/`](rust/) (`yomitsu_core`), YoMiTsu bundles high-performance native modules alongside a seamless Dart fallback (`lib/core/bridge/yomitsu_bridge.dart`):
- **Networking (`net/`):** Standard `reqwest` (`rustls-tls`) client with DNS-over-HTTPS (DoH), HTTP/SOCKS5 proxy, image optimization proxy, opt-in SSL override, ordered mirror failover, and clean challenge detection.
- **OTA Source Definitions ([`yomitsu-parsers`](https://github.com/YoMiTsuApp/yomitsu-parsers)):** 243 audited sources in hot-updatable `sources_bundle.json` with live status, title count, and content visibility telemetry.
- **Media (`media/`):** Strict integer **percentage-only (`0%–100%`)** streaming loader (never KB/MB in comic UI), JPEG/PNG/WebP/GIF + **JPEG XL (`jxl-oxide`)** decoding, auto border-crop, and native `.cbz`/`.epub` builders.
- **Crypto Sync (`crypto_sync/`):** 256-bit anonymous Device Key and `ChaCha20-Poly1305` encrypted backup vault.

---

## 🛡️ Brave Shields & Auto-Incognito

- **Brave `adblock-rust` Engine:** Compiles EasyList, EasyPrivacy, uBlock Annoyances, AdGuard Mobile, and Streaming Ads into fast binary `.dat` snapshots, `$redirect` `noop.js` surrogates, `##+js` scriptlets, cosmetic hiding, and Apple `WKContentRuleList` JSON.
- **Universal 18+ Gatekeeper:** Master `Hide 18+ Content` toggle hides 18+ sources, search results, **and** existing 18+ History entries.
- **Auto-Incognito for 18+ (Default ON):** Prevents 18+ reading/watching from writing to History, Feed, Statistics, or Discord RPC.
- **7 External Trackers & Sync:** `AniList`, `MyAnimeList`, `Kitsu`, `Shikimori`, `ComicK`, `MangaBaka`, and `Hardcover`, plus Device Key sync and Discord Rich Presence.

---

## ✍️ Creator CMS & Original Novels

Zero upload or admin UI exists in the default app. Tapping the **YoMiTsu version badge 7 times** under `Settings → About` opens the encrypted **Creator Key Vault** — entering a scoped GitHub PAT unlocks the **Creator CMS Dashboard** to publish Novels, Comics, Donghua, Anime, and Drama directly into [`YoMiTsuApp/yomitsu-originals`](https://github.com/YoMiTsuApp/yomitsu-originals).

---

## 🌐 Multi-Language Translator

- **Novels:** 100+ Google Translate target languages, **Bilingual paragraph-by-paragraph** mode, and **token-shielded custom Glossaries** preserving cultivation terms and honorifics.
- **Comics:** 4-stage `koharu` / `MangaTranslator` pipeline (bubble/OSB detection, OCR hook, background inpainting cleanup, wrapped typesetting) with optional external GPU server endpoint and Hold-to-Peek original image.

---

## 📦 Installation & Local Build

### Pre-Built Releases
Download the latest installer from [**YoMiTsu Releases**](https://github.com/YoMiTsuApp/YoMiTsu/releases/latest):
- **Android:** `yomitsu-android.apk` (permanently signed; preserves data across upgrades)
- **Linux (x64):** `yomitsu-linux-x64.tar.gz` — extract and run `./yomitsu`
- **Windows (x64):** `yomitsu-windows-x64.zip` — extract and run `yomitsu.exe`
- **macOS:** `yomitsu-macos.dmg` — drag `YoMiTsu.app` to Applications
- **iOS:** `yomitsu-ios-unsigned.ipa` — sideload via AltStore / SideStore

### Building Locally (Flutter + Rust)
```bash
# 1. Verify Rust core engine
cd rust
cargo test

# 2. Fetch Flutter packages & run tests
cd ..
flutter pub get
flutter analyze
flutter test

# 3. Build for your platform
flutter build linux --release   # or apk / windows / macos / ios --no-codesign
```

---

## 📬 Contact, Security & DMCA

- **Support, Security & DMCA / Source Takedowns:** `yomitsu.app@gmail.com` (see [SECURITY.md](SECURITY.md))
- **Ecosystem Repositories:** [`YoMiTsuApp/YoMiTsu`](https://github.com/YoMiTsuApp/YoMiTsu) • [`YoMiTsuApp/yomitsu-parsers`](https://github.com/YoMiTsuApp/yomitsu-parsers) • [`YoMiTsuApp/yomitsu-originals`](https://github.com/YoMiTsuApp/yomitsu-originals)
