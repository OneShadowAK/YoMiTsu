import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../domain/models/media_type.dart';
import '../../../domain/models/scrape_result.dart';

const String _aniListQuery = r'''
query ($id: Int, $type: MediaType) {
  Media(id: $id, type: $type) {
    id
    type
    format
    countryOfOrigin
    status
    description(asHtml: false)
    genres
    title {
      english
      romaji
      native
    }
    coverImage {
      extraLarge
      large
      medium
    }
    episodes
    chapters
    nextAiringEpisode {
      episode
      airingAt
    }
  }
}
''';

const String _aniListSearchQuery = r'''
query ($page: Int, $search: String, $type: MediaType, $country: CountryCode, $sort: [MediaSort]) {
  Page(page: $page, perPage: 30) {
    pageInfo {
      hasNextPage
    }
    media(
      search: $search
      type: $type
      countryOfOrigin: $country
      sort: $sort
    ) {
      id
      type
      format
      countryOfOrigin
      status
      title {
        english
        romaji
        native
      }
      coverImage {
        extraLarge
        large
        medium
      }
      episodes
      chapters
    }
  }
}
''';

String? _formatAniListStatus(String? raw) {
  return switch (raw?.toUpperCase()) {
    'RELEASING' => 'Ongoing',
    'FINISHED' => 'Completed',
    'NOT_YET_RELEASED' => 'Upcoming',
    'HIATUS' => 'Hiatus',
    'CANCELLED' => 'Cancelled',
    _ => raw,
  };
}

String? _firstNonEmpty(List<String?> values) {
  for (final v in values) {
    if (v != null && v.trim().isNotEmpty) return v.trim();
  }
  return null;
}

/// Parses an AniList GraphQL `Media` JSON response with synopsis, genres, status,
/// and up to 30 recent aired episodes/chapters.
ParsedNovelData parseAniListResponse({
  required String bookId,
  required String sourceUrl,
  required String jsonBody,
}) {
  final root = jsonDecode(jsonBody) as Map<String, Object?>;
  final data = root['data'] as Map<String, Object?>?;
  final media = data?['Media'] as Map<String, Object?>?;
  if (media == null) {
    throw const FormatException('Missing AniList Media entry in GraphQL response.');
  }

  final type = (media['type'] as String? ?? 'ANIME').toUpperCase();
  final format = (media['format'] as String? ?? '').toUpperCase();
  final country = (media['countryOfOrigin'] as String? ?? '').toUpperCase();

  final MediaType classifiedType;
  if (type == 'ANIME') {
    classifiedType = country == 'CN' ? MediaType.donghua : MediaType.anime;
  } else if (format == 'NOVEL') {
    classifiedType = MediaType.novel;
  } else {
    classifiedType = MediaType.comic;
  }

  final titleObj = (media['title'] as Map<String, Object?>?) ?? const {};
  final title = _firstNonEmpty([
    titleObj['english'] as String?,
    titleObj['romaji'] as String?,
    titleObj['native'] as String?,
  ]);
  final coverObj = (media['coverImage'] as Map<String, Object?>?) ?? const {};
  final coverUrl = _firstNonEmpty([
    coverObj['extraLarge'] as String?,
    coverObj['large'] as String?,
    coverObj['medium'] as String?,
  ]);

  final rawDesc = (media['description'] as String?)?.trim();
  final description = rawDesc?.replaceAll(RegExp(r'<[^>]+>'), '').trim();

  final genres = <String>[];
  final rawGenres = media['genres'];
  if (rawGenres is List<Object?>) {
    for (final g in rawGenres) {
      if (g is String && g.trim().isNotEmpty) genres.add(g.trim());
    }
  }

  final statusText = _formatAniListStatus(media['status'] as String?);
  final recentChapters = <RecentChapterItem>[];
  int? count;
  String? updatedAt;

  final nextEpRaw = media['nextAiringEpisode'] as Map<String, Object?>?;
  if (type == 'ANIME') {
    int? latestNum;
    if (nextEpRaw != null) {
      final nextEp = (nextEpRaw['episode'] as num?)?.toInt() ?? 0;
      final airingAt = (nextEpRaw['airingAt'] as num?)?.toInt();
      if (nextEp > 1) latestNum = nextEp - 1;
      if (airingAt != null && airingAt > 0) {
        updatedAt = DateTime.fromMillisecondsSinceEpoch(
          airingAt * 1000,
          isUtc: true,
        ).toIso8601String();
      }
    } else {
      final totalEps = (media['episodes'] as num?)?.toInt();
      if (totalEps != null && totalEps > 0) latestNum = totalEps;
    }

    if (latestNum != null && latestNum > 0) {
      count = latestNum;
      final start = (latestNum - 29).clamp(1, latestNum);
      for (var ep = latestNum; ep >= start; ep--) {
        recentChapters.add(
          RecentChapterItem(
            chapterId: 'ep:$ep',
            title: 'Episode $ep',
            url: sourceUrl,
            sourceUpdatedAt: ep == latestNum ? updatedAt : null,
            chapterNumber: ep.toDouble(),
          ),
        );
      }
    }
  } else {
    final totalChapters = (media['chapters'] as num?)?.toInt();
    if (totalChapters != null && totalChapters > 0) {
      count = totalChapters;
      final start = (totalChapters - 29).clamp(1, totalChapters);
      for (var ch = totalChapters; ch >= start; ch--) {
        recentChapters.add(
          RecentChapterItem(
            chapterId: 'ch:$ch',
            title: 'Chapter $ch',
            url: sourceUrl,
            chapterNumber: ch.toDouble(),
          ),
        );
      }
    }
  }

  final latest = recentChapters.isNotEmpty ? recentChapters.first : null;

  return ParsedNovelData(
    bookId: bookId,
    titleCn: title,
    coverUrl: coverUrl,
    description: description,
    genres: genres,
    statusText: statusText,
    latestChapterId: latest?.chapterId,
    latestChapterTitle: latest?.title,
    latestChapterUrl: sourceUrl,
    chapterCount: count,
    sourceUpdatedAt: updatedAt,
    mediaType: classifiedType,
    providerType: ProviderType.anilist,
    sourceSiteName: 'AniList',
    recentChapters: recentChapters,
  );
}

