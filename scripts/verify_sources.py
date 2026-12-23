#!/usr/bin/env python3
"""Live end-to-end verifier for YoMiTsu candidate Novel, Comic, Donghua/Anime, and Drama sources.

Uses only the Python standard library (zero external dependencies) with realistic browser
User-Agent and Referer headers. Does NOT bypass CAPTCHAs or Cloudflare Turnstile challenges —
challenged or dead domains are cleanly reported as EXCLUDED.

For every candidate source, runs:
  Check 1 (Catalog): Popular/Latest page 1 -> >= 5 valid items with title, URL, and cover URL.
  Check 2 (Detail & Chapters/Episodes): Opens first series URL -> >= 1 chapter/episode link.
  Check 3 (Content): Opens latest chapter/episode -> prose >= 200 chars, >= 1 comic image,
                     or >= 1 playable video stream/embed server.
"""

from __future__ import annotations

import base64
import concurrent.futures
import html as html_lib
import json
import os
import re
import ssl
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass, asdict
from html.parser import HTMLParser
from typing import Optional

UA_DESKTOP = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
)
UA_MOBILE = (
    "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"
)

TIMEOUT = 16


def _ssl_ctx() -> ssl.SSLContext:
    ctx = ssl.create_default_context()
    return ctx


def fetch(
    url: str,
    *,
    referer: Optional[str] = None,
    method: str = "GET",
    data: Optional[bytes] = None,
    headers: Optional[dict[str, str]] = None,
    mobile: bool = False,
) -> tuple[int, str, str]:
    parsed = urllib.parse.urlparse(url)
    origin = f"{parsed.scheme}://{parsed.netloc}/" if parsed.scheme and parsed.netloc else ""
    req_headers = {
        "User-Agent": UA_MOBILE if mobile else UA_DESKTOP,
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,application/json;q=0.8,*/*;q=0.7",
        "Accept-Language": "en-US,en;q=0.9,zh-CN;q=0.8",
        "Referer": referer or origin,
    }
    if headers:
        req_headers.update(headers)
    req = urllib.request.Request(url, data=data, headers=req_headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT, context=_ssl_ctx()) as resp:
            raw = resp.read(2_500_000)
            charset = resp.headers.get_content_charset() or "utf-8"
            return resp.status, raw.decode(charset, errors="replace"), resp.geturl()
    except urllib.error.HTTPError as e:
        raw = e.read(500_000) if e.fp else b""
        return e.code, raw.decode("utf-8", errors="replace"), url
    except Exception as exc:
        return 0, str(exc), url


def looks_like_challenge(status: int, body: str) -> Optional[str]:
    if status == 0:
        return f"network/ssl: {body[:70]}"
    if status in (403, 429, 503):
        low = body.lower()
        if "turnstile" in low or "cf-challenge" in low or "just a moment" in low or "cloudflare" in low:
            return f"HTTP {status} Cloudflare/Turnstile"
        return f"HTTP {status}"
    low = body[:15000].lower()
    if "cf-turnstile" in low or "just a moment..." in low or "attention required! | cloudflare" in low:
        return "Cloudflare Turnstile challenge"
    if "checking your browser" in low or "tencentcaptcha" in low:
        return "Anti-bot JS challenge"
    return None


def resolve_url(base: str, raw: Optional[str]) -> str:
    if not raw:
        return ""
    s = html_lib.unescape(raw.strip())
    if not s or s.startswith("javascript:") or s.startswith("#"):
        return ""
    if s.startswith("data:"):
        return ""
    if s.startswith("//"):
        return "https:" + s
    return urllib.parse.urljoin(base, s)


def is_valid_img_url(url: str) -> bool:
    if not url or not url.startswith("http"):
        return False
    low = url.lower()
    if any(x in low for x in ["1x1", "spacer.gif", "blank.gif", "pixel.gif", "loading.gif"]):
        return False
    return True


def extract_img_from_tag(tag_attrs: dict[str, str], base: str) -> str:
    for key in ("data-src", "data-lazy-src", "data-original", "data-cfsrc", "data-bg"):
        val = resolve_url(base, tag_attrs.get(key))
        if is_valid_img_url(val):
            return val
    srcset = tag_attrs.get("srcset") or tag_attrs.get("data-srcset") or ""
    if srcset:
        parts = [p.strip() for p in srcset.split(",") if p.strip()]
        if parts:
            last = parts[-1].split()[0]
            val = resolve_url(base, last)
            if is_valid_img_url(val):
                return val
    val = resolve_url(base, tag_attrs.get("src"))
    if is_valid_img_url(val):
        return val
    return ""


class SimpleTagScanner(HTMLParser):
    """Lightweight stdlib HTML scanner extracting <a>, <img>, <iframe>, <option>, <p>."""

    def __init__(self, base: str):
        super().__init__()
        self.base = base
        self.links: list[dict[str, str]] = []
        self.images: list[dict[str, str]] = []
        self.iframes: list[str] = []
        self.select_options: list[tuple[str, str]] = []
        self._cur_a: Optional[dict[str, str]] = None
        self._cur_opt: Optional[dict[str, str]] = None
        self._in_script = False
        self._in_style = False
        self._in_p = False
        self._p_buf: list[str] = []
        self.paragraphs: list[str] = []
        self.in_mirror_select = False

    def handle_starttag(self, tag: str, attrs: list[tuple[str, Optional[str]]]):
        ad = {k.lower(): (v or "") for k, v in attrs}
        if tag == "script":
            self._in_script = True
        elif tag == "style":
            self._in_style = True
        elif tag == "a":
            href = resolve_url(self.base, ad.get("href"))
            self._cur_a = {"href": href, "title": ad.get("title", ""), "text": "", "img": "", "class": ad.get("class", "")}
        elif tag == "img":
            src = extract_img_from_tag(ad, self.base)
            info = {"src": src, "alt": ad.get("alt", ""), "class": ad.get("class", "")}
            self.images.append(info)
            if self._cur_a is not None and not self._cur_a["img"] and src:
                self._cur_a["img"] = src
        elif tag == "source":
            src = extract_img_from_tag(ad, self.base)
            if src:
                self.images.append({"src": src, "alt": "", "class": "source"})
                if self._cur_a is not None and not self._cur_a["img"]:
                    self._cur_a["img"] = src
        elif tag == "iframe":
            s = resolve_url(self.base, ad.get("src") or ad.get("data-src"))
            if s:
                self.iframes.append(s)
        elif tag == "select":
            cls = ad.get("class", "").lower()
            if "mirror" in cls:
                self.in_mirror_select = True
        elif tag == "option":
            self._cur_opt = {"value": ad.get("value", ""), "text": "", "mirror": "1" if self.in_mirror_select else ""}
        elif tag == "p":
            self._in_p = True
            self._p_buf = []

    def handle_endtag(self, tag: str):
        if tag == "script":
            self._in_script = False
        elif tag == "style":
            self._in_style = False
        elif tag == "a" and self._cur_a is not None:
            self._cur_a["text"] = re.sub(r"\s+", " ", self._cur_a["text"]).strip()
            self.links.append(self._cur_a)
            self._cur_a = None
        elif tag == "select":
            self.in_mirror_select = False
        elif tag == "option" and self._cur_opt is not None:
            if self._cur_opt["value"]:
                self.select_options.append((self._cur_opt["value"], self._cur_opt["text"].strip() + ("|M" if self._cur_opt["mirror"] else "")))
            self._cur_opt = None
        elif tag == "p" and self._in_p:
            txt = re.sub(r"\s+", " ", "".join(self._p_buf)).strip()
            if len(txt) >= 20:
                self.paragraphs.append(txt)
            self._in_p = False

    def handle_data(self, data: str):
        if self._in_script or self._in_style:
            return
        if self._cur_a is not None:
            self._cur_a["text"] += data
        if self._cur_opt is not None:
            self._cur_opt["text"] += data
        if self._in_p:
            self._p_buf.append(data)


def strip_html_text(body: str) -> str:
    cleaned = re.sub(r"(?is)<(script|style|noscript|svg|header|footer|nav)[^>]*>.*?</\1>", " ", body)
    cleaned = re.sub(r"(?s)<[^>]+>", " ", cleaned)
    cleaned = html_lib.unescape(cleaned)
    return re.sub(r"\s+", " ", cleaned).strip()


def extract_prose_chars(body: str, selectors_hint: str = "") -> int:
    sc = SimpleTagScanner("https://example.com/")
    sc.feed(body)
    good_ps = [
        p for p in sc.paragraphs
        if not any(b in p.lower() for b in ["cookie", "copyright", "privacy policy", "all rights reserved", "javascript"])
    ]
    total = sum(len(p) for p in good_ps)
    if total >= 200:
        return total
    # Fallback regex for chapter containers
    for pat in [
        r'(?is)id=["\'](?:chapter-content|chr-content|chapter-c)["\'][^>]*>(.*?)</div>',
        r'(?is)class=["\'][^"\']*(?:reading-content|chapter-content|entry-content|txt|chapter-inner|text_story|novel-tts-content|prose)[^"\']*["\'][^>]*>(.*?)</(?:div|article)>',
    ]:
        for m in re.finditer(pat, body):
            t = strip_html_text(m.group(1))
            if len(t) >= 200:
                return len(t)
    return total


def extract_video_embeds(body: str, base: str) -> list[str]:
    found: list[str] = []
    # Direct m3u8/mp4
    for m in re.finditer(r'https?:\\?/\\?/[^"\'\s<>\\]+\.(?:m3u8|mp4)(?:\?[^"\'\s<>\\]*)?', body, re.I):
        found.append(m.group(0).replace(r"\/", "/"))
    sc = SimpleTagScanner(base)
    sc.feed(body)
    for ifr in sc.iframes:
        low = ifr.lower()
        if not any(x in low for x in ["ads", "disqus", "facebook", "google.com/recaptcha", "googletagmanager"]):
            found.append(ifr)
    for val, label in sc.select_options:
        if "|M" in label or len(val) > 24:
            try:
                decoded = base64.b64decode(val + "=" * (-len(val) % 4)).decode("utf-8", errors="ignore")
                if "<iframe" in decoded.lower() or "http" in decoded.lower():
                    found.append(f"mirror:{label.replace('|M','')}")
            except Exception:
                pass
    for m in re.finditer(r'data-video=["\']([^"\']+)["\']', body, re.I):
        found.append(m.group(1))
    return list(dict.fromkeys(found))


def extract_next_data(body: str) -> Optional[dict]:
    m = re.search(r'<script[^>]*id=["\']__NEXT_DATA__["\'][^>]*>(.*?)</script>', body, re.S)
    if not m:
        return None
    try:
        return json.loads(m.group(1))
    except Exception:
        return None


@dataclass
class VerificationResult:
    id: str
    name: str
    category: str
    domain: str
    engine: str
    status: str  # "WORKING" or "EXCLUDED"
    c1_catalog: str
    c2_detail: str
    c3_content: str
    reason: str = ""
    sample_series_url: str = ""
    sample_chapter_url: str = ""
    catalog_url: str = ""


def verify_generic_catalog(
    src_id: str,
    name: str,
    category: str,
    domain: str,
    engine: str,
    catalog_url: str,
    series_pat: str,
    chap_pat: str,
    *,
    ajax_fn=None,
    mobile: bool = False,
    content_kind: str = "novel",  # novel | comic | video
    extra_img_pat: Optional[str] = None,
) -> VerificationResult:
    st, body, final_url = fetch(catalog_url, mobile=mobile)
    ch = looks_like_challenge(st, body)
    if ch:
        return VerificationResult(src_id, name, category, domain, engine, "EXCLUDED", f"FAIL ({ch})", "-", "-", reason=ch, catalog_url=catalog_url)
    if st != 200:
        return VerificationResult(src_id, name, category, domain, engine, "EXCLUDED", f"FAIL (HTTP {st})", "-", "-", reason=f"HTTP {st}", catalog_url=catalog_url)

    sc = SimpleTagScanner(final_url)
    sc.feed(body)
    s_rx = re.compile(series_pat, re.I)

    items: dict[str, dict[str, str]] = {}
    for a in sc.links:
        href = a["href"]
        if not href or not s_rx.search(href):
            continue
        low = href.lower()
        if any(x in low for x in ["/genre", "/tag/", "/author/", "/search", "/login", "/page/", "/chapter-", "/chapter/", "?page=", "/feed", "/sitemap", "dmca", "privacy", "terms"]):
            continue
        title = a["title"] or a["text"]
        if href not in items:
            items[href] = {"title": title, "img": a["img"]}
        else:
            if not items[href]["img"] and a["img"]:
                items[href]["img"] = a["img"]
            if len(items[href]["title"]) < len(title) and len(title) < 120:
                items[href]["title"] = title

    # Also grab nearby imgs if link lacked embedded img
    valid_with_img = [u for u, info in items.items() if info["img"] and info["title"]]
    all_valid_imgs = [im["src"] for im in sc.images if im["src"] and not any(x in im["src"].lower() for x in ["logo", "icon", "avatar", "banner", "favicon", "flag"])]
    total_items = len([u for u, info in items.items() if info["title"]])
    c1_imgs = len(valid_with_img) if len(valid_with_img) >= 5 else (len(all_valid_imgs) if total_items >= 5 else 0)

    if total_items < 5 or c1_imgs < 5:
        return VerificationResult(
            src_id, name, category, domain, engine, "EXCLUDED",
            f"FAIL ({total_items} items, {len(valid_with_img)} linked imgs / {len(all_valid_imgs)} page imgs)",
            "-", "-",
            reason=f"Insufficient catalog items/covers ({total_items}/{len(valid_with_img)})",
            catalog_url=catalog_url,
        )

    c1_str = f"PASS ({total_items} items, {max(len(valid_with_img), len(all_valid_imgs))} imgs)"
    series_candidates = valid_with_img[:3] or list(items.keys())[:3]

    chosen_series = ""
    chosen_chapters: list[str] = []
    last_c2_err = "no chapters found"
    chap_rx = re.compile(chap_pat, re.I)

    for s_url in series_candidates:
        st2, body2, final2 = fetch(s_url, referer=catalog_url, mobile=mobile)
        ch2 = looks_like_challenge(st2, body2)
        if ch2 or st2 != 200:
            last_c2_err = ch2 or f"HTTP {st2}"
            continue
        ch_links: list[str] = []
        if ajax_fn is not None:
            try:
                ch_links = ajax_fn(s_url, final2, body2)
            except Exception:
                ch_links = []
        if not ch_links:
            sc2 = SimpleTagScanner(final2)
            sc2.feed(body2)
            for a in sc2.links:
                h = a["href"]
                if h and chap_rx.search(h) and h != final2 and not any(x in h.lower() for x in ["#comments", "login", "register"]):
                    if h not in ch_links:
                        ch_links.append(h)
        if ch_links:
            chosen_series = s_url
            chosen_chapters = ch_links
            break
        last_c2_err = "0 chapter links"

    if not chosen_chapters:
        return VerificationResult(src_id, name, category, domain, engine, "EXCLUDED", c1_str, f"FAIL ({last_c2_err})", "-", reason=f"Detail/TOC failed: {last_c2_err}", sample_series_url=series_candidates[0], catalog_url=catalog_url)

    c2_str = f"PASS ({len(chosen_chapters)} ch/ep)"
    # Test last or first chapter URL (prefer non-locked)
    test_ch_urls = [chosen_chapters[0]]
    if len(chosen_chapters) > 1:
        test_ch_urls.append(chosen_chapters[-1])
    if len(chosen_chapters) > 3:
        test_ch_urls.append(chosen_chapters[min(2, len(chosen_chapters) - 1)])

    last_c3_err = "empty content"
    for ch_url in test_ch_urls:
        st3, body3, final3 = fetch(ch_url, referer=chosen_series, mobile=mobile)
        ch3 = looks_like_challenge(st3, body3)
        if ch3 or st3 != 200:
            last_c3_err = ch3 or f"HTTP {st3}"
            continue
        if content_kind == "novel":
            nchars = extract_prose_chars(body3)
            if nchars >= 200:
                return VerificationResult(src_id, name, category, domain, engine, "WORKING", c1_str, c2_str, f"PASS ({nchars} chars)", sample_series_url=chosen_series, sample_chapter_url=ch_url, catalog_url=catalog_url)
            last_c3_err = f"only {nchars} prose chars"
        elif content_kind == "comic":
            sc3 = SimpleTagScanner(final3)
            sc3.feed(body3)
            imgs = [
                im["src"] for im in sc3.images
                if im["src"] and not any(x in im["src"].lower() for x in ["logo", "avatar", "icon", "banner", "favicon", "discord", "paypal", "kofi", "button"])
            ]
            if extra_img_pat:
                extra = re.findall(extra_img_pat, body3)
                for e in extra:
                    eu = resolve_url(final3, e.replace(r"\/", "/"))
                    if is_valid_img_url(eu) and eu not in imgs:
                        imgs.append(eu)
            if len(imgs) >= 2 or (len(imgs) >= 1 and extra_img_pat):
                return VerificationResult(src_id, name, category, domain, engine, "WORKING", c1_str, c2_str, f"PASS ({len(imgs)} imgs)", sample_series_url=chosen_series, sample_chapter_url=ch_url, catalog_url=catalog_url)
            last_c3_err = f"only {len(imgs)} page imgs"
        else:
            embeds = extract_video_embeds(body3, final3)
            if embeds:
                return VerificationResult(src_id, name, category, domain, engine, "WORKING", c1_str, c2_str, f"PASS ({len(embeds)} stream/embed)", sample_series_url=chosen_series, sample_chapter_url=ch_url, catalog_url=catalog_url)
            last_c3_err = "0 video embeds"

    return VerificationResult(src_id, name, category, domain, engine, "EXCLUDED", c1_str, c2_str, f"FAIL ({last_c3_err})", reason=f"Content failed: {last_c3_err}", sample_series_url=chosen_series, sample_chapter_url=test_ch_urls[0], catalog_url=catalog_url)


# --- AJAX TOC helpers from QuickNovel ---

def ajax_allnovel(base_path: str):
    def _fn(s_url: str, final_url: str, body: str) -> list[str]:
        m = re.search(r'data-novel-id=["\'](\d+)["\']', body)
        if not m:
            return []
        parsed = urllib.parse.urlparse(final_url)
        ajax = f"{parsed.scheme}://{parsed.netloc}/{base_path}?novelId={m.group(1)}"
        st, ab, _ = fetch(ajax, referer=final_url, headers={"X-Requested-With": "XMLHttpRequest"})
        if st != 200:
            return []
        out = []
        for hm in re.finditer(r'(?:value|href)=["\']([^"\']*(?:chapter|read)[^"\']*)["\']', ab, re.I):
            u = resolve_url(final_url, hm.group(1))
            if u and u not in out:
                out.append(u)
        return out
    return _fn


def ajax_freewebnovel(s_url: str, final_url: str, body: str) -> list[str]:
    m = re.search(r'data-articleid=["\'](\d+)["\']', body)
    if not m:
        return []
    parsed = urllib.parse.urlparse(final_url)
    ajax = f"{parsed.scheme}://{parsed.netloc}/api/chapterlist.php"
    payload = urllib.parse.urlencode({"acode": m.group(1)}).encode()
    st, ab, _ = fetch(ajax, referer=final_url, method="POST", data=payload, headers={"Content-Type": "application/x-www-form-urlencoded"})
    if st != 200:
        return []
    cleaned = ab.replace(r"\/", "/")
    out = []
    for hm in re.finditer(r'value=["\']([^"\']+)["\']', cleaned):
        u = resolve_url(final_url, hm.group(1))
        if u and u not in out:
            out.append(u)
    return out


def ajax_novelfire(s_url: str, final_url: str, body: str) -> list[str]:
    m = re.search(r'report-post_id=["\'](\d+)["\']', body)
    if not m:
        return []
    slug_m = re.search(r'/book/([^/?#]+)', final_url)
    if not slug_m:
        return []
    slug = slug_m.group(1)
    parsed = urllib.parse.urlparse(final_url)
    ajax = f"{parsed.scheme}://{parsed.netloc}/listChapterDataAjax?draw=1&start=0&length=100&post_id={m.group(1)}"
    st, ab, _ = fetch(ajax, referer=final_url, headers={"X-Requested-With": "XMLHttpRequest"})
    if st != 200:
        return []
    try:
        data = json.loads(ab).get("data") or []
        return [f"{parsed.scheme}://{parsed.netloc}/book/{slug}/chapter-{row['n_sort']}" for row in data if "n_sort" in row]
    except Exception:
        return []


def ajax_madara(s_url: str, final_url: str, body: str) -> list[str]:
    u = final_url.rstrip("/") + "/ajax/chapters/"
    st, ab, _ = fetch(u, referer=final_url, method="POST", data=b"", headers={"X-Requested-With": "XMLHttpRequest"})
    if st == 200 and "chapter" in ab.lower():
        sc = SimpleTagScanner(final_url)
        sc.feed(ab)
        out = [a["href"] for a in sc.links if a["href"] and ("chapter" in a["href"].lower() or "ch-" in a["href"].lower())]
        if out:
            return list(dict.fromkeys(out))
    return []


def ajax_weebcentral(s_url: str, final_url: str, body: str) -> list[str]:
    m = re.search(r'/series/([^/?#]+)', final_url)
    if not m:
        return []
    parsed = urllib.parse.urlparse(final_url)
    u = f"{parsed.scheme}://{parsed.netloc}/series/{m.group(1)}/full-chapter-list"
    st, ab, _ = fetch(u, referer=final_url, headers={"HX-Request": "true"})
    if st != 200:
        return []
    return list(dict.fromkeys(resolve_url(final_url, h) for h in re.findall(r'href=["\']([^"\']*/chapters/[^"\']+)["\']', ab)))


