use std::fs;
use std::path::Path;

use yomitsu_core::adblock::{AdblockEngine, ShieldsLevel};
use yomitsu_core::crypto_sync::{decrypt_backup, encrypt_backup, generate_device_key};
use yomitsu_core::media::{build_cbz_bytes, build_epub_bytes, compute_stream_percent, detect_border_crop, EpubChapterInput};
use yomitsu_core::net::{apply_image_proxy, detect_challenge, NetConfig};
use yomitsu_core::scraper::{extract_semantic_detail, extract_toc_chapters, parse_sources_bundle};
use yomitsu_core::translator::{
    apply_glossary_shields, restore_glossary_shields, run_comic_translation_pipeline,
    ComicTranslationConfig, GlossaryEntry, SUPPORTED_LANGUAGES,
};

#[test]
fn adblock_compiles_serializes_and_blocks_ads() {
    let engine = AdblockEngine::with_default_lists(&["||bad-tracker.example^".to_string()]);
    let snapshot = engine.export_dat_snapshot();
    assert!(!snapshot.is_empty());

    let mut restored = AdblockEngine::from_dat_snapshot(&snapshot).expect("snapshot deserializes");
    let blocked = restored.check_request(
        "https://ads.exoclick.com/popunder.js",
        "https://example.org/watch/1",
        "script",
        ShieldsLevel::Standard,
    );
    assert!(blocked.blocked);
    assert_eq!(restored.telemetry.blocked_requests, 1);

    let allowed = restored.check_request(
        "https://cdn.example.org/video/1080p.m3u8",
        "https://example.org/watch/1",
        "xmlhttprequest",
        ShieldsLevel::Standard,
    );
    assert!(!allowed.blocked);

    let wk_json = restored.export_wk_content_rule_list_json();
    assert!(wk_json.contains("exoclick"));
    assert!(wk_json.contains("css-display-none"));
}

#[test]
fn percentage_only_progress_never_exceeds_caps() {
    assert_eq!(compute_stream_percent(0, Some(1000), 1000, false), 0);
    assert_eq!(compute_stream_percent(500, Some(1000), 1000, false), 50);
    assert_eq!(compute_stream_percent(1000, Some(1000), 1000, false), 99);
    assert_eq!(compute_stream_percent(1000, Some(1000), 1000, true), 100);
    let unknown_cl = compute_stream_percent(10_000_000, None, 200_000, false);
    assert!(unknown_cl <= 95);
    assert_eq!(compute_stream_percent(200_000, None, 200_000, true), 100);
}

#[test]
fn glossary_token_shield_preserves_terms() {
    assert!(SUPPORTED_LANGUAGES.len() >= 100);
    let glossary = vec![GlossaryEntry {
        source_term: "Qi Condensation".to_string(),
        target_term: "Qi Refinement".to_string(),
        case_sensitive: false,
    }];
    let (shielded, tokens) = apply_glossary_shields("He reached qi condensation stage.", &glossary);
    assert!(shielded.contains("[[KMT0]]"));
    let restored = restore_glossary_shields(&shielded, &tokens);
    assert_eq!(restored, "He reached Qi Refinement stage.");
}

#[test]
fn comic_translation_pipeline_and_border_crop_work() {
    // 64x64 white image with a dark 16x16 square inside representing a text stroke.
    let mut img = image::RgbaImage::from_pixel(64, 64, image::Rgba([255, 255, 255, 255]));
    for y in 24..40 {
        for x in 24..40 {
            img.put_pixel(x, y, image::Rgba([20, 20, 20, 255]));
        }
    }
    let mut png_bytes = Vec::new();
    img.write_to(&mut std::io::Cursor::new(&mut png_bytes), image::ImageFormat::Png)
        .unwrap();

    let crop = detect_border_crop(&png_bytes).expect("crop detected");
    assert!(crop.left > 0 && crop.top > 0);

    let result = run_comic_translation_pipeline(
        &png_bytes,
        &ComicTranslationConfig {
            target_language: "en".to_string(),
            include_osb_sfx: true,
            cleaning_only: false,
            font_pack: "Komika Hand".to_string(),
            external_server_url: None,
        },
    )
    .expect("pipeline succeeds");
    assert!(!result.rendered_png_bytes.is_empty());
    assert_eq!(result.stage_log.len(), 4);
}

