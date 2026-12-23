import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../../../domain/models/media_type.dart';
import '../../../domain/models/scrape_result.dart';
import '../providers/anilist_provider.dart';
import '../providers/mangadex_provider.dart';
import '../qidian_parser.dart';
import 'source_registry.dart';

enum CatalogSort { popular, latest }

@immutable
class NovelChapterContent {
  const NovelChapterContent({
    required this.title,
    required this.paragraphs,
    this.prevUrl,
    this.nextUrl,
    this.sourceUrl,
  });

  final String title;
  final List<String> paragraphs;
  final String? prevUrl;
  final String? nextUrl;
  final String? sourceUrl;

  String get fullText => paragraphs.join('\n\n');
}

@immutable
class ComicChapterPages {
  const ComicChapterPages({
    required this.imageUrls,
    this.headers = const {},
    this.prevUrl,
    this.nextUrl,
  });

  final List<String> imageUrls;
  final Map<String, String> headers;
  final String? prevUrl;
  final String? nextUrl;
}

@immutable
class VideoStreamSource {
  const VideoStreamSource({
    required this.label,
    required this.url,
    required this.isDirectStream,
    this.headers = const {},
  });

  final String label;
  final String url;
  final bool isDirectStream; // true for .mp4 / .m3u8; false for iframe/embed page
  final Map<String, String> headers;
}

@immutable
class CatalogResult {
  const CatalogResult({
    required this.entries,
    this.challengeDetected = false,
    this.errorMessage,
    this.sourceUrl,
  });

  final List<CatalogEntry> entries;
  final bool challengeDetected;
  final String? errorMessage;
  final String? sourceUrl;
}

bool _looksLikeChallenge(int statusCode, String body) {
  if (statusCode == 403 || statusCode == 429 || statusCode == 503) return true;
  final lower = body.toLowerCase();
  return lower.contains('cf-turnstile') ||
      lower.contains('just a moment...') ||
      lower.contains('attention required! | cloudflare') ||
      lower.contains('checking your browser') ||
      lower.contains('tencentcaptcha');
}

String _resolveUrl(String baseUrl, String? raw) {
  if (raw == null || raw.trim().isEmpty) return '';
  final trimmed = raw.trim();
  if (trimmed.startsWith('//')) return 'https:$trimmed';
  final base = Uri.tryParse(baseUrl);
  final parsed = Uri.tryParse(trimmed);
  if (parsed == null) return '';
  if (parsed.hasScheme) return parsed.toString();
  return base != null ? base.resolveUri(parsed).toString() : trimmed;
}

String? _pickImgSrc(dom.Element? img, String baseUrl) {
  if (img == null) return null;
  final raw = img.attributes['data-src'] ??
      img.attributes['data-lazy-src'] ??
      img.attributes['data-original'] ??
      img.attributes['src'];
  final resolved = _resolveUrl(baseUrl, raw);
  return resolved.startsWith('http') ? resolved : null;
}

// ---------------------------------------------------------------------------
// Pure, testable parsers
// ---------------------------------------------------------------------------

List<CatalogEntry> parseRoyalRoadCatalogHtml(String htmlBody, String baseUrl) {
  final doc = html_parser.parse(htmlBody);
  final out = <CatalogEntry>[];
  final seen = <String>{};
  for (final item in doc.querySelectorAll('.fiction-list-item, .fiction-title')) {
    final link = item.querySelector('h2.fiction-title a, a[href*="/fiction/"]');
    if (link == null) continue;
    final href = _resolveUrl(baseUrl, link.attributes['href']);
    final title = link.text.trim();
    if (href.isEmpty || title.isEmpty || !seen.add(href)) continue;
    final cover = _pickImgSrc(item.querySelector('img'), baseUrl);
    final stats = item.querySelector('.stats')?.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    out.add(
      CatalogEntry(
        urlOrId: href,
        canonicalId: href,
        title: title,
        subtitle: stats ?? 'Royal Road',
        coverUrl: cover,
        mediaType: MediaType.novel,
        providerType: ProviderType.rss,
        siteName: 'Royal Road',
      ),
    );
  }
  return out;
}

