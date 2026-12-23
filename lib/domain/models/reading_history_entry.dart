import 'package:flutter/foundation.dart';

import 'media_type.dart';

/// Persisted reading / watching progress entry displayed in the `History` tab.
@immutable
class ReadingHistoryEntry {
  const ReadingHistoryEntry({
    required this.id,
    required this.seriesKey,
    required this.sourceId,
    required this.mediaType,
    required this.seriesTitle,
    this.translatedSeriesTitle,
    this.coverUrl,
    this.seriesUrl,
    required this.itemTitle,
    this.translatedItemTitle,
    required this.itemUrl,
    this.progressPercent = 0.0,
    required this.lastOpenedAt,
  });

  final int id;
  final String seriesKey;
  final String sourceId;
  final MediaType mediaType;
  final String seriesTitle;
  final String? translatedSeriesTitle;
  final String? coverUrl;
  final String? seriesUrl;
  final String itemTitle;
  final String? translatedItemTitle;
  final String itemUrl;
  final double progressPercent;
  final String lastOpenedAt;

  String get displaySeriesTitle =>
      (translatedSeriesTitle != null && translatedSeriesTitle!.trim().isNotEmpty)
          ? translatedSeriesTitle!.trim()
          : seriesTitle;

  String get displayItemTitle =>
      (translatedItemTitle != null && translatedItemTitle!.trim().isNotEmpty)
          ? translatedItemTitle!.trim()
          : itemTitle;

  factory ReadingHistoryEntry.fromMap(Map<String, Object?> map) {
    return ReadingHistoryEntry(
      id: (map['id'] as num).toInt(),
      seriesKey: map['series_key'] as String,
      sourceId: (map['source_id'] as String?) ?? 'universal_web',
      mediaType: MediaType.fromDb(map['media_type'] as String?),
      seriesTitle: (map['series_title'] as String?) ?? '',
      translatedSeriesTitle: map['translated_series_title'] as String?,
      coverUrl: map['cover_url'] as String?,
      seriesUrl: map['series_url'] as String?,
      itemTitle: (map['item_title'] as String?) ?? '',
      translatedItemTitle: map['translated_item_title'] as String?,
      itemUrl: (map['item_url'] as String?) ?? '',
      progressPercent: ((map['progress_percent'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 100.0),
      lastOpenedAt: (map['last_opened_at'] as String?) ?? '',
    );
  }
}