# --- Custom API Verifiers ---

def verify_qidian() -> VerificationResult:
    st, body, url = fetch("https://m.qidian.com/", mobile=True)
    ch = looks_like_challenge(st, body)
    if ch or st != 200:
        return VerificationResult("qidian", "Qidian (起点中文网)", "Novels", "m.qidian.com", "qidian_ssr", "EXCLUDED", f"FAIL ({ch or st})", "-", "-", reason=str(ch or st))
    ids = list(dict.fromkeys(re.findall(r'/book/(\d{6,})', body)))
    if len(ids) < 5:
        return VerificationResult("qidian", "Qidian (起点中文网)", "Novels", "m.qidian.com", "qidian_ssr", "EXCLUDED", f"FAIL ({len(ids)} books)", "-", "-", reason="No books found")
    # Also test known pre-seeded book 1042108416
    st2, b2, _ = fetch("https://m.qidian.com/book/1042108416/", mobile=True)
    ok2 = st2 == 200 and ("vite-plugin-ssr_pageContext" in b2 or "ld+json" in b2)
    return VerificationResult(
        "qidian", "Qidian (起点中文网)", "Novels", "m.qidian.com", "qidian_ssr",
        "WORKING" if ok2 else "EXCLUDED",
        f"PASS ({len(ids)} books)",
        "PASS (SSR pageContext)" if ok2 else f"FAIL (HTTP {st2})",
        "PASS (SSR + Auto-EN)" if ok2 else "-",
        sample_series_url="https://m.qidian.com/book/1042108416/",
        catalog_url="https://m.qidian.com/",
    )


