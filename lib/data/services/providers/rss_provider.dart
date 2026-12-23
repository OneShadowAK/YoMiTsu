import 'dart:convert';
import 'dart:io';

import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../../../domain/models/media_type.dart';
import '../../../domain/models/scrape_result.dart';
import '../qidian_parser.dart';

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

/// Parses RSS 2.0 or Atom XML feed extracting synopsis, genres, and up to 30 entries.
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

    final siteTitle = cleanText(channel?.getElement('title')?.innerText) ?? hostName;
    final description = cleanText(channel?.getElement('description')?.innerText);
    final genres = <String>[];
    if (channel != null) {
      for (final cat in channel.findElements('category').take(8)) {
        final c = cleanText(cat.innerText);
        if (c != null && !genres.contains(c)) genres.add(c);
      }
    }

    final chapters = <RecentChapterItem>[];
    for (final item in items.take(30)) {
      final entryTitle = cleanText(item.getElement('title')?.innerText);
      final entryLink = normalizeHttpUrl(
        cleanText(item.getElement('link')?.innerText),
        feedUrl,
      );
      final guid = cleanText(item.getElement('guid')?.innerText);
      final pubDate = cleanText(
        item.getElement('pubDate')?.innerText ??
            item.getElement('dc:date')?.innerText,
      );
      if (entryTitle == null && entryLink == null) continue;
      chapters.add(
        RecentChapterItem(
          chapterId: guid ?? entryLink,
          title: entryTitle ?? entryLink!,
          url: entryLink ?? feedUrl,
          sourceUpdatedAt: pubDate,
        ),
      );
    }
    if (chapters.isEmpty) return null;
    final latest = chapters.first;

    return ParsedNovelData(
      bookId: bookId,
      titleCn: siteTitle,
      description: description,
      genres: genres,
      latestChapterId: latest.chapterId,
      latestChapterTitle: latest.title,
      latestChapterUrl: latest.url,
      sourceUpdatedAt: latest.sourceUpdatedAt,
      providerType: ProviderType.rss,
      sourceSiteName: siteTitle ?? hostName,
      recentChapters: chapters,
    );
  }

  if (rootName == 'feed') {
    final entries = doc.findAllElements('entry');
    if (entries.isEmpty) return null;

    final siteTitle = cleanText(doc.rootElement.getElement('title')?.innerText) ?? hostName;
    final description = cleanText(doc.rootElement.getElement('subtitle')?.innerText);

    final chapters = <RecentChapterItem>[];
    for (final entry in entries.take(30)) {
      final entryTitle = cleanText(entry.getElement('title')?.innerText);
      final entryId = cleanText(entry.getElement('id')?.innerText);

      String? entryLink;
      for (final linkEl in entry.findElements('link')) {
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
        entry.getElement('published')?.innerText ??
            entry.getElement('updated')?.innerText,
      );
      if (entryTitle == null && entryLink == null) continue;
      chapters.add(
        RecentChapterItem(
          chapterId: entryId ?? entryLink,
          title: entryTitle ?? entryLink!,
          url: entryLink ?? feedUrl,
          sourceUpdatedAt: updated,
        ),
      );
    }
    if (chapters.isEmpty) return null;
    final latest = chapters.first;

    return ParsedNovelData(
      bookId: bookId,
      titleCn: siteTitle,
      description: description,
      latestChapterId: latest.chapterId,
      latestChapterTitle: latest.title,
      latestChapterUrl: latest.url,
      sourceUpdatedAt: latest.sourceUpdatedAt,
      providerType: ProviderType.rss,
      sourceSiteName: siteTitle ?? hostName,
      recentChapters: chapters,
    );
  }

  return null;
}

/// Parses WordPress REST API `/wp-json/wp/v2/posts` JSON (up to 30 posts).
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

  final hostName = Uri.tryParse(sourceUrl)?.host.replaceFirst(RegExp(r'^www\.'), '');
  final chapters = <RecentChapterItem>[];

  for (final raw in decoded.take(30)) {
    if (raw is! Map<String, Object?>) continue;
    final titleObj = raw['title'] as Map<String, Object?>?;
    final renderedRaw = titleObj?['rendered'] as String?;
    final renderedTitle = renderedRaw != null
        ? cleanText(html_parser.parseFragment(renderedRaw).text)
        : null;
    final link = normalizeHttpUrl(raw['link'] as String?, sourceUrl);
    final id = raw['id']?.toString();
    final date = cleanText(raw['date_gmt'] ?? raw['date']);
    if (renderedTitle == null && link == null) continue;

    chapters.add(
      RecentChapterItem(
        chapterId: id != null ? 'wp:$id' : link,
        title: renderedTitle ?? link!,
        url: link ?? sourceUrl,
        sourceUpdatedAt: date,
      ),
    );
  }
  if (chapters.isEmpty) return null;
  final latest = chapters.first;

  return ParsedNovelData(
    bookId: bookId,
    titleCn: hostName,
    latestChapterId: latest.chapterId,
    latestChapterTitle: latest.title,
    latestChapterUrl: latest.url,
    sourceUpdatedAt: latest.sourceUpdatedAt,
    providerType: ProviderType.rss,
    sourceSiteName: hostName,
    recentChapters: chapters,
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

        final discovered = discoverFeedUrlFromHtml(resp.body, sourceUrl);
        if (discovered != null && discovered != sourceUrl) {
          final feedRes = await _trySingleFeedUrl(bookId, discovered);
          if (feedRes != null) {
            return (result: feedRes, initialHtml: resp.body, statusCode: 200);
          }
        }

        final baseUri = Uri.parse(sourceUrl);
        final candidates = <String>[
          '${baseUri.origin}/feed/',
          '${baseUri.origin}/wp-json/wp/v2/posts?per_page=30',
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
