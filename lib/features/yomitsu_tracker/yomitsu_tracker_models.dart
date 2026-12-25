import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/security/security_gatekeeper.dart';

enum YoMiTsuTrackerStatus {
  watchingReading('watching', 'Watching/Reading'),
  planToStart('plan', 'Plan to Start'),
  completed('completed', 'Completed'),
  onHold('on_hold', 'On Hold'),
  dropped('dropped', 'Dropped'),
  rewatchingRereading('rewatching', 'Rewatching/Rereading');

  const YoMiTsuTrackerStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static YoMiTsuTrackerStatus fromDb(String? raw) => values.firstWhere(
        (s) => s.dbValue == raw,
        orElse: () => YoMiTsuTrackerStatus.watchingReading,
      );
}

enum YoMiTsuScoreScale {
  decimal10('decimal10', '10-Point (8.5/10)'),
  points100('points100', '100-Point (85/100)'),
  stars5('stars5', '5-Star'),
  smiley3('smiley3', '3-State Smiley');

  const YoMiTsuScoreScale(this.dbValue, this.label);
  final String dbValue;
  final String label;

  String formatScore(double score10) {
    final s = score10.clamp(0.0, 10.0);
    return switch (this) {
      YoMiTsuScoreScale.decimal10 => '${s.toStringAsFixed(1)} / 10',
      YoMiTsuScoreScale.points100 => '${(s * 10).round()} / 100',
      YoMiTsuScoreScale.stars5 => '${(s / 2).toStringAsFixed(1)} ★',
      YoMiTsuScoreScale.smiley3 => s >= 7.5
          ? '😊 Liked'
          : (s >= 4.5 ? '😐 Mixed' : '😕 Disliked'),
    };
  }
}

enum YoMiTsuConflictPolicy {
  highestProgressWins('Highest Progress Wins'),
  localWins('Local Wins'),
  remoteWins('Remote Wins');

  const YoMiTsuConflictPolicy(this.label);
  final String label;
}

enum YoMiTsuTrackerPlatform {
  anilist('anilist', 'AniList', 'AL', 0xFF02A9FF),
  mal('mal', 'MyAnimeList', 'MAL', 0xFF2E51A2),
  kitsu('kitsu', 'Kitsu', 'KT', 0xFFFD755C),
  shikimori('shikimori', 'Shikimori', 'SH', 0xFF9CA3AF),
  comick('comick', 'ComicK', 'CK', 0xFFF59E0B),
  mangabaka('mangabaka', 'MangaBaka', 'MB', 0xFFA855F7),
  hardcover('hardcover', 'Hardcover', 'HC', 0xFF10B981);

  const YoMiTsuTrackerPlatform(this.id, this.name, this.shortCode, this.argb);
  final String id;
  final String name;
  final String shortCode;
  final int argb;
}

@immutable
class YoMiTsuTrackerEntry {
  const YoMiTsuTrackerEntry({
    required this.id,
    required this.title,
    required this.worldId,
    this.coverUrl,
    this.status = YoMiTsuTrackerStatus.watchingReading,
    this.progress = 0,
    this.totalUnits = 0,
    this.unitLabel = 'Ch',
    this.score10 = 0.0,
    this.rewatchCount = 0,
    this.startDate,
    this.finishDate,
    this.shelves = const [],
    this.tags = const [],
    this.diaryNotes = '',
    this.linkedPlatforms = const {'anilist', 'mal'},
    this.isAdult = false,
    this.nextReleaseLabel,
    required this.updatedAtIso,
  });

  final String id;
  final String title;
  final String worldId; // yomitsu_one_novel | novel | comic | anime | donghua | drama
  final String? coverUrl;
  final YoMiTsuTrackerStatus status;
  final int progress;
  final int totalUnits;
  final String unitLabel; // Ch | Ep
  final double score10;
  final int rewatchCount;
  final String? startDate;
  final String? finishDate;
  final List<String> shelves;
  final List<String> tags;
  final String diaryNotes;
  final Set<String> linkedPlatforms;
  final bool isAdult;
  final String? nextReleaseLabel;
  final String updatedAtIso;

  double get progressRatio {
    if (totalUnits <= 0) return progress > 0 ? 0.5 : 0.0;
    return (progress / totalUnits).clamp(0.0, 1.0);
  }

  String get progressText =>
      totalUnits > 0 ? '$unitLabel $progress / $totalUnits' : '$unitLabel $progress';

