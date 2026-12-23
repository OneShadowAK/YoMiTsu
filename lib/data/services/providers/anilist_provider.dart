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
    title {
      english
      romaji
      native
    }
    coverImage {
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

/// Parses an AniList GraphQL `Media` JSON response.
/// Automatically classifies Chinese entries (`countryOfOrigin == "CN"`) of anime type as `donghua`.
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
    coverObj['large'] as String?,
    coverObj['medium'] as String?,
  ]);

  String? latestId;
  String? latestTitle;
  int? count;
  String? updatedAt;

  final nextEpRaw = media['nextAiringEpisode'] as Map<String, Object?>?;
  if (type == 'ANIME') {
    if (nextEpRaw != null) {
      final nextEp = (nextEpRaw['episode'] as num?)?.toInt() ?? 0;
      final airingAt = (nextEpRaw['airingAt'] as num?)?.toInt();
      if (nextEp > 1) {
        final aired = nextEp - 1;
        latestId = 'ep:$aired';
        latestTitle = 'Episode $aired';
        count = aired;
      }
      if (airingAt != null && airingAt > 0) {
        updatedAt = DateTime.fromMillisecondsSinceEpoch(
          airingAt * 1000,
          isUtc: true,
        ).toIso8601String();
      }
    } else {
      final totalEps = (media['episodes'] as num?)?.toInt();
      if (totalEps != null && totalEps > 0) {
        latestId = 'ep:$totalEps';
        latestTitle = 'Episode $totalEps';
        count = totalEps;
      }
    }
  } else {
    final totalChapters = (media['chapters'] as num?)?.toInt();
    if (totalChapters != null && totalChapters > 0) {
      latestId = 'ch:$totalChapters';
      latestTitle = 'Chapter $totalChapters';
      count = totalChapters;
    }
  }

  return ParsedNovelData(
    bookId: bookId,
    titleCn: title,
    coverUrl: coverUrl,
    latestChapterId: latestId,
    latestChapterTitle: latestTitle,
    latestChapterUrl: sourceUrl,
    chapterCount: count,
    sourceUpdatedAt: updatedAt,
    mediaType: classifiedType,
    providerType: ProviderType.anilist,
    sourceSiteName: 'AniList',
  );
}

String? _firstNonEmpty(List<String?> values) {
  for (final v in values) {
    if (v != null && v.trim().isNotEmpty) return v.trim();
  }
  return null;
}

class AniListProvider {
  AniListProvider({
    required this._client,
    this.timeout = const Duration(seconds: 20),
  });

  final http.Client _client;
  final Duration timeout;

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
            headers: {
              HttpHeaders.contentTypeHeader: 'application/json',
              HttpHeaders.acceptHeader: 'application/json',
              HttpHeaders.userAgentHeader: 'UniversalReleaseTracker/1.0',
            },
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
}