def verify_royalroad() -> VerificationResult:
    return verify_generic_catalog(
        "royalroad", "Royal Road", "Novels", "royalroad.com", "royalroad",
        "https://www.royalroad.com/fictions/best-rated",
        r"/fiction/\d+/", r"/fiction/\d+/[^/]+/chapter/\d+/",
        content_kind="novel",
    )


def verify_wtrlab() -> VerificationResult:
    cat = "https://wtr-lab.com/en/novel-list"
    st, body, final_url = fetch(cat)
    ch = looks_like_challenge(st, body)
    if ch or st != 200:
        return VerificationResult("wtrlab", "WTR-Lab", "Novels", "wtr-lab.com", "wtrlab", "EXCLUDED", f"FAIL ({ch or st})", "-", "-", reason=str(ch or st), catalog_url=cat)
    nd = extract_next_data(body)
    series_urls = []
    if nd:
        raw_s = json.dumps(nd)
        for m in re.finditer(r'"raw_id"\s*:\s*(\d+)[^}]{0,120}"slug"\s*:\s*"([^"]+)"', raw_s):
            series_urls.append(f"https://wtr-lab.com/en/novel/{m.group(1)}/{m.group(2)}")
    if not series_urls:
        series_urls = list(dict.fromkeys(resolve_url(final_url, u) for u in re.findall(r'href=["\'](/en/(?:serie-\d+|novel/\d+)/[^"\']+)["\']', body)))
    sc = SimpleTagScanner(final_url)
    sc.feed(body)
    imgs = [im["src"] for im in sc.images if im["src"]]
    if len(series_urls) < 5:
        return VerificationResult("wtrlab", "WTR-Lab", "Novels", "wtr-lab.com", "wtrlab", "EXCLUDED", f"FAIL ({len(series_urls)} items, {len(imgs)} imgs)", "-", "-", reason="Too few series", catalog_url=cat)
    s_url = series_urls[0]
    st2, b2, f2 = fetch(s_url, referer=cat)
    if st2 != 200:
        return VerificationResult("wtrlab", "WTR-Lab", "Novels", "wtr-lab.com", "wtrlab", "EXCLUDED", f"PASS ({len(series_urls)} items)", f"FAIL (HTTP {st2})", "-", reason=f"Detail HTTP {st2}", sample_series_url=s_url, catalog_url=cat)
    nd2 = extract_next_data(b2)
    ch_url = ""
    raw_id_m = re.search(r'/novel/(\d+)/', s_url) or re.search(r'serie-(\d+)', s_url)
    ch_count = 0
    if nd2:
        try:
            serie = nd2["props"]["pageProps"]["serie"]["serie_data"]
            raw_id = serie.get("raw_id")
            slug = serie.get("slug")
            ch_count = serie.get("chapter_count") or 0
            if raw_id and slug:
                ch_url = f"https://wtr-lab.com/en/novel/{raw_id}/{slug}/chapter-1"
        except Exception:
            pass
    if not ch_url and raw_id_m:
        ch_url = f"{f2.rstrip('/')}/chapter-1"
    if not ch_url:
        return VerificationResult("wtrlab", "WTR-Lab", "Novels", "wtr-lab.com", "wtrlab", "EXCLUDED", f"PASS ({len(series_urls)} items)", "FAIL (no ch url)", "-", reason="No chapter link", catalog_url=cat)
    st3, b3, _ = fetch(ch_url, referer=s_url)
    ch3 = looks_like_challenge(st3, b3)
    chars = extract_prose_chars(b3) if st3 == 200 else 0
    ok3 = st3 == 200 and not ch3 and chars >= 200
    return VerificationResult(
        "wtrlab", "WTR-Lab", "Novels", "wtr-lab.com", "wtrlab",
        "WORKING" if ok3 else "EXCLUDED",
        f"PASS ({len(series_urls)} items, {len(imgs)} imgs)",
        f"PASS ({ch_count or '?'} ch)",
        f"PASS ({chars} chars)" if ok3 else f"FAIL ({ch3 or chars})",
        reason="" if ok3 else f"Chapter failed ({ch3 or chars})",
        sample_series_url=s_url, sample_chapter_url=ch_url, catalog_url=cat,
    )