List<CatalogEntry> parseGenericHtmlCatalog(
  String htmlBody,
  String baseUrl,
  SourceDefinition source,
) {
  final doc = html_parser.parse(htmlBody);
  final out = <CatalogEntry>[];
  final seen = <String>{};

  // Prefer structured series cards common across WordPress/Madara/MangaStream/Next.js/Novel portals.
  const cardSelectors = [
    '.listupd .bsx',
    '.page-item-detail',
    '.novel-item',
    '.book-item',
    '.list-item',
    '.post',
    'article',
    '.grid a[href*="/series/"]',
    'a[href*="/book/"]',
    'a[href*="/novel/"]',
    'a[href*="/manga/"]',
    'a[href*="/anime/"]',
  ];

  for (final sel in cardSelectors) {
    final nodes = doc.querySelectorAll(sel);
    if (nodes.isEmpty) continue;
    for (final node in nodes) {
      final link = node.localName == 'a' ? node : node.querySelector('a[href]');
      if (link == null) continue;
      final href = _resolveUrl(baseUrl, link.attributes['href']);
      if (!href.startsWith('http') || !seen.add(href)) continue;
      final lowerHref = href.toLowerCase();
      if (lowerHref.contains('/login') ||
          lowerHref.contains('/register') ||
          lowerHref.contains('/genre/') ||
          lowerHref.contains('/tag/')) {
        continue;
      }

      var title = link.attributes['title']?.trim() ??
          node.querySelector('.tt, .title, h2, h3, h4, .name')?.text.trim() ??
          link.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (title.isEmpty || title.length < 2) continue;
      if (title.length > 100) title = '${title.substring(0, 97)}…';

      final cover = _pickImgSrc(node.querySelector('img'), baseUrl);
      final ep = node.querySelector('.epxs, .chapter, .latest-chap, .status')?.text
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      out.add(
        CatalogEntry(
          urlOrId: href,
          canonicalId: href,
          title: title,
          subtitle: ep?.isNotEmpty == true ? ep : source.bannerTitle,
          coverUrl: cover,
          mediaType: source.mediaType,
          providerType: source.id == 'qidian'
              ? ProviderType.qidian
              : (source.id == 'mangadex' ? ProviderType.mangadex : ProviderType.custom),
          siteName: source.bannerTitle,
        ),
      );
      if (out.length >= 40) return out;
    }
    if (out.length >= 4) return out;
  }
  return out;
}

List<CatalogEntry> parseYouTubeRssEntries(String xmlBody, {String siteName = 'YOUTUBE'}) {
  final doc = XmlDocument.parse(xmlBody);
  final out = <CatalogEntry>[];
  for (final entry in doc.findAllElements('entry')) {
    final title = entry.getElement('title')?.innerText.trim() ?? '';
    final link = entry
        .findElements('link')
        .map((e) => e.getAttribute('href') ?? '')
        .firstWhere((h) => h.startsWith('http'), orElse: () => '');
    final thumb = entry
        .findAllElements('thumbnail', namespaceUri: '*')
        .map((e) => e.getAttribute('url') ?? '')
        .firstWhere((u) => u.startsWith('http'), orElse: () => '');
    final author = entry.getElement('author')?.getElement('name')?.innerText.trim();
    if (title.isEmpty || link.isEmpty) continue;
    out.add(
      CatalogEntry(
        urlOrId: link,
        canonicalId: link,
        title: title,
        subtitle: author ?? siteName,
        coverUrl: thumb.isNotEmpty ? thumb : null,
        mediaType: MediaType.video,
        providerType: ProviderType.rss,
        siteName: siteName,
      ),
    );
  }
  return out;
}

