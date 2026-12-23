import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'media_type.dart';

/// Represents a tracked series across Qidian, MangaDex, AniList, RSS, AsuraScans, or Custom sites.
@immutable
class Novel {
  const Novel({
    required this.id,
    required this.bookId,
    required this.aliasEn,
    this.sourceUrl,
    this.mediaType = MediaType.novel,
    this.providerType = ProviderType.qidian,
    this.customSelector,
    this.notificationsMuted = false,
    this.sourceSiteName,
    this.titleCn,
    this.translatedTitle,
    this.author,
    this.coverUrl,
    this.description,
    this.translatedDescription,
    this.genres = const [],
    this.statusText,
    this.latestChapterId,
    this.latestChapterTitle,
    this.latestChapterUrl,
    this.chapterCount,
    this.sourceUpdatedAt,
    this.isPaused = false,
    this.lastCheckedAt,
    this.lastStatus = 'never',
    this.lastErrorType,
    this.lastError,
    required this.createdAt,
    required this.updatedAt,
    this.pendingCount = 0,
    this.releaseCount = 0,
  });

  final int id;
  final String bookId;
  final String aliasEn;
  final String? sourceUrl;
  final MediaType mediaType;
  final ProviderType providerType;
  final String? customSelector;
  final bool notificationsMuted;
  final String? sourceSiteName;
  final String? titleCn;
  final String? translatedTitle;
  final String? author;
  final String? coverUrl;
  final String? description;
  final String? translatedDescription;
  final List<String> genres;
  final String? statusText;
  final String? latestChapterId;
  final String? latestChapterTitle;
  final String? latestChapterUrl;
  final int? chapterCount;
  final String? sourceUpdatedAt;
  final bool isPaused;
  final String? lastCheckedAt;
  final String lastStatus; // never | ok | error | rate_limited | paused
  final String? lastErrorType;
  final String? lastError;
  final String createdAt;
  final String updatedAt;
  final int pendingCount;
  final int releaseCount;

  bool get isQidian => providerType == ProviderType.qidian;

  String get displayName {
    if (aliasEn.trim().isNotEmpty) return aliasEn.trim();
    if (translatedTitle != null && translatedTitle!.trim().isNotEmpty) {
      return translatedTitle!.trim();
    }
    if (titleCn != null && titleCn!.trim().isNotEmpty) return titleCn!.trim();
    return bookId;
  }

  String get pageUrl {
    if (sourceUrl != null && sourceUrl!.startsWith(RegExp(r'^https?://'))) {
      return sourceUrl!;
    }
    return 'https://m.qidian.com/book/$bookId/';
  }

  String get platformBadge =>
      (sourceSiteName != null && sourceSiteName!.trim().isNotEmpty)
          ? sourceSiteName!.trim()
          : providerType.label;

  String get latestCountLabel =>
      (mediaType == MediaType.anime || mediaType == MediaType.donghua)
          ? 'episodes'
          : 'chapters';

  bool get hasError =>
      !isPaused &&
      (lastStatus == 'error' || lastStatus == 'rate_limited') &&
      lastError != null &&
      lastError!.isNotEmpty;

  static List<String> _decodeGenres(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List<Object?>) {
        return decoded
            .whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
      }
    } on FormatException {
      // ignore malformed JSON
    }
    return const [];
  }

  factory Novel.fromMap(Map<String, Object?> map) {
    final provider = ProviderType.fromDb(map['provider_type'] as String?);
    final media = MediaType.fromDb(map['media_type'] as String?);
    return Novel(
      id: (map['id'] as num).toInt(),
      bookId: map['book_id'] as String,
      aliasEn: (map['alias_en'] as String?) ?? '',
      sourceUrl: map['source_url'] as String?,
      mediaType: media,
      providerType: provider,
      customSelector: map['custom_selector'] as String?,
      notificationsMuted: ((map['notifications_muted'] as num?)?.toInt() ?? 0) == 1,
      sourceSiteName: map['source_site_name'] as String?,
      titleCn: map['title_cn'] as String?,
      translatedTitle: map['translated_title'] as String?,
      author: map['author'] as String?,
      coverUrl: map['cover_url'] as String?,
      description: map['description'] as String?,
      translatedDescription: map['translated_description'] as String?,
      genres: _decodeGenres(map['genres_json'] as String?),
      statusText: map['status_text'] as String?,
      latestChapterId: map['latest_chapter_id'] as String?,
      latestChapterTitle: map['latest_chapter_title'] as String?,
      latestChapterUrl: map['latest_chapter_url'] as String?,
      chapterCount: (map['chapter_count'] as num?)?.toInt(),
      sourceUpdatedAt: map['source_updated_at'] as String?,
      isPaused: ((map['is_paused'] as num?)?.toInt() ?? 0) == 1,
      lastCheckedAt: map['last_checked_at'] as String?,
      lastStatus: (map['last_status'] as String?) ?? 'never',
      lastErrorType: map['last_error_type'] as String?,
      lastError: map['last_error'] as String?,
      createdAt: map['created_at'] as String,
      updatedAt: map['updated_at'] as String,
      pendingCount: (map['pending_count'] as num?)?.toInt() ?? 0,
      releaseCount: (map['release_count'] as num?)?.toInt() ?? 0,
    );
  }
}
