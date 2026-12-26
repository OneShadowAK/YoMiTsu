import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../../../core/net/headless_webview_bridge.dart';
import '../../../domain/models/media_type.dart';
import '../../../domain/models/scrape_result.dart';
import '../anti_bot_http_client.dart';
import '../html_image_extractor.dart';
import '../isolate_parser_runner.dart';
import '../parsers/verified_parsers.dart';
import '../providers/anilist_provider.dart';
import '../providers/mangadex_provider.dart';
import '../qidian_parser.dart';
import 'source_registry.dart';

enum CatalogSort { popular, latest, oldest }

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
    this.hasMore = false,
    this.page = 1,
    this.challengeDetected = false,
    this.errorMessage,
    this.sourceUrl,
    this.availableGenres = const [],
  });

  final List<CatalogEntry> entries;
  final bool hasMore;
  final int page;
  final bool challengeDetected;
  final String? errorMessage;
  final String? sourceUrl;
  final List<String> availableGenres;
}

/// Rejects social share widgets, external trackers, and standalone download links
/// mistakenly captured by broad episode selectors (e.g. WowTopix / MyDonghua / OnlyKDrama).
bool isSocialOrNonEpisodeLink(String href, String label) {
  final lowUrl = href.toLowerCase();
  final lowLabel = label.toLowerCase().trim();
  if (lowUrl.isEmpty || lowUrl.startsWith('javascript:') || lowUrl.startsWith('mailto:')) {
    return true;
  }
  const blockedUrlTokens = [
    'facebook.com',
    'fb.com',
    'twitter.com',
    'x.com/intent',
    'intent/tweet',
    'whatsapp',
    't.me/',
    'telegram.me',
    'pinterest.com',
    'reddit.com/submit',
    'linkedin.com/share',
    'tumblr.com/share',
    'addtoany',
    'sharer.php',
    '/share?',
    'disqus.com',
    'onesignal.com',
    'instagram.com',
    'youtube.com/channel',
  ];
  if (blockedUrlTokens.any(lowUrl.contains)) return true;

  const exactBadLabels = {
    'facebook',
    'twitter',
    'whatsapp',
    'telegram',
    'pinterest',
    'reddit',
    'share',
    'tweet',
    'download',
    'download now',
    'next',
    'prev',
    'previous',
    'home',
    'comments',
  };
  if (exactBadLabels.contains(lowLabel)) return true;
  if (lowLabel.startsWith('share on ') || lowLabel.startsWith('post on ')) return true;
  return false;
}

/// Scrapes real website-specific genres/tags from catalog HTML so every source
/// displays its own live tag list instead of hardcoded placeholder tags.
List<String> extractSourceGenresFromHtml(String htmlBody) {
  if (htmlBody.length < 120) return const [];
  final doc = html_parser.parse(htmlBody);
  final seen = <String>{};
  final out = <String>[];
  for (final el in doc.querySelectorAll(
    '.genxed a, .genre a, .genres a, .filter-genre a, ul.filter li a, '
    '.mgen a, .tag-links a, a[href*="/genre/"], a[href*="/genres/"], '
    'select[name*="genre"] option, input[name="genre[]"] + label',
  )) {
    var t = el.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isEmpty || t.length < 2 || t.length > 24) continue;
    final low = t.toLowerCase();
    if (low == 'all' || low == 'genres' || low == 'genre' || low == 'default' || low == 'any') {
      continue;
    }
    if (RegExp(r'^\d+$').hasMatch(t)) continue;
    if (seen.add(low)) out.add(t);
    if (out.length >= 24) break;
  }
  return out;
}

/// Scrapes genuine related/recommended series from a detail page rather than
/// showing dummy placeholder cards that reuse the current series cover.
List<CatalogEntry> extractRelatedSeriesFromDoc(
  dom.Document doc, {
  required String baseUrl,
  required String currentTitle,
  required MediaType mediaType,
  required String siteName,
}) {
  final out = <CatalogEntry>[];
  final seen = <String>{baseUrl};
  final lowCur = currentTitle.trim().toLowerCase();
  final containers = doc.querySelectorAll(
    '.related .bs, .related-anime .bs, .bixbox .listupd .bs, .related-series .item, '
    '.related-posts article, .similar-manga .item, .recommend-list .item, '
    '.listupd .bsx, #related-items .item',
  );
  for (final c in containers) {
    final a = c.querySelector('a[href]');
    if (a == null) continue;
    final href = _resolveUrl(baseUrl, a.attributes['href']);
    if (href.isEmpty || isSocialOrNonEpisodeLink(href, a.text) || !seen.add(href)) {
      continue;
    }
    final titleEl = c.querySelector('.tt, .title, h2, h3, h4, .name');
    final title = (titleEl?.text ?? a.attributes['title'] ?? a.text)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (title.isEmpty || title.toLowerCase() == lowCur) continue;
    final cover = HtmlImageExtractor.extractFirstFromContainer(c, baseUrl);
    if (cover == null || cover.isEmpty) continue;
    out.add(
      CatalogEntry(
        urlOrId: href,
        canonicalId: href,
        title: title,
        subtitle: siteName,
        coverUrl: cover,
        mediaType: mediaType,
        providerType: ProviderType.custom,
        siteName: siteName,
      ),
    );
    if (out.length >= 10) break;
  }
  return out;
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
  if (trimmed.startsWith('javascript:') || trimmed.startsWith('#')) return '';
  if (trimmed.startsWith('//')) return 'https:$trimmed';
  final base = Uri.tryParse(baseUrl);
  final parsed = Uri.tryParse(trimmed);
  if (parsed == null) return '';
  if (parsed.hasScheme) return parsed.toString();
  return base != null && base.hasScheme ? base.resolveUri(parsed).toString() : trimmed;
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
    final cover = HtmlImageExtractor.extractFirstFromContainer(item, baseUrl);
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

  // Prefer structured series cards common across QuickNovel/Madara/MangaStream/Themesia/Next.js portals.
  const cardSelectors = [
    '.listupd .bsx',
    '.anime-card',
    '.page-item-detail',
    '.ul-list1 .li-row',
    'div.list > div.row',
    '.novel-item',
    '.book-item',
    '.manga-list li',
    'article.read_list-story-item',
    '.item-summary',
    '.list-item',
    '#book_list .item',
    '.post',
    'article',
    'a[href*="/novel/"]',
    'a[href*="/book/"]',
    'a[href*="/manga/"]',
    'a[href*="/series/"]',
    'a[href*="/read/"]',
    'a[href*="/info/"]',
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
          lowerHref.contains('/tag/') ||
          lowerHref.contains('/chapter-') ||
          lowerHref.contains('/author/') ||
          lowerHref.contains('/page/')) {
        continue;
      }

      var title = link.attributes['title']?.trim() ??
          node.querySelector('.tt, .title, h2, h3, h4, .name, .tit')?.text.trim() ??
          node.querySelector('img')?.attributes['alt']?.trim() ??
          link.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (title.isEmpty || title.length < 2) continue;
      if (title.length > 100) title = '${title.substring(0, 97)}…';

      final cover = HtmlImageExtractor.extractFirstFromContainer(node, baseUrl);
      final ep = node
          .querySelector('.epxs, .chapter, .latest-chap, .status, .chapter-text')
          ?.text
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
              : ProviderType.custom,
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
  for (final noisy in doc.querySelectorAll(
    'script, style, noscript, iframe, nav, footer, header, aside, .ads, .ad, .advertisement, .comments, #comments, .notice-text, .slot-frame, .reader-ad-skip',
  )) {
    noisy.remove();
  }

  final title = doc
          .querySelector('h1, .chapter-title, .chr-title, .txtnav h1, h2.tit, title')
          ?.text
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim() ??
      'Chapter';

  const contentSelectors = [
    '#chapter-content',
    '#chr-content',
    '.chapter-inner',
    '.chapter-content',
    'div.txt',
    'div.text_story',
    '.reading-content',
    '.txtnav',
    'div.prose',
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
        : const [
            'Unable to extract readable chapter text cleanly. Try opening the chapter externally if the host requires interactive verification.',
          ],
    prevUrl: findNav(['prev', 'previous', '上一章']),
    nextUrl: findNav(['next', '下一章']),
    sourceUrl: pageUrl,
  );
}