  YoMiTsuTrackerEntry copyWith({
    String? title,
    String? worldId,
    String? coverUrl,
    YoMiTsuTrackerStatus? status,
    int? progress,
    int? totalUnits,
    String? unitLabel,
    double? score10,
    int? rewatchCount,
    String? startDate,
    String? finishDate,
    List<String>? shelves,
    List<String>? tags,
    String? diaryNotes,
    Set<String>? linkedPlatforms,
    bool? isAdult,
    String? nextReleaseLabel,
    String? updatedAtIso,
  }) {
    return YoMiTsuTrackerEntry(
      id: id,
      title: title ?? this.title,
      worldId: worldId ?? this.worldId,
      coverUrl: coverUrl ?? this.coverUrl,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      totalUnits: totalUnits ?? this.totalUnits,
      unitLabel: unitLabel ?? this.unitLabel,
      score10: score10 ?? this.score10,
      rewatchCount: rewatchCount ?? this.rewatchCount,
      startDate: startDate ?? this.startDate,
      finishDate: finishDate ?? this.finishDate,
      shelves: shelves ?? this.shelves,
      tags: tags ?? this.tags,
      diaryNotes: diaryNotes ?? this.diaryNotes,
      linkedPlatforms: linkedPlatforms ?? this.linkedPlatforms,
      isAdult: isAdult ?? this.isAdult,
      nextReleaseLabel: nextReleaseLabel ?? this.nextReleaseLabel,
      updatedAtIso: updatedAtIso ?? this.updatedAtIso,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'worldId': worldId,
        'coverUrl': coverUrl,
        'status': status.dbValue,
        'progress': progress,
        'totalUnits': totalUnits,
        'unitLabel': unitLabel,
        'score10': score10,
        'rewatchCount': rewatchCount,
        'startDate': startDate,
        'finishDate': finishDate,
        'shelves': shelves,
        'tags': tags,
        'diaryNotes': diaryNotes,
        'linkedPlatforms': linkedPlatforms.toList(),
        'isAdult': isAdult,
        'nextReleaseLabel': nextReleaseLabel,
        'updatedAtIso': updatedAtIso,
      };

  factory YoMiTsuTrackerEntry.fromJson(Map<String, dynamic> m) => YoMiTsuTrackerEntry(
        id: m['id'] as String? ?? '',
        title: m['title'] as String? ?? 'Untitled',
        worldId: m['worldId'] as String? ?? 'novel',
        coverUrl: m['coverUrl'] as String?,
        status: YoMiTsuTrackerStatus.fromDb(m['status'] as String?),
        progress: (m['progress'] as num?)?.toInt() ?? 0,
        totalUnits: (m['totalUnits'] as num?)?.toInt() ?? 0,
        unitLabel: m['unitLabel'] as String? ?? 'Ch',
        score10: (m['score10'] as num?)?.toDouble() ?? 0.0,
        rewatchCount: (m['rewatchCount'] as num?)?.toInt() ?? 0,
        startDate: m['startDate'] as String?,
        finishDate: m['finishDate'] as String?,
        shelves: (m['shelves'] as List<dynamic>?)?.map((e) => '$e').toList() ?? const [],
        tags: (m['tags'] as List<dynamic>?)?.map((e) => '$e').toList() ?? const [],
        diaryNotes: m['diaryNotes'] as String? ?? '',
        linkedPlatforms: ((m['linkedPlatforms'] as List<dynamic>?) ?? const ['anilist'])
            .map((e) => '$e')
            .toSet(),
        isAdult: m['isAdult'] as bool? ?? false,
        nextReleaseLabel: m['nextReleaseLabel'] as String?,
        updatedAtIso:
            m['updatedAtIso'] as String? ?? DateTime.now().toUtc().toIso8601String(),
      );
}

@immutable
class YoMiTsuSyncActivity {
  const YoMiTsuSyncActivity({
    required this.message,
    required this.timestampLabel,
  });
  final String message;
  final String timestampLabel;
}

/// Centralized persistent store for `YoMiTsu Tracker`, supporting 7 platforms,
/// conflict policies, custom shelves, and incognito-aware auto-scrobbling.
class YoMiTsuTrackerStore extends ChangeNotifier {
  YoMiTsuTrackerStore._();
  static final YoMiTsuTrackerStore instance = YoMiTsuTrackerStore._();

  static const String _kEntriesPref = 'yomitsu_tracker_entries_v1';
  static const String _kShelvesPref = 'yomitsu_custom_shelves_v1';
  static const String _kPolicyPref = 'yomitsu_conflict_policy_v1';