#[test]
fn epub_cbz_and_encrypted_backup_roundtrip() {
    let epub = build_epub_bytes(
        "Test Novel",
        "YoMiTsu",
        &[EpubChapterInput {
            title: "Chapter 1".to_string(),
            paragraphs: vec!["Hello world.".to_string()],
        }],
    )
    .expect("epub built");
    assert!(epub.windows(8).any(|w| w == b"mimetype"));

    let cbz = build_cbz_bytes(&[("001.png".to_string(), vec![1, 2, 3])]).expect("cbz built");
    assert!(!cbz.is_empty());

    let key = generate_device_key();
    let payload = r#"{"tracked":["1042108416"]}"#;
    let enc = encrypt_backup(payload, &key).expect("encrypt ok");
    let dec = decrypt_backup(&enc, &key).expect("decrypt ok");
    assert_eq!(dec, payload);
    assert!(decrypt_backup(&enc, "wrong-key").is_err());
}

#[test]
fn semantic_detail_and_accordion_toc_extract_cleanly() {
    let html = r#"
    <html><head>
      <meta property="og:title" content="Night Without Borders"/>
      <meta property="og:image" content="//img.example.com/cover.jpg"/>
    </head><body>
      <nav><a href="/noise">Chapter 999 Noise</a></nav>
      <div class="book-info">
        <p class="book-summary">A journey beyond borders.</p>
        <div class="genres-content"><a href="/g/fantasy">Fantasy</a></div>
      </div>
      <details><summary>Volume 1</summary>
        <ul><li><a href="/ch/1">Chapter 1: Dawn</a></li></ul>
      </details>
      <div style="display:none"><a href="/ch/2">Chapter 2: Dusk</a></div>
    </body></html>
    "#;
    let detail = extract_semantic_detail(html, "https://example.com/book/1");
    assert_eq!(detail.title, "Night Without Borders");
    assert_eq!(detail.cover_url.as_deref(), Some("https://img.example.com/cover.jpg"));
    assert_eq!(detail.genres, vec!["Fantasy"]);

    let toc = extract_toc_chapters(html, "https://example.com/book/1");
    assert_eq!(toc.len(), 2);
    assert_eq!(toc[0].title, "Chapter 1: Dawn");
    assert_eq!(toc[1].title, "Chapter 2: Dusk");
}

#[test]
fn net_helpers_and_source_bundle_audit() {
    let cfg = NetConfig {
        image_proxy_template: Some("https://imgproxy.local/?u={url}".to_string()),
        ..Default::default()
    };
    assert!(apply_image_proxy("https://cdn.site/1.jpg", &cfg).starts_with("https://imgproxy.local/?u="));
    assert!(detect_challenge(403, "Checking your browser - Cloudflare"));
    assert!(!detect_challenge(200, "<html>Normal catalog page</html>"));

    let candidates = [
        Path::new("../assets/sources_bundle.json"),
        Path::new("../../yomitsu-parsers/sources_bundle.json"),
    ];
    for path in candidates {
        if path.exists() {
            let raw = fs::read_to_string(path).expect("bundle readable");
            let bundle = parse_sources_bundle(&raw).expect("bundle parses");
            assert!(bundle.source_count >= 240);
            assert_eq!(bundle.source_count, bundle.sources.len());
            for s in &bundle.sources {
                assert!(!s.id.is_empty());
                assert!(!s.world.is_empty());
                assert!(!s.mirrors.is_empty());
            }
            return;
        }
    }
    panic!("sources_bundle.json not found for source audit");
}