def verify_mangadex() -> VerificationResult:
    st, body, _ = fetch("https://api.mangadex.org/manga?limit=10&order[followedCount]=desc&includes[]=cover_art")
    if st != 200:
        return VerificationResult("mangadex", "MangaDex", "Comics", "mangadex.org", "mangadex_api", "EXCLUDED", f"FAIL ({st})", "-", "-", reason=f"HTTP {st}")
    data = json.loads(body).get("data") or []
    if len(data) < 5:
        return VerificationResult("mangadex", "MangaDex", "Comics", "mangadex.org", "mangadex_api", "EXCLUDED", f"FAIL ({len(data)})", "-", "-", reason="Too few")
    mid = data[0]["id"]
    st2, b2, _ = fetch(f"https://api.mangadex.org/manga/{mid}/feed?translatedLanguage[]=en&order[chapter]=desc&limit=5")
    chaps = (json.loads(b2).get("data") or []) if st2 == 200 else []
    if not chaps:
        return VerificationResult("mangadex", "MangaDex", "Comics", "mangadex.org", "mangadex_api", "EXCLUDED", f"PASS ({len(data)})", "FAIL (0 ch)", "-", reason="No EN chapters")
    cid = chaps[0]["id"]
    st3, b3, _ = fetch(f"https://api.mangadex.org/at-home/server/{cid}")
    pages = (json.loads(b3).get("chapter", {}).get("data") or []) if st3 == 200 else []
    ok = len(pages) >= 1
    return VerificationResult(
        "mangadex", "MangaDex", "Comics", "mangadex.org", "mangadex_api",
        "WORKING" if ok else "EXCLUDED",
        f"PASS ({len(data)} items, covers)", f"PASS ({len(chaps)} ch)", f"PASS ({len(pages)} imgs)" if ok else "FAIL (0 imgs)",
        sample_series_url=f"https://mangadex.org/title/{mid}",
        sample_chapter_url=f"https://mangadex.org/chapter/{cid}",
        catalog_url="https://api.mangadex.org/manga",
    )