List<CatalogEntry> parseDailymotionApiJson(String jsonBody) {
  final root = jsonDecode(jsonBody) as Map<String, Object?>;
  final rawList = root['list'];
  if (rawList is! List<Object?>) return const [];
  final out = <CatalogEntry>[];
  for (final item in rawList) {
    if (item is! Map<String, Object?>) continue;
    final id = (item['id'] as String? ?? '').trim();
    final title = (item['title'] as String? ?? '').trim();
    if (id.isEmpty || title.isEmpty) continue;
    final url = (item['url'] as String?) ?? 'https://www.dailymotion.com/video/$id';
    final thumb = (item['thumbnail_480_url'] ?? item['thumbnail_url']) as String?;
    final owner = item['owner.screenname'] as String?;
    out.add(
      CatalogEntry(
        urlOrId: url,
        canonicalId: 'dm:$id',
        title: title,
        subtitle: owner ?? 'Dailymotion',
        coverUrl: thumb,
        mediaType: MediaType.video,
        providerType: ProviderType.custom,
        siteName: 'DAILYMOTION',
      ),
    );
  }
  return out;
}

/// Extracts and sanitizes distraction-free chapter text from a novel chapter HTML page.
NovelChapterContent parseNovelChapterHtml(String htmlBody, String pageUrl) {
  final doc = html_parser.parse(htmlBody);
  // Strip noisy tags first
  for (final noisy in doc.querySelectorAll(
    'script, style, noscript, iframe, nav, footer, header, aside, .ads, .ad, .advertisement, .comments, #comments',
  )) {
    noisy.remove();
  }

  final title = doc
          .querySelector('h1, .chapter-title, .chr-title, .txtnav h1, title')
          ?.text
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim() ??
      'Chapter';

  const contentSelectors = [
    '.chapter-inner',
    '.chapter-content',
    '#chapter-content',
    '#chr-content',
    '.reading-content',
    '.txtnav',
    'main .content',
    '.read-content',
    '.content-body',
    'article',
  ];

  dom.Element? container;
  for (final sel in contentSelectors) {
    final cand = doc.querySelector(sel);
    if (cand != null && cand.text.trim().length >= 120) {
      container = cand;
      break;
    }
  }
  container ??= doc.body;

  final paragraphs = <String>[];
  if (container != null) {
    final pTags = container.querySelectorAll('p');
    if (pTags.length >= 2) {
      for (final p in pTags) {
        final t = p.text.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (t.isNotEmpty) paragraphs.add(t);
      }
    } else {
      for (final raw in container.text.split(RegExp(r'\n+'))) {
        final t = raw.trim();
        if (t.length >= 2) paragraphs.add(t);
      }
    }
  }

  String? findNav(List<String> labels) {
    for (final a in doc.querySelectorAll('a[href]')) {
      final text = a.text.toLowerCase().trim();
      final rel = (a.attributes['rel'] ?? '').toLowerCase();
      final cls = (a.attributes['class'] ?? '').toLowerCase();
      if (labels.any((l) => text.contains(l) || rel == l || cls.contains(l))) {
        final resolved = _resolveUrl(pageUrl, a.attributes['href']);
        if (resolved.startsWith('http')) return resolved;
      }
    }
    return null;
  }

  return NovelChapterContent(
    title: title,
    paragraphs: paragraphs.isNotEmpty
        ? paragraphs
        : const ['Unable to extract readable chapter text cleanly. Try opening the source page in WebView or browser.'],
    prevUrl: findNav(['prev', 'previous', '上一章']),
    nextUrl: findNav(['next', '下一章']),
    sourceUrl: pageUrl,
  );
}

/// Extracts ordered comic page image URLs from a Manga/Manhwa chapter HTML page.
ComicChapterPages parseComicChapterHtml(String htmlBody, String pageUrl) {
  final doc = html_parser.parse(htmlBody);
  const imgSelectors = [
    '#readerarea img',
    '.reading-content img',
    '.chapter-content img',
    '.container-chapter-reader img',
    'img.wp-manga-chapter-img',
    'main img',
  ];

  final urls = <String>[];
  final seen = <String>{};
  for (final sel in imgSelectors) {
    final imgs = doc.querySelectorAll(sel);
    if (imgs.isEmpty) continue;
    for (final img in imgs) {
      final src = _pickImgSrc(img, pageUrl);
      if (src == null) continue;
      final lower = src.toLowerCase();
      if (lower.contains('logo') ||
          lower.contains('avatar') ||
          lower.contains('icon') ||
          lower.contains('banner')) {
        continue;
      }
      if (seen.add(src)) urls.add(src);
    }
    if (urls.length >= 2) break;
  }

  return ComicChapterPages(
    imageUrls: urls,
    headers: {'Referer': pageUrl},
  );
}

