import 'dart:convert';
import 'dart:io';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../../../domain/models/media_type.dart';
import '../../../domain/models/scrape_result.dart';
import '../qidian_parser.dart';

final List<RegExp> _chapterUrlPatterns = [
  RegExp(r'/chapter[-_/]?(\d+(?:\.\d+)?)', caseSensitive: false),
  RegExp(r'/ch[-_/]?(\d+(?:\.\d+)?)', caseSensitive: false),
  RegExp(r'/ep(?:isode)?[-_/]?(\d+(?:\.\d+)?)', caseSensitive: false),
  RegExp(r'/v\d+/c(\d+(?:\.\d+)?)', caseSensitive: false),
];

final List<RegExp> _chapterTextPatterns = [
  RegExp(r'\bchapter\s*(\d+(?:\.\d+)?)\b', caseSensitive: false),
  RegExp(r'\bch\.?\s*(\d+(?:\.\d+)?)\b', caseSensitive: false),
  RegExp(r'\bepisode\s*(\d+(?:\.\d+)?)\b', caseSensitive: false),
  RegExp(r'\bep\.?\s*(\d+(?:\.\d+)?)\b', caseSensitive: false),
  RegExp(r'第\s*(\d+(?:\.\d+)?)\s*[章节话集]'),
];

final RegExp _ignoredHrefRe = RegExp(
  r'^(?:#|javascript:|mailto:|tel:)|(?:/login|/register|/signup|/bookmark|/comment|/discord|/privacy|/terms|/dmca|/contact)',
  caseSensitive: false,
);

final RegExp _nextFlightChunkRe = RegExp(
  r'self\.__next_f\.push\(\[\s*\d+\s*,\s*("(?:\\.|[^"\\])*")\s*\]\)',
);

class _RankedEntry {
  const _RankedEntry({
    required this.number,
    required this.title,
    required this.url,
    required this.score,
    this.chapterId,
    this.updatedAt,
  });

  final double number;
  final String title;
  final String url;
  final int score;
  final String? chapterId;
  final String? updatedAt;
}

double? _extractNumberFromPatterns(String input, List<RegExp> patterns) {
  for (final re in patterns) {
    final m = re.firstMatch(input);
    if (m != null && m.group(1) != null) {
      return double.tryParse(m.group(1)!);
    }
  }
  return null;
}

String? _extractCover(Document doc, String sourceUrl) {
  String? metaProp(String prop) =>
      cleanText(doc.querySelector('meta[property="$prop"]')?.attributes['content']);
  String? metaName(String name) =>
      cleanText(doc.querySelector('meta[name="$name"]')?.attributes['content']);

  for (final c in [
    metaProp('og:image'),
    metaName('twitter:image'),
    metaProp('twitter:image'),
    metaName('image'),
  ]) {
    final resolved = normalizeHttpUrl(c, sourceUrl);
    if (resolved != null) return resolved;
  }

  for (final sel in [
    'img[class*="poster"]',
    'img[class*="cover"]',
    'img[alt*="poster" i]',
    'img[alt*="cover" i]',
    'img[src*="cover" i]',
    'img[src*="poster" i]',
  ]) {
    final el = doc.querySelector(sel);
    if (el != null) {
      final resolved = normalizeHttpUrl(
        el.attributes['src'] ?? el.attributes['data-src'],
        sourceUrl,
      );
      if (resolved != null) return resolved;
    }
  }
  return null;
}

String? _extractDescription(Document doc) {
  return cleanText(
    doc.querySelector('meta[property="og:description"]')?.attributes['content'] ??
        doc.querySelector('meta[name="description"]')?.attributes['content'],
  );
}