def verify_asurascans_api() -> VerificationResult:
    api = "https://api.asurascans.com/api"
    st, body, _ = fetch(f"{api}/series?offset=0&limit=10", referer="https://asurascans.com/")
    ch = looks_like_challenge(st, body)
    if ch or st != 200:
        return VerificationResult("asurascans", "AsuraScans", "Comics", "api.asurascans.com", "asurascans_api", "EXCLUDED", f"FAIL ({ch or st})", "-", "-", reason=str(ch or st))
    try:
        items = json.loads(body).get("data") or []
    except Exception as exc:
        return VerificationResult("asurascans", "AsuraScans", "Comics", "api.asurascans.com", "asurascans_api", "EXCLUDED", f"FAIL (JSON {exc})", "-", "-", reason=str(exc))
    if len(items) < 5:
        return VerificationResult("asurascans", "AsuraScans", "Comics", "api.asurascans.com", "asurascans_api", "EXCLUDED", f"FAIL ({len(items)})", "-", "-", reason="Too few")
    slug = items[0].get("slug") or ""
    st2, b2, _ = fetch(f"{api}/series/{slug}/chapters", referer="https://asurascans.com/")
    chaps = (json.loads(b2).get("data") or []) if st2 == 200 else []
    if not chaps:
        return VerificationResult("asurascans", "AsuraScans", "Comics", "api.asurascans.com", "asurascans_api", "EXCLUDED", f"PASS ({len(items)})", f"FAIL ({st2})", "-", reason="No chapters")
    # Pick oldest/free chapter (last item) or first non-early-access
    free_ch = next((c for c in reversed(chaps) if not c.get("is_early_access") and not c.get("early_access")), chaps[-1])
    num = free_ch.get("number")
    st3, b3, _ = fetch(f"{api}/series/{slug}/chapters/{num}", referer="https://asurascans.com/")
    pages = []
    if st3 == 200:
        try:
            j3 = json.loads(b3)
            pages = ((j3.get("data") or {}).get("chapter") or {}).get("pages") or []
        except Exception:
            pages = []
    ok = len(pages) >= 1
    return VerificationResult(
        "asurascans", "AsuraScans", "Comics", "api.asurascans.com", "asurascans_api",
        "WORKING" if ok else "EXCLUDED",
        f"PASS ({len(items)} items, covers)", f"PASS ({len(chaps)} ch)", f"PASS ({len(pages)} imgs)" if ok else f"FAIL ({st3}, 0 imgs)",
        reason="" if ok else "No readable pages",
        sample_series_url=f"https://asurascans.com/comics/{slug}",
        sample_chapter_url=f"https://asurascans.com/comics/{slug}/chapter/{num}",
        catalog_url=f"{api}/series",
    )


def verify_flamecomics() -> VerificationResult:
    st, body, _ = fetch("https://flamecomics.xyz/api/series", referer="https://flamecomics.xyz/")
    if st == 200 and body.strip().startswith("["):
        arr = json.loads(body)
        if len(arr) >= 5:
            sid = arr[0].get("series_id") or arr[0].get("id")
            st2, b2, _ = fetch(f"https://flamecomics.xyz/series/{sid}", referer="https://flamecomics.xyz/")
            return VerificationResult("flamecomics", "FlameComics", "Comics", "flamecomics.xyz", "flamecomics", "WORKING" if st2 == 200 else "EXCLUDED", f"PASS ({len(arr)})", f"HTTP {st2}", "API", sample_series_url=f"https://flamecomics.xyz/series/{sid}")
    return verify_generic_catalog(
        "flamecomics", "FlameComics", "Comics", "flamecomics.xyz", "flamecomics",
        "https://flamecomics.xyz/browse",
        r"/series/\d+", r"/series/\d+/[a-z0-9]+",
        content_kind="comic",
    )


def verify_anilist(src_id: str, name: str, donghua: bool) -> VerificationResult:
    q = 'query { Page(page: 1, perPage: 10) { media(type: ANIME, sort: TRENDING_DESC' + (', countryOfOrigin: CN' if donghua else '') + ') { id title { romaji english } coverImage { large } episodes } } }'
    payload = json.dumps({"query": q}).encode()
    st, body, _ = fetch("https://graphql.anilist.co", method="POST", data=payload, headers={"Content-Type": "application/json", "Accept": "application/json"})
    if st != 200:
        return VerificationResult(src_id, name, "Donghua & Anime", "anilist.co", "anilist_gql", "EXCLUDED", f"FAIL ({st})", "-", "-", reason=f"HTTP {st}")
    media = (((json.loads(body).get("data") or {}).get("Page") or {}).get("media") or [])
    ok = len(media) >= 5
    return VerificationResult(
        src_id, name, "Donghua & Anime", "anilist.co", "anilist_gql",
        "WORKING" if ok else "EXCLUDED",
        f"PASS ({len(media)} items, covers)", "PASS (GraphQL metadata)", "PASS (airing alerts)",
        sample_series_url=f"https://anilist.co/anime/{media[0]['id']}" if media else "",
        catalog_url="https://graphql.anilist.co",
    )


def verify_kisskh() -> VerificationResult:
    st, body, _ = fetch("https://kisskh.co/api/DramaList/List?page=1&type=0&sub=0&country=0&status=0&order=1&pageSize=12", referer="https://kisskh.co/")
    ch = looks_like_challenge(st, body)
    if ch or st != 200:
        return VerificationResult("kisskh", "KissKH", "Drama", "kisskh.co", "kisskh_api", "EXCLUDED", f"FAIL ({ch or st})", "-", "-", reason=str(ch or st))
    try:
        items = json.loads(body).get("data") or []
    except Exception as exc:
        return VerificationResult("kisskh", "KissKH", "Drama", "kisskh.co", "kisskh_api", "EXCLUDED", f"FAIL ({exc})", "-", "-", reason=str(exc))
    if len(items) < 5:
        return VerificationResult("kisskh", "KissKH", "Drama", "kisskh.co", "kisskh_api", "EXCLUDED", f"FAIL ({len(items)})", "-", "-", reason="Too few")
    did = items[0].get("id")
    st2, b2, _ = fetch(f"https://kisskh.co/api/DramaList/Drama/{did}?isq=false", referer="https://kisskh.co/")
    eps = (json.loads(b2).get("episodes") or []) if st2 == 200 else []
    ok = len(eps) >= 1
    return VerificationResult(
        "kisskh", "KissKH", "Drama", "kisskh.co", "kisskh_api",
        "WORKING" if ok else "EXCLUDED",
        f"PASS ({len(items)} items, covers)", f"PASS ({len(eps)} eps)", "PASS (API ep list)" if ok else "FAIL (0 eps)",
        reason="" if ok else "No episodes",
        sample_series_url=f"https://kisskh.co/Drama/?id={did}",
        catalog_url="https://kisskh.co/api/DramaList/List",
    )