/// Extracts direct MP4/HLS `.m3u8` streams and iframe embed URLs from a video/episode page.
List<VideoStreamSource> parseVideoStreamsHtml(String htmlBody, String pageUrl) {
  final streams = <VideoStreamSource>[];
  final seen = <String>{};

  void addStream(String label, String rawUrl, bool direct) {
    final resolved = _resolveUrl(pageUrl, rawUrl.replaceAll(r'\/', '/'));
    if (!resolved.startsWith('http') || !seen.add(resolved)) return;
    streams.add(
      VideoStreamSource(
        label: label,
        url: resolved,
        isDirectStream: direct,
        headers: {'Referer': pageUrl},
      ),
    );
  }

  // 1. Direct MP4 / HLS (.m3u8) URLs embedded in HTML or JS state
  final mediaRegex = RegExp(
    r'''https?:\\?/\\?/[^"'\s<>\\]+\.(?:m3u8|mp4)(?:\?[^"'\s<>\\]*)?''',
    caseSensitive: false,
  );
  var idx = 1;
  for (final m in mediaRegex.allMatches(htmlBody)) {
    final raw = m.group(0)!;
    final isHls = raw.toLowerCase().contains('.m3u8');
    addStream('Direct ${isHls ? 'HLS' : 'MP4'} #$idx', raw, true);
    idx++;
    if (idx > 6) break;
  }

  // 2. Embedded iframe players
  final doc = html_parser.parse(htmlBody);
  var srv = 1;
  for (final iframe in doc.querySelectorAll('iframe[src], iframe[data-src]')) {
    final src = iframe.attributes['src'] ?? iframe.attributes['data-src'];
    if (src == null || src.trim().isEmpty) continue;
    final lower = src.toLowerCase();
    if (lower.contains('ads') || lower.contains('disqus') || lower.contains('facebook')) {
      continue;
    }
    final host = Uri.tryParse(_resolveUrl(pageUrl, src))?.host ?? 'Embed';
    addStream('Server $srv ($host)', src, false);
    srv++;
    if (srv > 6) break;
  }

  // 3. Fallback: page itself as WebView player
  if (streams.isEmpty) {
    addStream('Source Web Player', pageUrl, false);
  }
  return streams;
}

// ---------------------------------------------------------------------------
// Live Catalog, Reader & Player Service
// ---------------------------------------------------------------------------

