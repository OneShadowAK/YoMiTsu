import 'package:flutter/foundation.dart';

import 'media_type.dart';

enum ReleaseStatus {
  pending,
  completed;

  static ReleaseStatus fromDb(String? value) {
    return value == 'completed' ? ReleaseStatus.completed : ReleaseStatus.pending;
  }

  String get dbValue => this == ReleaseStatus.completed ? 'completed' : 'pending';
  String get label => this == ReleaseStatus.completed ? 'Completed' : 'Pending';
}

/// Represents a detected chapter/episode release persisted in SQLite.
@immutable
class ChapterRelease {
  const ChapterRelease({
    required this.id,
    required this.novelId,
    required this.bookId,
    this.chapterId,
    required this.chapterTitle,
    this.translatedTitle,
    required this.normalizedTitle,
    this.chapterUrl,
    this.sourceUpdatedAt,
    this.chapterCountSnapshot,
    this.isBaseline = false,
    required this.status,
    this.completedAt,
    required this.detectedAt,
    this.aliasEn = '',
    this.titleCn,
    this.novelTranslatedTitle,
    this.coverUrl,
    this.author,
    this.mediaType = MediaType.novel,
    this.providerType = ProviderType.qidian,
    this.sourceSiteName,
    this.sourceUrl,
  });

  final int id;
  final int novelId;
  final String bookId;
  final String? chapterId;
  final String chapterTitle;
  final String? translatedTitle;
  final String normalizedTitle;
  final String? chapterUrl;
  final String? sourceUpdatedAt;
  final int? chapterCountSnapshot;
  final bool isBaseline;
  final ReleaseStatus status;
  final String? completedAt;
  final String detectedAt;
  final String aliasEn;
  final String? titleCn;
  final String? novelTranslatedTitle;
  final String? coverUrl;
  final String? author;
  final MediaType mediaType;
  final ProviderType providerType;
  final String? sourceSiteName;
  final String? sourceUrl;

  String get bestChapterTitle =>
      (translatedTitle != null && translatedTitle!.trim().isNotEmpty)
          ? translatedTitle!.trim()
          : chapterTitle;

  String get novelDisplayName {
    if (aliasEn.trim().isNotEmpty) return aliasEn.trim();
    if (novelTranslatedTitle != null && novelTranslatedTitle!.trim().isNotEmpty) {
      return novelTranslatedTitle!.trim();
    }
    if (titleCn != null && titleCn!.trim().isNotEmpty) return titleCn!.trim();
    return bookId;
  }

  String get platformBadge =>
      (sourceSiteName != null && sourceSiteName!.trim().isNotEmpty)
          ? sourceSiteName!.trim()
          : providerType.label;

  String get targetUrl {
    if (chapterUrl != null && chapterUrl!.startsWith(RegExp(r'^https?://'))) {
      return chapterUrl!;
    }
    if (providerType == ProviderType.qidian &&
        chapterId != null &&
        chapterId!.isNotEmpty) {
      return 'https://www.qidian.com/chapter/$bookId/$chapterId/';
    }
    if (sourceUrl != null && sourceUrl!.startsWith(RegExp(r'^https?://'))) {
      return sourceUrl!;
    }
    return 'https://m.qidian.com/book/$bookId/';
  }

  factory ChapterRelease.fromMap(Map<String, Object?> map) {
    return ChapterRelease(
      id: (map['id'] as num).toInt(),
      novelId: (map['novel_id'] as num).toInt(),
      bookId: map['book_id'] as String,
      chapterId: map['chapter_id'] as String?,
      chapterTitle: map['chapter_title'] as String,
      translatedTitle: map['translated_title'] as String?,
      normalizedTitle: map['normalized_title'] as String,
      chapterUrl: map['chapter_url'] as String?,
      sourceUpdatedAt: map['source_updated_at'] as String?,
      chapterCountSnapshot: (map['chapter_count_snapshot'] as num?)?.toInt(),
      isBaseline: ((map['is_baseline'] as num?)?.toInt() ?? 0) == 1,
      status: ReleaseStatus.fromDb(map['status'] as String?),
      completedAt: map['completed_at'] as String?,
      detectedAt: map['detected_at'] as String,
      aliasEn: (map['alias_en'] as String?) ?? '',
      titleCn: map['title_cn'] as String?,
      novelTranslatedTitle: map['novel_translated_title'] as String?,
      coverUrl: map['cover_url'] as String?,
      author: map['author'] as String?,
      mediaType: MediaType.fromDb(map['media_type'] as String?),
      providerType: ProviderType.fromDb(map['provider_type'] as String?),
      sourceSiteName: map['source_site_name'] as String?,
      sourceUrl: map['source_url'] as String?,
    );
  }
}