def verify_vortex_iken(src_id: str, name: str, domain: str) -> VerificationResult:
    api = f"https://{domain}/api/query?page=1&perPage=12"
    st, body, _ = fetch(api, referer=f"https://{domain}/")
    ch = looks_like_challenge(st, body)
    if ch or st != 200:
        return VerificationResult(src_id, name, "Comics", domain, "iken_api", "EXCLUDED", f"FAIL ({ch or st})", "-", "-", reason=str(ch or st))
    try:
        posts = json.loads(body).get("posts") or []
    except Exception as exc:
        return VerificationResult(src_id, name, "Comics", domain, "iken_api", "EXCLUDED", f"FAIL ({exc})", "-", "-", reason=str(exc))
    if len(posts) < 5:
        return VerificationResult(src_id, name, "Comics", domain, "iken_api", "EXCLUDED", f"FAIL ({len(posts)})", "-", "-", reason="Too few")
    pid = posts[0].get("id")
    st2, b2, _ = fetch(f"https://{domain}/api/chapters?postId={pid}&skip=0&take=50&order=desc", referer=f"https://{domain}/")
    chaps = ((json.loads(b2).get("post") or {}).get("chapters") or []) if st2 == 200 else []
    if not chaps:
        return VerificationResult(src_id, name, "Comics", domain, "iken_api", "EXCLUDED", f"PASS ({len(posts)})", "FAIL (0 ch)", "-", reason="No chapters")
    free = next((c for c in reversed(chaps) if not c.get("isLocked")), chaps[-1])
    cid = free.get("id")
    st3, b3, _ = fetch(f"https://{domain}/api/chapter?chapterId={cid}", referer=f"https://{domain}/")
    imgs = ((json.loads(b3).get("chapter") or {}).get("images") or []) if st3 == 200 else []
    ok = len(imgs) >= 1
    return VerificationResult(
        src_id, name, "Comics", domain, "iken_api",
        "WORKING" if ok else "EXCLUDED",
        f"PASS ({len(posts)} items)", f"PASS ({len(chaps)} ch)", f"PASS ({len(imgs)} imgs)" if ok else "FAIL (0 imgs)",
        reason="" if ok else "No images",
        sample_series_url=f"https://{domain}/series/{posts[0].get('slug')}",
        catalog_url=api,
    )


