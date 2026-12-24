import 'package:flutter/foundation.dart';

import 'media_type.dart';

enum StatsPeriod {
  day('Day'),
  week('Week'),
  month('Month'),
  year('Year'),
  allTime('All time');

  const StatsPeriod(this.label);
  final String label;
}

@immutable
class ReadingSessionRecord {
  const ReadingSessionRecord({
    this.id,
    required this.seriesKey,
    required this.sourceId,
    required this.mediaType,
    required this.seriesTitle,
    this.coverUrl,
    this.chaptersCount = 1,
    this.pagesCount = 0,
    this.durationSeconds = 0,
    required this.startedAt,
    required this.dayKey,
  });

  final int? id;
  final String seriesKey;
  final String sourceId;
  final MediaType mediaType;
  final String seriesTitle;
  final String? coverUrl;
  final int chaptersCount;
  final int pagesCount;
  final int durationSeconds;
  final String startedAt;
  final String dayKey; // yyyy-MM-dd (local)
}

@immutable
class TopSeriesStat {
  const TopSeriesStat({
    required this.seriesKey,
    required this.sourceId,
    required this.seriesTitle,
    required this.mediaType,
    this.coverUrl,
    required this.chaptersCount,
    required this.pagesCount,
    required this.durationSeconds,
    required this.progressPercent,
  });

  final String seriesKey;
  final String sourceId;
  final String seriesTitle;
  final MediaType mediaType;
  final String? coverUrl;
  final int chaptersCount;
  final int pagesCount;
  final int durationSeconds;
  final double progressPercent;
}

@immutable
class DailyActivityPoint {
  const DailyActivityPoint({
    required this.dayKey,
    required this.label,
    required this.minutes,
    required this.isPeak,
  });

  final String dayKey;
  final String label; // M, T, W...
  final int minutes;
  final bool isPeak;
}

@immutable
class ReadingStatisticsSnapshot {
  const ReadingStatisticsSnapshot({
    required this.period,
    required this.totalSeconds,
    required this.previousPeriodSeconds,
    required this.totalPages,
    required this.totalChapters,
    required this.totalEpisodes,
    required this.uniqueSeriesCount,
    required this.uniqueSourcesCount,
    required this.sessionCount,
    required this.currentStreakDays,
    required this.bestStreakDays,
    required this.last7DaysStreakMask,
    required this.last7Days,
    required this.peakDayLabel,
    required this.topSeries,
    required this.mediaBreakdown,
    required this.rankTitle,
    required this.rankLevel,
    required this.xpProgress,
    required this.readerType,
  });

  final StatsPeriod period;
  final int totalSeconds;
  final int previousPeriodSeconds;
  final int totalPages;
  final int totalChapters;
  final int totalEpisodes;
  final int uniqueSeriesCount;
  final int uniqueSourcesCount;
  final int sessionCount;
  final int currentStreakDays;
  final int bestStreakDays;
  final List<bool> last7DaysStreakMask;
  final List<DailyActivityPoint> last7Days;
  final String peakDayLabel;
  final List<TopSeriesStat> topSeries;
  final Map<MediaType, int> mediaBreakdown;
  final String rankTitle;
  final int rankLevel;
  final double xpProgress;
  final String readerType;

  int get totalMinutes => (totalSeconds / 60).round();
  int get avgMinutesPerSession =>
      sessionCount > 0 ? (totalMinutes / sessionCount).round() : 0;

  double get deltaPercent {
    if (previousPeriodSeconds <= 0) {
      return totalSeconds > 0 ? 100.0 : 0.0;
    }
    return ((totalSeconds - previousPeriodSeconds) / previousPeriodSeconds) * 100.0;
  }

  String get formattedDuration {
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }
}

/// Computes RPG Rank, Level, XP progress, and reader archetype from activity.
({String title, int level, double xpProgress, String archetype}) computeReaderRank({
  required int totalChapters,
  required int totalEpisodes,
  required int totalSeconds,
  required Map<MediaType, int> breakdown,
}) {
  final xp = (totalChapters * 25) + (totalEpisodes * 40) + (totalSeconds ~/ 60) * 2;
  final level = 1 + (xp ~/ 250);
  final xpProgress = (xp % 250) / 250.0;

  final title = switch (level) {
    <= 2 => 'Scroll Seeker',
    <= 5 => 'Page Wanderer',
    <= 10 => 'Lore Keeper',
    <= 18 => 'Sage Archivist',
    <= 30 => 'Grand Chronicler',
    _ => 'Mythic Sovereign',
  };

  MediaType? topType;
  var topVal = -1;
  breakdown.forEach((k, v) {
    if (v > topVal) {
      topVal = v;
      topType = k;
    }
  });
  final archetype = switch (topType) {
    MediaType.novel => 'Web Novel Binger',
    MediaType.comic || MediaType.hentaiReading => 'Panel Connoisseur',
    MediaType.donghua || MediaType.hentaiStreaming => 'Donghua Tactician',
    MediaType.anime => 'Midnight Otaku',
    MediaType.drama => 'Drama Marathoner',
    MediaType.video => 'Audio Explorer',
    _ => 'All-Realm Tracker',
  };

  return (title: title, level: level, xpProgress: xpProgress, archetype: archetype);
}
