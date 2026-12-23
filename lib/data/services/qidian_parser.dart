import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../../domain/models/scrape_result.dart';

final RegExp _bookIdOnlyRe = RegExp(r'^\d{5,15}$');
final RegExp _qidianUrlRe = RegExp(
  r'^(?:https?://)?(?:www\.|m\.|book\.)?qidian\.com/(?:book|info)/(\d{5,15})(?:\.html|/)?(?:[?#].*)?$',
  caseSensitive: false,
);
final RegExp _chapterIdInUrlRe = RegExp(r'/chapter/\d+/(\d+)', caseSensitive: false);
final RegExp _whitespaceRe = RegExp(r'\s+');
final List<RegExp> _chapterCountPatterns = [
  RegExp(r'已更新\s*(\d{1,6})\s*章'),
  RegExp(r'共\s*(\d{1,6})\s*章'),
  RegExp(r'\((\d{1,6})\s*章\)'),
  RegExp(r'（(\d{1,6})\s*章）'),
];
final RegExp _isoDateRe = RegExp(r'\d{4}-\d{2}-\d{2}');

const List<String> _rateLimitMarkers = [
  '访问过于频繁',
  '请求过于频繁',
  '操作太频繁',
  'too many requests',
  'rate limit',
  'access frequency',
];

const List<String> _wafChallengeMarkers = [
  'tencentcaptcha',
  'tcaptcha.js',
  't.captcha.qq.com',
  'ssl.captcha.qq.com',
  '__captcha',
  'waf_nc',
  '安全验证',
  '人机验证',
  '请完成安全验证',
  '滑动验证',
  '请输入验证码',
];

/// Parses a Qidian book URL (`www.qidian.com/book/...`, `m.qidian.com/book/...`,
/// `book.qidian.com/info/...`) or plain numeric Book ID.
String parseQidianBookId(String rawInput) {
  final cleaned = rawInput.trim();
  if (cleaned.isEmpty) {
    throw const FormatException('Please enter a Qidian book URL or numeric Book ID.');
  }
  if (_bookIdOnlyRe.hasMatch(cleaned)) {
    return cleaned;
  }
  final match = _qidianUrlRe.firstMatch(cleaned);
  if (match != null && match.group(1) != null) {
    return match.group(1)!;
  }
  throw const FormatException(
    'Invalid Qidian URL or Book ID. Example: https://www.qidian.com/book/1042108416/ or 1042108416',
  );
}

/// Normalizes a chapter title for cross-source deduplication.
String normalizeChapterTitle(String? rawTitle) {
  if (rawTitle == null) return '';
  return rawTitle.replaceAll(_whitespaceRe, ' ').trim().toLowerCase();
}

/// Cleans whitespace without changing casing (used for display values).
String? cleanText(Object? raw) {
  if (raw == null) return null;
  final text = raw.toString().replaceAll(_whitespaceRe, ' ').trim();
  return text.isEmpty ? null : text;
}

/// Resolves protocol-relative (`//...`) and root-relative (`/...`) URLs.
String? normalizeHttpUrl(String? rawUrl, String baseUrl) {
  if (rawUrl == null) return null;
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.startsWith('//')) return 'https:$trimmed';
  if (trimmed.startsWith('https://') || trimmed.startsWith('http://')) {
    return trimmed;
  }
  if (trimmed.startsWith('/')) {
    return Uri.parse(baseUrl).resolve(trimmed).toString();
  }
  return null;
}

/// Extracts a canonical numeric chapter ID from a Qidian chapter URL if present.
String? extractChapterIdFromUrl(String? url) {
  if (url == null || url.isEmpty) return null;
  final match = _chapterIdInUrlRe.firstMatch(url);
  return match?.group(1);
}

int? _parsePositiveInt(Object? raw) {
  if (raw == null || raw is bool) return null;
  if (raw is num) {
    final val = raw.toInt();
    return val > 0 ? val : null;
  }
  final digits = RegExp(r'\d+').firstMatch(raw.toString().replaceAll(',', ''));
  if (digits == null) return null;
  final parsed = int.tryParse(digits.group(0)!);
  return (parsed != null && parsed > 0) ? parsed : null;
}

