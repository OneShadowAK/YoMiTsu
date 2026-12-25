//! `komitsu_core` — Hybrid Rust engine for YoMiTsu / KoMitsu v3.0.
//!
//! Modules:
//! - [`net`]: Standard `rustls` HTTP client with DoH, HTTP/SOCKS5 proxy, image optimization proxy,
//!   opt-in SSL error override, mirror failover, and clean challenge detection.
//! - [`adblock`]: Brave `adblock-rust` engine compiling EasyList/EasyPrivacy/uBlock rules into
//!   fast binary `.dat` snapshots, `$redirect` surrogates, scriptlets, cosmetic CSS, and
//!   Apple `WKContentRuleList` JSON.
//! - [`scraper`]: OTA `sources_bundle.json` loader, semantic detail extractor (excluding nav/footer/sidebar),
//!   and collapsed accordion/dropdown + AJAX TOC parser.
//! - [`translator`]: Multi-language Google Translate batch engine (100+ languages) with token-shielded
//!   glossary protection + 4-stage `koharu` / `MangaTranslator` comic translation pipeline.
//! - [`media`]: Strict percentage-only (`0..=100`) streaming image progress calculator, JPEG/PNG/WebP/GIF/JXL
//!   decoder, auto border-cropping detector, and native `.cbz`/`.epub` builder.
//! - [`crypto_sync`]: Anonymous Device Key generation & ChaCha20-Poly1305 encrypted backup vault.

pub mod adblock;
pub mod api;
pub mod crypto_sync;
pub mod media;
pub mod net;
pub mod scraper;
pub mod translator;