String _resolveChapterUrlFromSlug({
  required String sourceUrl,
  required String? rawUrl,
  required String? slug,
  required double number,
}) {
  if (rawUrl != null && rawUrl.isNotEmpty) {
    final resolved = normalizeHttpUrl(rawUrl, sourceUrl);
    if (resolved != null) return resolved;
  }
  final base = sourceUrl.replaceAll(RegExp(r'/$'), '');
  final numStr = number == number.roundToDouble()
      ? number.toInt().toString()
      : number.toString();

  if (slug != null && slug.isNotEmpty) {
    if (slug.startsWith('http://') || slug.startsWith('https://') || slug.startsWith('/')) {
      return normalizeHttpUrl(slug, sourceUrl) ?? '$base/chapter/$numStr';
    }
    if (slug.contains('chapter') || slug.contains('episode')) {
      return '$base/$slug';
    }
  }
  return '$base/chapter/$numStr';
}

void _collectNextChapters(
  Object? node,
  String sourceUrl,
  List<_RankedEntry> out, {
  void Function(String key, Object value)? onSeriesMeta,
  int depth = 0,
}) {
  if (depth > 14 || node == null) return;

  if (node is Map<String, Object?>) {
    if (onSeriesMeta != null) {
      final hasSeriesHints = node.containsKey('slug') ||
          node.containsKey('chapters') ||
          node.containsKey('cover') ||
          node.containsKey('coverImage') ||
          node.containsKey('poster');
      if (hasSeriesHints) {
        for (final key in ['seriesName', 'name', 'title']) {
          final v = node[key];
          if (v is String && v.trim().isNotEmpty && v.length < 180) {
            onSeriesMeta('title', v.trim());
            break;
          }
        }
        for (final key in ['cover', 'cover_url', 'coverImage', 'poster', 'thumb']) {
          final v = node[key];
          if (v is String && v.trim().isNotEmpty) {
            onSeriesMeta('cover', v.trim());
            break;
          }
        }
        for (final key in ['author', 'authorName']) {
          final v = node[key];
          if (v is String && v.trim().isNotEmpty && v.length < 120) {
            onSeriesMeta('author', v.trim());
            break;
          }
        }
        for (final key in ['description', 'synopsis', 'summary']) {
          final v = node[key];
          if (v is String && v.trim().isNotEmpty && v.length > 20) {
            onSeriesMeta('description', v.trim());
            break;
          }
        }
        final statusVal = node['status'];
        if (statusVal is String && statusVal.trim().isNotEmpty && statusVal.length < 40) {
          onSeriesMeta('status', statusVal.trim());
        }
        final genresVal = node['genres'];
        if (genresVal is List<Object?>) {
          onSeriesMeta('genres', genresVal);
        }
      }
    }

    final rawNum = node['number'] ??
        node['chapter_number'] ??
        node['chapterNumber'] ??
        node['episode'];
    final rawChapterField = node['chapter'];
    final double? parsedNum = switch (rawNum) {
      num n => n.toDouble(),
      String s => double.tryParse(s.trim()),
      _ => switch (rawChapterField) {
          num n => n.toDouble(),
          String s => double.tryParse(s.trim()) ??
              _extractNumberFromPatterns(s, _chapterTextPatterns),
          _ => null,
        },
    };

    final hasChapterShape = parsedNum != null &&
        parsedNum > 0 &&
        (node.containsKey('slug') ||
            node.containsKey('url') ||
            node.containsKey('href') ||
            node.containsKey('created_at') ||
            node.containsKey('published_at') ||
            node.containsKey('updated_at') ||
            node.containsKey('chapter_number') ||
            node.containsKey('chapterNumber') ||
            (node.containsKey('name') && node.containsKey('id')) ||
            (node.containsKey('title') && node.containsKey('id')));

    if (hasChapterShape) {
      final rawTitle = cleanText(node['title'] ?? node['name']);
      final slug = cleanText(node['slug']);
      final rawUrl = cleanText(node['url'] ?? node['href']);
      final url = _resolveChapterUrlFromSlug(
        sourceUrl: sourceUrl,
        rawUrl: rawUrl,
        slug: slug,
        number: parsedNum,
      );
      final numDisplay = parsedNum == parsedNum.roundToDouble()
          ? parsedNum.toInt().toString()
          : parsedNum.toString();
      final isEpisode = node.containsKey('episode') || url.toLowerCase().contains('/ep');
      final prefix = isEpisode ? 'Episode' : 'Chapter';
      final displayTitle = (rawTitle != null && rawTitle.isNotEmpty)
          ? (RegExp(r'\d').hasMatch(rawTitle) ? rawTitle : '$prefix $numDisplay — $rawTitle')
          : '$prefix $numDisplay';

      out.add(
        _RankedEntry(
          number: parsedNum,
          title: displayTitle,
          url: url,
          score: rawUrl != null ? 3 : 2,
          chapterId: cleanText(node['id']) ?? '${isEpisode ? 'ep' : 'ch'}:$numDisplay',
          updatedAt: cleanText(
            node['published_at'] ?? node['created_at'] ?? node['updated_at'],
          ),
        ),
      );
    }

    for (final value in node.values) {
      if (value is Map || value is List) {
        _collectNextChapters(
          value,
          sourceUrl,
          out,
          onSeriesMeta: onSeriesMeta,
          depth: depth + 1,
        );
      }
    }
  } else if (node is List<Object?>) {
    for (final item in node) {
      _collectNextChapters(
        item,
        sourceUrl,
        out,
        onSeriesMeta: onSeriesMeta,
        depth: depth + 1,
      );
    }
  }
}