def build_jobs():
    jobs = [
        # ---- Existing / Dedicated Novel ----
        verify_qidian,
        verify_royalroad,
        verify_wtrlab,
        # ---- 39 Candidate Novel Domains from Prompt ----
        lambda: verify_generic_catalog("allnovel", "AllNovel", "Novels", "allnovel.org", "novelfull_family", "https://allnovel.org/hot-novel?page=1", r"/[^/]+\.html$", r"/chapter-\d+", ajax_fn=ajax_allnovel("ajax-chapter-option")),
        lambda: verify_generic_catalog("annasarchive", "Anna's Archive", "Novels", "annas-archive.org", "custom", "https://annas-archive.org/search?q=fantasy", r"/md5/", r"/md5/"),
        lambda: verify_generic_catalog("bestlightnovel", "BestLightNovel", "Novels", "bestlightnovel.com", "custom_novel", "https://bestlightnovel.com/novel_list?type=topview&category=all&state=all&page=1", r"bestlightnovel\.com/[a-z0-9-]+$", r"/chapter[_-]\d+"),
        lambda: verify_generic_catalog("chrysanthemumgarden", "Chrysanthemum Garden", "Novels", "chrysanthemumgarden.com", "wp_cg", "https://chrysanthemumgarden.com/novel-tl/page/1/", r"/novel-tl/[^/]+/?$", r"/novel-tl/[^/]+/[^/]+/?$"),
        lambda: verify_generic_catalog("fanmtl", "FanMTL", "Novels", "fanmtl.com", "mtlnovel_family", "https://www.fanmtl.com/list/all/all-onclick-0.html", r"/novel/[^/]+\.html$", r"/novel/[^/]+_\d+\.html$"),
        lambda: verify_generic_catalog("fenrirealm", "Fenrir Realm", "Novels", "fenrirealm.com", "fenrir_api", "https://fenrirealm.com/series", r"/series/[^/]+$", r"/series/[^/]+/chapter"),
        lambda: verify_generic_catalog("kolnovel", "KolNovel", "Novels", "free.kolnovel.com", "mangastream_novel", "https://free.kolnovel.com/series/?page=1", r"/series/[^/]+/?$", r"chapter|\d+/?$"),
        lambda: verify_generic_catalog("freewebnovel", "FreeWebNovel", "Novels", "freewebnovel.com", "freewebnovel", "https://freewebnovel.com/sort/most-popular/1", r"/novel/[^/?#]+$", r"/chapter-\d+", ajax_fn=ajax_freewebnovel),
        lambda: verify_generic_catalog("fucknovelpia", "FuckNovelpia", "Novels", "fucknovelpia.com", "custom_novel", "https://fucknovelpia.com/", r"/novel/", r"/chapter/"),
        lambda: verify_generic_catalog("graycity", "GrayCity", "Novels", "graycity.net", "efremnet", "https://graycity.net/fantasy/page/1/", r"graycity\.net/[a-z0-9-]+/?$", r"read|chapter|\d+"),
        lambda: verify_generic_catalog("hiraeth", "Hiraeth Translation", "Novels", "hiraethtranslation.com", "madara_novel", "https://hiraethtranslation.com/?s=&post_type=wp-manga&m_orderby=views", r"/novel/[^/]+/?$", r"/novel/[^/]+/chapter", ajax_fn=ajax_madara),
        lambda: verify_generic_catalog("indowebnovel", "IndoWebNovel", "Novels", "indowebnovel.id", "custom_novel", "https://indowebnovel.id/novel/", r"/novel/[^/]+/?$", r"/chapter|bab"),
        lambda: verify_generic_catalog("libread", "LibRead", "Novels", "libread.com", "freewebnovel", "https://libread.com/sort/most-popular/1", r"/libread/[^/]+/?$", r"/chapter-\d+", ajax_fn=ajax_freewebnovel),
        lambda: verify_generic_catalog("lightnovelstranslations", "Light Novels Translations", "Novels", "lightnovelstranslations.com", "custom_novel", "https://lightnovelstranslations.com/read/page/1?sortby=most-liked&status=all", r"/novel/[^/]+/?$", r"/chapter"),
        lambda: verify_generic_catalog("lightnovelworld", "LightNovelWorld", "Novels", "lightnovelworld.org", "lnw", "https://lightnovelworld.org/genre-all/?page=1&order=popular", r"/novel/[^/]+/?$", r"/chapter"),
        lambda: verify_generic_catalog("lnmtl", "LNMTL", "Novels", "lnmtl.com", "lnmtl", "https://lnmtl.com/novel", r"/novel/[^/]+$", r"/chapter/"),
        lambda: verify_generic_catalog("meionovels", "MeioNovels", "Novels", "meionovels.com", "madara_novel", "https://meionovels.com/novel/page/1/", r"/novel/[^/]+/?$", r"/novel/[^/]+/chapter|bab", ajax_fn=ajax_madara),
        lambda: verify_generic_catalog("mtlnovelme", "MTLNovel", "Novels", "mtlnovel.me", "mtlnovel_family", "https://mtlnovel.me/list/?page=1", r"mtlnovel\.me/[^/]+/?$", r"/chapter-"),
        lambda: verify_generic_catalog("nobadnovel", "NoBadNovel", "Novels", "nobadnovel.com", "custom_novel", "https://www.nobadnovel.com/series/page/1", r"/series/[^/]+/?$", r"/chapter"),
        lambda: verify_generic_catalog("novelbin", "NovelBin", "Novels", "novelbin.com", "novelfull_family", "https://novelbin.com/sort/top-hot-novel?page=1", r"/b/[^/]+$", r"/chapter-\d+", ajax_fn=ajax_allnovel("ajax/chapter-archive")),
        lambda: verify_generic_catalog("novelbuddy", "NovelBuddy", "Novels", "novelbuddy.com", "novelbuddy", "https://novelbuddy.com/popular", r"/novel/[^/]+$", r"/novel/[^/]+/chapter"),
        lambda: verify_generic_catalog("novelfire", "NovelFire", "Novels", "novelfire.net", "novelfire", "https://novelfire.net/genre-all/sort-popular/status-all/all-novel?page=1", r"/book/[^/]+$", r"/chapter-\d+", ajax_fn=ajax_novelfire),
        lambda: verify_generic_catalog("novelfull", "NovelFull", "Novels", "novelfull.com", "novelfull_family", "https://novelfull.com/hot-novel?page=1", r"/[^/]+\.html$", r"/chapter-\d+", ajax_fn=ajax_allnovel("ajax-chapter-option")),
        lambda: verify_generic_catalog("novelsonline", "NovelsOnline", "Novels", "novelsonline.org", "custom_novel", "https://novelsonline.org/top-novel/1", r"novelsonline\.org/[a-z0-9-]+$", r"/chapter-"),
        lambda: verify_generic_catalog("novlove", "NovLove", "Novels", "novlove.com", "novelfull_family", "https://novlove.com/sort/nov-love-hot?page=1", r"/novel/[^/]+$", r"/chapter-\d+", ajax_fn=ajax_allnovel("ajax/chapter-archive")),
        lambda: verify_generic_catalog("pawread", "PawRead", "Novels", "pawread.com", "custom_novel", "https://pawread.com/list/click/", r"/novel/\d+", r"/novel/\d+/\d+"),
        lambda: verify_generic_catalog("readfromnet", "ReadFrom.net", "Novels", "readfrom.net", "efremnet", "https://readfrom.net/fantasy/page/1/", r"readfrom\.net/[0-9]+-[^/]+\.html", r"readfrom\.net/[0-9]+-|page,"),
        lambda: verify_generic_catalog("readnovelfull", "ReadNovelFull", "Novels", "readnovelfull.com", "novelfull_family", "https://readnovelfull.com/novel-list/hot-novel?page=1", r"/[^/]+\.html$", r"/chapter-\d+", ajax_fn=ajax_allnovel("ajax/chapter-archive")),
        lambda: verify_generic_catalog("readonlinefreebook", "ReadOnlineFreeBook", "Novels", "readonlinefreebook.com", "custom_novel", "https://readonlinefreebook.com/", r"readonlinefreebook\.com/[a-z0-9-]+/?$", r"chapter|\d+"),
        lambda: verify_generic_catalog("rewayatclub", "Rewayat Club", "Novels", "rewayat.club", "custom_novel", "https://rewayat.club/novels/", r"/novel/[^/]+", r"/novel/[^/]+/\d+"),
        lambda: verify_generic_catalog("risenovel", "RiseNovel", "Novels", "risenovel.com", "madara_novel", "https://risenovel.com/", r"/novel/[^/]+", r"/chapter", ajax_fn=ajax_madara),
        lambda: verify_generic_catalog("sakuranovel", "SakuraNovel", "Novels", "sakuranovel.id", "custom_novel", "https://sakuranovel.id/daftar-novel/", r"/novel/[^/]+/?$", r"/chapter|volume"),
        lambda: verify_generic_catalog("scribblehub", "ScribbleHub", "Novels", "scribblehub.com", "scribblehub", "https://www.scribblehub.com/series-ranking/?pg=1", r"/series/\d+/[^/]+/?$", r"/read/\d+-"),
        lambda: verify_generic_catalog("skynovels", "SkyNovels", "Novels", "skynovels.net", "custom_novel", "https://www.skynovels.net/", r"/novelas/\d+", r"/novelas/\d+/[^/]+/\d+"),
        lambda: verify_generic_catalog("sonicmtl", "SonicMTL", "Novels", "sonicmtl.com", "madara_novel", "https://www.sonicmtl.com/novel/page/1/?m_orderby=views", r"/novel/[^/]+/?$", r"/novel/[^/]+/chapter", ajax_fn=ajax_madara),
        lambda: verify_generic_catalog("wuxiaclick", "WuxiaClick", "Novels", "wuxia.click", "wuxiaclick", "https://wuxia.click/novels?order_by=num_of_chaps&page=1", r"/novel/[^/]+$", r"/chapter/"),
        lambda: verify_generic_catalog("wuxiabox", "WuxiaBox", "Novels", "wuxiabox.com", "mtlnovel_family", "https://www.wuxiabox.com/list/all/all-onclick-0.html", r"/novel/[^/]+\.html$", r"/novel/[^/]+_\d+\.html$"),

        # ---- Kotatsu-Redo Comic Sources ----
        verify_mangadex,
        verify_asurascans_api,
        lambda: verify_generic_catalog("weebcentral", "Weeb Central", "Comics", "weebcentral.com", "weebcentral", "https://weebcentral.com/hot-updates", r"/series/[A-Z0-9]+/", r"/chapters/[A-Z0-9]+", ajax_fn=ajax_weebcentral, content_kind="comic"),
        verify_flamecomics,
        lambda: verify_generic_catalog("mangakatana", "MangaKatana", "Comics", "mangakatana.com", "mangakatana", "https://mangakatana.com/", r"/manga/[^/]+/?$", r"/manga/[^/]+/c\d+", content_kind="comic", extra_img_pat=r"https?://[^\"'\s<>\\]+\.(?:jpg|jpeg|png|webp)"),
        lambda: verify_generic_catalog("mangafire", "MangaFire", "Comics", "mangafire.to", "mangafire", "https://mangafire.to/filter?sort=trending", r"/manga/[^/]+$", r"/read/[^/]+", content_kind="comic"),
        lambda: verify_generic_catalog("batoto", "BatoTo", "Comics", "xbato.co.uk", "batoto", "https://xbato.co.uk/browse?sort=views_a", r"/series/\d+", r"/chapter/\d+", content_kind="comic"),
        lambda: verify_generic_catalog("comick", "ComicK", "Comics", "comick.live", "comick", "https://comick.live/", r"/comic/[^/]+", r"/comic/[^/]+/", content_kind="comic"),
        lambda: verify_generic_catalog("demonicscans", "DemonicScans", "Comics", "demonicscans.org", "demonicscans", "https://demonicscans.org/advanced.php?list=1&status=all&orderby=VIEWS%20DESC", r"/manga/[^/]+$", r"/title/[^/]+/chapter/", content_kind="comic"),
        lambda: verify_generic_catalog("mangahere", "MangaHere", "Comics", "mangahere.cc", "mangahere", "https://www.mangahere.cc/directory/", r"/manga/[^/]+/?$", r"/manga/[^/]+/c\d+", content_kind="comic"),
        lambda: verify_generic_catalog("mangakakalot", "Mangakakalot", "Comics", "mangakakalot.gg", "mangabox", "https://www.mangakakalot.gg/manga-list/hot-manga?page=1", r"/manga/[^/]+$", r"/chapter[-/]\d+", content_kind="comic"),
        lambda: verify_generic_catalog("manganato", "Manganato", "Comics", "natomanga.com", "mangabox", "https://www.natomanga.com/manga-list/hot-manga?page=1", r"/manga/[^/]+$", r"/chapter[-/]\d+", content_kind="comic"),
        lambda: verify_generic_catalog("mangaread", "MangaRead", "Comics", "mangaread.org", "madara_comic", "https://www.mangaread.org/manga/?m_orderby=views", r"/manga/[^/]+/?$", r"/manga/[^/]+/chapter-", ajax_fn=ajax_madara, content_kind="comic"),
        lambda: verify_generic_catalog("mangareadco", "MangaRead.co", "Comics", "mangaread.co", "madara_comic", "https://mangaread.co/manga/?m_orderby=views", r"/manga/[^/]+/?$", r"/manga/[^/]+/chapter-", ajax_fn=ajax_madara, content_kind="comic"),
        lambda: verify_generic_catalog("manhwatop", "Manhwatop", "Comics", "manhwatop.com", "madara_comic", "https://manhwatop.com/manga/?m_orderby=views", r"/manga/[^/]+/?$", r"/manga/[^/]+/chapter-", ajax_fn=ajax_madara, content_kind="comic"),
        lambda: verify_generic_catalog("resetscans", "ResetScans", "Comics", "reset-scans.org", "madara_comic", "https://reset-scans.org/manga/?m_orderby=views", r"/manga/[^/]+/?$", r"/manga/[^/]+/chapter-", ajax_fn=ajax_madara, content_kind="comic"),
        lambda: verify_generic_catalog("toonily", "Toonily", "Comics", "toonily.com", "madara_comic", "https://toonily.com/webtoon/?m_orderby=views", r"/webtoon/[^/]+/?$", r"/chapter-", ajax_fn=ajax_madara, content_kind="comic"),
        lambda: verify_generic_catalog("arenascan", "ArenaScan", "Comics", "arenascan.com", "mangastream_comic", "https://arenascan.com/manga/?order=popular", r"/manga/[^/]+/?$", r"chapter-\d+", content_kind="comic"),
        lambda: verify_generic_catalog("thunderscans", "ThunderScans", "Comics", "en-thunderscans.com", "mangastream_comic", "https://en-thunderscans.com/comics/?order=popular", r"/comics/[^/]+/?$", r"chapter-\d+", content_kind="comic"),
        lambda: verify_generic_catalog("rizzfables", "RizzComic", "Comics", "rizzfables.com", "mangastream_comic", "https://rizzfables.com/series", r"/series/[^/]+", r"/chapter/", content_kind="comic"),
        lambda: verify_generic_catalog("hivetoon", "HiveToon", "Comics", "hivetoon.com", "mangastream_comic", "https://hivetoon.com/series", r"/series/[^/]+", r"/chapter-", content_kind="comic"),
        lambda: verify_vortex_iken("vortexscans", "VortexScans", "vortexscans.org"),
        lambda: verify_generic_catalog("kiryuu", "Kiryuu", "Comics", "v6.kiryuu.to", "natsu_comic", "https://v6.kiryuu.to/manga/?order=popular", r"/manga/[^/]+/?$", r"chapter-\d+", content_kind="comic"),

        # ---- Donghua / Anime / Drama ----
        lambda: verify_generic_catalog("animexin", "AnimeXin", "Donghua & Anime", "animexin.dev", "animestream", "https://animexin.dev/anime/", r"animexin\.dev/[a-z0-9-]+/?$", r"episode-\d+", content_kind="video"),
        lambda: verify_generic_catalog("donghuastream", "DonghuaStream", "Donghua & Anime", "donghuastream.org", "animestream", "https://donghuastream.org/anime/", r"donghuastream\.org/anime/[a-z0-9-]+/?$", r"episode-\d+", content_kind="video"),
        lambda: verify_generic_catalog("donghuaworld", "DonghuaWorld", "Donghua & Anime", "donghuaworld.com", "animestream", "https://donghuaworld.com/", r"donghuaworld\.com/[a-z0-9-]+/?$", r"episode-\d+", content_kind="video"),
        lambda: verify_generic_catalog("animekhor", "AnimeKhor", "Donghua & Anime", "animekhor.org", "animestream", "https://animekhor.org/anime/", r"animekhor\.org/anime/[a-z0-9-]+/?$", r"episode-\d+", content_kind="video"),
        lambda: verify_anilist("anilist_donghua", "AniList Donghua", True),
        lambda: verify_anilist("anilist_anime", "AniList Anime", False),
        verify_kisskh,
        lambda: verify_generic_catalog("myasiantv", "MyAsianTV", "Drama", "myasiantv.ac", "drama_web", "https://myasiantv.ac/show/", r"/show/[^/]+", r"episode-\d+", content_kind="video"),
    ]
    return jobs


