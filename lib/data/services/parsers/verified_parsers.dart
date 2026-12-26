import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html_parser;

import '../../../domain/models/media_type.dart';
import '../../../domain/models/scrape_result.dart';
import '../html_image_extractor.dart';

/// Parsed rich series detail & complete chapter/episode table of contents used
/// when opening any title directly from the in-app `Sources` catalog.
@immutable
class SeriesTocChapter {
  const SeriesTocChapter({
    required this.title,
    required this.url,
    this.chapterId,
    this.publishedAt,
  });

  final String title;
  final String url;
  final String? chapterId;
  final String? publishedAt;
}

@immutable
class SeriesDetailPayload {
  const SeriesDetailPayload({
    required this.title,
    required this.url,
    required this.mediaType,
    this.author,
    this.status,
    this.description,
    this.coverUrl,
    this.genres = const [],
    this.chapters = const [],
    this.related = const [],
  });

  final String title;
  final String url;
  final MediaType mediaType;
  final String? author;
  final String? status;
  final String? description;
  final String? coverUrl;
  final List<String> genres;
  final List<SeriesTocChapter> chapters;
  final List<CatalogEntry> related;
}

@immutable
class DecodedMirrorServer {
  const DecodedMirrorServer({
    required this.label,
    required this.url,
    required this.isDirectStream,
  });

  final String label;
  final String url;
  final bool isDirectStream;
}

String _resolveUrl(String baseUrl, String? raw) {
  if (raw == null || raw.trim().isEmpty) return '';
  final trimmed = raw.trim();
  if (trimmed.startsWith('javascript:') || trimmed.startsWith('#')) return '';
  if (trimmed.startsWith('//')) return 'https:$trimmed';
  final parsed = Uri.tryParse(trimmed);
  if (parsed == null) return '';
  if (parsed.hasScheme) return parsed.toString();
  final base = Uri.tryParse(baseUrl);
  return base != null && base.hasScheme ? base.resolveUri(parsed).toString() : '';
}

String _cleanServerLabel(String rawLabel, String url, int fallbackIdx) {
  final t = rawLabel.replaceAll(RegExp(r'\s+'), ' ').trim();
  final lowerUrl = url.toLowerCase();
  if (lowerUrl.contains('dailymotion')) return t.isNotEmpty ? t : 'Dailymotion';
  if (lowerUrl.contains('ok.ru') || lowerUrl.contains('odnoklassniki')) {
    return t.isNotEmpty ? t : 'Ok.ru';
  }
  if (lowerUrl.contains('streamwish') || lowerUrl.contains('wishembed') || lowerUrl.contains('swdyu')) {
    return t.isNotEmpty ? t : 'StreamWish';
  }
  if (lowerUrl.contains('filemoon')) return t.isNotEmpty ? t : 'Filemoon';
  if (lowerUrl.contains('dood')) return t.isNotEmpty ? t : 'DoodStream';
  if (lowerUrl.contains('vidhide')) return t.isNotEmpty ? t : 'VidHide';
  if (lowerUrl.contains('rumble')) return t.isNotEmpty ? t : 'Rumble';
  if (lowerUrl.contains('youtube') || lowerUrl.contains('youtu.be')) {
    return t.isNotEmpty ? t : 'YouTube';
  }
  if (t.isNotEmpty && !t.toLowerCase().contains('select video server')) {
    return t;
  }
  final host = Uri.tryParse(url)?.host.replaceFirst('www.', '');
  return (host != null && host.isNotEmpty) ? host : 'Server $fallbackIdx';
}

