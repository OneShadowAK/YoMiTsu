//! Media utilities:
//! - Strict integer percentage-only streaming progress (`0..=100`, NEVER KB/MB/speed strings)
//! - JPEG, PNG, WebP, GIF, and JPEG XL (`.jxl`) decoding via `jxl-oxide`
//! - Automatic whitespace / black border-cropping detection
//! - Native-thread `.cbz` and `.epub` archive builders (uncompressed `mimetype` first per spec)

use std::io::{Cursor, Write};

use image::{DynamicImage, GenericImageView};
use jxl_oxide::JxlImage;
use serde::{Deserialize, Serialize};
use zip::write::SimpleFileOptions;
use zip::{CompressionMethod, ZipWriter};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct CropBounds {
    pub left: u32,
    pub top: u32,
    pub width: u32,
    pub height: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EpubChapterInput {
    pub title: String,
    pub paragraphs: Vec<String>,
}

/// Computes a strict integer progress percentage (`0..=100`).
/// - When `content_length` is present: clamps `(bytes_received * 100 / content_length)` to `0..=99`
///   and snaps to `100` once `is_finished` is true.
/// - When `content_length` is absent: applies a smooth asymptotic curve capped at `95%` based on
///   `rolling_avg_bytes`, snapping to `100` at EOF.
pub fn compute_stream_percent(
    bytes_received: u64,
    content_length: Option<u64>,
    rolling_avg_bytes: u64,
    is_finished: bool,
) -> u8 {
    if is_finished {
        return 100;
    }
    if let Some(total) = content_length.filter(|&v| v > 0) {
        let pct = ((bytes_received.saturating_mul(100)) / total).min(99);
        return pct as u8;
    }
    let avg = rolling_avg_bytes.max(1);
    let ratio = bytes_received as f64 / avg as f64;
    let asymptotic = 95.0 * (1.0 - (-ratio * 1.4).exp());
    asymptotic.round().clamp(0.0, 95.0) as u8
}

/// Decodes standard raster images (JPEG/PNG/WebP/GIF) as well as JPEG XL (`.jxl`) bitstreams.
pub fn decode_image_any(bytes: &[u8]) -> Result<DynamicImage, String> {
    if bytes.starts_with(&[0xFF, 0x0A])
        || bytes.starts_with(&[0x00, 0x00, 0x00, 0x0C, 0x4A, 0x58, 0x4C, 0x20])
    {
        let jxl = JxlImage::builder()
            .read(Cursor::new(bytes))
            .map_err(|e| format!("JXL decode error: {e}"))?;
        let render = jxl
            .render_frame(0)
            .map_err(|e| format!("JXL render error: {e}"))?;
        let fb = render.image_all_channels();
        let w = fb.width() as u32;
        let h = fb.height() as u32;
        let buf = fb.buf();
        let mut rgba = Vec::with_capacity((w * h * 4) as usize);
        let ch = fb.channels();
        for idx in 0..(w * h) as usize {
            let base = idx * ch;
            let r = (buf.get(base).copied().unwrap_or(0.0).clamp(0.0, 1.0) * 255.0) as u8;
            let g = (buf.get(base + 1).copied().unwrap_or(r as f32 / 255.0).clamp(0.0, 1.0) * 255.0) as u8;
            let b = (buf.get(base + 2).copied().unwrap_or(r as f32 / 255.0).clamp(0.0, 1.0) * 255.0) as u8;
            let a = if ch >= 4 {
                (buf.get(base + 3).copied().unwrap_or(1.0).clamp(0.0, 1.0) * 255.0) as u8
            } else {
                255
            };
            rgba.extend_from_slice(&[r, g, b, a]);
        }
        let img = image::RgbaImage::from_raw(w, h, rgba)
            .ok_or_else(|| "Failed to construct RGBA image from JXL".to_string())?;
        return Ok(DynamicImage::ImageRgba8(img));
    }
    image::load_from_memory(bytes).map_err(|e| format!("Image decode error: {e}"))
}

/// Detects uniform white or black horizontal/vertical borders for automatic page cropping.
pub fn detect_border_crop(bytes: &[u8]) -> Option<CropBounds> {
    let img = decode_image_any(bytes).ok()?;
    let (w, h) = img.dimensions();
    if w < 16 || h < 16 {
        return None;
    }
    let is_uniform_bg = |x: u32, y: u32| -> bool {
        let p = img.get_pixel(x, y);
        let white = p[0] >= 242 && p[1] >= 242 && p[2] >= 242;
        let black = p[0] <= 14 && p[1] <= 14 && p[2] <= 14;
        white || black
    };

    let row_is_bg = |y: u32| (0..w).step_by(4).all(|x| is_uniform_bg(x, y));
    let col_is_bg = |x: u32| (0..h).step_by(4).all(|y| is_uniform_bg(x, y));

    let mut top = 0;
    while top < h / 3 && row_is_bg(top) {
        top += 1;
    }
    let mut bottom = h.saturating_sub(1);
    while bottom > h * 2 / 3 && row_is_bg(bottom) {
        bottom -= 1;
    }
    let mut left = 0;
    while left < w / 3 && col_is_bg(left) {
        left += 1;
    }
    let mut right = w.saturating_sub(1);
    while right > w * 2 / 3 && col_is_bg(right) {
        right -= 1;
    }

    let cw = right.saturating_sub(left) + 1;
    let ch = bottom.saturating_sub(top) + 1;
    if cw < 8 || ch < 8 {
        return None;
    }
    Some(CropBounds {
        left,
        top,
        width: cw,
        height: ch,
    })
}

/// Builds a `.cbz` archive containing ordered comic page images.
pub fn build_cbz_bytes(pages: &[(String, Vec<u8>)]) -> Result<Vec<u8>, String> {
    let mut out = Cursor::new(Vec::new());
    {
        let mut zip = ZipWriter::new(&mut out);
        let opts = SimpleFileOptions::default().compression_method(CompressionMethod::Stored);
        for (name, bytes) in pages {
            zip.start_file(name, opts).map_err(|e| e.to_string())?;
            zip.write_all(bytes).map_err(|e| e.to_string())?;
        }
        zip.finish().map_err(|e| e.to_string())?;
    }
    Ok(out.into_inner())
}

/// Builds a spec-compliant `.epub` archive with uncompressed `mimetype` as the first entry.
pub fn build_epub_bytes(
    title: &str,
    author: &str,
    chapters: &[EpubChapterInput],
) -> Result<Vec<u8>, String> {
    let esc = |s: &str| {
        s.replace('&', "&amp;")
            .replace('<', "&lt;")
            .replace('>', "&gt;")
            .replace('"', "&quot;")
    };
    let mut out = Cursor::new(Vec::new());
    {
        let mut zip = ZipWriter::new(&mut out);
        let stored = SimpleFileOptions::default().compression_method(CompressionMethod::Stored);
        let deflated = SimpleFileOptions::default().compression_method(CompressionMethod::Deflated);

        zip.start_file("mimetype", stored).map_err(|e| e.to_string())?;
        zip.write_all(b"application/epub+zip").map_err(|e| e.to_string())?;

        zip.start_file("META-INF/container.xml", deflated).map_err(|e| e.to_string())?;
        zip.write_all(
            br#"<?xml version="1.0" encoding="UTF-8"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>"#,
        )
        .map_err(|e| e.to_string())?;

        let mut manifest = String::new();
        let mut spine = String::new();
        for (i, ch) in chapters.iter().enumerate() {
            let id = format!("ch{}", i + 1);
            let href = format!("ch{}.xhtml", i + 1);
            manifest.push_str(&format!(
                r#"<item id="{id}" href="{href}" media-type="application/xhtml+xml"/>"#
            ));
            spine.push_str(&format!(r#"<itemref idref="{id}"/>"#));

            let body: String = ch
                .paragraphs
                .iter()
                .map(|p| format!("<p>{}</p>", esc(p)))
                .collect();
            let xhtml = format!(
                r#"<?xml version="1.0" encoding="UTF-8"?><html xmlns="http://www.w3.org/1999/xhtml"><head><title>{}</title></head><body><h1>{}</h1>{}</body></html>"#,
                esc(&ch.title),
                esc(&ch.title),
                body
            );
            zip.start_file(format!("OEBPS/{href}"), deflated).map_err(|e| e.to_string())?;
            zip.write_all(xhtml.as_bytes()).map_err(|e| e.to_string())?;
        }

        let opf = format!(
            r#"<?xml version="1.0" encoding="UTF-8"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="uid">urn:yomitsu:{}</dc:identifier><dc:title>{}</dc:title><dc:creator>{}</dc:creator><dc:language>en</dc:language></metadata><manifest>{}</manifest><spine>{}</spine></package>"#,
            esc(title),
            esc(title),
            esc(author),
            manifest,
            spine
        );
        zip.start_file("OEBPS/content.opf", deflated).map_err(|e| e.to_string())?;
        zip.write_all(opf.as_bytes()).map_err(|e| e.to_string())?;
        zip.finish().map_err(|e| e.to_string())?;
    }
    Ok(out.into_inner())
}
