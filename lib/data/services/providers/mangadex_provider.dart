import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../domain/models/media_type.dart';
import '../../../domain/models/scrape_result.dart';

String? _pickLocalizedText(Map<String, Object?> map) {
  for (final key in ['en', 'ja-ro', 'zh', 'zh-hk', 'ko-ro', 'ja', 'ko']) {
    final val = map[key];
    if (val is String && val.trim().isNotEmpty) return val.trim();
  }
  for (final val in map.values) {
    if (val is String && val.trim().isNotEmpty) return val.trim();
  }
  return null;
}

String? _formatMangaDexStatus(String? raw) {
  return switch (raw?.toLowerCase()) {
    'ongoing' => 'Ongoing',
    'completed' => 'Completed',
    'hiatus' => 'Hiatus',
    'cancelled' => 'Cancelled',
    _ => raw,
  };
}

/// Parses MangaDex `/manga/<uuid>` + `/feed?limit=30` JSON responses.
ParsedNovelData parseMangaDexResponses({
  required String bookId,
  required String uuid,
  required String mangaJsonBody,
  required String feedJsonBody,
}) {
  final mangaRoot = jsonDecode(mangaJsonBody) as Map<String, Object?>;
  final data = mangaRoot['data'] as Map<String, Object?>?;
  if (data == null) {
    throw const FormatException('Missing MangaDex manga data object.');
  }

  final attrs = (data['attributes'] as Map<String, Object?>?) ?? const {};
  final titles = (attrs['title'] as Map<String, Object?>?) ?? const {};
  final title = _pickLocalizedText(titles);
  final descMap = (attrs['description'] as Map<String, Object?>?) ?? const {};
  final description = _pickLocalizedText(descMap);
  final statusText = _formatMangaDexStatus(attrs['status'] as String?);

  final genres = <String>[];
  final tagsRaw = attrs['tags'];
  if (tagsRaw is List<Object?>) {
    for (final rawTag in tagsRaw.take(10)) {
      if (rawTag is! Map<String, Object?>) continue;
      final tAttrs = rawTag['attributes'] as Map<String, Object?>?;
      final tNameMap = tAttrs?['name'] as Map<String, Object?>?;
      final name = tNameMap != null ? _pickLocalizedText(tNameMap) : null;
      if (name != null && !genres.contains(name)) genres.add(name);
    }
  }

  String? author;
  String? coverFile;
  final relationships = data['relationships'];
  if (relationships is List<Object?>) {
    for (final rawRel in relationships) {
      if (rawRel is! Map<String, Object?>) continue;
      final type = rawRel['type'];
      final relAttrs = rawRel['attributes'] as Map<String, Object?>?;
      if (type == 'author' && author == null && relAttrs?['name'] is String) {
        author = (relAttrs!['name']! as String).trim();
      } else if (type == 'cover_art' &&
          coverFile == null &&
          relAttrs?['fileName'] is String) {
        coverFile = (relAttrs!['fileName']! as String).trim();
      }
    }
  }
  final coverUrl = coverFile != null
      ? 'https://uploads.mangadex.org/covers/$uuid/$coverFile.512.jpg'
      : null;

  final feedRoot = jsonDecode(feedJsonBody) as Map<String, Object?>;
  final feedList = feedRoot['data'];
  final recentChapters = <RecentChapterItem>[];
  int? chapterCount;

  if (feedList is List<Object?>) {
    for (final rawCh in feedList.take(30)) {
      if (rawCh is! Map<String, Object?>) continue;
      final chId = rawCh['id'] as String?;
      final chAttrs = (rawCh['attributes'] as Map<String, Object?>?) ?? const {};
      final chNum = (chAttrs['chapter'] as String?)?.trim();
      final chTitle = (chAttrs['title'] as String?)?.trim();

      final String displayTitle;
      if (chNum != null && chNum.isNotEmpty && chTitle != null && chTitle.isNotEmpty) {
        displayTitle = 'Ch. $chNum — $chTitle';
      } else if (chNum != null && chNum.isNotEmpty) {
        displayTitle = 'Chapter $chNum';
      } else if (chTitle != null && chTitle.isNotEmpty) {
        displayTitle = chTitle;
      } else {
        displayTitle = 'Latest Chapter';
      }

      final parsedNum = chNum != null ? double.tryParse(chNum) : null;
      if (recentChapters.isEmpty && parsedNum != null) {
        chapterCount = parsedNum.floor();
      }
      final chUrl = (chId != null && chId.isNotEmpty)
          ? 'https://mangadex.org/chapter/$chId'
          : null;
      final updatedAt = (chAttrs['readableAt'] ??
          chAttrs['publishAt'] ??
          chAttrs['updatedAt']) as String?;

      recentChapters.add(
        RecentChapterItem(
          chapterId: chId,
          title: displayTitle,
          url: chUrl,
          sourceUpdatedAt: updatedAt,
          chapterNumber: parsedNum,
        ),
      );
    }
  }

  final latest = recentChapters.isNotEmpty ? recentChapters.first : null;

  return ParsedNovelData(
    bookId: bookId,
    titleCn: title,
    author: author,
    coverUrl: coverUrl,
    description: description,
    genres: genres,
    statusText: statusText,
    latestChapterId: latest?.chapterId,
    latestChapterTitle: latest?.title,
    latestChapterUrl: latest?.url,
    chapterCount: (chapterCount != null && chapterCount > 0) ? chapterCount : null,
    sourceUpdatedAt: latest?.sourceUpdatedAt,
    mediaType: MediaType.comic,
    providerType: ProviderType.mangadex,
    sourceSiteName: 'MangaDex',
    recentChapters: recentChapters,
  );
}