List<CatalogEntry> parseAniListCatalog(String jsonBody) {
  final root = jsonDecode(jsonBody) as Map<String, Object?>;
  final data = root['data'] as Map<String, Object?>?;
  final page = data?['Page'] as Map<String, Object?>?;
  final list = page?['media'];
  if (list is! List<Object?>) return const [];

  final results = <CatalogEntry>[];
  for (final raw in list) {
    if (raw is! Map<String, Object?>) continue;
    final id = (raw['id'] as num?)?.toInt();
    if (id == null) continue;
    final type = (raw['type'] as String? ?? 'ANIME').toUpperCase();
    final kind = type.toLowerCase();
    final country = (raw['countryOfOrigin'] as String? ?? '').toUpperCase();
    final mediaType = type == 'ANIME'
        ? (country == 'CN' ? MediaType.donghua : MediaType.anime)
        : MediaType.comic;

    final titleObj = (raw['title'] as Map<String, Object?>?) ?? const {};
    final title = _firstNonEmpty([
          titleObj['english'] as String?,
          titleObj['romaji'] as String?,
          titleObj['native'] as String?,
        ]) ??
        'AniList $id';
    final coverObj = (raw['coverImage'] as Map<String, Object?>?) ?? const {};
    final coverUrl = _firstNonEmpty([
      coverObj['large'] as String?,
      coverObj['medium'] as String?,
    ]);
    final status = _formatAniListStatus(raw['status'] as String?);
    final eps = (raw['episodes'] as num?)?.toInt();
    final chs = (raw['chapters'] as num?)?.toInt();
    final parts = <String>[
      ?status,
      if (type == 'ANIME' && eps != null) '$eps eps',
      if (type != 'ANIME' && chs != null) '$chs chs',
    ];

    results.add(
      CatalogEntry(
        urlOrId: 'https://anilist.co/$kind/$id',
        canonicalId: 'anilist:$kind:$id',
        title: title,
        subtitle: parts.isEmpty ? null : parts.join(' • '),
        coverUrl: coverUrl,
        mediaType: mediaType,
        providerType: ProviderType.anilist,
        siteName: 'AniList',
      ),
    );
  }
  return results;
}

class AniListProvider {
  AniListProvider({
    required this._client,
    this.timeout = const Duration(seconds: 20),
  });

