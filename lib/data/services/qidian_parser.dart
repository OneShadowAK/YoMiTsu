import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../../domain/models/media_type.dart';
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

String normalizeChapterTitle(String? rawTitle) {
  if (rawTitle == null) return '';
  return rawTitle.replaceAll(_whitespaceRe, ' ').trim().toLowerCase();
}

String? cleanText(Object? raw) {
  if (raw == null) return null;
  final text = raw.toString().replaceAll(_whitespaceRe, ' ').trim();
  return text.isEmpty ? null : text;
}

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

String? _normalizeQidianStatus(String? raw) {
  final text = cleanText(raw);
  if (text == null) return null;
  if (text.contains('完')) return 'Completed';
  if (text.contains('连载') || text.contains('更新')) return 'Ongoing';
  if (text.contains('停') || text.contains('暂停')) return 'Hiatus';
  return text;
}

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
  String? description;
  List<String> genres = [];
  String? statusText;
  String? latestChapterId;
  String? latestChapterTitle;
  String? latestChapterUrl;
  int? chapterCount;
  String? sourceUpdatedAt;
  List<RecentChapterItem> recentChapters = [];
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
  final bookInfo = bookInfoRaw is Map<String, Object?>
      ? bookInfoRaw
      : const <String, Object?>{};

  final recentRaw = pageData['recentChapters'];
  if (recentRaw is List<Object?>) {
    for (final item in recentRaw.take(30)) {
      if (item is! Map<String, Object?>) continue;
      final title = cleanText(item['cN']);
      if (title == null) continue;
      final chapId = cleanText(item['id']);
      final url = chapId != null
          ? 'https://www.qidian.com/chapter/$bookId/$chapId/'
          : null;
      final updated = cleanText(item['uT'] ?? item['uTm']);
      out.recentChapters.add(
        RecentChapterItem(
          chapterId: chapId,
          title: title,
          url: url,
          sourceUpdatedAt: updated,
        ),
      );
    }
  }

  final recent0 = out.recentChapters.isNotEmpty ? out.recentChapters.first : null;

  out.titleCn = cleanText(bookInfo['bookName']);
  out.author = cleanText(bookInfo['authorName']);
  out.description = cleanText(bookInfo['desc']);
  out.statusText = _normalizeQidianStatus(bookInfo['bookStatus']?.toString());

  final genres = <String>[];
  for (final g in [bookInfo['chanName'], bookInfo['subCateName']]) {
    final cleaned = cleanText(g);
    if (cleaned != null && !genres.contains(cleaned)) genres.add(cleaned);
  }
  final labels = bookInfo['bookLabels'];
  if (labels is List<Object?>) {
    for (final lbl in labels.take(8)) {
      if (lbl is Map<String, Object?>) {
        final tag = cleanText(lbl['tag'] ?? lbl['name']);
        if (tag != null && !genres.contains(tag)) genres.add(tag);
      } else if (lbl is String) {
        final tag = cleanText(lbl);
        if (tag != null && !genres.contains(tag)) genres.add(tag);
      }
    }
  }
  out.genres = genres;

  out.chapterCount = _parsePositiveInt(pageData['cTCnt']) ??
      _parsePositiveInt(bookInfo['chapterTotalCnt']) ??
      _parsePositiveInt(bookInfo['chapCnt']);
  out.latestChapterTitle = cleanText(bookInfo['updChapterName'] ?? recent0?.title);

  final rawUrl = cleanText(bookInfo['updChapterUrl']);
  out.latestChapterUrl = normalizeHttpUrl(rawUrl, baseUrl);

  final rawChapId = cleanText(bookInfo['updChapterId'] ?? recent0?.chapterId);
  out.latestChapterId = rawChapId ?? extractChapterIdFromUrl(out.latestChapterUrl);

  if (out.latestChapterUrl == null && out.latestChapterId != null) {
    out.latestChapterUrl = 'https://www.qidian.com/chapter/$bookId/${out.latestChapterId}/';
  }

  out.sourceUpdatedAt = cleanText(recent0?.sourceUpdatedAt ?? bookInfo['updTime']);
  out.coverUrl = normalizeHttpUrl(
    cleanText(bookInfo['cover'] ?? bookInfo['bookCover']),
    baseUrl,
  );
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
      out.description ??= cleanText(item['description']);
      if (out.coverUrl == null) {
        final image = item['image'];
        if (image is String) {
          out.coverUrl = normalizeHttpUrl(image, baseUrl);
        } else if (image is List<Object?> &&
            image.isNotEmpty &&
            image.first is String) {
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
  out.description = _metaContent(doc, property: 'og:description') ??
      _metaContent(doc, name: 'description');
  out.statusText = _normalizeQidianStatus(_metaContent(doc, property: 'og:novel:status'));
  final category = _metaContent(doc, property: 'og:novel:category');
  if (category != null) out.genres = [category];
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
  final latestTitle = ssr.latestChapterTitle ?? meta.latestChapterTitle;

  String? updatedAt;
  for (final candidate in [meta.sourceUpdatedAt, ssr.sourceUpdatedAt]) {
    if (candidate != null && _isoDateRe.hasMatch(candidate)) {
      updatedAt = candidate;
      break;
    }
  }
  updatedAt ??= ssr.sourceUpdatedAt ?? meta.sourceUpdatedAt;

  // Ensure latest chapter is first in recentChapters list, capped at 30.
  final chapters = <RecentChapterItem>[];
  if (latestTitle != null) {
    chapters.add(
      RecentChapterItem(
        chapterId: latestId,
        title: latestTitle,
        url: latestUrl ??
            (latestId != null
                ? 'https://www.qidian.com/chapter/$bookId/$latestId/'
                : null),
        sourceUpdatedAt: updatedAt,
      ),
    );
  }
  for (final item in ssr.recentChapters) {
    final isDup = chapters.any(
      (c) =>
          (c.chapterId != null && c.chapterId == item.chapterId) ||
          normalizeChapterTitle(c.title) == normalizeChapterTitle(item.title),
    );
    if (!isDup) chapters.add(item);
    if (chapters.length >= 30) break;
  }

  return ParsedNovelData(
    bookId: bookId,
    titleCn: ssr.titleCn ?? meta.titleCn ?? ld.titleCn,
    author: ssr.author ?? meta.author ?? ld.author,
    coverUrl: ld.coverUrl ?? ssr.coverUrl ?? meta.coverUrl ?? buildQidianYuewenCoverUrl(bookId),
    description: ssr.description ?? meta.description ?? ld.description,
    genres: ssr.genres.isNotEmpty ? ssr.genres : meta.genres,
    statusText: ssr.statusText ?? meta.statusText,
    latestChapterId: latestId,
    latestChapterTitle: latestTitle,
    latestChapterUrl: latestUrl ??
        (latestId != null ? 'https://www.qidian.com/chapter/$bookId/$latestId/' : null),
    chapterCount: ssr.chapterCount ?? meta.chapterCount,
    sourceUpdatedAt: updatedAt,
    mediaType: MediaType.novel,
    providerType: ProviderType.qidian,
    sourceSiteName: 'Qidian',
    recentChapters: chapters,
  );
}

/// Builds a high-res Yuewen CDN cover URL directly from a Qidian Book ID.
String buildQidianYuewenCoverUrl(String bookId, {int size = 600}) =>
    'https://bookcover.yuewen.com/qdbimg/349573/$bookId/$size';

/// Parses `_csrfToken=...` from a `Set-Cookie` header string.
String? extractQidianCsrfToken(Map<String, String> headers) {
  final raw = headers['set-cookie'] ?? headers['Set-Cookie'] ?? '';
  final m = RegExp(r'_csrfToken=([^;\s,]+)').firstMatch(raw);
  return m?.group(1);
}

/// Dedicated parser for Qidian mobile JSON endpoints (`/majax/rank/hotsales`,
/// `/majax/category/list`, `/majax/search/list`, `/majax/book/category`) and
/// mobile chapter prose pages.
abstract final class QidianApiAndSsrParser {
  static String rankCatalogUrl(int page, String csrfToken) =>
      'https://m.qidian.com/majax/rank/hotsales?pageNum=$page&_csrfToken=$csrfToken';

  static String categoryListUrl(int page, String csrfToken) =>
      'https://m.qidian.com/majax/category/list?pageNum=$page&_csrfToken=$csrfToken';

  static String searchUrl(String query, int page, String csrfToken) =>
      'https://m.qidian.com/majax/search/list?kw=${Uri.encodeQueryComponent(query)}&pageNum=$page&_csrfToken=$csrfToken';

  static String bookCategoryUrl(String bookId, String csrfToken) =>
      'https://m.qidian.com/majax/book/category?bookId=$bookId&_csrfToken=$csrfToken';

  /// Parses Qidian `/majax/rank/*`, `/majax/category/list`, or `/majax/search/list` JSON.
  static List<CatalogEntry> parseMajaxCatalogJson(String jsonBody) {
    final Object? decoded;
    try {
      decoded = jsonDecode(jsonBody);
    } on FormatException {
      return const [];
    }
    if (decoded is! Map<String, Object?>) return const [];
    final data = decoded['data'];
    if (data is! Map<String, Object?>) return const [];

    final rawList = data['records'] ??
        (data['bookInfo'] is Map ? (data['bookInfo'] as Map)['records'] : null) ??
        data['list'] ??
        const <Object?>[];
    if (rawList is! List<Object?>) return const [];

    final out = <CatalogEntry>[];
    final seen = <String>{};
    for (final item in rawList) {
      if (item is! Map<String, Object?>) continue;
      final bid = cleanText(item['bid'] ?? item['bookId'] ?? item['id']);
      final title = cleanText(item['bName'] ?? item['bookName'] ?? item['name']);
      if (bid == null || title == null || !seen.add(bid)) continue;
      final author = cleanText(item['bAuth'] ?? item['authorName']);
      final cat = cleanText(item['cat'] ?? item['subCateName']);
      final latest = cleanText(item['updChapterName'] ?? item['lastChapter']);
      final sub = [
        ?author,
        ?cat,
        ?latest,
      ].join(' • ');
      out.add(
        CatalogEntry(
          urlOrId: 'https://m.qidian.com/book/$bid/',
          canonicalId: bid,
          title: title,
          subtitle: sub.isNotEmpty ? sub : 'Qidian',
          coverUrl: buildQidianYuewenCoverUrl(bid, size: 300),
          mediaType: MediaType.novel,
          providerType: ProviderType.qidian,
          siteName: 'Qidian',
        ),
      );
    }
    return out;
  }

  /// Parses Qidian `/majax/book/category` complete volume/chapter JSON into TOC items.
  static List<({String chapterId, String title, String url, String? updatedAt})>
      parseMajaxCategoryChapters(String jsonBody, String bookId) {
    final Object? decoded;
    try {
      decoded = jsonDecode(jsonBody);
    } on FormatException {
      return const [];
    }
    if (decoded is! Map<String, Object?>) return const [];
    final data = decoded['data'];
    if (data is! Map<String, Object?>) return const [];
    final volumes = data['vs'];
    if (volumes is! List<Object?>) return const [];

    final out = <({String chapterId, String title, String url, String? updatedAt})>[];
    final seen = <String>{};
    for (final vol in volumes) {
      if (vol is! Map<String, Object?>) continue;
      final cs = vol['cs'];
      if (cs is! List<Object?>) continue;
      for (final ch in cs) {
        if (ch is! Map<String, Object?>) continue;
        final cid = cleanText(ch['id']);
        final title = cleanText(ch['cN']);
        if (cid == null || title == null || !seen.add(cid)) continue;
        final updatedAt = cleanText(ch['uT']);
        out.add((
          chapterId: cid,
          title: title,
          url: 'https://m.qidian.com/chapter/$bookId/$cid/',
          updatedAt: updatedAt,
        ));
      }
    }
    return out;
  }

  /// Extracts clean readable chapter prose paragraphs from Qidian mobile/desktop HTML.
  static List<String> extractChapterParagraphs(String htmlBody) {
    final doc = html_parser.parse(htmlBody);
    final paragraphs = <String>[];

    // Layer 1: SSR JSON content field (`chapterInfo.content`)
    final ssrText = doc.getElementById('vite-plugin-ssr_pageContext')?.text.trim();
    if (ssrText != null && ssrText.isNotEmpty) {
      try {
        final decoded = jsonDecode(ssrText);
        if (decoded is Map<String, Object?>) {
          final info = (((decoded['pageContext'] as Map?)?['pageProps'] as Map?)?['pageData']
              as Map?)?['chapterInfo'] as Map?;
          final rawContent = info?['content']?.toString() ?? '';
          if (rawContent.trim().isNotEmpty) {
            final cleanHtml = rawContent
                .replaceAll(RegExp(r'<p[^>]*>', caseSensitive: false), '\n')
                .replaceAll(RegExp(r'</p>|<br\s*/?>', caseSensitive: false), '\n')
                .replaceAll(RegExp(r'<[^>]+>'), '');
            for (final line in cleanHtml.split(RegExp(r'[\r\n]+'))) {
              final t = line.replaceAll('\u3000', ' ').trim();
              if (t.isNotEmpty) paragraphs.add(t);
            }
            if (paragraphs.isNotEmpty) return paragraphs;
          }
        }
      } on FormatException {
        // Fall through to DOM selectors.
      }
    }

    // Layer 2: DOM prose containers
    for (final sel in [
      '.read-content p',
      'main .content p',
      'article p',
      '.chapter-content p',
      '.content-wrap p',
    ]) {
      final els = doc.querySelectorAll(sel);
      if (els.isEmpty) continue;
      for (final el in els) {
        final t = el.text.replaceAll('\u3000', ' ').trim();
        if (t.isNotEmpty) paragraphs.add(t);
      }
      if (paragraphs.isNotEmpty) return paragraphs;
    }
    return paragraphs;
  }
}
