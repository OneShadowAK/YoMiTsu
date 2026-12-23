import 'dart:convert';
import 'dart:io';

import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../../../domain/models/media_type.dart';
import '../../../domain/models/scrape_result.dart';
import '../qidian_parser.dart';

/// Discovers `<link rel="alternate" type="application/rss+xml|application/atom+xml">`
/// inside an HTML document.
String? discoverFeedUrlFromHtml(String html, String baseUrl) {
  final doc = html_parser.parse(html);
  for (final link in doc.querySelectorAll('link[rel~="alternate"]')) {
    final type = (link.attributes['type'] ?? '').toLowerCase();
    if (type.contains('rss+xml') || type.contains('atom+xml')) {
      final resolved = normalizeHttpUrl(link.attributes['href'], baseUrl);
      if (resolved != null) return resolved;
    }
  }
  return null;
}

/// Parses RSS 2.0 or Atom XML feed and returns the newest entry.
ParsedNovelData? parseRssOrAtomXml({
  required String bookId,
  required String xmlBody,
  required String feedUrl,
}) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(xmlBody);
  } on XmlException {
    return null;
  }

  final rootName = doc.rootElement.name.local.toLowerCase();
  final hostName = Uri.tryParse(feedUrl)?.host.replaceFirst(RegExp(r'^www\.'), '');

  if (rootName == 'rss' || rootName == 'rdf') {
    final channel = doc.findAllElements('channel').firstOrNull;
    final items = doc.findAllElements('item');
    if (items.isEmpty) return null;
    final latest = items.first;

    final siteTitle = cleanText(channel?.getElement('title')?.innerText) ?? hostName;
    final entryTitle = cleanText(latest.getElement('title')?.innerText);
    final entryLink = normalizeHttpUrl(
      cleanText(latest.getElement('link')?.innerText),
      feedUrl,
    );
    final guid = cleanText(latest.getElement('guid')?.innerText);
    final pubDate = cleanText(
      latest.getElement('pubDate')?.innerText ??
          latest.getElement('dc:date')?.innerText,
    );

    if (entryTitle == null && entryLink == null) return null;
    return ParsedNovelData(
      bookId: bookId,
      titleCn: siteTitle,
      latestChapterId: guid ?? entryLink,
      latestChapterTitle: entryTitle ?? entryLink,
      latestChapterUrl: entryLink ?? feedUrl,
      sourceUpdatedAt: pubDate,
      providerType: ProviderType.rss,
      sourceSiteName: siteTitle ?? hostName,
    );
  }

  if (rootName == 'feed') {
    final entries = doc.findAllElements('entry');
    if (entries.isEmpty) return null;
    final latest = entries.first;

    final siteTitle = cleanText(doc.rootElement.getElement('title')?.innerText) ?? hostName;
    final entryTitle = cleanText(latest.getElement('title')?.innerText);
    final entryId = cleanText(latest.getElement('id')?.innerText);

    String? entryLink;
    for (final linkEl in latest.findElements('link')) {
      final rel = linkEl.getAttribute('rel') ?? 'alternate';
      if (rel == 'alternate' || entryLink == null) {
        final href = normalizeHttpUrl(linkEl.getAttribute('href'), feedUrl);
        if (href != null) {
          entryLink = href;
          if (rel == 'alternate') break;
        }
      }
    }

    final updated = cleanText(
      latest.getElement('published')?.innerText ??
          latest.getElement('updated')?.innerText,
    );
    if (entryTitle == null && entryLink == null) return null;
    return ParsedNovelData(
      bookId: bookId,
      titleCn: siteTitle,
      latestChapterId: entryId ?? entryLink,
      latestChapterTitle: entryTitle ?? entryLink,
      latestChapterUrl: entryLink ?? feedUrl,
      sourceUpdatedAt: updated,
      providerType: ProviderType.rss,
      sourceSiteName: siteTitle ?? hostName,
    );
  }

  return null;
}

