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

@immutable
class ParsedNovelData {
  const ParsedNovelData({
    required this.bookId,
    this.titleCn,
    this.author,
    this.coverUrl,
    this.latestChapterId,
    this.latestChapterTitle,
    this.latestChapterUrl,
    this.chapterCount,
    this.sourceUpdatedAt,
    this.mediaType,
    this.providerType,
    this.sourceSiteName,
  });

  final String bookId;
  final String? titleCn;
  final String? author;
  final String? coverUrl;
  final String? latestChapterId;
  final String? latestChapterTitle;
  final String? latestChapterUrl;
  final int? chapterCount;
  final String? sourceUpdatedAt;
  final MediaType? mediaType;
  final ProviderType? providerType;
  final String? sourceSiteName;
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
    this.isBaseline = false,
    this.notified = false,
  });

  final int novelId;
  final String bookId;
  final bool ok;
  final ScrapeErrorType? errorType;
  final String? errorMessage;
  final ChapterRelease? newRelease;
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
