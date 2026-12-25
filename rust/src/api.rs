//! Public API surface exposed to Dart via `flutter_rust_bridge` (`^2.13.0`)
//! and thin C-ABI JSON helpers for direct dynamic-library fallback.

use std::ffi::{CStr, CString};
use std::os::raw::c_char;

use serde::{Deserialize, Serialize};

use crate::adblock::{AdblockCheckResult, AdblockEngine, ShieldsLevel};
use crate::crypto_sync::{decrypt_backup, encrypt_backup, generate_device_key};
use crate::media::{
    build_cbz_bytes, build_epub_bytes, compute_stream_percent, detect_border_crop, CropBounds,
    EpubChapterInput,
};
use crate::net::{detect_challenge, NetConfig};
use crate::scraper::{extract_semantic_detail, extract_toc_chapters, parse_sources_bundle};
use crate::translator::{
    apply_glossary_shields, restore_glossary_shields, run_comic_translation_pipeline,
    ComicTranslationConfig, ComicTranslationPageResult, GlossaryEntry, SUPPORTED_LANGUAGES,
};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CoreCapabilities {
    pub version: String,
    pub adblock_rust: bool,
    pub jxl_oxide: bool,
    pub chacha20poly1305: bool,
    pub supported_languages: usize,
    pub media_worlds: Vec<String>,
}

pub fn get_core_capabilities() -> CoreCapabilities {
    CoreCapabilities {
        version: env!("CARGO_PKG_VERSION").to_string(),
        adblock_rust: true,
        jxl_oxide: true,
        chacha20poly1305: true,
        supported_languages: SUPPORTED_LANGUAGES.len(),
        media_worlds: vec![
            "yomitsu_one_novel".to_string(),
            "novel".to_string(),
            "comic".to_string(),
            "anime".to_string(),
            "donghua".to_string(),
            "drama".to_string(),
        ],
    }
}

pub fn check_adblock_url(
    url: String,
    source_url: String,
    request_type: String,
    level: ShieldsLevel,
    custom_rules: Vec<String>,
) -> AdblockCheckResult {
    let mut engine = AdblockEngine::with_default_lists(&custom_rules);
    engine.check_request(&url, &source_url, &request_type, level)
}

pub fn export_wk_content_rule_list(custom_rules: Vec<String>) -> String {
    let engine = AdblockEngine::with_default_lists(&custom_rules);
    engine.export_wk_content_rule_list_json()
}

pub fn compute_image_progress_percent(
    bytes_received: u64,
    content_length: Option<u64>,
    rolling_avg_bytes: u64,
    is_finished: bool,
) -> u8 {
    compute_stream_percent(bytes_received, content_length, rolling_avg_bytes, is_finished)
}

pub fn detect_image_crop_bounds(bytes: Vec<u8>) -> Option<CropBounds> {
    detect_border_crop(&bytes)
}

pub fn create_device_key() -> String {
    generate_device_key()
}

pub fn seal_encrypted_backup(plaintext_json: String, device_key_hex: String) -> Result<String, String> {
    encrypt_backup(&plaintext_json, &device_key_hex)
}

pub fn open_encrypted_backup(ciphertext_b64: String, device_key_hex: String) -> Result<String, String> {
    decrypt_backup(&ciphertext_b64, &device_key_hex)
}

pub fn translate_glossary_protect(text: String, glossary: Vec<GlossaryEntry>) -> (String, Vec<(String, String)>) {
    apply_glossary_shields(&text, &glossary)
}

pub fn translate_glossary_restore(text: String, tokens: Vec<(String, String)>) -> String {
    restore_glossary_shields(&text, &tokens)
}

pub fn translate_comic_page_local(
    image_bytes: Vec<u8>,
    config: ComicTranslationConfig,
) -> Result<ComicTranslationPageResult, String> {
    run_comic_translation_pipeline(&image_bytes, &config)
}

pub fn build_epub_archive(
    title: String,
    author: String,
    chapters: Vec<EpubChapterInput>,
) -> Result<Vec<u8>, String> {
    build_epub_bytes(&title, &author, &chapters)
}

pub fn build_cbz_archive(pages: Vec<(String, Vec<u8>)>) -> Result<Vec<u8>, String> {
    build_cbz_bytes(&pages)
}

pub fn parse_bundle_summary(bundle_json: String) -> Result<String, String> {
    let bundle = parse_sources_bundle(&bundle_json)?;
    serde_json::to_string(&bundle.summary).map_err(|e| e.to_string())
}

pub fn parse_detail_json(html: String, base_url: String) -> Result<String, String> {
    let detail = extract_semantic_detail(&html, &base_url);
    serde_json::to_string(&detail).map_err(|e| e.to_string())
}

pub fn parse_toc_json(html: String, base_url: String) -> Result<String, String> {
    let toc = extract_toc_chapters(&html, &base_url);
    serde_json::to_string(&toc).map_err(|e| e.to_string())
}

pub fn check_http_challenge(status_code: u16, body: String) -> bool {
    detect_challenge(status_code, &body)
}

pub fn validate_net_config(config_json: String) -> Result<NetConfig, String> {
    serde_json::from_str(&config_json).map_err(|e| e.to_string())
}

/// C-ABI entry point returning a heap-allocated JSON string describing core capabilities.
/// Callers must release the returned pointer using [`yomitsu_free_string`].
#[no_mangle]
pub extern "C" fn yomitsu_capabilities_json() -> *mut c_char {
    let json = serde_json::to_string(&get_core_capabilities()).unwrap_or_else(|_| "{}".to_string());
    CString::new(json).map(|s| s.into_raw()).unwrap_or(std::ptr::null_mut())
}

/// C-ABI percentage-only progress helper (never returns byte strings).
#[no_mangle]
pub extern "C" fn yomitsu_stream_percent(
    bytes_received: u64,
    content_length: u64,
    rolling_avg_bytes: u64,
    is_finished: bool,
) -> u8 {
    let cl = if content_length == 0 { None } else { Some(content_length) };
    compute_stream_percent(bytes_received, cl, rolling_avg_bytes, is_finished)
}

/// Releases a C string previously returned by `yomitsu_*`.
///
/// # Safety
/// `ptr` must be null or a valid pointer returned by `CString::into_raw` from this crate.
#[no_mangle]
pub unsafe extern "C" fn yomitsu_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        let _ = unsafe { CString::from_raw(ptr) };
    }
}

/// C-ABI challenge detector wrapper.
///
/// # Safety
/// `body_ptr` must be null or a valid NUL-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn yomitsu_detect_challenge(status_code: u16, body_ptr: *const c_char) -> bool {
    if body_ptr.is_null() {
        return detect_challenge(status_code, "");
    }
    let body = unsafe { CStr::from_ptr(body_ptr) }.to_string_lossy();
    detect_challenge(status_code, &body)
}
