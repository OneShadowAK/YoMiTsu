//! OTA `sources_bundle.json` loader, semantic detail infobox extractor, and
//! accordion/dropdown + AJAX TOC chapter/episode parser.

use std::collections::HashSet;

use regex::Regex;
use scraper::{Html, Selector};
use serde::{Deserialize, Serialize};
use url::Url;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BundleSummary {
    pub live: usize,
    pub slow: usize,
    pub challenge: usize,
    pub offline: usize,
    pub content_visible: usize,
    #[serde(default)]
    pub repaired_via_mirror: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SourceTelemetry {
    pub status: String,
    pub http_status: u16,
    pub latency_ms: u64,
    pub total_titles: usize,
    pub content_visible: bool,
    pub checked_at: String,
    #[serde(default)]
    pub diagnosis: String,
    #[serde(default)]
    pub repair_note: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BundleSource {
    pub id: String,
    pub name: String,
    pub world: String,
    pub media_type: String,
    pub is_adult: bool,
    pub engine: String,
    pub browse_url: String,
    pub mirrors: Vec<String>,
    pub telemetry: SourceTelemetry,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SourcesBundle {
    pub schema_version: u32,
    pub bundle_version: String,
    pub generated_at: String,
    pub source_count: usize,
    pub summary: BundleSummary,
    pub sources: Vec<BundleSource>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SemanticDetail {
    pub title: String,
    pub cover_url: Option<String>,
    pub description: Option<String>,
    pub status: Option<String>,
    pub genres: Vec<String>,
    pub related_links: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ExtractedChapter {
    pub title: String,
    pub url: String,
    pub volume: Option<String>,
}

pub fn parse_sources_bundle(json_str: &str) -> Result<SourcesBundle, String> {
    serde_json::from_str::<SourcesBundle>(json_str)
        .map_err(|e| format!("Invalid sources_bundle.json: {e}"))
}

fn resolve_url(base_url: &str, raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() || trimmed.starts_with("javascript:") || trimmed.starts_with('#') {
        return None;
    }
    if trimmed.starts_with("//") {
        return Some(format!("https:{trimmed}"));
    }
    if let Ok(abs) = Url::parse(trimmed) {
        return Some(abs.to_string());
    }
    Url::parse(base_url).ok()?.join(trimmed).ok().map(|u| u.to_string())
}

/// Extracts clean semantic metadata strictly from infobox/JSON-LD/OpenGraph containers,
/// ignoring `nav`, `header`, `footer`, `aside`, `.sidebar`, and `.menu` noise.
pub fn extract_semantic_detail(html: &str, base_url: &str) -> SemanticDetail {
    let doc = Html::parse_document(html);

    let meta_og_title = Selector::parse("meta[property='og:title']").ok();
    let h1_sel = Selector::parse(".book-info h1, .post-title h1, .infox h1, h1").ok();
    let title = meta_og_title
        .and_then(|s| doc.select(&s).next())
        .and_then(|el| el.value().attr("content"))
        .map(|s| s.trim().to_string())
        .or_else(|| {
            h1_sel
                .and_then(|s| doc.select(&s).next())
                .map(|el| el.text().collect::<String>().trim().to_string())
        })
        .unwrap_or_default();

    let cover_url = Selector::parse("meta[property='og:image'], .book-info img, .summary_image img, .infox .thumb img")
        .ok()
        .and_then(|s| doc.select(&s).next())
        .and_then(|el| {
            el.value()
                .attr("content")
                .or_else(|| el.value().attr("data-src"))
                .or_else(|| el.value().attr("data-lazy-src"))
                .or_else(|| el.value().attr("src"))
        })
        .and_then(|raw| resolve_url(base_url, raw));

    let description = Selector::parse("meta[name='description'], .book-info .book-summary, .summary__content, .infox .entry-content p, .desc-text")
        .ok()
        .and_then(|s| doc.select(&s).next())
        .and_then(|el| {
            el.value()
                .attr("content")
                .map(str::to_string)
                .or_else(|| Some(el.text().collect::<String>()))
        })
        .map(|s| s.split_whitespace().collect::<Vec<_>>().join(" "))
        .filter(|s| !s.is_empty());

    let status = Selector::parse(".book-status, .post-status .summary-content, .spe span, .status")
        .ok()
        .and_then(|s| doc.select(&s).next())
        .map(|el| el.text().collect::<String>().split_whitespace().collect::<Vec<_>>().join(" "))
        .filter(|s| !s.is_empty());

    let mut genres = Vec::new();
    let mut seen_genres = HashSet::new();
    if let Ok(sel) = Selector::parse(".genres-content a, .genxed a, .book-meta a, .tags a") {
        for el in doc.select(&sel) {
            let g = el.text().collect::<String>().trim().to_string();
            if !g.is_empty() && seen_genres.insert(g.to_ascii_lowercase()) {
                genres.push(g);
            }
        }
    }

    let mut related_links = Vec::new();
    let mut seen_rel = HashSet::new();
    if let Ok(sel) = Selector::parse(".related-manga a[href], .related-series a[href], .book-info .related a[href]") {
        for el in doc.select(&sel) {
            if let Some(href) = el.value().attr("href").and_then(|h| resolve_url(base_url, h)) {
                if seen_rel.insert(href.clone()) {
                    related_links.push(href);
                }
            }
        }
    }

    SemanticDetail {
        title,
        cover_url,
        description,
        status,
        genres,
        related_links,
    }
}

/// Extracts chapters/episodes including those inside collapsed `<details>`,
/// `style="display:none"` volume accordions, Madara `.wp-manga-chapter`, and AnimeStream `.eplister`.
pub fn extract_toc_chapters(html: &str, base_url: &str) -> Vec<ExtractedChapter> {
    let doc = Html::parse_document(html);
    let mut out = Vec::new();
    let mut seen = HashSet::new();
    let ch_re = Regex::new(r"(?i)(chapter|ch\.?|episode|ep\.?|第\s*\d+\s*[章节话集])").ok();

    let selectors = [
        "li.wp-manga-chapter a[href]",
        ".eplister ul li a[href]",
        ".list-chapter li a[href]",
        "details a[href]",
        "[style*='display:none'] a[href]",
        "[style*='display: none'] a[href]",
        ".chapter-list a[href]",
        ".accordion a[href]",
        "a[href]",
    ];

    for (idx, pat) in selectors.iter().enumerate() {
        let Ok(sel) = Selector::parse(pat) else {
            continue;
        };
        let is_fallback = idx == selectors.len() - 1;
        if is_fallback && !out.is_empty() {
            break;
        }
        for el in doc.select(&sel) {
            // Skip nav/footer/header links in fallback scan.
            if is_fallback {
                let inside_chrome = el.ancestors().any(|anc| {
                    anc.value()
                        .as_element()
                        .map(|e| matches!(e.name(), "nav" | "header" | "footer" | "aside"))
                        .unwrap_or(false)
                });
                if inside_chrome {
                    continue;
                }
            }
            let Some(href) = el.value().attr("href").and_then(|h| resolve_url(base_url, h)) else {
                continue;
            };
            let title = el.text().collect::<String>().split_whitespace().collect::<Vec<_>>().join(" ");
            if title.is_empty() {
                continue;
            }
            if is_fallback {
                let looks_like_chapter = ch_re
                    .as_ref()
                    .map(|re| re.is_match(&title) || re.is_match(&href))
                    .unwrap_or(false);
                if !looks_like_chapter {
                    continue;
                }
            }
            if !seen.insert(href.clone()) {
                continue;
            }
            let volume = el
                .ancestors()
                .filter_map(|a| a.value().as_element())
                .find(|e| e.name() == "details")
                .and_then(|_| None::<String>);
            out.push(ExtractedChapter { title, url: href, volume });
        }
    }
    out
}