String? _tryDecodeBase64IframeUrl(String rawValue, String pageUrl) {
  final trimmed = rawValue.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.startsWith('http://') ||
      trimmed.startsWith('https://') ||
      trimmed.startsWith('//')) {
    final resolved = _resolveUrl(pageUrl, trimmed);
    return resolved.startsWith('http') ? resolved : null;
  }

  // Pad base64 safely and decode.
  final cleanB64 = trimmed.replaceAll(RegExp(r'\s+'), '');
  if (cleanB64.length < 12) return null;
  try {
    final padded = cleanB64 + '=' * ((4 - cleanB64.length % 4) % 4);
    final decoded = utf8.decode(base64.decode(padded), allowMalformed: true);
    final srcMatch = RegExp(
      r'''(?:src|data-src)\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(decoded);
    if (srcMatch != null) {
      final resolved = _resolveUrl(pageUrl, srcMatch.group(1));
      if (resolved.startsWith('http')) return resolved;
    }
    final urlMatch = RegExp(
      r'''https?://[^\s"'<>]+''',
      caseSensitive: false,
    ).firstMatch(decoded);
    if (urlMatch != null) return urlMatch.group(0);
  } catch (_) {
    return null;
  }
  return null;
}

/// Decodes WordPress AnimeStream `select.mirror option` base64 `<iframe>` embeds,
/// `.server-item` / `data-video` / `data-embed` attributes, direct `.m3u8`/`.mp4`
/// streams, and standard `<iframe>` players into clean selectable servers.
List<DecodedMirrorServer> decodeAnimeStreamMirrors(
  String htmlBody,
  String pageUrl,
) {
  final servers = <DecodedMirrorServer>[];
  final seen = <String>{};

  void add(String rawLabel, String rawUrl, bool isDirect) {
    final resolved = _resolveUrl(pageUrl, rawUrl.replaceAll(r'\/', '/'));
    if (!resolved.startsWith('http')) return;
    final lower = resolved.toLowerCase();
    if (lower.contains('ads') ||
        lower.contains('disqus') ||
        lower.contains('facebook.com/plugins') ||
        lower.contains('recaptcha') ||
        lower.contains('googletagmanager')) {
      return;
    }
    if (!seen.add(resolved)) return;
    servers.add(
      DecodedMirrorServer(
        label: _cleanServerLabel(rawLabel, resolved, servers.length + 1),
        url: resolved,
        isDirectStream: isDirect,
      ),
    );
  }

  // 1. Direct MP4 / HLS (.m3u8) URLs embedded in HTML/JSON.
  final mediaRegex = RegExp(
    r'''https?:\\?/\\?/[^"'\s<>\\]+\.(?:m3u8|mp4)(?:\?[^"'\s<>\\]*)?''',
    caseSensitive: false,
  );
  var directIdx = 1;
  for (final m in mediaRegex.allMatches(htmlBody)) {
    final raw = m.group(0)!.replaceAll(r'\/', '/');
    final kind = raw.toLowerCase().contains('.m3u8') ? 'HLS' : 'MP4';
    add('Direct $kind #$directIdx', raw, true);
    directIdx++;
    if (directIdx > 6) break;
  }

  final doc = html_parser.parse(htmlBody);

  // 2. WordPress AnimeStream `select.mirror option` base64 iframe embeds.
  for (final option in doc.querySelectorAll('select.mirror option, select[name="mirror"] option')) {
    final val = option.attributes['value'] ?? '';
    final label = option.text.trim();
    final url = _tryDecodeBase64IframeUrl(val, pageUrl);
    if (url != null) {
      final isDirect = RegExp(r'\.(m3u8|mp4)(\?|$)', caseSensitive: false).hasMatch(url);
      add(label, url, isDirect);
    }
  }

  // 3. `.server-item`, `data-video`, `data-embed`, `data-url` server selectors.
  for (final node in doc.querySelectorAll(
    '.server-item, [data-video], [data-embed], .video-server a, .episode-servers button, a[data-server]',
  )) {
    final rawAttr = node.attributes['data-video'] ??
        node.attributes['data-embed'] ??
        node.attributes['data-url'] ??
        node.attributes['data-src'] ??
        node.attributes['value'] ??
        '';
    final url = _tryDecodeBase64IframeUrl(rawAttr, pageUrl);
    if (url != null) {
      final isDirect = RegExp(r'\.(m3u8|mp4)(\?|$)', caseSensitive: false).hasMatch(url);
      final serverLabel = node.attributes['data-server']?.trim() ??
          node.attributes['data-name']?.trim() ??
          node.text.trim();
      add(serverLabel, url, isDirect);
    }
  }

  // 3b. DonghuaNation inline Dailymotion web-sdk JSON config (`video_id` + `player_id`).
  final dmJsonRe = RegExp(
    r'"provider"\s*:\s*"dailymotion"[^}]{0,400}?"video_id"\s*:\s*"([A-Za-z0-9]+)"(?:[^}]{0,240}?"player_id"\s*:\s*"([A-Za-z0-9]+)")?',
    caseSensitive: false,
  );
  for (final m in dmJsonRe.allMatches(htmlBody)) {
    final videoId = m.group(1);
    final playerId = m.group(2) ?? 'x1j18a';
    if (videoId != null && videoId.isNotEmpty) {
      add(
        'Dailymotion HD',
        'https://geo.dailymotion.com/player/$playerId.html?video=$videoId',
        false,
      );
    }
  }

  // 3c. MyDonghua / WordPress escaped `const defaultEmbed = "<iframe ... src=\"https:\/\/...\""`.
  final escapedIframeRe = RegExp(
    r'(?:defaultEmbed|embedHtml|videoEmbed)\s*=\s*["\x27][^;]{0,600}?src=\\?["\x27](https?:[^"\x27\s<>]+)',
    caseSensitive: false,
  );
  for (final m in escapedIframeRe.allMatches(htmlBody)) {
    final raw = m
        .group(1)
        ?.replaceAll(r'\/', '/')
        .replaceAll(r'\"', '')
        .replaceAll(r'\', '');
    if (raw != null && raw.startsWith('http')) {
      add('Primary Player', raw, false);
    }
  }

  // 4. Standard `<iframe>` embeds on page (skip about:blank placeholders).
  for (final iframe in doc.querySelectorAll('iframe[src], iframe[data-src]')) {
    final src = (iframe.attributes['src'] ?? iframe.attributes['data-src'] ?? '').trim();
    if (src.isNotEmpty && !src.startsWith('about:') && !src.startsWith('javascript:')) {
      add('Server ${servers.length + 1}', src, false);
    }
  }

  return servers;
}

// ---------------------------------------------------------------------------
// 1. Kotatsu-Redo: AsuraScans JSON API (`api.asurascans.com/api`)
// ---------------------------------------------------------------------------

List<CatalogEntry> parseAsuraScansApiList(String jsonBody) {
  final root = jsonDecode(jsonBody) as Map<String, Object?>;
  final data = root['data'];
  if (data is! List<Object?>) return const [];
  final out = <CatalogEntry>[];
  for (final item in data) {
    if (item is! Map<String, Object?>) continue;
    final slug = (item['slug'] as String? ?? '').trim();
    final title = (item['title'] ?? item['name'] ?? '') as String;
    if (slug.isEmpty || title.trim().isEmpty) continue;
    final cover = (item['cover'] ?? item['cover_url'] ?? item['thumbnail']) as String?;
    final status = item['status'] as String?;
    final latestCh = item['latest_chapter'] ?? item['latestChapter'];
    final sub = latestCh != null
        ? 'Ch. $latestCh${status != null ? ' • $status' : ''}'
        : (status ?? 'AsuraScans');
    out.add(
      CatalogEntry(
        urlOrId: 'https://asurascans.com/comics/$slug',
        canonicalId: 'asura:$slug',
        title: title.trim(),
        subtitle: sub,
        coverUrl: cover,
        mediaType: MediaType.comic,
        providerType: ProviderType.custom,
        siteName: 'ASURASCANS',
      ),
    );
  }
  return out;
}

List<SeriesTocChapter> parseAsuraScansApiChapters(String jsonBody, String slug) {
  final root = jsonDecode(jsonBody) as Map<String, Object?>;
  final data = root['data'];
  if (data is! List<Object?>) return const [];
  final out = <SeriesTocChapter>[];
  for (final item in data) {
    if (item is! Map<String, Object?>) continue;
    final num = item['number']?.toString() ?? '';
    if (num.isEmpty) continue;
    final rawTitle = (item['title'] as String?)?.trim();
    final label = (rawTitle != null && rawTitle.isNotEmpty)
        ? 'Chapter $num — $rawTitle'
        : 'Chapter $num';
    out.add(
      SeriesTocChapter(
        title: label,
        url: 'https://asurascans.com/comics/$slug/chapter/$num',
        chapterId: '$slug:$num',
        publishedAt: (item['published_at'] ?? item['created_at']) as String?,
      ),
    );
  }
  return out;
}

List<String> parseAsuraScansApiPages(String jsonBody) {
  final root = jsonDecode(jsonBody) as Map<String, Object?>;
  final data = root['data'];
  if (data is! Map<String, Object?>) return const [];
  final chap = data['chapter'];
  if (chap is! Map<String, Object?>) return const [];
  final pages = chap['pages'];
  if (pages is! List<Object?>) return const [];
  final urls = <String>[];
  for (final p in pages) {
    if (p is String && p.startsWith('http')) {
      urls.add(p);
    } else if (p is Map<String, Object?>) {
      final u = (p['url'] ?? p['image'] ?? p['src']) as String?;
      if (u != null && u.startsWith('http')) urls.add(u);
    }
  }
  return urls;
}

// ---------------------------------------------------------------------------
// 2. Kotatsu-Redo: FlameComics API + Next.js `__NEXT_DATA__`
// ---------------------------------------------------------------------------

List<CatalogEntry> parseFlameComicsApiList(String jsonBody, {String query = ''}) {
  final decoded = jsonDecode(jsonBody);
  if (decoded is! List<Object?>) return const [];
  final q = query.trim().toLowerCase();
  final out = <CatalogEntry>[];
  for (final item in decoded) {
    if (item is! Map<String, Object?>) continue;
    final id = (item['series_id'] ?? item['id'])?.toString() ?? '';
    final title = (item['title'] as String? ?? '').trim();
    if (id.isEmpty || title.isEmpty) continue;
    if (q.isNotEmpty && !title.toLowerCase().contains(q)) continue;
    final coverFile = (item['cover'] as String? ?? '').trim();
    final cover = coverFile.startsWith('http')
        ? coverFile
        : (coverFile.isNotEmpty
            ? 'https://flamecomics.xyz/api/series/$id/$coverFile'
            : null);
    final status = item['status'] as String?;
    out.add(
      CatalogEntry(
        urlOrId: 'https://flamecomics.xyz/series/$id',
        canonicalId: 'flame:$id',
        title: title,
        subtitle: status ?? 'FlameComics',
        coverUrl: cover,
        mediaType: MediaType.comic,
        providerType: ProviderType.custom,
        siteName: 'FLAMECOMICS',
      ),
    );
  }
  return out;
}

// ---------------------------------------------------------------------------
// 3. Kotatsu-Redo: Weeb Central HTMX catalog + chapter list + pages
// ---------------------------------------------------------------------------

List<CatalogEntry> parseWeebCentralCatalogHtml(String htmlBody, String baseUrl) {
  final doc = html_parser.parse(htmlBody);
  final out = <CatalogEntry>[];
  final seen = <String>{};
  for (final article in doc.querySelectorAll('article')) {
    final link = article.querySelector('a[href*="/series/"]');
    if (link == null) continue;
    final href = _resolveUrl(baseUrl, link.attributes['href']);
    if (!href.startsWith('http') || !seen.add(href)) continue;
    final lowerHref = href.toLowerCase();
    if (lowerHref.contains('/list-mode') ||
        lowerHref.contains('/bookmark') ||
        lowerHref.contains('/schedule')) {
      continue;
    }
    final titleEl = article.querySelector('a[href*="/series/"] .truncate, .text-ellipsis, img');
    final title = (titleEl?.localName == 'img'
            ? titleEl?.attributes['alt']
            : titleEl?.text)
        ?.replaceAll(RegExp(r'\s+'), ' ')
        .trim() ??
        link.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (title.isEmpty) continue;
    final cover = HtmlImageExtractor.extractFirstFromContainer(article, baseUrl);
    final status = article.querySelector('span')?.text.trim();
    out.add(
      CatalogEntry(
        urlOrId: href,
        canonicalId: href,
        title: title,
        subtitle: (status != null && status.isNotEmpty) ? status : 'Weeb Central',
        coverUrl: cover,
        mediaType: MediaType.comic,
        providerType: ProviderType.custom,
        siteName: 'WEEB CENTRAL',
      ),
    );
  }
  return out;
}

// ---------------------------------------------------------------------------
// 4. KissKH JSON API (`kisskh.is`)
// ---------------------------------------------------------------------------

List<CatalogEntry> parseKissKhListJson(String jsonBody) {
  final root = jsonDecode(jsonBody) as Map<String, Object?>;
  final data = root['data'];
  if (data is! List<Object?>) return const [];
  final out = <CatalogEntry>[];
  for (final item in data) {
    if (item is! Map<String, Object?>) continue;
    final id = item['id']?.toString() ?? '';
    final title = (item['title'] as String? ?? '').trim();
    if (id.isEmpty || title.isEmpty) continue;
    final thumb = (item['thumbnail'] as String?)?.trim();
    final epCount = item['episodesCount'];
    final slug = Uri.encodeComponent(title.replaceAll(' ', '-'));
    out.add(
      CatalogEntry(
        urlOrId: 'https://kisskh.is/Drama/$slug?id=$id',
        canonicalId: 'kisskh:$id',
        title: title,
        subtitle: epCount != null ? '$epCount Episodes' : 'KissKH',
        coverUrl: thumb,
        mediaType: MediaType.drama,
        providerType: ProviderType.custom,
        siteName: 'KISSKH',
      ),
    );
  }
  return out;
}

// ---------------------------------------------------------------------------
// 5. QuickNovel Family HTML Catalog Parsers
// ---------------------------------------------------------------------------

List<CatalogEntry> parseNovelFullFamilyCatalogHtml(
  String htmlBody,
  String baseUrl,
  String siteName,
) {
  final doc = html_parser.parse(htmlBody);
  final out = <CatalogEntry>[];
  final seen = <String>{};
  final rows = doc.querySelectorAll('div.list > div.row, .archive .row, div.col-novel-main .row');
  for (final row in rows) {
    final link = row.querySelector('h3.truyen-title a, h3.novel-title a, a[href*=".html"]');
    if (link == null) continue;
    final href = _resolveUrl(baseUrl, link.attributes['href']);
    final title = (link.attributes['title'] ?? link.text).replaceAll(RegExp(r'\s+'), ' ').trim();
    if (href.isEmpty || title.isEmpty || !seen.add(href)) continue;
    final cover = HtmlImageExtractor.extractFirstFromContainer(row, baseUrl);
    final latest = row.querySelector('.chapter-text, .text-info a')?.text.trim();
    out.add(
      CatalogEntry(
        urlOrId: href,
        canonicalId: href,
        title: title,
        subtitle: (latest != null && latest.isNotEmpty) ? latest : siteName,
        coverUrl: cover,
        mediaType: MediaType.novel,
        providerType: ProviderType.custom,
        siteName: siteName,
      ),
    );
  }
  return out;
}

List<CatalogEntry> parseFreeWebNovelCatalogHtml(String htmlBody, String baseUrl) {
  final doc = html_parser.parse(htmlBody);
  final out = <CatalogEntry>[];
  final seen = <String>{};
  for (final row in doc.querySelectorAll('div.ul-list1 div.li-row, div.li-row')) {
    final link = row.querySelector('h3.tit a, a[href*="/novel/"]');
    if (link == null) continue;
    final href = _resolveUrl(baseUrl, link.attributes['href']);
    final title = (link.attributes['title'] ?? link.text).replaceAll(RegExp(r'\s+'), ' ').trim();
    if (href.isEmpty || title.isEmpty || !seen.add(href)) continue;
    final cover = HtmlImageExtractor.extractFirstFromContainer(row, baseUrl);
    final latest = row.querySelector('a.chapter, .s1')?.text.trim();
    out.add(
      CatalogEntry(
        urlOrId: href,
        canonicalId: href,
        title: title,
        subtitle: (latest != null && latest.isNotEmpty) ? latest : 'FREEWEBNOVEL',
        coverUrl: cover,
        mediaType: MediaType.novel,
        providerType: ProviderType.custom,
        siteName: 'FREEWEBNOVEL',
      ),
    );
  }
  return out;
}

/// Parses AJAX chapter-list HTML fragment returned by AllNovel/NovelFull/ReadNovelFull
/// (`ajax-chapter-option` or `ajax/chapter-archive`) and Madara (`POST ajax/chapters/`).
List<SeriesTocChapter> parseAjaxChapterListHtml(String htmlBody, String baseUrl) {
  final cleaned = htmlBody.replaceAll(r'\/', '/');
  final doc = html_parser.parse(cleaned);
  final out = <SeriesTocChapter>[];
  final seen = <String>{};

  // 1. `<select><option value="/chapter-1">Chapter 1</option>`
  for (final opt in doc.querySelectorAll('option[value]')) {
    final href = _resolveUrl(baseUrl, opt.attributes['value']);
    final title = opt.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (href.isEmpty || title.isEmpty || !seen.add(href)) continue;
    out.add(SeriesTocChapter(title: title, url: href));
  }
  if (out.isNotEmpty) return out;

  // 2. `<li class="wp-manga-chapter"><a href="...">` / `li[data-chapter-item] a` / `a[href]`
  for (final a in doc.querySelectorAll(
    'li.wp-manga-chapter a[href], li[data-chapter-item] a[href], ul.list-chapter a[href], a[href]',
  )) {
    final href = _resolveUrl(baseUrl, a.attributes['href']);
    final title = (a.attributes['title'] ?? a.text).replaceAll(RegExp(r'\s+'), ' ').trim();
    if (href.isEmpty || title.isEmpty || !seen.add(href)) continue;
    out.add(SeriesTocChapter(title: title, url: href));
  }
  return out;
}

/// Parses `ts_reader.run({...})` JSON blocks embedded on MangaStream / Themesia reader pages.
List<String> parseMangaStreamReaderImages(String htmlBody, String pageUrl) {
  final m = RegExp(r'ts_reader\.run\((\{.+?\})\);', dotAll: true).firstMatch(htmlBody);
  if (m == null) return const [];
  try {
    final json = jsonDecode(m.group(1)!) as Map<String, Object?>;
    final sources = json['sources'];
    if (sources is List<Object?> && sources.isNotEmpty) {
      final first = sources.first;
      if (first is Map<String, Object?> && first['images'] is List<Object?>) {
        return (first['images'] as List<Object?>)
            .whereType<String>()
            .map((u) => HtmlImageExtractor.resolveImageUrl(u, pageUrl))
            .whereType<String>()
            .toList();
      }
    }
  } catch (_) {}
  return const [];
}

/// Parses `thzq=[...]` image arrays used by MangaKatana chapter pages.
List<String> parseMangaKatanaImages(String htmlBody, String pageUrl) {
  final m = RegExp(r'var\s+thzq\s*=\s*\[(.*?)\];', dotAll: true).firstMatch(htmlBody);
  if (m == null) return const [];
  final urls = <String>[];
  for (final um in RegExp(r'''['"](https?://[^'"]+)['"]''').allMatches(m.group(1)!)) {
    final resolved = HtmlImageExtractor.resolveImageUrl(um.group(1), pageUrl);
    if (resolved != null) urls.add(resolved);
  }
  return urls;
}

// ---------------------------------------------------------------------------
// 6. AnimeStream / Themesia `.bsx` Catalog Parser (AnimeXin, DonghuaStream, etc.)
// ---------------------------------------------------------------------------

List<CatalogEntry> parseAnimeStreamCatalogHtml(
  String htmlBody,
  String baseUrl,
  String siteName,
  MediaType mediaType,
) {
  final doc = html_parser.parse(htmlBody);
  final out = <CatalogEntry>[];
  final seen = <String>{};
  for (final card in doc.querySelectorAll('.listupd .bsx, .bsx, article.bs')) {
    final link = card.querySelector('a[href]');
    if (link == null) continue;
    final href = _resolveUrl(baseUrl, link.attributes['href']);
    if (!href.startsWith('http') || !seen.add(href)) continue;
    final lowerHref = href.toLowerCase();
    if (lowerHref.contains('/list-mode') ||
        lowerHref.contains('/bookmark') ||
        lowerHref.contains('/schedule')) {
      continue;
    }
    final title = (card.querySelector('.tt')?.text ??
            link.attributes['title'] ??
            card.querySelector('img')?.attributes['alt'] ??
            link.text)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (title.isEmpty) continue;
    final cover = HtmlImageExtractor.extractFirstFromContainer(card, baseUrl);
    final ep = card.querySelector('.epx, .epxs, .status, .typez')?.text
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    out.add(
      CatalogEntry(
        urlOrId: href,
        canonicalId: href,
        title: title,
        subtitle: (ep != null && ep.isNotEmpty) ? ep : siteName,
        coverUrl: cover,
        mediaType: mediaType,
        providerType: ProviderType.custom,
        siteName: siteName,
      ),
    );
  }
  return out;
}

// ---------------------------------------------------------------------------
// 7. Wuxia.click Next.js `__NEXT_DATA__` + CDN Cover Extractor
// ---------------------------------------------------------------------------

List<CatalogEntry> parseWuxiaClickCatalogHtml(String htmlBody, String baseUrl) {
  final out = <CatalogEntry>[];
  final seen = <String>{};

  void collectFromJson(Object? node) {
    if (node is Map<String, Object?>) {
      final slug = node['slug'] as String?;
      final title = (node['title'] ?? node['name']) as String?;
      final rawCover = (node['coverUrl'] ??
              node['cover_url'] ??
              node['cover'] ??
              node['image'] ??
              node['poster'])
          as String?;
      if (slug != null &&
          slug.isNotEmpty &&
          title != null &&
          title.trim().isNotEmpty &&
          rawCover != null &&
          rawCover.isNotEmpty) {
        final href = 'https://wuxia.click/novel/$slug';
        if (seen.add(href)) {
          final cover = rawCover.startsWith('http')
              ? rawCover
              : _resolveUrl('https://wuxia.click/', rawCover);
          final chCount = node['chapterCount'] ?? node['chapter_count'];
          out.add(
            CatalogEntry(
              urlOrId: href,
              canonicalId: 'wuxiaclick:$slug',
              title: title.trim(),
              subtitle: chCount != null ? '$chCount Chapters' : 'WUXIA.CLICK',
              coverUrl: cover.startsWith('http') ? cover : null,
              mediaType: MediaType.novel,
              providerType: ProviderType.custom,
              siteName: 'WUXIA.CLICK',
            ),
          );
        }
      }
      for (final v in node.values) {
        collectFromJson(v);
      }
    } else if (node is List<Object?>) {
      for (final item in node) {
        collectFromJson(item);
      }
    }
  }

  final ndMatch = RegExp(
    r'<script[^>]*id="__NEXT_DATA__"[^>]*>(.*?)</script>',
    dotAll: true,
  ).firstMatch(htmlBody);
  if (ndMatch != null) {
    try {
      final decoded = jsonDecode(ndMatch.group(1)!);
      collectFromJson(decoded);
    } catch (_) {}
  }

  // Fallback to DOM cards (skipping blurred backdrop imgs without `alt`).
  if (out.isEmpty) {
    final doc = html_parser.parse(htmlBody);
    for (final a in doc.querySelectorAll('a[href^="/novel/"], a[href*="wuxia.click/novel/"]')) {
      final href = _resolveUrl(baseUrl, a.attributes['href']);
      if (href.isEmpty || !seen.add(href)) continue;
      final title = (a.querySelector('h3, h2, .title')?.text ??
              a.querySelector('img[alt]')?.attributes['alt'] ??
              a.attributes['title'] ??
              a.text)
          .replaceAll(RegExp(r'\s+'), ' ')
          .replaceAll(RegExp(r'\s+cover$', caseSensitive: false), '')
          .trim();
      if (title.isEmpty || title.length < 2) continue;
      final imgs = a.querySelectorAll('img');
      String? cover;
      for (final img in imgs) {
        final cls = img.attributes['class'] ?? '';
        if (cls.contains('blur-2xl')) continue;
        cover = HtmlImageExtractor.extractFromElement(img, baseUrl);
        if (cover != null) break;
      }
      out.add(
        CatalogEntry(
          urlOrId: href,
          canonicalId: href,
          title: title,
          subtitle: 'WUXIA.CLICK',
          coverUrl: cover,
          mediaType: MediaType.novel,
          providerType: ProviderType.custom,
          siteName: 'WUXIA.CLICK',
        ),
      );
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// 8. Generic `__NEXT_DATA__` Novel Catalog (WTR-Lab, NovelBuddy.me)
// ---------------------------------------------------------------------------

List<CatalogEntry> parseNextDataNovelCatalog(
  String htmlBody,
  String baseUrl,
  String siteName,
) {
  final out = <CatalogEntry>[];
  final seen = <String>{};
  final ndMatch = RegExp(
    r'<script[^>]*id="__NEXT_DATA__"[^>]*>(.*?)</script>',
    dotAll: true,
  ).firstMatch(htmlBody);
  if (ndMatch == null) return out;

  void walk(Object? node) {
    if (node is Map<String, Object?>) {
      final slug = node['slug'] as String?;
      final rawId = node['raw_id'] ?? node['id'];
      final data = node['data'] is Map<String, Object?>
          ? node['data'] as Map<String, Object?>
          : null;
      final title = (node['title'] ??
              node['name'] ??
              data?['title'] ??
              data?['name'])
          ?.toString()
          .trim();
      final rawCover = (node['cover'] ??
              node['cover_url'] ??
              node['image'] ??
              node['thumbnail'] ??
              data?['image'])
          ?.toString()
          .trim();
      if (slug != null &&
          slug.isNotEmpty &&
          title != null &&
          title.length >= 2 &&
          rawCover != null &&
          rawCover.isNotEmpty) {
        final String href;
        if (baseUrl.contains('wtr-lab.com') && rawId != null) {
          href = 'https://wtr-lab.com/en/novel/$rawId/$slug';
        } else if (baseUrl.contains('novelbuddy')) {
          href = 'https://novelbuddy.me/novel/$slug';
        } else {
          href = _resolveUrl(baseUrl, '/novel/$slug');
        }
        if (seen.add(href)) {
          final cover = rawCover.startsWith('http')
              ? rawCover
              : _resolveUrl(baseUrl, rawCover);
          out.add(
            CatalogEntry(
              urlOrId: href,
              canonicalId: href,
              title: title,
              subtitle: siteName,
              coverUrl: cover.startsWith('http') ? cover : null,
              mediaType: MediaType.novel,
              providerType: ProviderType.custom,
              siteName: siteName,
            ),
          );
        }
      }
      for (final v in node.values) {
        if (out.length >= 40) return;
        walk(v);
      }
    } else if (node is List<Object?>) {
      for (final item in node) {
        if (out.length >= 40) return;
        walk(item);
      }
    }
  }

  try {
    walk(jsonDecode(ndMatch.group(1)!));
  } catch (_) {}
  return out;
}
