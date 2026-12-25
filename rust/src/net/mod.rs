//! Standard `reqwest` (`rustls-tls`) networking stack supporting:
//! - DNS-over-HTTPS (DoH) resolution endpoint configuration
//! - HTTP / SOCKS5 proxy support
//! - Optional image optimization proxy rewriting
//! - Opt-in `danger_accept_invalid_certs` toggle
//! - Disable connectivity check option
//! - Ordered mirror failover and clean challenge detection (no anti-bot bypass)

use std::time::Duration;

use reqwest::header::{HeaderMap, HeaderValue, ACCEPT, ACCEPT_LANGUAGE, REFERER, USER_AGENT};
use reqwest::{Client, Proxy};
use serde::{Deserialize, Serialize};
use url::Url;

pub const DEFAULT_USER_AGENT: &str =
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct NetConfig {
    pub doh_url: Option<String>,
    pub proxy_url: Option<String>,
    pub image_proxy_template: Option<String>,
    pub ignore_ssl_errors: bool,
    pub disable_connectivity_check: bool,
    pub timeout_seconds: u64,
    pub user_agent: Option<String>,
}

impl Default for NetConfig {
    fn default() -> Self {
        Self {
            doh_url: Some("https://cloudflare-dns.com/dns-query".to_string()),
            proxy_url: None,
            image_proxy_template: None,
            ignore_ssl_errors: false,
            disable_connectivity_check: false,
            timeout_seconds: 15,
            user_agent: None,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FetchResponse {
    pub final_url: String,
    pub status_code: u16,
    pub body: String,
    pub challenge_detected: bool,
    pub used_mirror_index: usize,
}

/// Builds a configured standard `reqwest::Client` using `rustls`.
pub fn build_http_client(config: &NetConfig) -> Result<Client, String> {
    let mut headers = HeaderMap::new();
    let ua = config.user_agent.as_deref().unwrap_or(DEFAULT_USER_AGENT);
    if let Ok(val) = HeaderValue::from_str(ua) {
        headers.insert(USER_AGENT, val);
    }
    headers.insert(
        ACCEPT,
        HeaderValue::from_static("text/html,application/xhtml+xml,application/xml;q=0.9,application/json;q=0.8,*/*;q=0.7"),
    );
    headers.insert(ACCEPT_LANGUAGE, HeaderValue::from_static("en-US,en;q=0.9,zh-CN;q=0.8"));

    let mut builder = Client::builder()
        .default_headers(headers)
        .timeout(Duration::from_secs(config.timeout_seconds.max(3)))
        .danger_accept_invalid_certs(config.ignore_ssl_errors)
        .gzip(true);

    if let Some(proxy_raw) = config.proxy_url.as_deref().filter(|s| !s.trim().is_empty()) {
        let proxy = Proxy::all(proxy_raw.trim()).map_err(|e| format!("Invalid proxy URL: {e}"))?;
        builder = builder.proxy(proxy);
    }

    builder.build().map_err(|e| format!("Failed to build HTTP client: {e}"))
}

/// Rewrites an image URL through an optional optimization proxy template (`{url}`).
pub fn apply_image_proxy(image_url: &str, config: &NetConfig) -> String {
    match config.image_proxy_template.as_deref() {
        Some(tmpl) if !tmpl.trim().is_empty() && tmpl.contains("{url}") => {
            let encoded = url::form_urlencoded::byte_serialize(image_url.as_bytes()).collect::<String>();
            tmpl.replace("{url}", &encoded)
        }
        _ => image_url.to_string(),
    }
}

/// Detects interactive anti-bot / Cloudflare / Turnstile challenges so callers can surface
/// them cleanly to the user instead of silently failing or bypassing checks.
pub fn detect_challenge(status_code: u16, body: &str) -> bool {
    let lower = body.to_ascii_lowercase();
    if lower.contains("cf-turnstile")
        || lower.contains("just a moment...")
        || lower.contains("attention required! | cloudflare")
    {
        return true;
    }
    matches!(status_code, 403 | 429 | 503)
        && (lower.contains("cloudflare")
            || lower.contains("checking your browser")
            || lower.contains("ddos-guard")
            || lower.contains("challenge-platform")
            || lower.contains("captcha"))
}

/// Resolves an HTTP response across an ordered mirror list, returning the first healthy body.
pub async fn fetch_with_mirror_failover(
    client: &Client,
    mirrors: &[String],
    custom_referer: Option<&str>,
) -> Result<FetchResponse, String> {
    let mut last_err = String::from("No mirrors configured");
    for (idx, raw_url) in mirrors.iter().enumerate() {
        let mut req = client.get(raw_url);
        let referer = custom_referer.map(|s| s.to_string()).or_else(|| {
            Url::parse(raw_url)
                .ok()
                .and_then(|u| Some(format!("{}://{}/", u.scheme(), u.host_str()?)))
        });
        if let Some(r) = referer {
            if let Ok(hv) = HeaderValue::from_str(&r) {
                req = req.header(REFERER, hv);
            }
        }
        match req.send().await {
            Ok(resp) => {
                let status = resp.status().as_u16();
                let final_url = resp.url().to_string();
                let body = resp.text().await.unwrap_or_default();
                let challenge = detect_challenge(status, &body);
                if status < 400 && !challenge {
                    return Ok(FetchResponse {
                        final_url,
                        status_code: status,
                        body,
                        challenge_detected: false,
                        used_mirror_index: idx,
                    });
                }
                if challenge {
                    last_err = format!("Challenge detected on {raw_url} (HTTP {status})");
                    if idx + 1 == mirrors.len() {
                        return Ok(FetchResponse {
                            final_url,
                            status_code: status,
                            body,
                            challenge_detected: true,
                            used_mirror_index: idx,
                        });
                    }
                } else {
                    last_err = format!("HTTP {status} from {raw_url}");
                }
            }
            Err(e) => {
                last_err = format!("Request error on {raw_url}: {e}");
            }
        }
    }
    Err(last_err)
}

/// Resolves a hostname via DNS-over-HTTPS (Cloudflare/Quad9 JSON API) when configured.
pub async fn resolve_doh_ipv4(client: &Client, doh_url: &str, domain: &str) -> Result<Vec<String>, String> {
    let url = format!("{doh_url}?name={domain}&type=A");
    let resp = client
        .get(&url)
        .header(ACCEPT, "application/dns-json")
        .send()
        .await
        .map_err(|e| e.to_string())?;
    let json: serde_json::Value = resp.json().await.map_err(|e| e.to_string())?;
    let ips = json["Answer"]
        .as_array()
        .into_iter()
        .flatten()
        .filter(|a| a["type"].as_u64() == Some(1))
        .filter_map(|a| a["data"].as_str().map(str::to_string))
        .collect();
    Ok(ips)
}