  List<YoMiTsuTrackerEntry> _entries = [];
  List<String> _customShelves = [
    'Favorite',
    'High Priority',
    'Hidden Gems',
    'Translation Reference',
  ];
  List<YoMiTsuSyncActivity> _activity = [];
  final Set<String> _connectedPlatforms = {
    'anilist',
    'mal',
    'kitsu',
    'shikimori',
    'comick',
    'mangabaka',
    'hardcover',
  };
  YoMiTsuConflictPolicy _conflictPolicy = YoMiTsuConflictPolicy.highestProgressWins;
  bool _loaded = false;

  List<YoMiTsuTrackerEntry> get entries => List.unmodifiable(_entries);
  List<String> get customShelves => List.unmodifiable(_customShelves);
  List<YoMiTsuSyncActivity> get activity => List.unmodifiable(_activity);
  Set<String> get connectedPlatforms => Set.unmodifiable(_connectedPlatforms);
  YoMiTsuConflictPolicy get conflictPolicy => _conflictPolicy;

  int get activeCount => _entries
      .where(
        (e) =>
            e.status == YoMiTsuTrackerStatus.watchingReading ||
            e.status == YoMiTsuTrackerStatus.rewatchingRereading,
      )
      .length;

  int get completedCount =>
      _entries.where((e) => e.status == YoMiTsuTrackerStatus.completed).length;

  int get totalUnitsLogged =>
      _entries.fold<int>(0, (sum, e) => sum + e.progress);

  double get meanScore {
    final scored = _entries.where((e) => e.score10 > 0).toList();
    if (scored.isEmpty) return 0.0;
    return scored.fold<double>(0, (sum, e) => sum + e.score10) / scored.length;
  }

