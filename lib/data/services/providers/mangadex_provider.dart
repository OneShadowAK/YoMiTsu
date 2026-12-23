import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../domain/models/media_type.dart';
import '../../../domain/models/scrape_result.dart';

/// Parses MangaDex `/manga/<uuid>` + `/feed` JSON responses.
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
  final title = _pickLocalizedTitle(titles);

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
      ? 'https://uploads.mangadex.org/covers/$uuid/$coverFile.256.jpg'
      : null;

  final feedRoot = jsonDecode(feedJsonBody) as Map<String, Object?>;
  final feedList = feedRoot['data'];
  String? latestChapterId;
  String? latestChapterTitle;
  String? latestChapterUrl;
  String? updatedAt;
  int? chapterCount;

  if (feedList is List<Object?> && feedList.isNotEmpty) {
    final first = feedList.first;
    if (first is Map<String, Object?>) {
      latestChapterId = first['id'] as String?;
      final chAttrs = (first['attributes'] as Map<String, Object?>?) ?? const {};
      final chNum = (chAttrs['chapter'] as String?)?.trim();
      final chTitle = (chAttrs['title'] as String?)?.trim();

      if (chNum != null && chNum.isNotEmpty && chTitle != null && chTitle.isNotEmpty) {
        latestChapterTitle = 'Ch. $chNum — $chTitle';
      } else if (chNum != null && chNum.isNotEmpty) {
        latestChapterTitle = 'Chapter $chNum';
      } else if (chTitle != null && chTitle.isNotEmpty) {
        latestChapterTitle = chTitle;
      } else {
        latestChapterTitle = 'Latest Chapter';
      }

      if (chNum != null) {
        chapterCount = double.tryParse(chNum)?.floor();
      }
      if (latestChapterId != null && latestChapterId.isNotEmpty) {
        latestChapterUrl = 'https://mangadex.org/chapter/$latestChapterId';
      }
      updatedAt = (chAttrs['readableAt'] ?? chAttrs['publishAt'] ?? chAttrs['updatedAt'])
          as String?;
    }
  }

  return ParsedNovelData(
    bookId: bookId,
    titleCn: title,
    author: author,
    coverUrl: coverUrl,
    latestChapterId: latestChapterId,
    latestChapterTitle: latestChapterTitle,
    latestChapterUrl: latestChapterUrl,
    chapterCount: (chapterCount != null && chapterCount > 0) ? chapterCount : null,
    sourceUpdatedAt: updatedAt,
    mediaType: MediaType.comic,
    providerType: ProviderType.mangadex,
    sourceSiteName: 'MangaDex',
  );
}

String? _pickLocalizedTitle(Map<String, Object?> map) {
  for (final key in ['en', 'ja-ro', 'zh', 'zh-hk', 'ko-ro', 'ja', 'ko']) {
    final val = map[key];
    if (val is String && val.trim().isNotEmpty) return val.trim();
  }
  for (final val in map.values) {
    if (val is String && val.trim().isNotEmpty) return val.trim();
  }
  return null;
}

class MangaDexProvider {
  MangaDexProvider({
    required this._client,
    this.timeout = const Duration(seconds: 20),
  });

  final http.Client _client;
  final Duration timeout;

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
    final headers = {
      HttpHeaders.userAgentHeader: 'UniversalReleaseTracker/1.0',
      HttpHeaders.acceptHeader: 'application/json',
    };

    try {
      final mangaResp = await _client
          .get(
            Uri.parse(
              'https://api.mangadex.org/manga/$uuid?includes[]=cover_art&includes[]=author',
            ),
            headers: headers,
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
              'https://api.mangadex.org/manga/$uuid/feed?order[chapter]=desc&limit=5&translatedLanguage[]=en',
            ),
            headers: headers,
          )
          .timeout(timeout);

      // Fallback to any language if no English chapters are listed.
      if (feedResp.statusCode == 200) {
        final decoded = jsonDecode(feedResp.body) as Map<String, Object?>;
        final list = decoded['data'];
        if (list is List<Object?> && list.isEmpty) {
          feedResp = await _client
              .get(
                Uri.parse(
                  'https://api.mangadex.org/manga/$uuid/feed?order[chapter]=desc&limit=5',
                ),
                headers: headers,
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
}