/// Parses MangaDex catalog search/trending JSON into [CatalogEntry] items.
List<CatalogEntry> parseMangaDexCatalog(String jsonBody) {
  final root = jsonDecode(jsonBody) as Map<String, Object?>;
  final list = root['data'];
  if (list is! List<Object?>) return const [];

  final results = <CatalogEntry>[];
  for (final raw in list) {
    if (raw is! Map<String, Object?>) continue;
    final uuid = raw['id'] as String?;
    if (uuid == null || uuid.isEmpty) continue;
    final attrs = (raw['attributes'] as Map<String, Object?>?) ?? const {};
    final titles = (attrs['title'] as Map<String, Object?>?) ?? const {};
    final title = _pickLocalizedText(titles) ?? uuid;
    final status = _formatMangaDexStatus(attrs['status'] as String?);

    String? author;
    String? coverFile;
    final rels = raw['relationships'];
    if (rels is List<Object?>) {
      for (final rel in rels) {
        if (rel is! Map<String, Object?>) continue;
        final ra = rel['attributes'] as Map<String, Object?>?;
        if (rel['type'] == 'author' && author == null && ra?['name'] is String) {
          author = (ra!['name']! as String).trim();
        } else if (rel['type'] == 'cover_art' &&
            coverFile == null &&
            ra?['fileName'] is String) {
          coverFile = (ra!['fileName']! as String).trim();
        }
      }
    }

    final coverUrl = coverFile != null
        ? 'https://uploads.mangadex.org/covers/$uuid/$coverFile.256.jpg'
        : null;
    final subtitleParts = [
      if (author != null && author.isNotEmpty) author,
      if (status != null && status.isNotEmpty) status,
    ];

    results.add(
      CatalogEntry(
        urlOrId: 'https://mangadex.org/title/$uuid',
        canonicalId: 'mangadex:$uuid',
        title: title,
        subtitle: subtitleParts.isEmpty ? null : subtitleParts.join(' • '),
        coverUrl: coverUrl,
        mediaType: MediaType.comic,
        providerType: ProviderType.mangadex,
        siteName: 'MangaDex',
      ),
    );
  }
  return results;
}

class MangaDexProvider {
  MangaDexProvider({
    required this._client,
    this.timeout = const Duration(seconds: 20),
  });

  final http.Client _client;
  final Duration timeout;

  Map<String, String> get _headers => {
        HttpHeaders.userAgentHeader: 'UniversalReleaseTracker/1.2',
        HttpHeaders.acceptHeader: 'application/json',
      };