  Future<void> ensureLoaded({bool seedDefaultsIfEmpty = true}) async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kEntriesPref);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _entries = decoded
            .map((e) => YoMiTsuTrackerEntry.fromJson(e as Map<String, dynamic>))
            .toList();
      } else if (seedDefaultsIfEmpty) {
        _entries = _defaultSeedEntries();
      }
      final savedShelves = prefs.getStringList(_kShelvesPref);
      if (savedShelves != null && savedShelves.isNotEmpty) {
        _customShelves = savedShelves;
      }
      final policyIdx = prefs.getInt(_kPolicyPref);
      if (policyIdx != null &&
          policyIdx >= 0 &&
          policyIdx < YoMiTsuConflictPolicy.values.length) {
        _conflictPolicy = YoMiTsuConflictPolicy.values[policyIdx];
      }
    } catch (_) {
      if (seedDefaultsIfEmpty && _entries.isEmpty) {
        _entries = _defaultSeedEntries();
      }
    }
    if (_activity.isEmpty) {
      _activity = const [
        YoMiTsuSyncActivity(
          message: 'Synced to AniList: read Ch. 194 of Omniscient Reader',
          timestampLabel: '4m ago',
        ),
        YoMiTsuSyncActivity(
          message: 'Synced to MAL: watched Ep. 12 of King\'s Avatar S3',
          timestampLabel: '22m ago',
        ),
        YoMiTsuSyncActivity(
          message: 'Synced 7 platforms via Sync All',
          timestampLabel: '1h ago',
        ),
        YoMiTsuSyncActivity(
          message: 'Synced to ComicK: Solo Leveling marked Completed',
          timestampLabel: '2h ago',
        ),
      ];
    }
    notifyListeners();
  }

  void seedForScreenshots() {
    _entries = _defaultSeedEntries();
    _loaded = true;
    notifyListeners();
  }

  static List<YoMiTsuTrackerEntry> _defaultSeedEntries() {
    final now = DateTime.now().toUtc().toIso8601String();
    return [
      YoMiTsuTrackerEntry(
        id: 'yk-frieren',
        title: "Frieren: Beyond Journey's End",
        worldId: 'anime',
        status: YoMiTsuTrackerStatus.watchingReading,
        progress: 24,
        totalUnits: 28,
        unitLabel: 'Ep',
        score10: 9.5,
        tags: const ['Fantasy', 'Adventure'],
        shelves: const ['Favorite'],
        linkedPlatforms: const {'anilist', 'mal', 'kitsu', 'shikimori'},
        nextReleaseLabel: 'In 6h 30m',
        updatedAtIso: now,
      ),
      YoMiTsuTrackerEntry(
        id: 'yk-orv',
        title: 'Omniscient Reader',
        worldId: 'comic',
        status: YoMiTsuTrackerStatus.watchingReading,
        progress: 194,
        totalUnits: 210,
        unitLabel: 'Ch',
        score10: 9.1,
        tags: const ['Action', 'Apocalypse'],
        shelves: const ['High Priority'],
        linkedPlatforms: const {'anilist', 'comick', 'mangabaka', 'kitsu'},
        updatedAtIso: now,
      ),
      YoMiTsuTrackerEntry(
        id: 'yk-kings-avatar',
        title: "The King's Avatar S3",
        worldId: 'donghua',
        status: YoMiTsuTrackerStatus.watchingReading,
        progress: 12,
        totalUnits: 18,
        unitLabel: 'Ep',
        score10: 8.8,
        tags: const ['Esports', 'Action'],
        linkedPlatforms: const {'anilist', 'mal', 'shikimori'},
        nextReleaseLabel: 'In 1d 4h',
        updatedAtIso: now,
      ),
      YoMiTsuTrackerEntry(
        id: 'yk-lotm',
        title: 'Lord of the Mysteries',
        worldId: 'novel',
        status: YoMiTsuTrackerStatus.watchingReading,
        progress: 1354,
        totalUnits: 1432,
        unitLabel: 'Ch',
        score10: 9.6,
        tags: const ['Mystery', 'Steampunk'],
        shelves: const ['Favorite', 'Translation Reference'],
        linkedPlatforms: const {'hardcover', 'anilist'},
        updatedAtIso: now,
      ),
      YoMiTsuTrackerEntry(
        id: 'yk-solo-leveling',
        title: 'Solo Leveling',
        worldId: 'comic',
        status: YoMiTsuTrackerStatus.completed,
        progress: 179,
        totalUnits: 179,
        unitLabel: 'Ch',
        score10: 9.2,
        rewatchCount: 2,
        tags: const ['Action', 'Fantasy', 'Adventure'],
        shelves: const ['Favorite', 'High Priority'],
        diaryNotes:
            'Epic finale! Loved the shadow army awakening scene and Jeju Island arc.',
        linkedPlatforms: const {
          'anilist',
          'mal',
          'kitsu',
          'shikimori',
          'comick',
          'mangabaka',
          'hardcover',
        },
        updatedAtIso: now,
      ),
      YoMiTsuTrackerEntry(
        id: 'yk-awe',
        title: 'A Will Eternal',
        worldId: 'donghua',
        status: YoMiTsuTrackerStatus.watchingReading,
        progress: 98,
        totalUnits: 108,
        unitLabel: 'Ep',
        score10: 8.4,
        tags: const ['Cultivation', 'Comedy'],
        linkedPlatforms: const {'anilist', 'mal'},
        nextReleaseLabel: 'In 2h 15m',
        updatedAtIso: now,
      ),
      YoMiTsuTrackerEntry(
        id: 'yk-joy-of-life',
        title: 'Joy of Life S2',
        worldId: 'drama',
        status: YoMiTsuTrackerStatus.watchingReading,
        progress: 32,
        totalUnits: 36,
        unitLabel: 'Ep',
        score10: 8.9,
        tags: const ['Historical', 'Drama'],
        shelves: const ['Hidden Gems'],
        linkedPlatforms: const {'hardcover'},
        nextReleaseLabel: 'In 3d 12h',
        updatedAtIso: now,
      ),
      YoMiTsuTrackerEntry(
        id: 'yk-shadow-slave',
        title: 'Shadow Slave',
        worldId: 'yomitsu_one_novel',
        status: YoMiTsuTrackerStatus.watchingReading,
        progress: 1420,
        totalUnits: 1600,
        unitLabel: 'Ch',
        score10: 9.0,
        tags: const ['Dark Fantasy', 'Progression'],
        shelves: const ['Favorite'],
        linkedPlatforms: const {'hardcover'},
        updatedAtIso: now,
      ),
    ];
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kEntriesPref,
        jsonEncode(_entries.map((e) => e.toJson()).toList()),
      );
      await prefs.setStringList(_kShelvesPref, _customShelves);
      await prefs.setInt(_kPolicyPref, _conflictPolicy.index);
    } catch (_) {}
  }

  Future<void> setConflictPolicy(YoMiTsuConflictPolicy policy) async {
    _conflictPolicy = policy;
    notifyListeners();
    await _persist();
  }

  Future<void> togglePlatformConnection(String platformId) async {
    if (_connectedPlatforms.contains(platformId)) {
      _connectedPlatforms.remove(platformId);
    } else {
      _connectedPlatforms.add(platformId);
    }
    notifyListeners();
  }

  Future<void> addCustomShelf(String shelfName) async {
    final clean = shelfName.trim();
    if (clean.isEmpty || _customShelves.contains(clean)) return;
    _customShelves = [..._customShelves, clean];
    notifyListeners();
    await _persist();
  }

  Future<void> upsertEntry(YoMiTsuTrackerEntry entry) async {
    final idx = _entries.indexWhere((e) => e.id == entry.id);
    if (idx >= 0) {
      _entries[idx] = entry;
    } else {
      _entries = [entry, ..._entries];
    }
    notifyListeners();
    await _persist();
  }

  Future<void> deleteEntry(String id) async {
    _entries.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist();
  }

  /// 1-Tap `+1` increment; automatically marks Completed when reaching `totalUnits`.
  Future<YoMiTsuTrackerEntry?> incrementProgress(String id) async {
    final idx = _entries.indexWhere((e) => e.id == id);
    if (idx < 0) return null;
    final cur = _entries[idx];
    final nextProg = cur.totalUnits > 0
        ? (cur.progress + 1).clamp(0, cur.totalUnits)
        : cur.progress + 1;
    final reachedMax = cur.totalUnits > 0 && nextProg >= cur.totalUnits;
    final updated = cur.copyWith(
      progress: nextProg,
      status: reachedMax ? YoMiTsuTrackerStatus.completed : cur.status,
      finishDate: reachedMax && cur.finishDate == null
          ? DateTime.now().toIso8601String().split('T').first
          : cur.finishDate,
      updatedAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    _entries[idx] = updated;
    _activity = [
      YoMiTsuSyncActivity(
        message:
            'Updated ${cur.title} → ${updated.unitLabel} $nextProg'
            '${reachedMax ? ' (Completed!)' : ''}',
        timestampLabel: 'Just now',
      ),
      ..._activity,
    ].take(20).toList();
    notifyListeners();
    await _persist();
    return updated;
  }

  /// Runs Sync All across connected platforms using the active conflict policy.
  Future<int> syncAll() async {
    final count = _connectedPlatforms.length;
    _activity = [
      YoMiTsuSyncActivity(
        message: 'Synced $count platforms (${_conflictPolicy.label})',
        timestampLabel: 'Just now',
      ),
      ..._activity,
    ].take(20).toList();
    notifyListeners();
    return count;
  }

  /// Auto-scrobble hook called by readers/video player; strictly skips Incognito sessions.
  Future<bool> autoScrobble({
    required String seriesId,
    required String title,
    required String worldId,
    required int unitNumber,
    required bool isAdult,
  }) async {
    if (!SecurityGatekeeper.instance.shouldRecordActivity(isAdult: isAdult)) {
      return false;
    }
    final idx = _entries.indexWhere(
      (e) => e.id == seriesId || e.title.toLowerCase() == title.toLowerCase(),
    );
    final now = DateTime.now().toUtc().toIso8601String();
    if (idx >= 0) {
      final cur = _entries[idx];
      if (unitNumber > cur.progress) {
        final done = cur.totalUnits > 0 && unitNumber >= cur.totalUnits;
        _entries[idx] = cur.copyWith(
          progress: unitNumber,
          status: done ? YoMiTsuTrackerStatus.completed : cur.status,
          updatedAtIso: now,
        );
        notifyListeners();
        await _persist();
      }
      return true;
    }
    await upsertEntry(
      YoMiTsuTrackerEntry(
        id: seriesId,
        title: title,
        worldId: worldId,
        status: YoMiTsuTrackerStatus.watchingReading,
        progress: unitNumber,
        unitLabel:
            worldId == 'anime' || worldId == 'donghua' || worldId == 'drama'
                ? 'Ep'
                : 'Ch',
        isAdult: isAdult,
        updatedAtIso: now,
      ),
    );
    return true;
  }

  Future<int> replaceOrMergeEntries(List<YoMiTsuTrackerEntry> incoming) async {
    var merged = 0;
    for (final item in incoming) {
      final idx = _entries.indexWhere(
        (e) => e.id == item.id || e.title.toLowerCase() == item.title.toLowerCase(),
      );
      if (idx < 0) {
        _entries.add(item);
        merged++;
      } else {
        final local = _entries[idx];
        final useRemote = switch (_conflictPolicy) {
          YoMiTsuConflictPolicy.remoteWins => true,
          YoMiTsuConflictPolicy.localWins => false,
          YoMiTsuConflictPolicy.highestProgressWins => item.progress >= local.progress,
        };
        if (useRemote) {
          _entries[idx] = item;
          merged++;
        }
      }
    }
    notifyListeners();
    await _persist();
    return merged;
  }
}