/// Parses WordPress REST API `/wp-json/wp/v2/posts` JSON response.
ParsedNovelData? parseWordPressPostsJson({
  required String bookId,
  required String jsonBody,
  required String sourceUrl,
}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(jsonBody);
  } on FormatException {
    return null;
  }
  if (decoded is! List<Object?> || decoded.isEmpty) return null;
  final first = decoded.first;
  if (first is! Map<String, Object?>) return null;

  final titleObj = first['title'] as Map<String, Object?>?;
  final renderedRaw = titleObj?['rendered'] as String?;
  final renderedTitle = renderedRaw != null
      ? cleanText(html_parser.parseFragment(renderedRaw).text)
      : null;
  final link = normalizeHttpUrl(first['link'] as String?, sourceUrl);
  final id = first['id']?.toString();
  final date = cleanText(first['date_gmt'] ?? first['date']);
  final hostName = Uri.tryParse(sourceUrl)?.host.replaceFirst(RegExp(r'^www\.'), '');

  if (renderedTitle == null && link == null) return null;
  return ParsedNovelData(
    bookId: bookId,
    titleCn: hostName,
    latestChapterId: id != null ? 'wp:$id' : link,
    latestChapterTitle: renderedTitle ?? link,
    latestChapterUrl: link ?? sourceUrl,
    sourceUpdatedAt: date,
    providerType: ProviderType.rss,
    sourceSiteName: hostName,
  );
}

class RssProvider {
  RssProvider({
    required this._client,
    this.timeout = const Duration(seconds: 20),
  });

  final http.Client _client;
  final Duration timeout;

  Map<String, String> get _headers => {
        HttpHeaders.userAgentHeader:
            'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
        HttpHeaders.acceptHeader:
            'application/rss+xml, application/atom+xml, application/xml, text/xml, application/json, text/html;q=0.9',
      };

  /// Tries direct RSS/Atom/WP JSON, `<link rel="alternate">` discovery, `/feed`,
  /// and `/wp-json/wp/v2/posts`. Returns `null` if no feed was found (allowing HTML fallback).
  Future<({ScrapeResult? result, String? initialHtml, int? statusCode})> tryFetch(
    String bookId,
    String sourceUrl,
  ) async {
    try {
      final resp = await _client.get(Uri.parse(sourceUrl), headers: _headers).timeout(timeout);
      if (resp.statusCode == 429) {
        return (
          result: ScrapeResult.failure(
            errorType: ScrapeErrorType.rateLimited,
            errorMessage: 'Feed/site returned HTTP 429 (rate limited).',
            statusCode: 429,
          ),
          initialHtml: null,
          statusCode: 429,
        );
      }

      if (resp.statusCode == 200) {
        final directXml = parseRssOrAtomXml(
          bookId: bookId,
          xmlBody: resp.body,
          feedUrl: sourceUrl,
        );
        if (directXml != null) {
          return (
            result: ScrapeResult.success(directXml, statusCode: 200),
            initialHtml: null,
            statusCode: 200,
          );
        }

        final directWp = parseWordPressPostsJson(
          bookId: bookId,
          jsonBody: resp.body,
          sourceUrl: sourceUrl,
        );
        if (directWp != null) {
          return (
            result: ScrapeResult.success(directWp, statusCode: 200),
            initialHtml: null,
            statusCode: 200,
          );
        }

        // Auto-discover <link rel="alternate" type="application/rss+xml|atom+xml">
        final discovered = discoverFeedUrlFromHtml(resp.body, sourceUrl);
        if (discovered != null && discovered != sourceUrl) {
          final feedRes = await _trySingleFeedUrl(bookId, discovered);
          if (feedRes != null) {
            return (result: feedRes, initialHtml: resp.body, statusCode: 200);
          }
        }

        // Probe common WordPress / Madara / MangaStream feed endpoints
        final baseUri = Uri.parse(sourceUrl);
        final candidates = <String>[
          '${baseUri.origin}/feed/',
          '${baseUri.origin}/wp-json/wp/v2/posts?per_page=1',
        ];
        for (final candidate in candidates) {
          if (candidate == sourceUrl) continue;
          final probeRes = await _trySingleFeedUrl(bookId, candidate);
          if (probeRes != null) {
            return (result: probeRes, initialHtml: resp.body, statusCode: 200);
          }
        }

        return (result: null, initialHtml: resp.body, statusCode: 200);
      }

      return (result: null, initialHtml: null, statusCode: resp.statusCode);
    } catch (_) {
      return (result: null, initialHtml: null, statusCode: null);
    }
  }

  Future<ScrapeResult?> _trySingleFeedUrl(String bookId, String url) async {
    try {
      final resp = await _client.get(Uri.parse(url), headers: _headers).timeout(timeout);
      if (resp.statusCode != 200) return null;
      final xmlParsed = parseRssOrAtomXml(
        bookId: bookId,
        xmlBody: resp.body,
        feedUrl: url,
      );
      if (xmlParsed != null) return ScrapeResult.success(xmlParsed, statusCode: 200);
      final wpParsed = parseWordPressPostsJson(
        bookId: bookId,
        jsonBody: resp.body,
        sourceUrl: url,
      );
      if (wpParsed != null) return ScrapeResult.success(wpParsed, statusCode: 200);
    } catch (_) {}
    return null;
  }
}