  Future<ScrapeResult> fetch(String bookId, String sourceUrl) async {
    final match = RegExp(
      r'mangadex\.org/title/([0-9a-fA-F-]{36})',
      caseSensitive: false,
    ).firstMatch(sourceUrl);
    if (match == null) {
      return ScrapeResult.failure(
        errorType: ScrapeErrorType.parseError,
        errorMessage: 'Could not extract MangaDex UUID from $sourceUrl',
      );
    }
    final uuid = match.group(1)!.toLowerCase();

    try {
      final mangaResp = await _client
          .get(
            Uri.parse(
              'https://api.mangadex.org/manga/$uuid?includes[]=cover_art&includes[]=author',
            ),
            headers: _headers,
          )
          .timeout(timeout);
      if (mangaResp.statusCode == 429) {
        return ScrapeResult.failure(
          errorType: ScrapeErrorType.rateLimited,
          errorMessage: 'MangaDex API rate limited (HTTP 429).',
          statusCode: 429,
        );
      }
      if (mangaResp.statusCode != 200) {
        return ScrapeResult.failure(
          errorType: ScrapeErrorType.networkError,
          errorMessage: 'MangaDex API returned HTTP ${mangaResp.statusCode}.',
          statusCode: mangaResp.statusCode,
        );
      }

      var feedResp = await _client
          .get(
            Uri.parse(
              'https://api.mangadex.org/manga/$uuid/feed?order[chapter]=desc&limit=30&translatedLanguage[]=en',
            ),
            headers: _headers,
          )
          .timeout(timeout);

      if (feedResp.statusCode == 200) {
        final decoded = jsonDecode(feedResp.body) as Map<String, Object?>;
        final list = decoded['data'];
        if (list is List<Object?> && list.isEmpty) {
          feedResp = await _client
              .get(
                Uri.parse(
                  'https://api.mangadex.org/manga/$uuid/feed?order[chapter]=desc&limit=30',
                ),
                headers: _headers,
              )
              .timeout(timeout);
        }
      }

      if (feedResp.statusCode != 200) {
        return ScrapeResult.failure(
          errorType: ScrapeErrorType.networkError,
          errorMessage: 'MangaDex feed returned HTTP ${feedResp.statusCode}.',
          statusCode: feedResp.statusCode,
        );
      }

      final parsed = parseMangaDexResponses(
        bookId: bookId,
        uuid: uuid,
        mangaJsonBody: mangaResp.body,
        feedJsonBody: feedResp.body,
      );
      return ScrapeResult.success(parsed, statusCode: 200);
    } on FormatException catch (exc) {
      return ScrapeResult.failure(
        errorType: ScrapeErrorType.parseError,
        errorMessage: 'MangaDex JSON error: ${exc.message}',
      );
    } catch (exc) {
      return ScrapeResult.failure(
        errorType: ScrapeErrorType.networkError,
        errorMessage: 'MangaDex request failed: $exc',
      );
    }
  }

  /// Searches MangaDex or fetches popular trending titles when [query] is empty.
  Future<List<CatalogEntry>> searchCatalog({
    String query = '',
    String orderBy = 'popular',
    int page = 1,
  }) async {
    final offset = ((page < 1 ? 1 : page) - 1) * 20;
    final params = <String, dynamic>{
      'limit': '20',
      'offset': '$offset',
      'includes[]': ['cover_art', 'author'],
      if (orderBy == 'latest') 'order[latestUploadedChapter]': 'desc'
      else if (orderBy == 'oldest') 'order[latestUploadedChapter]': 'asc'
      else 'order[followedCount]': 'desc',
    };
    if (query.trim().isNotEmpty) {
      params['title'] = query.trim();
    }
    final uri = Uri.https('api.mangadex.org', '/manga', params);
    final resp = await _client.get(uri, headers: _headers).timeout(timeout);
    if (resp.statusCode != 200) {
      throw HttpException('MangaDex catalog returned HTTP ${resp.statusCode}');
    }
    return parseMangaDexCatalog(resp.body);
  }
}