List<RecentChapterItem> _dedupTop30(List<_RankedEntry> entries) {
  entries.sort((a, b) {
    final cmpNum = b.number.compareTo(a.number);
    if (cmpNum != 0) return cmpNum;
    final cmpScore = b.score.compareTo(a.score);
    if (cmpScore != 0) return cmpScore;
    return a.title.length.compareTo(b.title.length);
  });

  final seenKeys = <String>{};
  final chapters = <RecentChapterItem>[];
  for (final e in entries) {
    final key = '${e.chapterId ?? e.url}|${e.number}';
    if (!seenKeys.add(key)) continue;
    chapters.add(
      RecentChapterItem(
        chapterId: e.chapterId ?? e.url,
        title: e.title,
        url: e.url,
        sourceUpdatedAt: e.updatedAt,
        chapterNumber: e.number,
      ),
    );
    if (chapters.length >= 30) break;
  }
  return chapters;
}

ParsedNovelData? extractNextJsData({
  required Document doc,
  required String bookId,
  required String sourceUrl,
  required String rawHtml,
}) {
  String? seriesTitle;
  String? coverUrl;
  String? author;
  String? description;
  String? statusText;
  final genres = <String>[];
  final entries = <_RankedEntry>[];

  void recordMeta(String key, Object value) {
    if (key == 'title' && seriesTitle == null && value is String) {
      seriesTitle = value;
    } else if (key == 'cover' && coverUrl == null && value is String) {
      coverUrl = normalizeHttpUrl(value, sourceUrl);
    } else if (key == 'author' && author == null && value is String) {
      author = value;
    } else if (key == 'description' && description == null && value is String) {
      description = value;
    } else if (key == 'status' && statusText == null && value is String) {
      statusText = value;
    } else if (key == 'genres' && genres.isEmpty && value is List<Object?>) {
      for (final g in value.take(10)) {
        if (g is String && g.trim().isNotEmpty) {
          genres.add(g.trim());
        } else if (g is Map<String, Object?> && g['name'] is String) {
          genres.add((g['name']! as String).trim());
        }
      }
    }
  }

  final nextDataEl = doc.getElementById('__NEXT_DATA__');
  if (nextDataEl != null && nextDataEl.text.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(nextDataEl.text.trim());
      _collectNextChapters(decoded, sourceUrl, entries, onSeriesMeta: recordMeta);
    } on FormatException {
      // Fall through to App Router flight chunks.
    }
  }

  final flightBuffer = StringBuffer();
  for (final m in _nextFlightChunkRe.allMatches(rawHtml)) {
    final jsonStringLiteral = m.group(1);
    if (jsonStringLiteral == null) continue;
    try {
      final decodedChunk = jsonDecode(jsonStringLiteral);
      if (decodedChunk is String) {
        flightBuffer.write(decodedChunk);
        flightBuffer.write('\n');
      }
    } on FormatException {
      continue;
    }
  }

  final flight = flightBuffer.toString();
  if (flight.isNotEmpty) {
    final chapterObjRe = RegExp(
      r'\{[^{}]{0,420}"(?:number|chapter_number|chapterNumber|episode)"\s*:\s*"?(\d+(?:\.\d+)?)"?[^{}]{0,420}\}',
    );
    for (final m in chapterObjRe.allMatches(flight)) {
      final snippet = m.group(0);
      if (snippet == null) continue;
      try {
        final obj = jsonDecode(snippet);
        _collectNextChapters(obj, sourceUrl, entries);
      } on FormatException {
        final numVal = double.tryParse(m.group(1) ?? '');
        if (numVal == null || numVal <= 0) continue;
        final titleM = RegExp(r'"(?:title|name)"\s*:\s*"([^"]+)"').firstMatch(snippet);
        final slugM = RegExp(r'"slug"\s*:\s*"([^"]+)"').firstMatch(snippet);
        final dateM = RegExp(r'"(?:created_at|published_at|updated_at)"\s*:\s*"([^"]+)"')
            .firstMatch(snippet);
        final numStr = numVal == numVal.roundToDouble()
            ? numVal.toInt().toString()
            : numVal.toString();
        final resolvedUrl = _resolveChapterUrlFromSlug(
          sourceUrl: sourceUrl,
          rawUrl: null,
          slug: slugM?.group(1),
          number: numVal,
        );
        final t = cleanText(titleM?.group(1));
        entries.add(
          _RankedEntry(
            number: numVal,
            title: (t != null && t.isNotEmpty) ? t : 'Chapter $numStr',
            url: resolvedUrl,
            score: 1,
            chapterId: 'ch:$numStr',
            updatedAt: cleanText(dateM?.group(1)),
          ),
        );
      }
    }

    if (coverUrl == null) {
      final coverM = RegExp(r'"(?:cover|cover_url|coverImage|poster|thumb)"\s*:\s*"(https?:[^"]+)"')
          .firstMatch(flight);
      if (coverM != null) coverUrl = normalizeHttpUrl(coverM.group(1), sourceUrl);
    }
    if (seriesTitle == null) {
      final titleM = RegExp(r'"(?:seriesName|bookName)"\s*:\s*"([^"]+)"').firstMatch(flight);
      if (titleM != null) seriesTitle = cleanText(titleM.group(1));
    }
  }

  if (entries.isEmpty) return null;

  final chapters = _dedupTop30(entries);
  final best = chapters.first;

  coverUrl ??= _extractCover(doc, sourceUrl);
  description ??= _extractDescription(doc);
  seriesTitle ??= cleanText(
    doc.querySelector('meta[property="og:title"]')?.attributes['content'] ??
        doc.querySelector('h1')?.text ??
        doc.querySelector('title')?.text,
  );
  final siteName = cleanText(
        doc.querySelector('meta[property="og:site_name"]')?.attributes['content'],
      ) ??
      Uri.tryParse(sourceUrl)?.host.replaceFirst(RegExp(r'^www\.'), '');

  return ParsedNovelData(
    bookId: bookId,
    titleCn: seriesTitle,
    author: author,
    coverUrl: coverUrl,
    description: description,
    genres: genres,
    statusText: statusText,
    latestChapterId: best.chapterId,
    latestChapterTitle: best.title,
    latestChapterUrl: best.url,
    chapterCount: best.chapterNumber != null && best.chapterNumber! >= 1
        ? best.chapterNumber!.floor()
        : null,
    sourceUpdatedAt: best.sourceUpdatedAt,
    providerType: ProviderType.custom,
    sourceSiteName: siteName,
    recentChapters: chapters,
  );
}

