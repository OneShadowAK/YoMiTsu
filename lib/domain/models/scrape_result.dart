import 'package:flutter/foundation.dart';

import 'chapter_release.dart';
import 'media_type.dart';

enum ScrapeErrorType {
  rateLimited('rate_limited'),
  wafChallenge('waf_challenge'),
  timeout('timeout'),
  networkError('network_error'),
  parseError('parse_error');

  const ScrapeErrorType(this.code);
  final String code;
}

/// A single chapter/episode entry extracted from a series page or API feed.
@immutable
class RecentChapterItem {
  const RecentChapterItem({
    this.chapterId,
    required this.title,
    this.url,
    this.sourceUpdatedAt,
    this.chapterNumber,
  });

  final String? chapterId;
  final String title;
  final String? url;
  final String? sourceUpdatedAt;
  final double? chapterNumber;
}

@immutable
class ParsedNovelData {
  const ParsedNovelData({
    required this.bookId,
    this.titleCn,
    this.author,
    this.coverUrl,
    this.description,
    this.genres = const [],
    this.statusText,
    this.latestChapterId,
    this.latestChapterTitle,
    this.latestChapterUrl,
    this.chapterCount,
    this.sourceUpdatedAt,
    this.mediaType,
    this.providerType,
    this.sourceSiteName,
    this.recentChapters = const [],
  });

  final String bookId;
  final String? titleCn;
  final String? author;
  final String? coverUrl;
  final String? description;
  final List<String> genres;
  final String? statusText;
  final String? latestChapterId;
  final String? latestChapterTitle;
  final String? latestChapterUrl;
  final int? chapterCount;
  final String? sourceUpdatedAt;
  final MediaType? mediaType;
  final ProviderType? providerType;
  final String? sourceSiteName;
  final List<RecentChapterItem> recentChapters;
}

@immutable
class ScrapeResult {
  const ScrapeResult._({
    required this.ok,
    this.data,
    this.errorType,
    this.errorMessage,
    this.statusCode,
  });

  factory ScrapeResult.success(ParsedNovelData data, {int? statusCode}) =>
      ScrapeResult._(ok: true, data: data, statusCode: statusCode);

  factory ScrapeResult.failure({
    required ScrapeErrorType errorType,
    required String errorMessage,
    int? statusCode,
  }) =>
      ScrapeResult._(
        ok: false,
        errorType: errorType,
        errorMessage: errorMessage,
        statusCode: statusCode,
      );

  final bool ok;
  final ParsedNovelData? data;
  final ScrapeErrorType? errorType;
  final String? errorMessage;
  final int? statusCode;
}

@immutable
class NovelCheckOutcome {
  const NovelCheckOutcome({
    required this.novelId,
    required this.bookId,
    required this.ok,
    this.errorType,
    this.errorMessage,
    this.newRelease,
    this.newReleaseCount = 0,
    this.isBaseline = false,
    this.notified = false,
  });

  final int novelId;
  final String bookId;
  final bool ok;
  final ScrapeErrorType? errorType;
  final String? errorMessage;
  final ChapterRelease? newRelease;
  final int newReleaseCount;
  final bool isBaseline;
  final bool notified;
}

@immutable
class BatchCheckSummary {
  const BatchCheckSummary({
    required this.checkedCount,
    required this.newReleaseCount,
    required this.errorCount,
    required this.outcomes,
  });

  final int checkedCount;
  final int newReleaseCount;
  final int errorCount;
  final List<NovelCheckOutcome> outcomes;
}

/// Lightweight discovery entry returned by the Sources Catalog search/trending endpoints.
@immutable
class CatalogEntry {
  const CatalogEntry({
    required this.urlOrId,
    required this.canonicalId,
    required this.title,
    this.subtitle,
    this.coverUrl,
    required this.mediaType,
    required this.providerType,
    required this.siteName,
  });

  final String urlOrId;
  final String canonicalId;
  final String title;
  final String? subtitle;
  final String? coverUrl;
  final MediaType mediaType;
  final ProviderType providerType;
  final String siteName;
}