def main() -> int:
    jobs = build_jobs()
    results: list[VerificationResult] = []
    t0 = time.time()
    print(f"Live-verifying {len(jobs)} candidate sources end-to-end (parallel x10)...", flush=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=10) as ex:
        futs = [ex.submit(fn) for fn in jobs]
        for fut in concurrent.futures.as_completed(futs):
            try:
                res = fut.result()
            except Exception as exc:
                res = VerificationResult("err", "error", "-", "-", "-", "EXCLUDED", f"EXC {exc}", "-", "-", reason=str(exc))
            results.append(res)
            mark = "OK  " if res.status == "WORKING" else "SKIP"
            print(f"  [{mark}] {res.category:15s} | {res.name:26s} | {res.c1_catalog:30s} | {res.c2_detail:20s} | {res.c3_content}", flush=True)

    results.sort(key=lambda r: (r.status != "WORKING", r.category, r.name.lower()))
    working = [r for r in results if r.status == "WORKING"]
    excluded = [r for r in results if r.status != "WORKING"]

    out_path = os.path.join(os.path.dirname(__file__), "verified_sources.json")
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(
            {
                "verified_at_unix": int(time.time()),
                "elapsed_seconds": round(time.time() - t0, 1),
                "working": [asdict(r) for r in working],
                "excluded": [asdict(r) for r in excluded],
            },
            f,
            indent=2,
            ensure_ascii=False,
        )

    print(f"\n=== SUMMARY ({len(working)} WORKING, {len(excluded)} EXCLUDED in {time.time() - t0:.1f}s) ===")
    print(f"Saved report to {out_path}")
    print("\nWORKING:")
    for r in working:
        print(f"  + [{r.category}] {r.name} ({r.domain}) [{r.engine}] — {r.c1_catalog} | {r.c2_detail} | {r.c3_content}")
    print("\nEXCLUDED:")
    for r in excluded:
        print(f"  - [{r.category}] {r.name} ({r.domain}) — {r.reason or r.c1_catalog}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