ParsedNovelData? extractByChapterLinkRanker({
  required Document doc,
  required String bookId,
  required String sourceUrl,
}) {
  final ranked = <_RankedEntry>[];

  for (final anchor in doc.querySelectorAll('a[href]')) {
    final rawHref = anchor.attributes['href']?.trim();
    if (rawHref == null || rawHref.isEmpty || _ignoredHrefRe.hasMatch(rawHref)) {
      continue;
    }
    final resolvedUrl = normalizeHttpUrl(rawHref, sourceUrl);
    if (resolvedUrl == null) continue;

    final text = cleanText(anchor.text) ?? '';
    final urlNum = _extractNumberFromPatterns(rawHref, _chapterUrlPatterns);
    final textNum = _extractNumberFromPatterns(text, _chapterTextPatterns);

    final double? bestNum = textNum ?? urlNum;
    if (bestNum == null || bestNum <= 0) continue;

    var score = 0;
    if (urlNum != null && textNum != null) {
      score = 4;
    } else if (textNum != null) {
      score = 3;
    } else {
      score = 2;
    }
    if (text.length <= 60 && text.isNotEmpty) score += 1;

    final numStr = bestNum == bestNum.roundToDouble()
        ? bestNum.toInt().toString()
        : bestNum.toString();
    final isEpisode = RegExp(r'ep(?:isode)?|话|集', caseSensitive: false)
        .hasMatch('$rawHref $text');
    final cleanTitle = (text.isNotEmpty && text.length <= 120)
        ? text
        : '${isEpisode ? 'Episode' : 'Chapter'} $numStr';

    ranked.add(
      _RankedEntry(
        number: bestNum,
        title: cleanTitle,
        url: resolvedUrl,
        score: score,
        chapterId: '${isEpisode ? 'ep' : 'ch'}:$numStr',
      ),
    );
  }

  if (ranked.isEmpty) return null;

  final chapters = _dedupTop30(ranked);
  final best = chapters.first;
  final titleCn = cleanText(
    doc.querySelector('meta[property="og:title"]')?.attributes['content'] ??
        doc.querySelector('h1')?.text ??
        doc.querySelector('title')?.text,
  );
  final siteName = cleanText(
        doc.querySelector('meta[property="og:site_name"]')?.attributes['content'],
      ) ??
      Uri.tryParse(sourceUrl)?.host.replaceFirst(RegExp(r'^www\.'), '');

  return ParsedNovelData(
    bookId: bookId,
    titleCn: titleCn,
    coverUrl: _extractCover(doc, sourceUrl),
    description: _extractDescription(doc),
    latestChapterId: best.chapterId,
    latestChapterTitle: best.title,
    latestChapterUrl: best.url,
    chapterCount: best.chapterNumber != null && best.chapterNumber! >= 1
        ? best.chapterNumber!.floor()
        : null,
    providerType: ProviderType.custom,
    sourceSiteName: siteName,
    recentChapters: chapters,
  );
}

