import 'dart:convert';
import 'dart:io';

import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../../../domain/models/media_type.dart';
import '../../../domain/models/scrape_result.dart';
import '../qidian_parser.dart';

/// Extracts the latest chapter/episode link and title using an optional CSS selector,
/// falling back cleanly to JSON-LD and OpenGraph metadata.
ParsedNovelData parseCustomSiteHtml({
  required String bookId,
  required String html,
  required String sourceUrl,
  String? customSelector,
}) {
  final doc = html_parser.parse(html);
  final hostName = Uri.tryParse(sourceUrl)?.host.replaceFirst(RegExp(r'^www\.'), '');

  String? titleCn;
  String? siteName = hostName;
  String? coverUrl;
  String? author;
  String? latestTitle;
  String? latestUrl;
  String? updatedAt;

  // 1. Optional Custom CSS Selector extraction
  if (customSelector != null && customSelector.trim().isNotEmpty) {
    try {
      final el = doc.querySelector(customSelector.trim());
      if (el != null) {
        final anchor = el.localName == 'a' ? el : el.querySelector('a');
        latestTitle = cleanText(anchor?.text ?? el.text);
        latestUrl = normalizeHttpUrl(
          anchor?.attributes['href'] ?? el.attributes['href'],
          sourceUrl,
        );
      }
    } catch (_) {
      // Invalid CSS selector should fall through to metadata fallback safely.
    }
  }

  // 2. JSON-LD fallback
  for (final script in doc.querySelectorAll('script[type="application/ld+json"]')) {
    final raw = script.text.trim();
    if (raw.isEmpty) continue;
    try {
      final decoded = jsonDecode(raw);
      final items = <Map<String, Object?>>[];
      if (decoded is Map<String, Object?>) {
        final graph = decoded['@graph'];
        if (graph is List<Object?>) {
          for (final g in graph) {
            if (g is Map<String, Object?>) items.add(g);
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
        titleCn ??= cleanText(item['name'] ?? item['headline']);
        final img = item['image'];
        if (coverUrl == null && img is String) {
          coverUrl = normalizeHttpUrl(img, sourceUrl);
        } else if (coverUrl == null && img is List<Object?> && img.isNotEmpty && img.first is String) {
          coverUrl = normalizeHttpUrl(img.first! as String, sourceUrl);
        }
        updatedAt ??= cleanText(item['dateModified'] ?? item['datePublished']);
        final auth = item['author'];
        if (author == null && auth is Map<String, Object?>) {
          author = cleanText(auth['name']);
        } else if (author == null && auth is String) {
          author = cleanText(auth);
        }
        latestUrl ??= normalizeHttpUrl(cleanText(item['url']), sourceUrl);
      }
    } on FormatException {
      continue;
    }
  }

  // 3. OpenGraph / meta fallback
  String? meta(String prop) =>
      cleanText(doc.querySelector('meta[property="$prop"]')?.attributes['content']);

  titleCn ??= meta('og:title') ?? cleanText(doc.querySelector('title')?.text);
  siteName = meta('og:site_name') ?? siteName;
  coverUrl ??= normalizeHttpUrl(meta('og:image'), sourceUrl);
  updatedAt ??= meta('article:published_time') ?? meta('og:novel:update_time');
  latestTitle ??= meta('og:novel:latest_chapter_name') ?? meta('og:title');
  latestUrl ??= normalizeHttpUrl(
    meta('og:novel:latest_chapter_url') ?? meta('og:url'),
    sourceUrl,
  );

  return ParsedNovelData(
    bookId: bookId,
    titleCn: titleCn,
    author: author,
    coverUrl: coverUrl,
    latestChapterId: latestUrl,
    latestChapterTitle: latestTitle,
    latestChapterUrl: latestUrl ?? sourceUrl,
    sourceUpdatedAt: updatedAt,
    providerType: (customSelector != null && customSelector.trim().isNotEmpty)
        ? ProviderType.custom
        : ProviderType.rss,
    sourceSiteName: siteName,
  );
}

class CustomHtmlProvider {
  CustomHtmlProvider({
    required this._client,
    this.timeout = const Duration(seconds: 20),
  });

  final http.Client _client;
  final Duration timeout;

  Future<ScrapeResult> fetch({
    required String bookId,
    required String sourceUrl,
    String? customSelector,
    String? preloadedHtml,
  }) async {
    try {
      String html;
      int statusCode = 200;
      if (preloadedHtml != null && preloadedHtml.isNotEmpty) {
        html = preloadedHtml;
      } else {
        final resp = await _client
            .get(
              Uri.parse(sourceUrl),
              headers: {
                HttpHeaders.userAgentHeader:
                    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
                HttpHeaders.acceptHeader:
                    'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
              },
            )
            .timeout(timeout);
        statusCode = resp.statusCode;
        final block = detectBlockReason(resp.body, statusCode: statusCode);
        if (block != null) {
          return ScrapeResult.failure(
            errorType: block.$1,
            errorMessage: block.$2,
            statusCode: statusCode,
          );
        }
        if (statusCode != 200) {
          return ScrapeResult.failure(
            errorType: ScrapeErrorType.networkError,
            errorMessage: 'Site returned HTTP $statusCode.',
            statusCode: statusCode,
          );
        }
        html = resp.body;
      }

      final block = detectBlockReason(html, statusCode: statusCode);
      if (block != null) {
        return ScrapeResult.failure(
          errorType: block.$1,
          errorMessage: block.$2,
          statusCode: statusCode,
        );
      }

      final parsed = parseCustomSiteHtml(
        bookId: bookId,
        html: html,
        sourceUrl: sourceUrl,
        customSelector: customSelector,
      );
      if (parsed.latestChapterTitle == null && parsed.titleCn == null) {
        return ScrapeResult.failure(
          errorType: ScrapeErrorType.parseError,
          errorMessage:
              'Could not extract a chapter/episode or title. Try adding a Custom CSS Selector.',
          statusCode: statusCode,
        );
      }
      return ScrapeResult.success(parsed, statusCode: statusCode);
    } catch (exc) {
      return ScrapeResult.failure(
        errorType: ScrapeErrorType.networkError,
        errorMessage: 'Failed to fetch custom page: $exc',
      );
    }
  }
}