/// Detects HTTP 429, rate-limit messages, and interactive CAPTCHA/WAF pages.
(ScrapeErrorType, String)? detectBlockReason(String html, {int? statusCode}) {
  if (statusCode == 429) {
    return (
      ScrapeErrorType.rateLimited,
      'Qidian returned HTTP 429 (rate limited). Will retry on next cycle.',
    );
  }
  final lower = html.toLowerCase();
  for (final marker in _rateLimitMarkers) {
    if (lower.contains(marker)) {
      return (
        ScrapeErrorType.rateLimited,
        'Rate-limit notice detected on Qidian ("$marker").',
      );
    }
  }
  for (final marker in _wafChallengeMarkers) {
    if (lower.contains(marker)) {
      return (
        ScrapeErrorType.wafChallenge,
        'CAPTCHA/WAF challenge detected ("$marker"). Skipping safely.',
      );
    }
  }
  if (statusCode == 403 || statusCode == 503) {
    return (
      ScrapeErrorType.wafChallenge,
      'Qidian returned HTTP $statusCode (access blocked or unavailable).',
    );
  }
  if (statusCode == 202 &&
      lower.trim().length < 2500 &&
      !lower.contains('og:novel:book_name')) {
    return (
      ScrapeErrorType.wafChallenge,
      'Qidian returned HTTP 202 JavaScript challenge page without book data.',
    );
  }
  return null;
}

class _PartialData {
  String? titleCn;
  String? author;
  String? coverUrl;
  String? latestChapterId;
  String? latestChapterTitle;
  String? latestChapterUrl;
  int? chapterCount;
  String? sourceUpdatedAt;
}

_PartialData _extractFromViteSsr(Document doc, String bookId, String baseUrl) {
  final out = _PartialData();
  final script = doc.getElementById('vite-plugin-ssr_pageContext');
  final raw = script?.text.trim();
  if (raw == null || raw.isEmpty) return out;

  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return out;
  }
  if (decoded is! Map<String, Object?>) return out;

  final pageContext = decoded['pageContext'];
  if (pageContext is! Map<String, Object?>) return out;
  final pageProps = pageContext['pageProps'];
  if (pageProps is! Map<String, Object?>) return out;
  final pageData = pageProps['pageData'];
  if (pageData is! Map<String, Object?>) return out;

  final bookInfoRaw = pageData['bookInfo'];
  final bookInfo = bookInfoRaw is Map<String, Object?> ? bookInfoRaw : const <String, Object?>{};

  final recentRaw = pageData['recentChapters'];
  final Map<String, Object?> recent0 = (recentRaw is List<Object?> &&
          recentRaw.isNotEmpty &&
          recentRaw.first is Map<String, Object?>)
      ? recentRaw.first! as Map<String, Object?>
      : const <String, Object?>{};

  out.titleCn = cleanText(bookInfo['bookName']);
  out.author = cleanText(bookInfo['authorName']);
  out.chapterCount = _parsePositiveInt(pageData['cTCnt']) ??
      _parsePositiveInt(bookInfo['chapterTotalCnt']) ??
      _parsePositiveInt(bookInfo['chapCnt']);
  out.latestChapterTitle = cleanText(bookInfo['updChapterName'] ?? recent0['cN']);

  final rawUrl = cleanText(bookInfo['updChapterUrl']);
  out.latestChapterUrl = normalizeHttpUrl(rawUrl, baseUrl);

  final rawChapId = cleanText(bookInfo['updChapterId'] ?? recent0['id']);
  out.latestChapterId = rawChapId ?? extractChapterIdFromUrl(out.latestChapterUrl);

  if (out.latestChapterUrl == null && out.latestChapterId != null) {
    out.latestChapterUrl = 'https://www.qidian.com/chapter/$bookId/${out.latestChapterId}/';
  }

  out.sourceUpdatedAt = cleanText(
    recent0['uT'] ?? recent0['uTm'] ?? bookInfo['updTime'],
  );

  // Some mobile SSR payloads also embed cover URLs directly inside bookInfo.
  out.coverUrl = normalizeHttpUrl(cleanText(bookInfo['cover'] ?? bookInfo['bookCover']), baseUrl);
  return out;
}