ParsedNovelData? parseSmartWebHtml({
  required String bookId,
  required String html,
  required String sourceUrl,
}) {
  final doc = html_parser.parse(html);
  return extractNextJsData(
        doc: doc,
        bookId: bookId,
        sourceUrl: sourceUrl,
        rawHtml: html,
      ) ??
      extractByChapterLinkRanker(
        doc: doc,
        bookId: bookId,
        sourceUrl: sourceUrl,
      );
}

class SmartWebProvider {
  SmartWebProvider({
    required this._client,
    this.timeout = const Duration(seconds: 20),
  });

  final http.Client _client;
  final Duration timeout;

  Future<ScrapeResult> fetch({
    required String bookId,
    required String sourceUrl,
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

      final parsed = parseSmartWebHtml(
        bookId: bookId,
        html: html,
        sourceUrl: sourceUrl,
      );
      if (parsed == null) {
        return ScrapeResult.failure(
          errorType: ScrapeErrorType.parseError,
          errorMessage: 'No structured Next.js data or chapter/episode links found.',
          statusCode: statusCode,
        );
      }
      return ScrapeResult.success(parsed, statusCode: statusCode);
    } catch (exc) {
      return ScrapeResult.failure(
        errorType: ScrapeErrorType.networkError,
        errorMessage: 'Smart web fetch failed: $exc',
      );
    }
  }
}