/// Extracts ordered comic page image URLs from a Manga/Manhwa chapter HTML page
/// (supporting `ts_reader.run`, MangaKatana `thzq`, Natsu `data-image-data`,
/// WeebCentral `#chapter-images`, Madara, and lazy-load attributes).
ComicChapterPages parseComicChapterHtml(String htmlBody, String pageUrl) {
  final origin = (() {
    final u = Uri.tryParse(pageUrl);
    return (u != null && u.hasScheme && u.host.isNotEmpty)
        ? '${u.scheme}://${u.host}/'
        : pageUrl;
  })();

  // 1. Check MangaStream `ts_reader.run(...)`
  final tsImgs = parseMangaStreamReaderImages(htmlBody, pageUrl);
  if (tsImgs.length >= 2) {
    return ComicChapterPages(imageUrls: tsImgs, headers: {'Referer': origin});
  }

  // 2. Check MangaKatana `var thzq=[...]`
  final mkImgs = parseMangaKatanaImages(htmlBody, pageUrl);
  if (mkImgs.length >= 2) {
    return ComicChapterPages(imageUrls: mkImgs, headers: {'Referer': origin});
  }

  final doc = html_parser.parse(htmlBody);
  const imgSelectors = [
    '#chapter-images img',
    'section[data-image-data] img',
    'section[x-data~=scroll] > img',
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
      final src = HtmlImageExtractor.extractFromElement(img, pageUrl);
      if (src == null) continue;
      final lower = src.toLowerCase();
      if (lower.contains('logo') ||
          lower.contains('avatar') ||
          lower.contains('icon') ||
          lower.contains('banner') ||
          lower.contains('favicon') ||
          lower.contains('discord') ||
          lower.contains('kofi')) {
        continue;
      }
      if (seen.add(src)) urls.add(src);
    }
    if (urls.length >= 2) break;
  }

  return ComicChapterPages(
    imageUrls: urls,
    headers: {'Referer': origin},
  );
}

/// Extracts selectable server embeds & direct MP4/HLS `.m3u8` streams from a video/episode page,
/// including WordPress AnimeStream `select.mirror option` base64 `<iframe>` decoding.
List<VideoStreamSource> parseVideoStreamsHtml(String htmlBody, String pageUrl) {
  final origin = (() {
    final u = Uri.tryParse(pageUrl);
    return (u != null && u.hasScheme && u.host.isNotEmpty)
        ? '${u.scheme}://${u.host}/'
        : pageUrl;
  })();

  final decoded = decodeAnimeStreamMirrors(htmlBody, pageUrl);
  if (decoded.isNotEmpty) {
    return decoded
        .map(
          (s) => VideoStreamSource(
            label: s.label,
            url: s.url,
            isDirectStream: s.isDirectStream,
            headers: {'Referer': origin},
          ),
        )
        .toList();
  }

  return [
    VideoStreamSource(
      label: 'Source Web Player',
      url: pageUrl,
      isDirectStream: false,
      headers: {'Referer': origin},
    ),
  ];
}

