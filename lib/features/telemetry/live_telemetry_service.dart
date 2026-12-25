import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Live telemetry tracker recording real reading/listening/watching progress
/// per world and per day since install so `StatisticsWrappedPage` updates in real time.
class LiveTelemetryService extends ChangeNotifier {
  LiveTelemetryService._();
  static final LiveTelemetryService instance = LiveTelemetryService._();

  static const _prefKey = 'v31_live_telemetry_json';

  bool _loaded = false;
  int _chaptersRead = 0;
  int _pagesViewed = 0;
  int _episodesWatched = 0;
  int _readingSeconds = 0;
  int _watchingSeconds = 0;
  int _ttsSeconds = 0;
  final Map<String, int> _secondsByDay = {};
  final Map<String, int> _itemsByWorld = {};

  int get chaptersRead => _chaptersRead;
  int get pagesViewed => _pagesViewed;
  int get episodesWatched => _episodesWatched;
  int get readingSeconds => _readingSeconds;
  int get watchingSeconds => _watchingSeconds;
  int get ttsSeconds => _ttsSeconds;
  int get totalSeconds => _readingSeconds + _watchingSeconds + _ttsSeconds;
  Map<String, int> get secondsByDay => Map.unmodifiable(_secondsByDay);
  Map<String, int> get itemsByWorld => Map.unmodifiable(_itemsByWorld);

  static String _dayKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  int get currentStreakDays {
    var streak = 0;
    var cursor = DateTime.now();
    for (var i = 0; i < 365; i++) {
      final key = _dayKey(cursor);
      if ((_secondsByDay[key] ?? 0) > 0) {
        streak++;
        cursor = cursor.subtract(const Duration(days: 1));
      } else if (i == 0) {
        cursor = cursor.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }
    return streak;
  }

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw != null && raw.isNotEmpty) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        _chaptersRead = (m['chapters_read'] as num?)?.toInt() ?? 0;
        _pagesViewed = (m['pages_viewed'] as num?)?.toInt() ?? 0;
        _episodesWatched = (m['episodes_watched'] as num?)?.toInt() ?? 0;
        _readingSeconds = (m['reading_seconds'] as num?)?.toInt() ?? 0;
        _watchingSeconds = (m['watching_seconds'] as num?)?.toInt() ?? 0;
        _ttsSeconds = (m['tts_seconds'] as num?)?.toInt() ?? 0;
        final days = m['seconds_by_day'] as Map<String, dynamic>? ?? const {};
        _secondsByDay
          ..clear()
          ..addAll(days.map((k, v) => MapEntry(k, (v as num).toInt())));
        final worlds = m['items_by_world'] as Map<String, dynamic>? ?? const {};
        _itemsByWorld
          ..clear()
          ..addAll(worlds.map((k, v) => MapEntry(k, (v as num).toInt())));
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> recordChapterCompleted({required String worldId}) async {
    await ensureLoaded();
    _chaptersRead++;
    _itemsByWorld[worldId] = (_itemsByWorld[worldId] ?? 0) + 1;
    await _bumpTodaySeconds(60);
  }

  Future<void> recordPagesViewed(int count, {required String worldId}) async {
    if (count <= 0) return;
    await ensureLoaded();
    _pagesViewed += count;
    _readingSeconds += count * 12;
    _itemsByWorld[worldId] = (_itemsByWorld[worldId] ?? 0) + 0;
    await _bumpTodaySeconds(count * 12);
  }

  Future<void> recordTtsSeconds(int seconds) async {
    if (seconds <= 0) return;
    await ensureLoaded();
    _ttsSeconds += seconds;
    await _bumpTodaySeconds(seconds);
  }

  Future<void> recordWatchSeconds(int seconds, {required String worldId}) async {
    if (seconds <= 0) return;
    await ensureLoaded();
    _watchingSeconds += seconds;
    await _bumpTodaySeconds(seconds);
  }

  Future<void> recordEpisodeCompleted({required String worldId}) async {
    await ensureLoaded();
    _episodesWatched++;
    _itemsByWorld[worldId] = (_itemsByWorld[worldId] ?? 0) + 1;
    await _bumpTodaySeconds(120);
  }

  Future<void> _bumpTodaySeconds(int delta) async {
    final k = _dayKey(DateTime.now());
    _secondsByDay[k] = (_secondsByDay[k] ?? 0) + delta;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefKey,
        jsonEncode({
          'chapters_read': _chaptersRead,
          'pages_viewed': _pagesViewed,
          'episodes_watched': _episodesWatched,
          'reading_seconds': _readingSeconds,
          'watching_seconds': _watchingSeconds,
          'tts_seconds': _ttsSeconds,
          'seconds_by_day': _secondsByDay,
          'items_by_world': _itemsByWorld,
        }),
      );
    } catch (_) {}
  }
}