_PartialData _extractFromJsonLd(Document doc, String baseUrl) {
  final out = _PartialData();
  for (final script in doc.querySelectorAll('script[type="application/ld+json"]')) {
    final raw = script.text.trim();
    if (raw.isEmpty) continue;
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      continue;
    }

    final items = <Map<String, Object?>>[];
    if (decoded is Map<String, Object?>) {
      final graph = decoded['@graph'];
      if (graph is List<Object?>) {
        for (final node in graph) {
          if (node is Map<String, Object?>) items.add(node);
        }
      } else {
        items.add(decoded);
      }
    } else if (decoded is List<Object?>) {
      for (final node in decoded) {
        if (node is Map<String, Object?>) items.add(node);
      }
    }

    for (final item in items) {
      if (item['@type'] != 'Book') continue;
      out.titleCn ??= cleanText(item['name']);
      if (out.coverUrl == null) {
        final image = item['image'];
        if (image is String) {
          out.coverUrl = normalizeHttpUrl(image, baseUrl);
        } else if (image is List<Object?> && image.isNotEmpty && image.first is String) {
          out.coverUrl = normalizeHttpUrl(image.first! as String, baseUrl);
        }
      }
      if (out.author == null) {
        final author = item['author'];
        if (author is Map<String, Object?>) {
          out.author = cleanText(author['name']);
        } else if (author is String) {
          out.author = cleanText(author);
        }
      }
    }
  }
  return out;
}

String? _metaContent(Document doc, {String? property, String? name}) {
  final selector = property != null
      ? 'meta[property="$property"]'
      : 'meta[name="$name"]';
  return cleanText(doc.querySelector(selector)?.attributes['content']);
}

_PartialData _extractFromMeta(Document doc, String baseUrl) {
  final out = _PartialData();
  out.titleCn = _metaContent(doc, property: 'og:novel:book_name') ??
      _metaContent(doc, property: 'og:title');
  out.author = _metaContent(doc, property: 'og:novel:author');
  out.coverUrl = normalizeHttpUrl(_metaContent(doc, property: 'og:image'), baseUrl);
  out.latestChapterTitle = _metaContent(doc, property: 'og:novel:latest_chapter_name');
  out.latestChapterUrl = normalizeHttpUrl(
    _metaContent(doc, property: 'og:novel:latest_chapter_url'),
    baseUrl,
  );
  out.latestChapterId = extractChapterIdFromUrl(out.latestChapterUrl);
  out.sourceUpdatedAt = _metaContent(doc, property: 'og:novel:update_time');

  final description = _metaContent(doc, name: 'description') ?? '';
  for (final pattern in _chapterCountPatterns) {
    final match = pattern.firstMatch(description);
    if (match != null) {
      out.chapterCount = _parsePositiveInt(match.group(1));
      if (out.chapterCount != null) break;
    }
  }
  return out;
}

/// Layered parser for `https://m.qidian.com/book/<bookId>/` HTML.
/// Priority:
/// 1. `<script id="vite-plugin-ssr_pageContext">` JSON
/// 2. `<script type="application/ld+json">` (also preferred for high-res 600px cover)
/// 3. OpenGraph / `<meta>` tags (`og:title`, `og:image`, `description`, etc.)
ParsedNovelData parseQidianMobileHtml(String html, String bookId) {
  final baseUrl = 'https://m.qidian.com/book/$bookId/';
  final doc = html_parser.parse(html);

  final ssr = _extractFromViteSsr(doc, bookId, baseUrl);
  final ld = _extractFromJsonLd(doc, baseUrl);
  final meta = _extractFromMeta(doc, baseUrl);

  final latestUrl = ssr.latestChapterUrl ?? meta.latestChapterUrl;
  final latestId = ssr.latestChapterId ??
      meta.latestChapterId ??
      extractChapterIdFromUrl(latestUrl);

  // Prefer an exact ISO timestamp (YYYY-MM-DD ...) over relative text like "16小时前".
  String? updatedAt;
  for (final candidate in [meta.sourceUpdatedAt, ssr.sourceUpdatedAt]) {
    if (candidate != null && _isoDateRe.hasMatch(candidate)) {
      updatedAt = candidate;
      break;
    }
  }
  updatedAt ??= ssr.sourceUpdatedAt ?? meta.sourceUpdatedAt;

  return ParsedNovelData(
    bookId: bookId,
    titleCn: ssr.titleCn ?? meta.titleCn ?? ld.titleCn,
    author: ssr.author ?? meta.author ?? ld.author,
    // JSON-LD normally provides the crisp 600px cover instead of og:image's 180px thumbnail.
    coverUrl: ld.coverUrl ?? ssr.coverUrl ?? meta.coverUrl,
    latestChapterId: latestId,
    latestChapterTitle: ssr.latestChapterTitle ?? meta.latestChapterTitle,
    latestChapterUrl: latestUrl ??
        (latestId != null ? 'https://www.qidian.com/chapter/$bookId/$latestId/' : null),
    chapterCount: ssr.chapterCount ?? meta.chapterCount,
    sourceUpdatedAt: updatedAt,
  );
}