// ---------------------------------------------------------------------------
// Live Catalog, Detail/TOC, Reader & Player Service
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
        'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    HttpHeaders.acceptLanguageHeader: 'en-US,en;q=0.9,zh-CN;q=0.8',
  };

  Map<String, String> _headersFor(String url, {Map<String, String>? extra}) {
    return AntiBotHttpClient.shared.buildHeaders(url, extra: extra);
  }

  String _formatPageUrl(String template, int page, {String? query}) {
    final p0 = (page - 1).clamp(0, 9999);
    final off = p0 * 24;
    var url = template
        .replaceAll('{p}', '$page')
        .replaceAll('{p0}', '$p0')
        .replaceAll('{off}', '$off');
    if (query != null) {
      url = url.replaceAll('{q}', Uri.encodeQueryComponent(query));
    }
    return url;
  }

  Future<CatalogResult> fetchCatalog({
    required SourceDefinition source,
    String query = '',
    CatalogSort sort = CatalogSort.popular,
    String? genre,
    int page = 1,
  }) async {
    final cleanQ = query.trim();

    try {
      // 0. Qidian `_csrfToken` mobile JSON API with HTML fallback
      if (source.id == 'qidian') {
        try {
          final homeResp = await _client
              .get(Uri.parse('https://m.qidian.com/'), headers: _headersFor('https://m.qidian.com/'))
              .timeout(const Duration(seconds: 12));
          final csrf = extractQidianCsrfToken(homeResp.headers) ?? '';
          if (csrf.isNotEmpty) {
            final apiUrl = cleanQ.isNotEmpty
                ? QidianApiAndSsrParser.searchUrl(cleanQ, page, csrf)
                : (sort == CatalogSort.latest
                    ? QidianApiAndSsrParser.categoryListUrl(page, csrf)
                    : QidianApiAndSsrParser.rankCatalogUrl(page, csrf));
            final apiResp = await _client
                .get(
                  Uri.parse(apiUrl),
                  headers: {
                    ..._headersFor('https://m.qidian.com/'),
                    'Cookie': '_csrfToken=$csrf',
                    'Accept': 'application/json',
                  },
                )
                .timeout(const Duration(seconds: 14));
            if (apiResp.statusCode == 200) {
              final items = await IsolateParserRunner.parse(
                apiResp.body,
                QidianApiAndSsrParser.parseMajaxCatalogJson,
              );
              if (items.isNotEmpty) {
                return CatalogResult(
                  entries: items,
                  hasMore: items.length >= 10,
                  page: page,
                  sourceUrl: apiUrl,
                );
              }
            }
          }
        } catch (_) {
          // Fall through cleanly to SSR/HTML extractor below.
        }
      }

      // 1. AsuraScans JSON API (Cloudflare-free!)
      if (source.engine == 'asurascans_api') {
        final offset = (page - 1) * 24;
        final params = <String, String>{
          'offset': '$offset',
          'limit': '24',
          if (cleanQ.isNotEmpty) 'search': cleanQ,
          'order': sort == CatalogSort.popular ? 'popular' : 'update',
          if (sort == CatalogSort.oldest) 'dir': 'asc',
        };
        final uri = Uri.https('api.asurascans.com', '/api/series', params);
        final resp = await _client
            .get(uri, headers: _headersFor('https://asurascans.com/'))
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200) {
          var entries = parseAsuraScansApiList(resp.body);
          if (sort == CatalogSort.oldest && entries.length > 1) {
            entries = entries.reversed.toList();
          }
          return CatalogResult(
            entries: entries,
            hasMore: entries.length >= 20,
            page: page,
            sourceUrl: uri.toString(),
          );
        }
        return CatalogResult(
          entries: const [],
          page: page,
          errorMessage: 'AsuraScans API returned HTTP ${resp.statusCode}.',
          sourceUrl: source.browseUrl,
        );
      }

      // 2. FlameComics JSON API
      if (source.engine == 'flamecomics_api') {
        final uri = Uri.parse('https://flamecomics.xyz/api/series');
        final resp = await _client
            .get(uri, headers: _headersFor('https://flamecomics.xyz/'))
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200) {
          final all = List<CatalogEntry>.from(
            parseFlameComicsApiList(resp.body, query: cleanQ),
          );
          if (sort == CatalogSort.latest) {
            all.sort((a, b) => (int.tryParse(b.canonicalId.split(':').last) ?? 0)
                .compareTo(int.tryParse(a.canonicalId.split(':').last) ?? 0));
          } else if (sort == CatalogSort.oldest) {
            all.sort((a, b) => (int.tryParse(a.canonicalId.split(':').last) ?? 0)
                .compareTo(int.tryParse(b.canonicalId.split(':').last) ?? 0));
          }
          final start = (page - 1) * 24;
          final paged = start < all.length
              ? all.sublist(start, (start + 24).clamp(0, all.length))
              : const <CatalogEntry>[];
          return CatalogResult(
            entries: paged,
            hasMore: start + 24 < all.length,
            page: page,
            sourceUrl: uri.toString(),
          );
        }
        return CatalogResult(
          entries: const [],
          page: page,
          errorMessage: 'FlameComics API returned HTTP ${resp.statusCode}.',
          sourceUrl: source.browseUrl,
        );
      }

      // 3. KissKH JSON API with mirror failover (`kisskh.co`, `kisskh.is`, `kisskh.org`)
      if (source.engine == 'kisskh_api') {
        final order = sort == CatalogSort.latest ? '2' : '1';
        for (final host in const ['kisskh.co', 'kisskh.is', 'kisskh.org']) {
          try {
            final uri = cleanQ.isNotEmpty
                ? Uri.https(host, '/api/DramaList/Search', {
                    'q': cleanQ,
                    'type': '0',
                  })
                : Uri.https(host, '/api/DramaList/List', {
                    'page': '$page',
                    'type': '0',
                    'sub': '0',
                    'country': '0',
                    'status': '0',
                    'order': order,
                    'pageSize': '24',
                  });
            final resp = await _client
                .get(uri, headers: _headersFor('https://$host/'))
                .timeout(const Duration(seconds: 12));
            if (resp.statusCode == 200) {
              final body = resp.body.trim();
              final entries = await IsolateParserRunner.parse(
                body.startsWith('[') ? '{"data":$body}' : body,
                parseKissKhListJson,
              );
              if (entries.isNotEmpty) {
                return CatalogResult(
                  entries: entries,
                  hasMore: cleanQ.isEmpty && entries.length >= 18,
                  page: page,
                  sourceUrl: uri.toString(),
                );
              }
            }
          } catch (_) {
            // Try next KissKH mirror.
          }
        }
        return CatalogResult(
          entries: const [],
          page: page,
          errorMessage: 'Could not reach KissKH mirrors (kisskh.co / kisskh.is / kisskh.org).',
          sourceUrl: source.browseUrl,
        );
      }

      // 4. Dedicated MangaDex / AniList / Dailymotion / YouTube APIs
      if (source.id == 'mangadex') {
        final entries = await _mangadex.searchCatalog(
          query: cleanQ,
          orderBy: sort.name,
          page: page,
        );
        return CatalogResult(
          entries: entries,
          hasMore: entries.length >= 18,
          page: page,
          sourceUrl: source.browseUrl,
        );
      }
      if (source.id == 'anilist_donghua' || source.id == 'anilist_anime') {
        final paged = await _anilist.searchCatalogPaged(
          query: cleanQ,
          donghuaOnly: source.isDonghua,
          animeJapanOnly: !source.isDonghua,
          mediaType: 'ANIME',
          page: page,
          sortByLatest: sort == CatalogSort.latest,
        );
        return CatalogResult(
          entries: paged.entries,
          hasMore: paged.hasNextPage,
          page: page,
          sourceUrl: source.browseUrl,
        );
      }
      if (source.engine == 'donghuaworld_api') {
        final uri = cleanQ.isNotEmpty
            ? Uri.https('donghuaworld.com', '/api/search', {'q': cleanQ})
            : (sort == CatalogSort.popular
                ? Uri.https('donghuaworld.com', '/api/series/popular', {
                    'tab': 'weekly',
                    'limit': '24',
                  })
                : Uri.https('donghuaworld.com', '/api/series/latest-updates', {
                    'page': '$page',
                    'limit': '30',
                  }));
        final resp = await _client
            .get(uri, headers: _headersFor('https://donghuaworld.com/'))
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200) {
          final decoded = jsonDecode(resp.body);
          final rawList = decoded is List<Object?>
              ? decoded
              : (decoded is Map<String, Object?>
                  ? ((decoded['data'] as List<Object?>?) ?? const <Object?>[])
                  : const <Object?>[]);
          final seenSlugs = <String>{};
          final entries = <CatalogEntry>[];
          for (final item in rawList) {
            if (item is! Map<String, Object?>) continue;
            final slug = (item['series_slug'] ?? item['slug'] ?? '').toString().trim();
            final title = (item['series_title'] ?? item['title'] ?? '').toString().trim();
            if (slug.isEmpty || title.isEmpty || !seenSlugs.add(slug)) continue;
            final rawCover = (item['series_poster'] ??
                    item['poster_url'] ??
                    item['series_cover'] ??
                    item['cover_url'] ??
                    item['episode_thumbnail'])
                ?.toString();
            final cover = (rawCover != null && rawCover.isNotEmpty)
                ? (rawCover.startsWith('http')
                    ? rawCover
                    : 'https://donghuaworld.com${rawCover.startsWith('/') ? '' : '/'}$rawCover')
                : null;
            final epNum = item['episode_number'];
            final subType = item['subtitle_type']?.toString();
            final subtitle = epNum != null
                ? 'Ep. $epNum${subType != null && subType.isNotEmpty ? ' • $subType' : ''}'
                : (item['release_status']?.toString() ?? 'DonghuaWorld');
            entries.add(
              CatalogEntry(
                urlOrId: 'https://donghuaworld.com/api/series/$slug',
                canonicalId: 'donghuaworld:$slug',
                title: title,
                subtitle: subtitle,
                coverUrl: cover,
                mediaType: MediaType.donghua,
                providerType: ProviderType.custom,
                siteName: source.bannerTitle,
              ),
            );
          }
          return CatalogResult(
            entries: entries,
            hasMore: cleanQ.isEmpty && sort == CatalogSort.latest && rawList.length >= 20,
            page: page,
            sourceUrl: uri.toString(),
          );
        }
        return CatalogResult(
          entries: const [],
          page: page,
          errorMessage: 'DonghuaWorld API returned HTTP ${resp.statusCode}.',
          sourceUrl: uri.toString(),
        );
      }
      if (source.engine == 'dailymotion_api') {
        final q = cleanQ.isEmpty ? 'donghua audiobook' : cleanQ;
        final uri = Uri.https('api.dailymotion.com', '/videos', {
          'search': q,
          'limit': '24',
          'page': '$page',
          'sort': sort == CatalogSort.latest ? 'recent' : 'visited',
          'fields': 'id,title,url,thumbnail_480_url,owner.screenname',
        });
        final resp = await _client
            .get(uri, headers: _headers)
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200) {
          final entries = parseDailymotionApiJson(resp.body);
          return CatalogResult(
            entries: entries,
            hasMore: entries.length >= 20,
            page: page,
            sourceUrl: uri.toString(),
          );
        }
        return CatalogResult(
          entries: const [],
          page: page,
          errorMessage: 'Dailymotion API returned HTTP ${resp.statusCode}.',
          sourceUrl: source.browseUrl,
        );
      }
      if (source.engine == 'youtube_rss' &&
          cleanQ.contains('youtube.com/feeds/videos.xml')) {
        final resp = await _client
            .get(Uri.parse(cleanQ), headers: _headers)
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200) {
          return CatalogResult(
            entries: parseYouTubeRssEntries(resp.body),
            page: page,
            sourceUrl: cleanQ,
          );
        }
      }

      // 5. Paginated HTML catalog fetching for QuickNovel / Kotatsu / AnimeStream sites
      var template = (cleanQ.isNotEmpty && source.searchUrlTemplate != null)
          ? source.searchUrlTemplate!
          : ((sort == CatalogSort.latest || sort == CatalogSort.oldest) &&
                  source.latestUrl != null
              ? source.latestUrl!
              : source.browseUrl);
      // Pass real website sort parameters for Popular / Latest / Oldest.
      if (cleanQ.isEmpty && source.engine == 'weebcentral') {
        template = template.replaceAll(
          RegExp(r'order=(Ascending|Descending)'),
          sort == CatalogSort.oldest ? 'order=Ascending' : 'order=Descending',
        );
      }
      if (cleanQ.isEmpty && source.engine == 'animestream' && template.contains('order=')) {
        template = sort == CatalogSort.popular
            ? template.replaceAll(RegExp(r'order=\w+'), 'order=popular')
            : template.replaceAll(RegExp(r'order=\w+'), 'order=update');
      }
      final targetUrl = _formatPageUrl(template, page, query: cleanQ);
      final uri = Uri.parse(targetUrl);
      final extra = source.engine == 'weebcentral'
          ? const {'HX-Request': 'true'}
          : null;
      await AntiBotHttpClient.shared.ensureLoaded();
      final resp = await _client
          .get(uri, headers: _headersFor(targetUrl, extra: extra))
          .timeout(const Duration(seconds: 18));

      var htmlBody = HeadlessWebViewBridge.sanitizeExternalHtml(resp.body);
      final isChallenge = isCloudflareChallengeResponse(
            statusCode: resp.statusCode,
            body: resp.body,
            headers: resp.headers,
          ) ||
          _looksLikeChallenge(resp.statusCode, resp.body);
      final isSpaShell = resp.statusCode == 200 &&
          htmlBody.length < 22000 &&
          (source.id == 'donghuaworld' || source.id == 'onetouchtv');

      if (isChallenge || isSpaShell) {
        // Attempt silent background Cloudflare/JS solve (no manual Verify in App prompt!)
        final solvedHtml = await HeadlessWebViewBridge.instance.solveAndFetchHtml(
          targetUrl,
          timeout: const Duration(seconds: 16),
        );
        if (solvedHtml != null && solvedHtml.length >= 400) {
          htmlBody = solvedHtml;
        } else if (isChallenge) {
          return CatalogResult(
            entries: const [],
            page: page,
            challengeDetected: true,
            errorMessage:
                '${source.bannerTitle} is still running background Cloudflare verification (HTTP ${resp.statusCode}). Tap Retry in a moment.',
            sourceUrl: targetUrl,
          );
        }
      } else if (resp.statusCode != 200) {
        return CatalogResult(
          entries: const [],
          page: page,
          errorMessage: 'HTTP ${resp.statusCode} loading ${source.bannerTitle}.',
          sourceUrl: targetUrl,
        );
      }

      List<CatalogEntry> entries;
      switch (source.engine) {
        case 'weebcentral':
          entries = parseWeebCentralCatalogHtml(htmlBody, targetUrl);
        case 'wuxiaclick':
          entries = parseWuxiaClickCatalogHtml(htmlBody, targetUrl);
        case 'novelbuddy':
        case 'wtrlab':
          entries = parseNextDataNovelCatalog(
            htmlBody,
            targetUrl,
            source.bannerTitle,
          );
          if (entries.isEmpty) {
            entries = parseGenericHtmlCatalog(htmlBody, targetUrl, source);
          }
        case 'animestream':
          entries = parseAnimeStreamCatalogHtml(
            htmlBody,
            targetUrl,
            source.bannerTitle,
            source.mediaType,
          );
          if (entries.isEmpty) {
            entries = parseGenericHtmlCatalog(htmlBody, targetUrl, source);
          }
        case 'novelfull_family':
          entries = parseNovelFullFamilyCatalogHtml(
            htmlBody,
            targetUrl,
            source.bannerTitle,
          );
          if (entries.isEmpty) {
            entries = parseGenericHtmlCatalog(htmlBody, targetUrl, source);
          }
        case 'freewebnovel':
          entries = parseFreeWebNovelCatalogHtml(htmlBody, targetUrl);
          if (entries.isEmpty) {
            entries = parseGenericHtmlCatalog(htmlBody, targetUrl, source);
          }
        default:
          entries = source.id == 'royalroad'
              ? parseRoyalRoadCatalogHtml(htmlBody, targetUrl)
              : parseGenericHtmlCatalog(htmlBody, targetUrl, source);
      }
      final availableGenres = extractSourceGenresFromHtml(htmlBody);
      // Deterministic Oldest fallback when source omits native ascending sort params.
      if (cleanQ.isEmpty &&
          sort == CatalogSort.oldest &&
          source.engine != 'weebcentral' &&
          entries.length > 1) {
        final hasChNums = entries.any(
          (e) => RegExp(r'\d+').hasMatch(e.subtitle ?? ''),
        );
        if (hasChNums) {
          entries.sort((a, b) {
            final na = double.tryParse(
                    RegExp(r'(\d+(?:\.\d+)?)').firstMatch(a.subtitle ?? '')?.group(1) ?? '') ??
                double.infinity;
            final nb = double.tryParse(
                    RegExp(r'(\d+(?:\.\d+)?)').firstMatch(b.subtitle ?? '')?.group(1) ?? '') ??
                double.infinity;
            return na.compareTo(nb);
          });
        } else {
          entries = entries.reversed.toList();
        }
      }

      if (entries.isEmpty && source.id == 'qidian') {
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
          if (entries.length >= 24) break;
        }
      }

      if (genre != null && genre.isNotEmpty && genre != 'All') {
        final g = genre.toLowerCase();
        final matched = entries
            .where(
              (e) =>
                  e.title.toLowerCase().contains(g) ||
                  (e.subtitle?.toLowerCase().contains(g) ?? false),
            )
            .toList();
        if (matched.isNotEmpty) entries = matched;
      }

      final supportsPaging = template.contains('{p}') ||
          template.contains('{p0}') ||
          template.contains('{off}');
      return CatalogResult(
        entries: entries,
        hasMore: supportsPaging && entries.length >= 8,
        page: page,
        sourceUrl: targetUrl,
        availableGenres: availableGenres,
      );
    } catch (exc) {
      return CatalogResult(
        entries: const [],
        page: page,
        errorMessage: 'Could not reach ${source.bannerTitle}: $exc',
        sourceUrl: source.browseUrl,
      );
    }
  }

  /// Fetches full metadata & complete chapter/episode table of contents for any
  /// catalog entry so `SourceCatalogPage` opens a rich native `SeriesDetailPage`.
  Future<SeriesDetailPayload> fetchSeriesDetailAndChapters({
    required SourceDefinition source,
    required CatalogEntry entry,
  }) async {
    try {
      // AniList metadata + auto-resolve playable episodes from AnimeXin/DonghuaStream/NarulDonghua/LMAnime/Anime4i!
      if (source.engine == 'anilist_gql' ||
          entry.urlOrId.toLowerCase().contains('anilist.co/')) {
        final scrape = await _anilist.fetch(entry.canonicalId, entry.urlOrId);
        final parsed = scrape.data;
        final searchTitle = (parsed?.titleCn ?? entry.title).trim();
        final resolvedEpisodes = await _resolvePlayableEpisodesForTitle(
          searchTitle,
          isDonghua: source.isDonghua || entry.mediaType == MediaType.donghua,
        );
        return SeriesDetailPayload(
          title: searchTitle,
          url: entry.urlOrId,
          mediaType: parsed?.mediaType ?? entry.mediaType,
          status: parsed?.statusText,
          description: parsed?.description,
          coverUrl: parsed?.coverUrl ?? entry.coverUrl,
          genres: parsed?.genres ?? const [],
          chapters: resolvedEpisodes.isNotEmpty
              ? resolvedEpisodes
              : (parsed?.recentChapters ?? const [])
                  .map(
                    (c) => SeriesTocChapter(
                      title: c.title,
                      url: c.url ?? entry.urlOrId,
                      chapterId: c.chapterId,
                      publishedAt: c.sourceUpdatedAt,
                    ),
                  )
                  .toList(),
        );
      }

      // AsuraScans JSON API detail + chapters
      if (source.engine == 'asurascans_api') {
        final slug = RegExp(r'/(?:comics|series)/([^/?#]+)')
            .firstMatch(entry.urlOrId)
            ?.group(1);
        if (slug != null) {
          final dResp = await _client
              .get(
                Uri.parse('https://api.asurascans.com/api/series/$slug'),
                headers: _headersFor('https://asurascans.com/'),
              )
              .timeout(const Duration(seconds: 15));
          final cResp = await _client
              .get(
                Uri.parse('https://api.asurascans.com/api/series/$slug/chapters'),
                headers: _headersFor('https://asurascans.com/'),
              )
              .timeout(const Duration(seconds: 15));
          String? desc;
          String? status;
          String? cover = entry.coverUrl;
          var genres = const <String>[];
          if (dResp.statusCode == 200) {
            final d = (jsonDecode(dResp.body) as Map<String, Object?>)['data'];
            if (d is Map<String, Object?>) {
              desc = (d['description'] ?? d['summary']) as String?;
              status = d['status'] as String?;
              cover = (d['cover'] ?? d['cover_url'] ?? cover) as String?;
              final gs = d['genres'];
              if (gs is List<Object?>) {
                genres = gs
                    .map((g) => g is Map<String, Object?> ? g['name']?.toString() : g?.toString())
                    .whereType<String>()
                    .toList();
              }
            }
          }
          final chaps = cResp.statusCode == 200
              ? parseAsuraScansApiChapters(cResp.body, slug)
              : const <SeriesTocChapter>[];
          return SeriesDetailPayload(
            title: entry.title,
            url: entry.urlOrId,
            mediaType: MediaType.comic,
            status: status,
            description: desc,
            coverUrl: cover,
            genres: genres,
            chapters: chaps,
          );
        }
      }

      // DonghuaWorld public JSON API detail + episodes
      if (source.engine == 'donghuaworld_api' ||
          entry.urlOrId.contains('donghuaworld.com/api/series/') ||
          entry.urlOrId.contains('donghuaworld.com/series/')) {
        final slug = RegExp(r'donghuaworld\.com/(?:api/)?series/([^/?#]+)')
            .firstMatch(entry.urlOrId)
            ?.group(1);
        if (slug != null && slug.isNotEmpty) {
          final dResp = await _client
              .get(
                Uri.parse('https://donghuaworld.com/api/series/$slug'),
                headers: _headersFor('https://donghuaworld.com/'),
              )
              .timeout(const Duration(seconds: 15));
          final eResp = await _client
              .get(
                Uri.parse('https://donghuaworld.com/api/series/$slug/episodes'),
                headers: _headersFor('https://donghuaworld.com/'),
              )
              .timeout(const Duration(seconds: 15));
          String title = entry.title;
          String? desc;
          String? status;
          String? cover = entry.coverUrl;
          String? studio;
          var genres = const <String>[];
          if (dResp.statusCode == 200 && dResp.body.trim().startsWith('{')) {
            final d = jsonDecode(dResp.body) as Map<String, Object?>;
            title = (d['title']?.toString().trim().isNotEmpty == true)
                ? d['title'].toString().trim()
                : title;
            desc = d['synopsis']?.toString().trim();
            status = d['release_status']?.toString().trim();
            studio = d['studio']?.toString().trim();
            final rawCover = (d['poster_url'] ?? d['cover_url'] ?? d['thumbnail_url'])?.toString();
            if (rawCover != null && rawCover.isNotEmpty) {
              cover = rawCover.startsWith('http')
                  ? rawCover
                  : 'https://donghuaworld.com${rawCover.startsWith('/') ? '' : '/'}$rawCover';
            }
            final gs = d['genres'];
            if (gs is List<Object?>) {
              genres = gs
                  .map((g) => g is Map<String, Object?> ? g['name']?.toString() : g?.toString())
                  .whereType<String>()
                  .where((t) => t.trim().isNotEmpty)
                  .toList();
            }
          }
          final chapters = <SeriesTocChapter>[];
          if (eResp.statusCode == 200 && eResp.body.trim().startsWith('{')) {
            final ej = jsonDecode(eResp.body) as Map<String, Object?>;
            final eps = (ej['episodes'] as List<Object?>?) ?? const [];
            for (final ep in eps) {
              if (ep is! Map<String, Object?>) continue;
              final epSlug = ep['slug']?.toString().trim() ?? '';
              final epNum = ep['episode_number']?.toString().trim() ?? '';
              if (epSlug.isEmpty) continue;
              chapters.add(
                SeriesTocChapter(
                  title: epNum.isNotEmpty
                      ? 'Episode $epNum'
                      : (ep['title']?.toString() ?? epSlug),
                  url: 'https://donghuaworld.com/api/series/$slug/episode/$epSlug',
                  chapterId: ep['id']?.toString(),
                ),
              );
            }
          }
          return SeriesDetailPayload(
            title: title,
            url: entry.urlOrId,
            mediaType: MediaType.donghua,
            author: studio,
            status: status,
            description: desc,
            coverUrl: cover,
            genres: genres,
            chapters: chapters,
          );
        }
      }

      // KissKH API detail + episodes with mirror failover
      if (source.engine == 'kisskh_api') {
        final id = RegExp(r'[?&]id=(\d+)').firstMatch(entry.urlOrId)?.group(1);
        if (id != null) {
          for (final host in const ['kisskh.co', 'kisskh.is', 'kisskh.org']) {
            try {
              final resp = await _client
                  .get(
                    Uri.parse('https://$host/api/DramaList/Drama/$id?isq=false'),
                    headers: _headersFor('https://$host/'),
                  )
                  .timeout(const Duration(seconds: 12));
              if (resp.statusCode == 200) {
                final json = jsonDecode(resp.body) as Map<String, Object?>;
                final eps = (json['episodes'] as List<Object?>?) ?? const [];
                final chapters = <SeriesTocChapter>[];
                for (final ep in eps) {
                  if (ep is! Map<String, Object?>) continue;
                  final epId = ep['id']?.toString() ?? '';
                  final num = ep['number']?.toString() ?? '';
                  if (epId.isEmpty) continue;
                  chapters.add(
                    SeriesTocChapter(
                      title: 'Episode $num',
                      url: 'https://$host/Drama/Episode-$num?id=$id&ep=$epId',
                      chapterId: epId,
                    ),
                  );
                }
                return SeriesDetailPayload(
                  title: entry.title,
                  url: entry.urlOrId,
                  mediaType: MediaType.drama,
                  status: json['status'] as String?,
                  description: json['description'] as String?,
                  coverUrl: (json['thumbnail'] as String?) ?? entry.coverUrl,
                  chapters: chapters,
                );
              }
            } catch (_) {}
          }
        }
      }

      // FlameComics Next.js `__NEXT_DATA__` chapters
      if (source.engine == 'flamecomics_api') {
        final sid = RegExp(r'/series/(\d+)').firstMatch(entry.urlOrId)?.group(1);
        if (sid != null) {
          final resp = await _client
              .get(
                Uri.parse('https://flamecomics.xyz/series/$sid'),
                headers: _headersFor('https://flamecomics.xyz/'),
              )
              .timeout(const Duration(seconds: 16));
          if (resp.statusCode == 200) {
            final ndMatch = RegExp(
              r'<script[^>]*id="__NEXT_DATA__"[^>]*>(.*?)</script>',
              dotAll: true,
            ).firstMatch(resp.body);
            if (ndMatch != null) {
              final json = jsonDecode(ndMatch.group(1)!) as Map<String, Object?>;
              final pp = ((json['props'] as Map<String, Object?>?)?['pageProps']
                      as Map<String, Object?>?) ??
                  const {};
              final series = pp['series'] as Map<String, Object?>?;
              final chaps = (pp['chapters'] as List<Object?>?) ?? const [];
              final list = <SeriesTocChapter>[];
              for (final c in chaps) {
                if (c is! Map<String, Object?>) continue;
                final tok = c['token']?.toString() ?? '';
                final num = c['chapter']?.toString() ?? '';
                if (tok.isEmpty) continue;
                list.add(
                  SeriesTocChapter(
                    title: 'Chapter $num',
                    url: 'https://flamecomics.xyz/series/$sid/$tok',
                    chapterId: tok,
                  ),
                );
              }
              return SeriesDetailPayload(
                title: (series?['title'] as String?) ?? entry.title,
                url: entry.urlOrId,
                mediaType: MediaType.comic,
                description: series?['description'] as String?,
                status: series?['status'] as String?,
                coverUrl: entry.coverUrl,
                chapters: list,
              );
            }
          }
        }
      }

      // Generic HTML detail + AJAX chapter archive loader
      final uri = Uri.tryParse(entry.urlOrId);
      if (uri == null || !uri.hasScheme) {
        return SeriesDetailPayload(
          title: entry.title,
          url: entry.urlOrId,
          mediaType: entry.mediaType,
          coverUrl: entry.coverUrl,
        );
      }

      final resp = await _client
          .get(uri, headers: _headersFor(entry.urlOrId))
          .timeout(const Duration(seconds: 18));
      if (resp.statusCode != 200) {
        return SeriesDetailPayload(
          title: entry.title,
          url: entry.urlOrId,
          mediaType: entry.mediaType,
          coverUrl: entry.coverUrl,
        );
      }

      final doc = html_parser.parse(resp.body);
      final title = doc
              .querySelector('h1, h3.title, h3.tit, .novel-title, .entry-title')
              ?.text
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim() ??
          entry.title;
      final desc = doc
          .querySelector(
            '.desc-text, .summary__content, div.inner, .entry-content p, meta[name="description"]',
          )
          ?.let((el) => el.localName == 'meta' ? el.attributes['content'] : el.text)
          ?.replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final cover = HtmlImageExtractor.extractFirstFromContainer(
            doc.querySelector('div.book, div.pic, .summary_image, .thumb, figure.cover'),
            entry.urlOrId,
          ) ??
          entry.coverUrl;
      final author = doc
          .querySelector('a[href*="/author/"], .author-content a')
          ?.text
          .trim();
      final genres = doc
          .querySelectorAll('.genres-content a, div.info a[href*="genre"], .seriestugenre a')
          .map((e) => e.text.trim())
          .where((t) => t.isNotEmpty)
          .toSet()
          .toList();

      var chapters = <SeriesTocChapter>[];

      // WeebCentral HTMX full chapter list
      if (source.engine == 'weebcentral') {
        final sid = RegExp(r'/series/([A-Z0-9]+)').firstMatch(entry.urlOrId)?.group(1);
        if (sid != null) {
          final cResp = await _client
              .get(
                Uri.parse('https://weebcentral.com/series/$sid/full-chapter-list'),
                headers: _headersFor(
                  entry.urlOrId,
                  extra: const {'HX-Request': 'true'},
                ),
              )
              .timeout(const Duration(seconds: 15));
          if (cResp.statusCode == 200) {
            chapters = parseAjaxChapterListHtml(cResp.body, entry.urlOrId);
          }
        }
      }

      // AllNovel / NovelFull / ReadNovelFull AJAX chapter archive
      if (chapters.isEmpty && source.engine == 'novelfull_family') {
        final nid = RegExp(r'data-novel-id="(\d+)"').firstMatch(resp.body)?.group(1);
        if (nid != null) {
          final ajaxPath = source.id == 'readnovelfull'
              ? 'ajax/chapter-archive'
              : 'ajax-chapter-option';
          final ajaxUrl = '${uri.scheme}://${uri.host}/$ajaxPath?novelId=$nid';
          final aResp = await _client
              .get(
                Uri.parse(ajaxUrl),
                headers: _headersFor(
                  entry.urlOrId,
                  extra: const {'X-Requested-With': 'XMLHttpRequest'},
                ),
              )
              .timeout(const Duration(seconds: 15));
          if (aResp.statusCode == 200) {
            chapters = parseAjaxChapterListHtml(aResp.body, entry.urlOrId);
          }
        }
      }

      // FreeWebNovel `api/chapterlist.php`
      if (chapters.isEmpty && source.engine == 'freewebnovel') {
        final aid = RegExp(r'data-articleid="(\d+)"').firstMatch(resp.body)?.group(1);
        if (aid != null) {
          final aResp = await _client
              .post(
                Uri.parse('${uri.scheme}://${uri.host}/api/chapterlist.php'),
                headers: _headersFor(
                  entry.urlOrId,
                  extra: const {
                    'Content-Type': 'application/x-www-form-urlencoded',
                  },
                ),
                body: {'acode': aid},
              )
              .timeout(const Duration(seconds: 15));
          if (aResp.statusCode == 200) {
            chapters = parseAjaxChapterListHtml(aResp.body, entry.urlOrId);
          }
        }
      }

      // Madara `POST ajax/chapters/`
      if (chapters.isEmpty &&
          (source.engine == 'madara_novel' || source.engine == 'madara_comic')) {
        final ajaxUrl = '${entry.urlOrId.replaceFirst(RegExp(r'/$'), '')}/ajax/chapters/';
        final aResp = await _client
            .post(
              Uri.parse(ajaxUrl),
              headers: _headersFor(
                entry.urlOrId,
                extra: const {'X-Requested-With': 'XMLHttpRequest'},
              ),
            )
            .timeout(const Duration(seconds: 15));
        if (aResp.statusCode == 200) {
          chapters = parseAjaxChapterListHtml(aResp.body, entry.urlOrId);
        }
      }

      // MTLNovel.me `ajax/chapters/?slug=`
      if (chapters.isEmpty && source.engine == 'mtlnovel_me') {
        final slug = uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
        if (slug != null) {
          final aResp = await _client
              .get(
                Uri.parse('https://mtlnovel.me/ajax/chapters/?slug=$slug'),
                headers: _headersFor(entry.urlOrId),
              )
              .timeout(const Duration(seconds: 15));
          if (aResp.statusCode == 200) {
            chapters = parseAjaxChapterListHtml(aResp.body, entry.urlOrId);
          }
        }
      }

      // Strict tiered HTML chapter/episode extraction: stop at the FIRST selector
      // tier that matches so sidebar/latest episodes & social buttons NEVER mix in!
      if (chapters.isEmpty) {
        final seriesHost = Uri.tryParse(entry.urlOrId)?.host.toLowerCase() ?? '';
        final slugParts = (Uri.tryParse(entry.urlOrId)?.pathSegments ?? const [])
            .where((s) => s.isNotEmpty && s != 'anime' && s != 'drama' && s != 'series' && s != 'show' && s != 'novel')
            .toList();
        final rawSlug = slugParts.isNotEmpty ? slugParts.last.toLowerCase().replaceAll('.html', '') : '';
        final seriesSlug = rawSlug.replaceFirst(
          RegExp(r'[-_](?:episode|ep)[-_]?\d+.*$'),
          '',
        );

        const tieredSelectors = [
          '.eplister ul li a[href]',
          '.eplister li a[href]',
          '.sidebar-ep-grid a[href*="/watch/"]',
          '.episode-list .ep-block a[href]',
          '.episodelist ul li a[href]',
          '.episodelist a[href]',
          '.episode-list a[href]',
          'ul.all-episode a[href]',
          '#chapterlist li a[href]',
          'ul.list-chapter a[href]',
          'li.wp-manga-chapter a[href]',
          '.episodes a[href]',
          '.chapters a[href]',
          'main a[href*="episode"], article a[href*="episode"], .content a[href*="episode"], main a[href*="chapter"], article a[href*="chapter"]',
        ];

        for (final selector in tieredSelectors) {
          final seen = <String>{};
          final tierHits = <SeriesTocChapter>[];
          for (final a in doc.querySelectorAll(selector)) {
            final href = _resolveUrl(entry.urlOrId, a.attributes['href']);
            final label = a.text.replaceAll(RegExp(r'\s+'), ' ').trim();
            if (href.isEmpty ||
                label.isEmpty ||
                href == entry.urlOrId ||
                isSocialOrNonEpisodeLink(href, label) ||
                !seen.add(href)) {
              continue;
            }
            final linkHost = Uri.tryParse(href)?.host.toLowerCase() ?? '';
            if (seriesHost.isNotEmpty && linkHost.isNotEmpty && linkHost != seriesHost) {
              continue;
            }
            tierHits.add(SeriesTocChapter(title: label, url: href));
          }
          if (tierHits.isNotEmpty) {
            // If series slug is present and a subset matches the series slug (preventing cross-series mixing on LmAnime / ChikiAnimation / Donghua4K), keep that subset!
            if (seriesSlug.length >= 4 && tierHits.length > 1) {
              final slugMatched = tierHits
                  .where((c) => c.url.toLowerCase().contains(seriesSlug))
                  .toList();
              chapters = slugMatched.isNotEmpty ? slugMatched : tierHits;
            } else {
              chapters = tierHits;
            }
            break;
          }
        }
      }

      // If homepage card pointed straight to an episode page (e.g. WowTopix / AnimeStream),
      // automatically follow its "All Episodes" / parent series link and extract the full list.
      if (chapters.isEmpty) {
        String? parentUrl;
        for (final a in doc.querySelectorAll('.allc a[href], .nvs.nvsc a[href], a[href*="/anime/"], a[href*="/donghua/"]')) {
          final txt = a.text.toLowerCase();
          final href = _resolveUrl(entry.urlOrId, a.attributes['href']);
          if (href.isEmpty || href == entry.urlOrId || href.endsWith('/anime/')) continue;
          if (a.parent?.classes.contains('allc') == true ||
              a.parent?.classes.contains('nvsc') == true ||
              txt.contains('all episode')) {
            parentUrl = href;
            break;
          }
        }
        if (parentUrl != null && parentUrl.startsWith('http')) {
          try {
            final pResp = await _client
                .get(Uri.parse(parentUrl), headers: _headersFor(parentUrl))
                .timeout(const Duration(seconds: 15));
            if (pResp.statusCode == 200) {
              final pDoc = html_parser.parse(pResp.body);
              final seenP = <String>{};
              for (final a in pDoc.querySelectorAll(
                '.eplister ul li a[href], .episode-list .ep-block a[href], .sidebar-ep-grid a[href*="/watch/"], .episodelist a[href]',
              )) {
                final href = _resolveUrl(parentUrl, a.attributes['href']);
                final label = a.text.replaceAll(RegExp(r'\s+'), ' ').trim();
                if (href.isEmpty || label.isEmpty || isSocialOrNonEpisodeLink(href, label) || !seenP.add(href)) {
                  continue;
                }
                chapters.add(SeriesTocChapter(title: label, url: href));
              }
            }
          } catch (_) {}
        }
      }

      final related = extractRelatedSeriesFromDoc(
        doc,
        baseUrl: entry.urlOrId,
        currentTitle: title.isNotEmpty ? title : entry.title,
        mediaType: entry.mediaType,
        siteName: source.bannerTitle,
      );

      return SeriesDetailPayload(
        title: title.isNotEmpty ? title : entry.title,
        url: entry.urlOrId,
        mediaType: entry.mediaType,
        author: author,
        description: desc,
        coverUrl: cover,
        genres: genres,
        chapters: chapters,
        related: related,
      );
    } catch (_) {
      return SeriesDetailPayload(
        title: entry.title,
        url: entry.urlOrId,
        mediaType: entry.mediaType,
        coverUrl: entry.coverUrl,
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
      final resp = await _client
          .get(uri, headers: _headersFor(url))
          .timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) {
        return NovelChapterContent(
          title: 'Chapter Unavailable',
          paragraphs: [
            'Could not load chapter (HTTP ${resp.statusCode}).',
          ],
          sourceUrl: url,
        );
      }
      final parsed = parseNovelChapterHtml(resp.body, url);
      if (parsed.paragraphs.length == 1 && url.contains('qidian.com')) {
        final qParas = QidianApiAndSsrParser.extractChapterParagraphs(resp.body);
        final ssrTitle = cleanText(
          RegExp(r'"chapterName"\s*:\s*"([^"]+)"').firstMatch(resp.body)?.group(1),
        );
        if (qParas.isNotEmpty || ssrTitle != null) {
          return NovelChapterContent(
            title: ssrTitle ?? parsed.title,
            paragraphs: qParas.isNotEmpty ? qParas : parsed.paragraphs,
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
          'Could not reach the source right now ($exc). Check your connection and retry.',
        ],
        sourceUrl: url,
      );
    }
  }

  Future<ComicChapterPages> fetchComicPages(String url, {String? chapterId}) async {
    // 1. AsuraScans JSON API pages
    final asuraMatch = RegExp(
      r'asurascans\.com/(?:comics|series)/([^/]+)/chapter/([^/?#]+)',
      caseSensitive: false,
    ).firstMatch(url);
    if (asuraMatch != null) {
      try {
        final slug = asuraMatch.group(1)!;
        final num = asuraMatch.group(2)!;
        final resp = await _client
            .get(
              Uri.parse('https://api.asurascans.com/api/series/$slug/chapters/$num'),
              headers: _headersFor('https://asurascans.com/'),
            )
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200) {
          final imgs = parseAsuraScansApiPages(resp.body);
          if (imgs.isNotEmpty) {
            return ComicChapterPages(
              imageUrls: imgs,
              headers: const {'Referer': 'https://asurascans.com/'},
            );
          }
        }
      } catch (_) {}
    }

    // 2. WeebCentral HTMX long-strip images endpoint
    final wcMatch = RegExp(r'weebcentral\.com/chapters/([A-Z0-9]+)', caseSensitive: false)
        .firstMatch(url);
    if (wcMatch != null) {
      try {
        final cid = wcMatch.group(1)!;
        final resp = await _client
            .get(
              Uri.parse(
                'https://weebcentral.com/chapters/$cid/images?is_prev=False&current_page=1&reading_style=long_strip',
              ),
              headers: _headersFor(url, extra: const {'HX-Request': 'true'}),
            )
            .timeout(const Duration(seconds: 18));
        if (resp.statusCode == 200) {
          final parsed = parseComicChapterHtml(resp.body, url);
          if (parsed.imageUrls.isNotEmpty) return parsed;
        }
      } catch (_) {}
    }

    // 3. FlameComics Next.js chapter pages
    if (url.contains('flamecomics.xyz/series/')) {
      try {
        final resp = await _client
            .get(Uri.parse(url), headers: _headersFor(url))
            .timeout(const Duration(seconds: 18));
        if (resp.statusCode == 200) {
          final nd = RegExp(
            r'<script[^>]*id="__NEXT_DATA__"[^>]*>(.*?)</script>',
            dotAll: true,
          ).firstMatch(resp.body);
          if (nd != null) {
            final j = jsonDecode(nd.group(1)!) as Map<String, Object?>;
            final images = (((j['props'] as Map<String, Object?>?)?['pageProps']
                        as Map<String, Object?>?)?['chapter']
                    as Map<String, Object?>?)?['images'];
            if (images is Map<String, Object?>) {
              final urls = images.values
                  .map((v) => v is Map<String, Object?> ? v['name']?.toString() : null)
                  .whereType<String>()
                  .map((n) => n.startsWith('http') ? n : 'https://cdn.flamecomics.xyz/$n')
                  .toList();
              if (urls.isNotEmpty) {
                return ComicChapterPages(
                  imageUrls: urls,
                  headers: const {'Referer': 'https://flamecomics.xyz/'},
                );
              }
            } else if (images is List<Object?>) {
              final urls = images
                  .map((v) => v is Map<String, Object?>
                      ? (v['url'] ?? v['name'])?.toString()
                      : v?.toString())
                  .whereType<String>()
                  .where((u) => u.startsWith('http'))
                  .toList();
              if (urls.isNotEmpty) {
                return ComicChapterPages(
                  imageUrls: urls,
                  headers: const {'Referer': 'https://flamecomics.xyz/'},
                );
              }
            }
          }
        }
      } catch (_) {}
    }

    // 4. Direct MangaDex at-home API support for previously tracked entries
    final mdMatch = RegExp(
      r'mangadex\.org/chapter/([0-9a-f-]{20,})',
      caseSensitive: false,
    ).firstMatch(url);
    final mdId = chapterId ?? mdMatch?.group(1);
    if (mdId != null &&
        RegExp(r'^[0-9a-f-]{20,}$', caseSensitive: false).hasMatch(mdId)) {
      try {
        final resp = await _client
            .get(
              Uri.parse('https://api.mangadex.org/at-home/server/$mdId'),
              headers: _headersFor('https://mangadex.org/'),
            )
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200) {
          final json = jsonDecode(resp.body) as Map<String, Object?>;
          final baseUrl = json['baseUrl'] as String?;
          final chap = json['chapter'] as Map<String, Object?>?;
          final hash = chap?['hash'] as String?;
          final data =
              (chap?['data'] as List<Object?>?)?.whereType<String>().toList() ??
                  const <String>[];
          if (baseUrl != null && hash != null && data.isNotEmpty) {
            return ComicChapterPages(
              imageUrls: data.map((f) => '$baseUrl/data/$hash/$f').toList(),
              headers: const {'Referer': 'https://mangadex.org/'},
            );
          }
        }
      } catch (_) {}
    }

    // 5. General HTML extractor (`ts_reader.run`, `thzq`, lazy images, etc.)
    final parsedUri = Uri.tryParse(url);
    if (parsedUri == null ||
        (parsedUri.scheme != 'http' && parsedUri.scheme != 'https')) {
      return const ComicChapterPages(imageUrls: []);
    }
    try {
      final resp = await _client
          .get(parsedUri, headers: _headersFor(url))
          .timeout(const Duration(seconds: 20));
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
    // DonghuaWorld JSON API episode servers resolver
    if (url.contains('donghuaworld.com/api/series/') && url.contains('/episode/')) {
      try {
        final resp = await _client
            .get(Uri.parse(url), headers: _headersFor('https://donghuaworld.com/'))
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200 && resp.body.trim().startsWith('{')) {
          final data = jsonDecode(resp.body) as Map<String, Object?>;
          final servers = (data['servers'] as List<Object?>?) ?? const [];
          final out = <VideoStreamSource>[];
          for (final srv in servers) {
            if (srv is! Map<String, Object?>) continue;
            final name = (srv['server_name'] ?? srv['server_label'] ?? 'Server').toString().trim();
            final embed = (srv['embed_url'] ?? srv['url'] ?? '').toString();
            final srcMatch = RegExp(r'src\s*=\s*["\x27](https?://[^"\x27]+)["\x27]', caseSensitive: false)
                .firstMatch(embed);
            final target = srcMatch?.group(1) ?? (embed.startsWith('http') ? embed : '');
            if (target.isEmpty) continue;
            final isDirect = RegExp(r'\.(m3u8|mp4)(\?|$)', caseSensitive: false).hasMatch(target);
            out.add(
              VideoStreamSource(
                label: name,
                url: target,
                isDirectStream: isDirect,
                headers: const {'Referer': 'https://donghuaworld.com/'},
              ),
            );
          }
          if (out.isNotEmpty) return out;
        }
      } catch (_) {}
    }
    // KissKH API real `.m3u8`/`.mp4` stream resolver (fixes passing drama page URL as video source!)
    if (url.toLowerCase().contains('kisskh.')) {
      final epId = RegExp(r'[?&]ep=(\d+)').firstMatch(url)?.group(1);
      if (epId != null) {
        for (final host in const ['kisskh.is', 'kisskh.co', 'kisskh.org']) {
          try {
            final apiUri = Uri.parse(
              'https://$host/api/DramaList/Episode/$epId.png?err=false&ts=&time=',
            );
            final resp = await _client
                .get(apiUri, headers: _headersFor('https://$host/'))
                .timeout(const Duration(seconds: 12));
            if (resp.statusCode == 200 && resp.body.trim().startsWith('{')) {
              final data = jsonDecode(resp.body) as Map<String, Object?>;
              final videoUrl = (data['Video'] ?? data['video'] ?? '').toString().trim();
              if (videoUrl.startsWith('http')) {
                return [
                  VideoStreamSource(
                    label: 'KissKH Direct HD',
                    url: videoUrl,
                    isDirectStream: RegExp(r'\.(m3u8|mp4)(\?|$)', caseSensitive: false)
                        .hasMatch(videoUrl),
                    headers: {
                      'Referer': 'https://$host/',
                      'Origin': 'https://$host',
                      'User-Agent': kDefaultChromeUserAgent,
                    },
                  ),
                ];
              }
            }
          } catch (_) {}
        }
      }
    }
    final parsedUri = Uri.tryParse(url);
    if (parsedUri != null &&
        (parsedUri.scheme == 'http' || parsedUri.scheme == 'https')) {
      try {
        final resp = await _client
            .get(parsedUri, headers: _headersFor(url))
            .timeout(const Duration(seconds: 18));
        if (resp.statusCode == 200) {
          return parseVideoStreamsHtml(
            HeadlessWebViewBridge.sanitizeExternalHtml(resp.body),
            url,
          );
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

  /// Searches up to [maxSources] sources concurrently for the Category Hub's
  /// "Search Across All `<Category>` Sources" bar.
  Future<List<({SourceDefinition source, List<CatalogEntry> entries})>>
      searchAcrossSources({
    required List<SourceDefinition> sources,
    required String query,
    int maxSources = 8,
  }) async {
    final targets = sources.take(maxSources).toList();
    final futures = targets.map((s) async {
      try {
        final res = await fetchCatalog(source: s, query: query, page: 1);
        return (source: s, entries: res.entries.take(10).toList());
      } catch (_) {
        return (source: s, entries: const <CatalogEntry>[]);
      }
    });
    final results = await Future.wait(futures);
    return results.where((r) => r.entries.isNotEmpty).toList();
  }

  /// Searches working AnimeStream providers to link playable multi-server episodes
  /// directly onto AniList Anime & Donghua detail pages.
  Future<List<SeriesTocChapter>> _resolvePlayableEpisodesForTitle(
    String title, {
    required bool isDonghua,
  }) async {
    final cleanTitle = title.replaceAll(RegExp(r'[:\(\)\[\]]'), ' ').trim();
    if (cleanTitle.isEmpty) return const [];
    final providerIds = isDonghua
        ? const ['animexin', 'donghuastream', 'naruldonghua', 'lmanime', 'anime4i']
        : const ['lmanime', 'anime4i', 'animexin', 'donghuastream'];

    for (final pid in providerIds) {
      final src = findSourceById(pid);
      if (src == null) continue;
      try {
        final res = await fetchCatalog(source: src, query: cleanTitle, page: 1);
        if (res.entries.isEmpty) continue;
        final lowerTarget = cleanTitle.toLowerCase();
        final match = res.entries.firstWhere(
          (e) =>
              e.title.toLowerCase().contains(lowerTarget) ||
              lowerTarget.contains(e.title.toLowerCase()),
          orElse: () => res.entries.first,
        );
        final detail = await fetchSeriesDetailAndChapters(source: src, entry: match);
        if (detail.chapters.isNotEmpty) {
          return detail.chapters;
        }
      } catch (_) {}
    }
    return const [];
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

extension _LetExt<T> on T {
  R let<R>(R Function(T value) fn) => fn(this);
}