  final http.Client _client;
  final Duration timeout;

  Map<String, String> get _headers => {
        HttpHeaders.contentTypeHeader: 'application/json',
        HttpHeaders.acceptHeader: 'application/json',
        HttpHeaders.userAgentHeader:
            'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
      };

  Future<ScrapeResult> fetch(String bookId, String sourceUrl) async {
    final match = RegExp(
      r'anilist\.co/(anime|manga)/(\d+)',
      caseSensitive: false,
    ).firstMatch(sourceUrl);
    if (match == null) {
      return ScrapeResult.failure(
        errorType: ScrapeErrorType.parseError,
        errorMessage: 'Could not extract AniList media ID from $sourceUrl',
      );
    }

    final mediaType = match.group(1)!.toUpperCase();
    final id = int.parse(match.group(2)!);

    try {
      final resp = await _client
          .post(
            Uri.parse('https://graphql.anilist.co'),
            headers: _headers,
            body: jsonEncode({
              'query': _aniListQuery,
              'variables': {'id': id, 'type': mediaType},
            }),
          )
          .timeout(timeout);

      if (resp.statusCode == 429) {
        return ScrapeResult.failure(
          errorType: ScrapeErrorType.rateLimited,
          errorMessage: 'AniList GraphQL rate limited (HTTP 429).',
          statusCode: 429,
        );
      }
      if (resp.statusCode != 200) {
        return ScrapeResult.failure(
          errorType: ScrapeErrorType.networkError,
          errorMessage: 'AniList returned HTTP ${resp.statusCode}.',
          statusCode: resp.statusCode,
        );
      }

      final parsed = parseAniListResponse(
        bookId: bookId,
        sourceUrl: 'https://anilist.co/${mediaType.toLowerCase()}/$id',
        jsonBody: resp.body,
      );
      return ScrapeResult.success(parsed, statusCode: 200);
    } on FormatException catch (exc) {
      return ScrapeResult.failure(
        errorType: ScrapeErrorType.parseError,
        errorMessage: 'AniList JSON error: ${exc.message}',
      );
    } catch (exc) {
      return ScrapeResult.failure(
        errorType: ScrapeErrorType.networkError,
        errorMessage: 'AniList request failed: $exc',
      );
    }
  }

  Future<({List<CatalogEntry> entries, bool hasNextPage})> searchCatalogPaged({
    String query = '',
    bool donghuaOnly = false,
    bool animeJapanOnly = false,
    String mediaType = 'ANIME',
    int page = 1,
    bool sortByLatest = false,
  }) async {
    final variables = <String, Object?>{
      'page': page,
      'type': mediaType,
      'sort': sortByLatest ? ['UPDATED_AT_DESC', 'POPULARITY_DESC'] : ['POPULARITY_DESC'],
      if (query.trim().isNotEmpty) 'search': query.trim(),
      if (donghuaOnly)
        'country': 'CN'
      else if (animeJapanOnly && query.trim().isEmpty)
        'country': 'JP',
    };
    final resp = await _client
        .post(
          Uri.parse('https://graphql.anilist.co'),
          headers: _headers,
          body: jsonEncode({
            'query': _aniListSearchQuery,
            'variables': variables,
          }),
        )
        .timeout(timeout);
    if (resp.statusCode != 200) {
      throw HttpException('AniList catalog returned HTTP ${resp.statusCode}');
    }
    final root = jsonDecode(resp.body) as Map<String, Object?>;
    final pageObj = (root['data'] as Map<String, Object?>?)?['Page'] as Map<String, Object?>?;
    final hasNext =
        (pageObj?['pageInfo'] as Map<String, Object?>?)?['hasNextPage'] == true;
    return (entries: parseAniListCatalog(resp.body), hasNextPage: hasNext);
  }

  Future<List<CatalogEntry>> searchCatalog({
    String query = '',
    bool donghuaOnly = false,
    String mediaType = 'ANIME',
    int page = 1,
  }) async {
    final paged = await searchCatalogPaged(
      query: query,
      donghuaOnly: donghuaOnly,
      animeJapanOnly: !donghuaOnly && mediaType == 'ANIME',
      mediaType: mediaType,
      page: page,
    );
    return paged.entries;
  }
}