class CatalogService {
  CatalogService({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null {
    _mangadex = MangaDexProvider(client: _client);
    _anilist = AniListProvider(client: _client);
  }

  final http.Client _client;
  final bool _ownsClient;
  late final MangaDexProvider _mangadex;
  late final AniListProvider _anilist;

  static const Map<String, String> _headers = {
    HttpHeaders.userAgentHeader:
        'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
    HttpHeaders.acceptLanguageHeader: 'en-US,en;q=0.9,zh-CN;q=0.8',
  };

  Future<CatalogResult> fetchCatalog({
    required SourceDefinition source,
    String query = '',
    CatalogSort sort = CatalogSort.popular,
    String? genre,
  }) async {
    final cleanQ = query.trim();

    try {
      // Dedicated high-reliability API providers
      if (source.id == 'mangadex') {
        final entries = await _mangadex.searchCatalog(query: cleanQ);
        return CatalogResult(entries: entries, sourceUrl: source.browseUrl);
      }
      if (source.id == 'anilist_donghua' || source.id == 'anilist_anime') {
        final entries = await _anilist.searchCatalog(
          query: cleanQ,
          donghuaOnly: source.isDonghua,
          mediaType: 'ANIME',
        );
        return CatalogResult(entries: entries, sourceUrl: source.browseUrl);
      }
      if (source.id == 'dailymotion') {
        final q = cleanQ.isEmpty ? 'donghua audiobook' : cleanQ;
        final uri = Uri.https('api.dailymotion.com', '/videos', {
          'search': q,
          'limit': '24',
          'sort': sort == CatalogSort.latest ? 'recent' : 'visited',
          'fields': 'id,title,url,thumbnail_480_url,owner.screenname',
        });
        final resp = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200) {
          return CatalogResult(entries: parseDailymotionApiJson(resp.body), sourceUrl: uri.toString());
        }
        return CatalogResult(
          entries: const [],
          errorMessage: 'Dailymotion API returned HTTP ${resp.statusCode}.',
          sourceUrl: source.browseUrl,
        );
      }
      if (source.id == 'youtube' && cleanQ.contains('youtube.com/feeds/videos.xml')) {
        final resp = await _client.get(Uri.parse(cleanQ), headers: _headers).timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200) {
          return CatalogResult(entries: parseYouTubeRssEntries(resp.body), sourceUrl: cleanQ);
        }
      }

      // Build browse/search URL for web sources
      final targetUrl = (cleanQ.isNotEmpty && source.searchUrlTemplate != null)
          ? source.searchUrlTemplate!.replaceAll('{q}', Uri.encodeQueryComponent(cleanQ))
          : (source.id == 'royalroad' && sort == CatalogSort.latest
              ? 'https://www.royalroad.com/fictions/latest-updates'
              : source.browseUrl);

      final uri = Uri.parse(targetUrl);
      final resp = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 18));
      if (_looksLikeChallenge(resp.statusCode, resp.body)) {
        return CatalogResult(
          entries: const [],
          challengeDetected: true,
          errorMessage:
              '${source.bannerTitle} returned a verification/challenge page (HTTP ${resp.statusCode}). Tap "Open in In-App WebView" below to browse or track directly.',
          sourceUrl: targetUrl,
        );
      }
      if (resp.statusCode != 200) {
        return CatalogResult(
          entries: const [],
          errorMessage: 'HTTP ${resp.statusCode} loading ${source.bannerTitle}.',
          sourceUrl: targetUrl,
        );
      }

      var entries = source.id == 'royalroad'
          ? parseRoyalRoadCatalogHtml(resp.body, targetUrl)
          : parseGenericHtmlCatalog(resp.body, targetUrl, source);

      if (entries.isEmpty && source.id == 'qidian') {
        // Fallback: extract book IDs directly from m.qidian.com HTML/JSON
        final regex = RegExp(r'/book/(\d{6,})');
        final seen = <String>{};
        for (final m in regex.allMatches(resp.body)) {
          final id = m.group(1)!;
          if (!seen.add(id)) continue;
          entries.add(
            CatalogEntry(
              urlOrId: 'https://m.qidian.com/book/$id/',
              canonicalId: id,
              title: 'Qidian Book $id',
              subtitle: 'Qidian • Tap to load details',
              mediaType: MediaType.novel,
              providerType: ProviderType.qidian,
              siteName: 'Qidian',
            ),
          );
          if (entries.length >= 20) break;
        }
      }

      if (genre != null && genre.isNotEmpty && genre != 'All') {
        final g = genre.toLowerCase();
        final matched = entries
            .where((e) =>
                e.title.toLowerCase().contains(g) ||
                (e.subtitle?.toLowerCase().contains(g) ?? false))
            .toList();
        if (matched.isNotEmpty) entries = matched;
      }

      return CatalogResult(entries: entries, sourceUrl: targetUrl);
    } catch (exc) {
      return CatalogResult(
        entries: const [],
        errorMessage: 'Could not reach ${source.bannerTitle}: $exc',
        sourceUrl: source.browseUrl,
      );
    }
  }

  Future<NovelChapterContent> fetchNovelChapter(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return NovelChapterContent(
        title: 'Invalid Chapter URL',
        paragraphs: ['Cannot open malformed chapter link: $url'],
        sourceUrl: url,
      );
    }
    try {
      final resp = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) {
        return NovelChapterContent(
          title: 'Chapter Unavailable',
          paragraphs: [
            'Could not load chapter (HTTP ${resp.statusCode}). Open in WebView or browser if the site requires verification or login.',
          ],
          sourceUrl: url,
        );
      }
      // Check Qidian SSR JSON fallback first when reading m.qidian.com chapters
      final parsed = parseNovelChapterHtml(resp.body, url);
      if (parsed.paragraphs.length == 1 && url.contains('qidian.com')) {
        final ssrTitle = cleanText(
          RegExp(r'"chapterName"\s*:\s*"([^"]+)"').firstMatch(resp.body)?.group(1),
        );
        final bodyHint = RegExp(r'/book/(\d{5,})').firstMatch(url)?.group(1);
        if (ssrTitle != null || bodyHint != null) {
          return NovelChapterContent(
            title: ssrTitle ?? parsed.title,
            paragraphs: parsed.paragraphs,
            prevUrl: parsed.prevUrl,
            nextUrl: parsed.nextUrl,
            sourceUrl: url,
          );
        }
      }
      return parsed;
    } catch (exc) {
      return NovelChapterContent(
        title: 'Offline / Network Error',
        paragraphs: [
          'Could not reach the source right now ($exc). Check your connection or open the chapter in the browser.',
        ],
        sourceUrl: url,
      );
    }
  }

  Future<ComicChapterPages> fetchComicPages(String url, {String? chapterId}) async {
    // Direct MangaDex at-home API support for instant, ad-free pages!
    final mdMatch = RegExp(r'mangadex\.org/chapter/([0-9a-f-]{20,})', caseSensitive: false)
        .firstMatch(url);
    final mdId = chapterId ?? mdMatch?.group(1);
    if (mdId != null && RegExp(r'^[0-9a-f-]{20,}$', caseSensitive: false).hasMatch(mdId)) {
      try {
        final resp = await _client
            .get(Uri.parse('https://api.mangadex.org/at-home/server/$mdId'), headers: _headers)
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200) {
          final json = jsonDecode(resp.body) as Map<String, Object?>;
          final baseUrl = json['baseUrl'] as String?;
          final chap = json['chapter'] as Map<String, Object?>?;
          final hash = chap?['hash'] as String?;
          final data = (chap?['data'] as List<Object?>?)?.whereType<String>().toList() ??
              const <String>[];
          if (baseUrl != null && hash != null && data.isNotEmpty) {
            return ComicChapterPages(
              imageUrls: data.map((f) => '$baseUrl/data/$hash/$f').toList(),
            );
          }
        }
      } catch (_) {
        // fall through to HTML extraction
      }
    }

    final parsedUri = Uri.tryParse(url);
    if (parsedUri == null ||
        (parsedUri.scheme != 'http' && parsedUri.scheme != 'https')) {
      return const ComicChapterPages(imageUrls: []);
    }
    try {
      final resp = await _client.get(parsedUri, headers: _headers).timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) {
        return const ComicChapterPages(imageUrls: []);
      }
      return parseComicChapterHtml(resp.body, url);
    } catch (_) {
      return const ComicChapterPages(imageUrls: []);
    }
  }

  Future<List<VideoStreamSource>> fetchVideoStreams(String url) async {
    if (RegExp(r'\.(m3u8|mp4)(\?|$)', caseSensitive: false).hasMatch(url)) {
      return [
        VideoStreamSource(
          label: 'Direct Stream',
          url: url,
          isDirectStream: true,
        ),
      ];
    }
    final parsedUri = Uri.tryParse(url);
    if (parsedUri != null &&
        (parsedUri.scheme == 'http' || parsedUri.scheme == 'https')) {
      try {
        final resp = await _client.get(parsedUri, headers: _headers).timeout(const Duration(seconds: 18));
        if (resp.statusCode == 200) {
          return parseVideoStreamsHtml(resp.body, url);
        }
      } catch (_) {}
    }
    return [
      VideoStreamSource(
        label: 'Source Web Player',
        url: url,
        isDirectStream: false,
      ),
    ];
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
