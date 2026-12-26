import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../domain/models/app_settings.dart';
import '../../domain/models/chapter_release.dart';
import '../../domain/models/media_type.dart';
import '../../domain/models/novel.dart';
import '../../domain/models/reading_history_entry.dart';
import '../../domain/models/reading_stats.dart';
import '../../domain/models/scrape_result.dart';
import 'providers/series_identifier.dart';
import 'qidian_parser.dart';

class DuplicateNovelException implements Exception {
  DuplicateNovelException(this.canonicalId);
  final String canonicalId;

  @override
  String toString() => 'This series ($canonicalId) is already being tracked.';
}

class RecordScrapeOutcome {
  const RecordScrapeOutcome({
    this.release,
    this.insertedCount = 0,
    this.isBaseline = false,
  });

  final ChapterRelease? release;
  final int insertedCount;
  final bool isBaseline;
}

class ImportBackupSummary {
  const ImportBackupSummary({
    required this.importedCount,
    required this.skippedCount,
  });

  final int importedCount;
  final int skippedCount;
}

void ensureSqflitePlatformInitialized() {
  if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
}

/// Local SQLite storage service living inside the OS application support directory.
/// Schema v3 adds rich metadata (synopsis, genres, status), cached EN translations,
/// and multi-chapter history backfill while migrating v1/v2 databases safely.
class LocalDatabaseService {
  LocalDatabaseService({
    this._overrideDbPath,
    this._overrideFactory,
    this.singleInstance = true,
  });

  static const String _dbFileName = 'qidian_tracker.db';
  static const int schemaVersion = 6;

  static const List<({String bookId, String aliasEn})> defaultSeedNovels = [
    (bookId: '1042108416', aliasEn: 'The Primordial Law'),
    (bookId: '1040765595', aliasEn: 'Night Without Borders'),
  ];

  final String? _overrideDbPath;
  final DatabaseFactory? _overrideFactory;
  final bool singleInstance;

  Database? _db;
  String? _resolvedPath;

  String? get databasePath => _resolvedPath;

  static String _nowIso() => DateTime.now().toUtc().toIso8601String();

  Future<Database> _getDb() async {
    if (_db != null && _db!.isOpen) return _db!;
    await init();
    return _db!;
  }

  Future<void> init() async {
    if (_db != null && _db!.isOpen) return;

    final factory = _overrideFactory ??
        () {
          ensureSqflitePlatformInitialized();
          return databaseFactory;
        }();

    final String dbPath;
    if (_overrideDbPath != null) {
      dbPath = _overrideDbPath;
    } else {
      final supportDir = await getApplicationSupportDirectory();
      await Directory(supportDir.path).create(recursive: true);
      dbPath = p.join(supportDir.path, _dbFileName);
    }
    _resolvedPath = dbPath;

    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        singleInstance: singleInstance,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createSchemaV3(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) await _migrateV1ToV2(db);
          if (oldVersion < 3) await _migrateV2ToV3(db);
          if (oldVersion < 4) await _migrateV3ToV4(db);
          if (oldVersion < 5) await _migrateV4ToV5(db);
          if (oldVersion < 6) await _migrateV5ToV6(db);
        },
        onOpen: (db) async {
          await _createSchemaV3(db);
          await _migrateV1ToV2(db);
          await _migrateV2ToV3(db);
          await _migrateV3ToV4(db);
          await _migrateV4ToV5(db);
          await _migrateV5ToV6(db);
          await _seedDefaultsOnce(db);
        },
      ),
    );
  }

  Future<int> getDbVersion() async {
    final db = await _getDb();
    return db.getVersion();
  }

  Future<void> _createSchemaV3(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS novels (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        book_id TEXT NOT NULL UNIQUE,
        alias_en TEXT NOT NULL DEFAULT '',
        source_url TEXT,
        media_type TEXT NOT NULL DEFAULT 'novel',
        provider_type TEXT NOT NULL DEFAULT 'qidian',
        custom_selector TEXT,
        notifications_muted INTEGER NOT NULL DEFAULT 0,
        source_site_name TEXT,
        title_cn TEXT,
        translated_title TEXT,
        author TEXT,
        cover_url TEXT,
        description TEXT,
        translated_description TEXT,
        genres_json TEXT,
        status_text TEXT,
        latest_chapter_id TEXT,
        latest_chapter_title TEXT,
        latest_chapter_url TEXT,
        chapter_count INTEGER,
        source_updated_at TEXT,
        is_paused INTEGER NOT NULL DEFAULT 0,
        last_checked_at TEXT,
        last_status TEXT NOT NULL DEFAULT 'never',
        last_error_type TEXT,
        last_error TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS chapter_releases (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        novel_id INTEGER NOT NULL,
        book_id TEXT NOT NULL,
        chapter_id TEXT,
        chapter_title TEXT NOT NULL,
        translated_title TEXT,
        normalized_title TEXT NOT NULL,
        chapter_url TEXT,
        source_updated_at TEXT,
        chapter_count_snapshot INTEGER,
        is_baseline INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'pending'
          CHECK (status IN ('pending', 'completed')),
        completed_at TEXT,
        detected_at TEXT NOT NULL,
        FOREIGN KEY (novel_id) REFERENCES novels(id) ON DELETE CASCADE,
        UNIQUE (book_id, chapter_id),
        UNIQUE (book_id, normalized_title)
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_releases_novel_detected
        ON chapter_releases (novel_id, detected_at DESC, id DESC)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_releases_status
        ON chapter_releases (status, detected_at DESC)
    ''');
  }

  Future<void> _ensureColumn(
    Database db,
    String table,
    String column,
    String ddl,
  ) async {
    final cols = await db.rawQuery('PRAGMA table_info($table)');
    final names = cols.map((c) => c['name'] as String).toSet();
    if (!names.contains(column)) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $ddl');
    }
  }

  Future<void> _migrateV1ToV2(Database db) async {
    await _ensureColumn(db, 'novels', 'source_url', 'TEXT');
    await _ensureColumn(db, 'novels', 'media_type', "TEXT NOT NULL DEFAULT 'novel'");
    await _ensureColumn(db, 'novels', 'provider_type', "TEXT NOT NULL DEFAULT 'qidian'");
    await _ensureColumn(db, 'novels', 'custom_selector', 'TEXT');
    await _ensureColumn(
      db,
      'novels',
      'notifications_muted',
      'INTEGER NOT NULL DEFAULT 0',
    );
    await _ensureColumn(db, 'novels', 'source_site_name', 'TEXT');

    await db.execute('''
      UPDATE novels
      SET source_url = 'https://m.qidian.com/book/' || book_id || '/'
      WHERE provider_type = 'qidian' AND (source_url IS NULL OR source_url = '')
    ''');
    await db.execute('''
      UPDATE novels
      SET source_site_name = 'Qidian'
      WHERE provider_type = 'qidian' AND (source_site_name IS NULL OR source_site_name = '')
    ''');
  }

  Future<void> _migrateV2ToV3(Database db) async {
    await _ensureColumn(db, 'novels', 'description', 'TEXT');
    await _ensureColumn(db, 'novels', 'translated_description', 'TEXT');
    await _ensureColumn(db, 'novels', 'translated_title', 'TEXT');
    await _ensureColumn(db, 'novels', 'genres_json', 'TEXT');
    await _ensureColumn(db, 'novels', 'status_text', 'TEXT');
    await _ensureColumn(db, 'chapter_releases', 'translated_title', 'TEXT');
  }

  Future<void> _migrateV3ToV4(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS reading_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        series_key TEXT NOT NULL,
        source_id TEXT NOT NULL,
        media_type TEXT NOT NULL DEFAULT 'novel',
        series_title TEXT NOT NULL,
        translated_series_title TEXT,
        cover_url TEXT,
        series_url TEXT,
        item_title TEXT NOT NULL,
        translated_item_title TEXT,
        item_url TEXT NOT NULL,
        progress_percent REAL NOT NULL DEFAULT 0,
        last_opened_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_history_media_series
        ON reading_history (media_type, series_key)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_history_last_opened
        ON reading_history (last_opened_at DESC)
    ''');
  }

  /// v5 -> v6: deduplicate `reading_history` so every `(media_type, series_key)`
  /// holds strictly ONE card (keeping the most recent timestamp / highest progress).
  Future<void> _migrateV5ToV6(Database db) async {
    await db.execute('''
      DELETE FROM reading_history
      WHERE id NOT IN (
        SELECT id FROM (
          SELECT id,
                 ROW_NUMBER() OVER (
                   PARTITION BY media_type, LOWER(series_key)
                   ORDER BY last_opened_at DESC, progress_percent DESC, id DESC
                 ) AS rn
          FROM reading_history
        )
        WHERE rn = 1
      )
    ''');
    await db.execute('DROP INDEX IF EXISTS idx_history_series_item');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_history_media_series
        ON reading_history (media_type, series_key)
    ''');
  }

  Future<void> _migrateV4ToV5(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS reading_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        series_key TEXT NOT NULL,
        source_id TEXT NOT NULL,
        media_type TEXT NOT NULL DEFAULT 'novel',
        series_title TEXT NOT NULL,
        cover_url TEXT,
        chapters_count INTEGER NOT NULL DEFAULT 1,
        pages_count INTEGER NOT NULL DEFAULT 0,
        duration_seconds INTEGER NOT NULL DEFAULT 0,
        started_at TEXT NOT NULL,
        day_key TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_sessions_day_key
        ON reading_sessions (day_key DESC)
    ''');
  }

  Future<void> _seedDefaultsOnce(Database db) async {
    final rows = await db.query(
      'app_meta',
      where: 'key = ?',
      whereArgs: ['initial_seed_done'],
      limit: 1,
    );
    if (rows.isNotEmpty) return;

    final now = _nowIso();
    await db.transaction((txn) async {
      for (final seed in defaultSeedNovels) {
        await txn.insert(
          'novels',
          {
            'book_id': seed.bookId,
            'alias_en': seed.aliasEn,
            'source_url': 'https://m.qidian.com/book/${seed.bookId}/',
            'media_type': MediaType.novel.dbValue,
            'provider_type': ProviderType.qidian.dbValue,
            'source_site_name': 'Qidian',
            'notifications_muted': 0,
            'last_status': 'never',
            'is_paused': 0,
            'created_at': now,
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await txn.insert(
        'app_meta',
        {'key': 'initial_seed_done', 'value': '1'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Settings & meta helpers
  // ---------------------------------------------------------------------------

  Future<AppSettings> loadSettings() async {
    final db = await _getDb();
    final rows = await db.query('app_meta');
    final map = <String, String>{
      for (final r in rows) r['key']! as String: r['value']! as String,
    };
    final interval = int.tryParse(map['poll_interval_minutes'] ?? '') ?? 10;
    final qStart = int.tryParse(map['quiet_hours_start'] ?? '') ?? 23;
    final qEnd = int.tryParse(map['quiet_hours_end'] ?? '') ?? 7;

    return AppSettings(
      pollIntervalMinutes: interval < 5 ? 5 : interval,
      notifyOnBaseline: map['notify_on_baseline'] == '1',
      themePreference: AppThemePreference.fromDb(map['theme_preference']),
      accentPreset: AppAccentPreset.fromDb(map['accent_preset']),
      cardStyle: AppCardStyle.fromDb(map['card_style']),
      uiFontScale:
          (double.tryParse(map['ui_font_scale'] ?? '') ?? 1.0).clamp(0.85, 1.25),
      hideAdultSources: map['hide_adult_sources'] == '1',
      seamlessComicNextChapter: map['seamless_comic_next_chapter'] != '0',
      onboardingCompleted: map['onboarding_completed'] == '1',
      quietHoursEnabled: map['quiet_hours_enabled'] == '1',
      quietHoursStartHour: qStart.clamp(0, 23),
      quietHoursEndHour: qEnd.clamp(0, 23),
      autoCheckUpdatesOnLaunch: map['auto_check_updates_on_launch'] != '0',
      defaultNovelTheme: map['default_novel_theme'] ?? 'midnight',
      defaultNovelFontSize:
          (double.tryParse(map['default_novel_font_size'] ?? '') ?? 18.0)
              .clamp(14.0, 28.0),
      autoTranslateChinese: map['auto_translate_chinese'] != '0',
      defaultComicMode: map['default_comic_mode'] ?? 'webtoon',
      autoPlayNextEpisode: map['auto_play_next_episode'] != '0',
      fastLaunchAnimation: map['fast_launch_animation'] == '1',
      lastGlobalCheckAt: map['last_global_check_at'],
      lastAppUpdateCheckAt: map['last_app_update_check_at'],
      lastNotifiedAppVersion: map['last_notified_app_version'],
      dismissedAppUpdateVersion: map['dismissed_app_update_version'],
      lastSeenAppVersion: map['last_seen_app_version'],
    );
  }

  Future<void> saveSettings(AppSettings settings) async {
    final db = await _getDb();
    await db.transaction((txn) async {
      Future<void> put(String key, String value) async {
        await txn.insert(
          'app_meta',
          {'key': key, 'value': value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      await put('poll_interval_minutes', settings.pollIntervalMinutes.toString());
      await put('notify_on_baseline', settings.notifyOnBaseline ? '1' : '0');
      await put('theme_preference', settings.themePreference.name);
      await put('accent_preset', settings.accentPreset.dbValue);
      await put('card_style', settings.cardStyle.dbValue);
      await put('ui_font_scale', settings.uiFontScale.clamp(0.85, 1.25).toString());
      await put('hide_adult_sources', settings.hideAdultSources ? '1' : '0');
      await put(
        'seamless_comic_next_chapter',
        settings.seamlessComicNextChapter ? '1' : '0',
      );
      await put('onboarding_completed', settings.onboardingCompleted ? '1' : '0');
      await put('quiet_hours_enabled', settings.quietHoursEnabled ? '1' : '0');
      await put('quiet_hours_start', settings.quietHoursStartHour.clamp(0, 23).toString());
      await put('quiet_hours_end', settings.quietHoursEndHour.clamp(0, 23).toString());
      await put('auto_check_updates_on_launch', settings.autoCheckUpdatesOnLaunch ? '1' : '0');
      await put('default_novel_theme', settings.defaultNovelTheme);
      await put('default_novel_font_size', settings.defaultNovelFontSize.clamp(14.0, 28.0).toString());
      await put('auto_translate_chinese', settings.autoTranslateChinese ? '1' : '0');
      await put('default_comic_mode', settings.defaultComicMode);
      await put('auto_play_next_episode', settings.autoPlayNextEpisode ? '1' : '0');
      await put('fast_launch_animation', settings.fastLaunchAnimation ? '1' : '0');
      if (settings.lastGlobalCheckAt != null) {
        await put('last_global_check_at', settings.lastGlobalCheckAt!);
      }
      if (settings.lastAppUpdateCheckAt != null) {
        await put('last_app_update_check_at', settings.lastAppUpdateCheckAt!);
      }
      if (settings.lastNotifiedAppVersion != null) {
        await put('last_notified_app_version', settings.lastNotifiedAppVersion!);
      }
      if (settings.dismissedAppUpdateVersion != null) {
        await put('dismissed_app_update_version', settings.dismissedAppUpdateVersion!);
      }
      if (settings.lastSeenAppVersion != null) {
        await put('last_seen_app_version', settings.lastSeenAppVersion!);
      }
    });
  }

  Future<String?> getMetaValue(String key) async {
    final db = await _getDb();
    final rows = await db.query(
      'app_meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setMetaValue(String key, String value) async {
    final db = await _getDb();
    await db.insert(
      'app_meta',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> setLastGlobalCheckAt(String isoTimestamp) =>
      setMetaValue('last_global_check_at', isoTimestamp);

  Future<Set<String>> getPinnedSourceIds() async {
    final raw = await getMetaValue('pinned_sources');
    if (raw == null || raw.trim().isEmpty) return {'qidian', 'asurascans'};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List<Object?>) {
        return decoded.whereType<String>().toSet();
      }
    } on FormatException {
      // ignore
    }
    return {'qidian', 'asurascans'};
  }

  Future<void> savePinnedSourceIds(Set<String> ids) =>
      setMetaValue('pinned_sources', jsonEncode(ids.toList()));

  // ---------------------------------------------------------------------------
  // Series CRUD & Translations
  // ---------------------------------------------------------------------------

  Future<List<Novel>> listNovels({
    bool activeOnly = false,
    MediaType? mediaTypeFilter,
  }) async {
    final db = await _getDb();
    final clauses = <String>[];
    final args = <Object?>[];
    if (activeOnly) clauses.add('n.is_paused = 0');
    if (mediaTypeFilter != null) {
      clauses.add('n.media_type = ?');
      args.add(mediaTypeFilter.dbValue);
    }
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT
        n.*,
        (SELECT COUNT(*) FROM chapter_releases r WHERE r.novel_id = n.id) AS release_count,
        (SELECT COUNT(*) FROM chapter_releases r WHERE r.novel_id = n.id AND r.status = 'pending') AS pending_count
      FROM novels n
      $where
      ORDER BY n.updated_at DESC, n.id ASC
    ''', args);
    return rows.map(Novel.fromMap).toList();
  }

  Future<Novel?> getNovel(int novelId) async {
    final db = await _getDb();
    final rows = await db.rawQuery('''
      SELECT
        n.*,
        (SELECT COUNT(*) FROM chapter_releases r WHERE r.novel_id = n.id) AS release_count,
        (SELECT COUNT(*) FROM chapter_releases r WHERE r.novel_id = n.id AND r.status = 'pending') AS pending_count
      FROM novels n
      WHERE n.id = ?
      LIMIT 1
    ''', [novelId]);
    if (rows.isEmpty) return null;
    return Novel.fromMap(rows.first);
  }

  Future<Novel> addNovel({
    required String urlOrId,
    String aliasEn = '',
    MediaType? mediaTypeOverride,
    String? customSelector,
  }) async {
    final identified = classifySeriesInput(
      urlOrId,
      mediaTypeOverride: mediaTypeOverride,
      customSelector: customSelector,
    );
    final cleanAlias = cleanText(aliasEn) ?? '';
    final cleanSelector = cleanText(customSelector);
    final now = _nowIso();
    final db = await _getDb();

    final existing = await db.query(
      'novels',
      columns: ['id'],
      where: 'book_id = ?',
      whereArgs: [identified.canonicalId],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      throw DuplicateNovelException(identified.canonicalId);
    }

    final id = await db.insert('novels', {
      'book_id': identified.canonicalId,
      'alias_en': cleanAlias,
      'source_url': identified.sourceUrl,
      'media_type': identified.mediaType.dbValue,
      'provider_type': identified.providerType.dbValue,
      'custom_selector': cleanSelector,
      'notifications_muted': 0,
      'source_site_name': identified.siteName,
      'is_paused': 0,
      'last_status': 'never',
      'created_at': now,
      'updated_at': now,
    });
    return (await getNovel(id))!;
  }

  Future<Novel?> updateNovel(
    int novelId, {
    String? aliasEn,
    bool? isPaused,
    bool? notificationsMuted,
    MediaType? mediaType,
    String? customSelector,
    bool clearCustomSelector = false,
  }) async {
    final db = await _getDb();
    final values = <String, Object?>{'updated_at': _nowIso()};
    if (aliasEn != null) values['alias_en'] = cleanText(aliasEn) ?? '';
    if (isPaused != null) values['is_paused'] = isPaused ? 1 : 0;
    if (notificationsMuted != null) {
      values['notifications_muted'] = notificationsMuted ? 1 : 0;
    }
    if (mediaType != null) values['media_type'] = mediaType.dbValue;
    if (clearCustomSelector) {
      values['custom_selector'] = null;
    } else if (customSelector != null) {
      final cleaned = cleanText(customSelector);
      values['custom_selector'] = cleaned;
      if (cleaned != null) {
        final existing = await getNovel(novelId);
        if (existing != null && existing.providerType == ProviderType.rss) {
          values['provider_type'] = ProviderType.custom.dbValue;
        }
      }
    }
    final changed = await db.update(
      'novels',
      values,
      where: 'id = ?',
      whereArgs: [novelId],
    );
    if (changed == 0) return null;
    return getNovel(novelId);
  }

  Future<void> saveNovelTranslations({
    required int novelId,
    String? translatedTitle,
    String? translatedDescription,
  }) async {
    final values = <String, Object?>{};
    if (translatedTitle != null && translatedTitle.trim().isNotEmpty) {
      values['translated_title'] = translatedTitle.trim();
    }
    if (translatedDescription != null && translatedDescription.trim().isNotEmpty) {
      values['translated_description'] = translatedDescription.trim();
    }
    if (values.isEmpty) return;
    final db = await _getDb();
    await db.update('novels', values, where: 'id = ?', whereArgs: [novelId]);
  }

  Future<void> saveChapterTranslation({
    required int releaseId,
    required String translatedTitle,
  }) async {
    final cleaned = translatedTitle.trim();
    if (cleaned.isEmpty) return;
    final db = await _getDb();
    await db.update(
      'chapter_releases',
      {'translated_title': cleaned},
      where: 'id = ?',
      whereArgs: [releaseId],
    );
  }

  Future<bool> deleteNovel(int novelId) async {
    final db = await _getDb();
    final removed = await db.delete('novels', where: 'id = ?', whereArgs: [novelId]);
    return removed > 0;
  }

  // ---------------------------------------------------------------------------
  // Backup Export / Import (JSON merge without duplicates)
  // ---------------------------------------------------------------------------

  Future<String> exportTrackedJson() async {
    final novels = await listNovels();
    final history = await listHistory(limit: 500);
    final pinned = await getPinnedSourceIds();
    final payload = {
      'schema': 'universal_release_tracker_backup',
      'version': schemaVersion,
      'exported_at': _nowIso(),
      'pinned_sources': pinned.toList(),
      'series': novels.map((n) {
        return {
          'book_id': n.bookId,
          'url': n.pageUrl,
          'alias_en': n.aliasEn,
          'media_type': n.mediaType.dbValue,
          'provider_type': n.providerType.dbValue,
          'custom_selector': n.customSelector,
          'notifications_muted': n.notificationsMuted,
          'is_paused': n.isPaused,
          'source_site_name': n.sourceSiteName,
        };
      }).toList(),
      'reading_history': history.map((h) {
        return {
          'series_key': h.seriesKey,
          'source_id': h.sourceId,
          'media_type': h.mediaType.dbValue,
          'series_title': h.seriesTitle,
          'translated_series_title': h.translatedSeriesTitle,
          'cover_url': h.coverUrl,
          'series_url': h.seriesUrl,
          'item_title': h.itemTitle,
          'translated_item_title': h.translatedItemTitle,
          'item_url': h.itemUrl,
          'progress_percent': h.progressPercent,
          'last_opened_at': h.lastOpenedAt,
        };
      }).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<ImportBackupSummary> importTrackedJson(String jsonString) async {
    final Object? decoded = jsonDecode(jsonString);
    final List<Object?> rawSeries;
    List<Object?> rawHistory = const [];
    if (decoded is Map<String, Object?> && decoded['series'] is List<Object?>) {
      rawSeries = decoded['series']! as List<Object?>;
      if (decoded['reading_history'] is List<Object?>) {
        rawHistory = decoded['reading_history']! as List<Object?>;
      }
      if (decoded['pinned_sources'] is List<Object?>) {
        final existingPinned = await getPinnedSourceIds();
        final mergedPinned = {
          ...existingPinned,
          ...(decoded['pinned_sources']! as List<Object?>).whereType<String>(),
        };
        await savePinnedSourceIds(mergedPinned);
      }
    } else if (decoded is List<Object?>) {
      rawSeries = decoded;
    } else {
      throw const FormatException('Invalid backup JSON: expected a "series" list.');
    }

    var imported = 0;
    var skipped = 0;
    for (final entry in rawSeries) {
      if (entry is! Map<String, Object?>) {
        skipped++;
        continue;
      }
      final rawUrlOrId =
          (entry['url'] ?? entry['source_url'] ?? entry['book_id']) as String?;
      if (rawUrlOrId == null || rawUrlOrId.trim().isEmpty) {
        skipped++;
        continue;
      }
      try {
        final mediaRaw = entry['media_type'] as String?;
        final mediaOverride = mediaRaw != null ? MediaType.fromDb(mediaRaw) : null;
        final created = await addNovel(
          urlOrId: rawUrlOrId,
          aliasEn: (entry['alias_en'] as String?) ?? '',
          mediaTypeOverride: mediaOverride,
          customSelector: entry['custom_selector'] as String?,
        );
        final muted = entry['notifications_muted'] == true;
        final paused = entry['is_paused'] == true;
        if (muted || paused) {
          await updateNovel(
            created.id,
            notificationsMuted: muted,
            isPaused: paused,
          );
        }
        imported++;
      } on DuplicateNovelException {
        skipped++;
      } on FormatException {
        skipped++;
      }
    }

    for (final h in rawHistory) {
      if (h is! Map<String, Object?>) continue;
      final seriesKey = (h['series_key'] as String?)?.trim() ?? '';
      final itemUrl = (h['item_url'] as String?)?.trim() ?? '';
      if (seriesKey.isEmpty || itemUrl.isEmpty) continue;
      await upsertHistoryEntry(
        seriesKey: seriesKey,
        sourceId: (h['source_id'] as String?) ?? 'universal_web',
        mediaType: MediaType.fromDb(h['media_type'] as String?),
        seriesTitle: (h['series_title'] as String?) ?? seriesKey,
        translatedSeriesTitle: h['translated_series_title'] as String?,
        coverUrl: h['cover_url'] as String?,
        seriesUrl: h['series_url'] as String?,
        itemTitle: (h['item_title'] as String?) ?? 'Chapter',
        translatedItemTitle: h['translated_item_title'] as String?,
        itemUrl: itemUrl,
        progressPercent: (h['progress_percent'] as num?)?.toDouble() ?? 0.0,
        lastOpenedAt: h['last_opened_at'] as String?,
      );
    }

    return ImportBackupSummary(importedCount: imported, skippedCount: skipped);
  }

  // ---------------------------------------------------------------------------
  // Scrape persistence, rich metadata & multi-chapter backfill
  // ---------------------------------------------------------------------------

  Future<void> recordScrapeError({
    required int novelId,
    required ScrapeErrorType errorType,
    required String errorMessage,
  }) async {
    final db = await _getDb();
    final now = _nowIso();
    final status =
        errorType == ScrapeErrorType.rateLimited ? 'rate_limited' : 'error';
    await db.update(
      'novels',
      {
        'last_checked_at': now,
        'last_status': status,
        'last_error_type': errorType.code,
        'last_error': errorMessage.length > 500
            ? errorMessage.substring(0, 500)
            : errorMessage,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [novelId],
    );
  }

  Future<RecordScrapeOutcome> recordScrapeSuccess({
    required int novelId,
    required ParsedNovelData data,
  }) async {
    final db = await _getDb();
    final now = _nowIso();
    ChapterRelease? newestNewRelease;
    var insertedCount = 0;
    var wasBaseline = false;

    await db.transaction((txn) async {
      final novelRows = await txn.query(
        'novels',
        where: 'id = ?',
        whereArgs: [novelId],
        limit: 1,
      );
      if (novelRows.isEmpty) return;

      final novelRow = novelRows.first;
      final bookId = novelRow['book_id']! as String;

      final countRows = await txn.rawQuery(
        'SELECT COUNT(*) AS cnt FROM chapter_releases WHERE novel_id = ?',
        [novelId],
      );
      final existingCount = (countRows.first['cnt'] as num?)?.toInt() ?? 0;
      wasBaseline = existingCount == 0;

      // Assemble chapters list (newest first), capped at 30.
      final candidates = <RecentChapterItem>[];
      if (data.recentChapters.isNotEmpty) {
        candidates.addAll(data.recentChapters.take(30));
      } else {
        final lt = cleanText(data.latestChapterTitle);
        if (lt != null) {
          candidates.add(
            RecentChapterItem(
              chapterId: cleanText(data.latestChapterId) ??
                  extractChapterIdFromUrl(data.latestChapterUrl),
              title: lt,
              url: cleanText(data.latestChapterUrl),
              sourceUpdatedAt: cleanText(data.sourceUpdatedAt),
            ),
          );
        }
      }

      // Insert oldest-to-newest so SQLite `id` order matches chapter progression cleanly.
      final ordered = candidates.reversed.toList();
      final newestIndex = ordered.length - 1;
      for (var i = 0; i < ordered.length; i++) {
        final item = ordered[i];
        final title = cleanText(item.title);
        final normTitle = normalizeChapterTitle(title);
        if (title == null || normTitle.isEmpty) continue;

        final chapId =
            cleanText(item.chapterId) ?? extractChapterIdFromUrl(item.url);
        final chapUrl = cleanText(item.url);

        Map<String, Object?>? dupById;
        if (chapId != null && chapId.isNotEmpty) {
          final rows = await txn.query(
            'chapter_releases',
            where: 'book_id = ? AND chapter_id = ?',
            whereArgs: [bookId, chapId],
            limit: 1,
          );
          if (rows.isNotEmpty) dupById = rows.first;
        }
        final titleRows = await txn.query(
          'chapter_releases',
          where: 'book_id = ? AND normalized_title = ?',
          whereArgs: [bookId, normTitle],
          limit: 1,
        );
        final dupByTitle = titleRows.isNotEmpty ? titleRows.first : null;

        if (dupById == null && dupByTitle == null) {
          // Only the newest item on a non-baseline scrape is marked non-baseline (triggers notification).
          final itemIsBaseline = wasBaseline || (i != newestIndex);
          final relId = await txn.insert(
            'chapter_releases',
            {
              'novel_id': novelId,
              'book_id': bookId,
              'chapter_id': chapId,
              'chapter_title': title,
              'normalized_title': normTitle,
              'chapter_url': chapUrl,
              'source_updated_at': cleanText(item.sourceUpdatedAt),
              'chapter_count_snapshot':
                  i == newestIndex ? data.chapterCount : item.chapterNumber?.floor(),
              'is_baseline': itemIsBaseline ? 1 : 0,
              'status': 'pending',
              'detected_at': now,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          if (relId > 0) {
            insertedCount++;
            if (i == newestIndex) {
              final joined = await txn.rawQuery('''
                SELECT r.*, n.alias_en, n.title_cn, n.translated_title AS novel_translated_title,
                       n.cover_url, n.author, n.media_type, n.provider_type,
                       n.source_site_name, n.source_url
                FROM chapter_releases r
                JOIN novels n ON n.id = r.novel_id
                WHERE r.id = ?
                LIMIT 1
              ''', [relId]);
              if (joined.isNotEmpty) {
                newestNewRelease = ChapterRelease.fromMap(joined.first);
              }
            }
          }
        } else if (dupByTitle != null &&
            dupByTitle['chapter_id'] == null &&
            chapId != null) {
          await txn.update(
            'chapter_releases',
            {'chapter_id': chapId, 'chapter_url': ?chapUrl},
            where: 'id = ?',
            whereArgs: [dupByTitle['id']],
          );
        }
      }

      final latestTitle = cleanText(data.latestChapterTitle) ??
          (candidates.isNotEmpty ? cleanText(candidates.first.title) : null);
      final latestId = cleanText(data.latestChapterId) ??
          (candidates.isNotEmpty ? cleanText(candidates.first.chapterId) : null) ??
          extractChapterIdFromUrl(data.latestChapterUrl);
      final latestUrl = cleanText(data.latestChapterUrl) ??
          (candidates.isNotEmpty ? cleanText(candidates.first.url) : null);

      final shouldUpdateLatest = newestNewRelease != null ||
          (latestTitle != null && novelRow['latest_chapter_title'] == null);

      final novelUpdates = <String, Object?>{
        'last_checked_at': now,
        'last_status': 'ok',
        'last_error_type': null,
        'last_error': null,
        'updated_at': now,
      };
      if (cleanText(data.titleCn) != null) novelUpdates['title_cn'] = cleanText(data.titleCn);
      if (cleanText(data.author) != null) novelUpdates['author'] = cleanText(data.author);
      if (cleanText(data.coverUrl) != null) novelUpdates['cover_url'] = cleanText(data.coverUrl);
      if (cleanText(data.description) != null) {
        novelUpdates['description'] = cleanText(data.description);
      }
      if (data.genres.isNotEmpty) {
        novelUpdates['genres_json'] = jsonEncode(data.genres);
      }
      if (cleanText(data.statusText) != null) {
        novelUpdates['status_text'] = cleanText(data.statusText);
      }
      final resolvedChapterCount = (data.chapterCount != null && data.chapterCount! > 0)
          ? data.chapterCount
          : (candidates.isNotEmpty ? candidates.length : null);
      if (resolvedChapterCount != null) {
        novelUpdates['chapter_count'] = resolvedChapterCount;
      }
      if (cleanText(data.sourceUpdatedAt) != null) {
        novelUpdates['source_updated_at'] = cleanText(data.sourceUpdatedAt);
      }
      if (data.mediaType != null) {
        novelUpdates['media_type'] = data.mediaType!.dbValue;
      }
      if (cleanText(data.sourceSiteName) != null) {
        novelUpdates['source_site_name'] = cleanText(data.sourceSiteName);
      }
      if (shouldUpdateLatest && latestTitle != null) {
        novelUpdates['latest_chapter_title'] = latestTitle;
        if (latestId != null) novelUpdates['latest_chapter_id'] = latestId;
        if (latestUrl != null) novelUpdates['latest_chapter_url'] = latestUrl;
      }

      await txn.update('novels', novelUpdates, where: 'id = ?', whereArgs: [novelId]);
    });

    if (newestNewRelease != null) {
      final refreshed = await db.rawQuery('''
        SELECT r.*, n.alias_en, n.title_cn, n.translated_title AS novel_translated_title,
               n.cover_url, n.author, n.media_type, n.provider_type,
               n.source_site_name, n.source_url
        FROM chapter_releases r
        JOIN novels n ON n.id = r.novel_id
        WHERE r.id = ?
        LIMIT 1
      ''', [newestNewRelease!.id]);
      if (refreshed.isNotEmpty) {
        newestNewRelease = ChapterRelease.fromMap(refreshed.first);
      }
    }

    return RecordScrapeOutcome(
      release: newestNewRelease,
      insertedCount: insertedCount,
      isBaseline: wasBaseline,
    );
  }

  // ---------------------------------------------------------------------------
  // Chapter / Episode Releases queries & status toggle
  // ---------------------------------------------------------------------------

  Future<List<ChapterRelease>> listReleases({
    ReleaseStatus? statusFilter,
    MediaType? mediaTypeFilter,
    int? novelId,
    String? search,
    bool newestFirst = true,
    int limit = 250,
  }) async {
    final db = await _getDb();
    final clauses = <String>[];
    final args = <Object?>[];
    if (statusFilter != null) {
      clauses.add('r.status = ?');
      args.add(statusFilter.dbValue);
    }
    if (mediaTypeFilter != null) {
      clauses.add('n.media_type = ?');
      args.add(mediaTypeFilter.dbValue);
    }
    if (novelId != null) {
      clauses.add('r.novel_id = ?');
      args.add(novelId);
    }
    if (search != null && search.trim().isNotEmpty) {
      final like = '%${search.trim()}%';
      clauses.add(
        '(r.chapter_title LIKE ? OR r.translated_title LIKE ? OR n.alias_en LIKE ? OR n.title_cn LIKE ? OR r.book_id LIKE ?)',
      );
      args.addAll([like, like, like, like, like]);
    }
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    final orderDir = newestFirst ? 'DESC' : 'ASC';
    args.add(limit);

    final rows = await db.rawQuery('''
      SELECT r.*, n.alias_en, n.title_cn, n.translated_title AS novel_translated_title,
             n.cover_url, n.author, n.media_type, n.provider_type,
             n.source_site_name, n.source_url
      FROM chapter_releases r
      JOIN novels n ON n.id = r.novel_id
      $where
      ORDER BY r.id $orderDir
      LIMIT ?
    ''', args);
    return rows.map(ChapterRelease.fromMap).toList();
  }

  Future<ChapterRelease?> updateReleaseStatus(int releaseId, ReleaseStatus status) async {
    final db = await _getDb();
    final completedAt = status == ReleaseStatus.completed ? _nowIso() : null;
    final changed = await db.update(
      'chapter_releases',
      {'status': status.dbValue, 'completed_at': completedAt},
      where: 'id = ?',
      whereArgs: [releaseId],
    );
    if (changed == 0) return null;
    final rows = await db.rawQuery('''
      SELECT r.*, n.alias_en, n.title_cn, n.translated_title AS novel_translated_title,
             n.cover_url, n.author, n.media_type, n.provider_type,
             n.source_site_name, n.source_url
      FROM chapter_releases r
      JOIN novels n ON n.id = r.novel_id
      WHERE r.id = ?
      LIMIT 1
    ''', [releaseId]);
    return rows.isEmpty ? null : ChapterRelease.fromMap(rows.first);
  }

  // ---------------------------------------------------------------------------
  // Reading / Watching History (SQLite v4)
  // ---------------------------------------------------------------------------

  Future<void> upsertHistoryEntry({
    required String seriesKey,
    required String sourceId,
    required MediaType mediaType,
    required String seriesTitle,
    String? translatedSeriesTitle,
    String? coverUrl,
    String? seriesUrl,
    required String itemTitle,
    String? translatedItemTitle,
    required String itemUrl,
    double progressPercent = 0.0,
    String? lastOpenedAt,
  }) async {
    final db = await _getDb();
    final now = (lastOpenedAt != null && lastOpenedAt.isNotEmpty)
        ? lastOpenedAt
        : _nowIso();
    await db.execute('''
      INSERT INTO reading_history (
        series_key, source_id, media_type, series_title, translated_series_title,
        cover_url, series_url, item_title, translated_item_title, item_url,
        progress_percent, last_opened_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT (media_type, series_key) DO UPDATE SET
        source_id = excluded.source_id,
        series_title = excluded.series_title,
        translated_series_title = COALESCE(excluded.translated_series_title, reading_history.translated_series_title),
        cover_url = COALESCE(excluded.cover_url, reading_history.cover_url),
        series_url = COALESCE(excluded.series_url, reading_history.series_url),
        item_title = excluded.item_title,
        translated_item_title = COALESCE(excluded.translated_item_title, reading_history.translated_item_title),
        item_url = excluded.item_url,
        progress_percent = excluded.progress_percent,
        last_opened_at = excluded.last_opened_at
    ''', [
      seriesKey,
      sourceId,
      mediaType.dbValue,
      seriesTitle,
      cleanText(translatedSeriesTitle),
      cleanText(coverUrl),
      cleanText(seriesUrl),
      itemTitle,
      cleanText(translatedItemTitle),
      itemUrl,
      progressPercent.clamp(0.0, 100.0),
      now,
    ]);
  }

  Future<List<ReadingHistoryEntry>> listHistory({
    MediaType? mediaTypeFilter,
    String? search,
    int limit = 250,
  }) async {
    final db = await _getDb();
    final clauses = <String>[];
    final args = <Object?>[];
    if (mediaTypeFilter != null) {
      if (mediaTypeFilter == MediaType.donghua) {
        clauses.add("media_type IN ('donghua', 'anime', 'drama')");
      } else {
        clauses.add('media_type = ?');
        args.add(mediaTypeFilter.dbValue);
      }
    }
    if (search != null && search.trim().isNotEmpty) {
      final like = '%${search.trim()}%';
      clauses.add(
        '(series_title LIKE ? OR translated_series_title LIKE ? OR item_title LIKE ? OR translated_item_title LIKE ?)',
      );
      args.addAll([like, like, like, like]);
    }
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    args.add(limit);
    final rows = await db.rawQuery('''
      SELECT * FROM reading_history
      $where
      ORDER BY last_opened_at DESC, id DESC
      LIMIT ?
    ''', args);
    return rows.map(ReadingHistoryEntry.fromMap).toList();
  }

  Future<bool> deleteHistoryEntry(int historyId) async {
    final db = await _getDb();
    final removed = await db.delete(
      'reading_history',
      where: 'id = ?',
      whereArgs: [historyId],
    );
    return removed > 0;
  }

  Future<void> clearHistory() async {
    final db = await _getDb();
    await db.delete('reading_history');
  }

  Future<int> getDatabaseSizeBytes() async {
    final path = _resolvedPath;
    if (path == null) return 0;
    final f = File(path);
    if (!f.existsSync()) return 0;
    return f.length();
  }

  Future<Set<String>> getDisabledSourceIds() async {
    final raw = await getMetaValue('disabled_source_ids');
    if (raw == null || raw.trim().isEmpty) return <String>{};
    try {
      final list = (jsonDecode(raw) as List<Object?>).whereType<String>().toSet();
      return list;
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> setDisabledSourceIds(Set<String> ids) =>
      setMetaValue('disabled_source_ids', jsonEncode(ids.toList()));

  Future<void> recordReadingSession(ReadingSessionRecord session) async {
    final db = await _getDb();
    await db.insert('reading_sessions', {
      'series_key': session.seriesKey,
      'source_id': session.sourceId,
      'media_type': session.mediaType.dbValue,
      'series_title': session.seriesTitle,
      'cover_url': cleanText(session.coverUrl),
      'chapters_count': session.chaptersCount,
      'pages_count': session.pagesCount,
      'duration_seconds': session.durationSeconds,
      'started_at': session.startedAt,
      'day_key': session.dayKey,
    });
  }

  /// Aggregates game-like Statistics & Reading Wrap data across `reading_sessions`
  /// (falling back seamlessly to `reading_history` when sessions are sparse).
  Future<ReadingStatisticsSnapshot> computeStatistics(
    StatsPeriod period, {
    Set<MediaType>? filterTypes,
  }) async {
    final db = await _getDb();
    final now = DateTime.now();
    String fmtDay(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final DateTime? startDay = switch (period) {
      StatsPeriod.day => DateTime(now.year, now.month, now.day),
      StatsPeriod.week => DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6)),
      StatsPeriod.month => DateTime(now.year, now.month, now.day).subtract(const Duration(days: 29)),
      StatsPeriod.year => DateTime(now.year, 1, 1),
      StatsPeriod.allTime => null,
    };
    final DateTime? prevStart = switch (period) {
      StatsPeriod.day => startDay!.subtract(const Duration(days: 1)),
      StatsPeriod.week => startDay!.subtract(const Duration(days: 7)),
      StatsPeriod.month => startDay!.subtract(const Duration(days: 30)),
      StatsPeriod.year => DateTime(now.year - 1, 1, 1),
      StatsPeriod.allTime => null,
    };

    var rows = await db.query('reading_sessions', orderBy: 'started_at DESC');
    if (rows.isEmpty) {
      // Seed virtual session views from reading_history so fresh upgrades display rich stats immediately.
      final hist = await db.query('reading_history', orderBy: 'last_opened_at DESC');
      rows = hist.map((h) {
        final dt = DateTime.tryParse(h['last_opened_at'] as String? ?? '')?.toLocal() ?? now;
        final mt = MediaType.fromDb(h['media_type'] as String?);
        final isVid = mt == MediaType.donghua ||
            mt == MediaType.anime ||
            mt == MediaType.drama ||
            mt == MediaType.video ||
            mt == MediaType.hentaiStreaming;
        return <String, Object?>{
          'series_key': h['series_key'],
          'source_id': h['source_id'],
          'media_type': h['media_type'],
          'series_title': h['translated_series_title'] ?? h['series_title'],
          'cover_url': h['cover_url'],
          'chapters_count': 1,
          'pages_count': isVid ? 0 : 18,
          'duration_seconds': isVid ? 1320 : 480,
          'started_at': h['last_opened_at'],
          'day_key': fmtDay(dt),
        };
      }).toList();
    }

    final activeDaysAll = <String>{};
    final dailyMinutes = <String, int>{};
    var totalSeconds = 0;
    var prevSeconds = 0;
    var totalPages = 0;
    var totalChapters = 0;
    var totalEpisodes = 0;
    var sessionCount = 0;
    final seriesKeys = <String>{};
    final sourceIds = <String>{};
    final breakdown = <MediaType, int>{};
    final perSeries = <String, TopSeriesStat>{};

    for (final r in rows) {
      final mt = MediaType.fromDb(r['media_type'] as String?);
      if (filterTypes != null && filterTypes.isNotEmpty && !filterTypes.contains(mt)) {
        continue;
      }
      final dayKey = (r['day_key'] as String?) ?? fmtDay(now);
      activeDaysAll.add(dayKey);
      final dayDt = DateTime.tryParse(dayKey) ?? now;
      final dur = (r['duration_seconds'] as num?)?.toInt() ?? 0;
      final chs = (r['chapters_count'] as num?)?.toInt() ?? 1;
      final pgs = (r['pages_count'] as num?)?.toInt() ?? 0;

      dailyMinutes[dayKey] = (dailyMinutes[dayKey] ?? 0) + (dur / 60).round();

      final inPeriod = startDay == null || !dayDt.isBefore(startDay);
      final inPrev = !inPeriod &&
          prevStart != null &&
          !dayDt.isBefore(prevStart) &&
          dayDt.isBefore(startDay);

      if (inPrev) {
        prevSeconds += dur;
        continue;
      }
      if (!inPeriod) continue;

      totalSeconds += dur;
      totalPages += pgs;
      sessionCount++;
      final isVideo = mt == MediaType.donghua ||
          mt == MediaType.anime ||
          mt == MediaType.drama ||
          mt == MediaType.video ||
          mt == MediaType.hentaiStreaming;
      if (isVideo) {
        totalEpisodes += chs;
      } else {
        totalChapters += chs;
      }
      final sk = (r['series_key'] as String?) ?? '';
      final sid = (r['source_id'] as String?) ?? '';
      if (sk.isNotEmpty) seriesKeys.add(sk);
      if (sid.isNotEmpty) sourceIds.add(sid);
      breakdown[mt] = (breakdown[mt] ?? 0) + chs;

      if (sk.isNotEmpty) {
        final existing = perSeries[sk];
        if (existing == null) {
          perSeries[sk] = TopSeriesStat(
            seriesKey: sk,
            sourceId: sid,
            seriesTitle: (r['series_title'] as String?) ?? 'Untitled',
            mediaType: mt,
            coverUrl: r['cover_url'] as String?,
            chaptersCount: chs,
            pagesCount: pgs,
            durationSeconds: dur,
            progressPercent: 100.0,
          );
        } else {
          perSeries[sk] = TopSeriesStat(
            seriesKey: sk,
            sourceId: sid,
            seriesTitle: existing.seriesTitle,
            mediaType: mt,
            coverUrl: existing.coverUrl ?? (r['cover_url'] as String?),
            chaptersCount: existing.chaptersCount + chs,
            pagesCount: existing.pagesCount + pgs,
            durationSeconds: existing.durationSeconds + dur,
            progressPercent: existing.progressPercent,
          );
        }
      }
    }

    // Current & best streaks from activeDaysAll
    var currentStreak = 0;
    for (var i = 0; i < 365; i++) {
      final k = fmtDay(DateTime(now.year, now.month, now.day).subtract(Duration(days: i)));
      if (activeDaysAll.contains(k)) {
        currentStreak++;
      } else if (i > 0) {
        break;
      }
    }

    final sortedDays = activeDaysAll.toList()..sort();
    var bestStreak = 0;
    var run = 0;
    DateTime? prevD;
    for (final k in sortedDays) {
      final d = DateTime.tryParse(k);
      if (d == null) continue;
      if (prevD != null && d.difference(prevD).inDays == 1) {
        run++;
      } else {
        run = 1;
      }
      if (run > bestStreak) bestStreak = run;
      prevD = d;
    }

    const dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final last7Raw = <({String key, String letter, String name, int mins})>[];
    var peakMins = -1;
    var peakDay = '—';
    for (var i = 6; i >= 0; i--) {
      final d = DateTime(now.year, now.month, now.day).subtract(Duration(days: i));
      final k = fmtDay(d);
      final mins = dailyMinutes[k] ?? 0;
      if (mins > peakMins && mins > 0) {
        peakMins = mins;
        peakDay = dayNames[d.weekday - 1];
      }
      last7Raw.add((
        key: k,
        letter: dayLetters[d.weekday - 1],
        name: dayNames[d.weekday - 1],
        mins: mins,
      ));
    }

    final last7 = last7Raw
        .map(
          (p) => DailyActivityPoint(
            dayKey: p.key,
            label: p.letter,
            minutes: p.mins,
            isPeak: peakMins > 0 && p.mins == peakMins,
          ),
        )
        .toList();
    final streakMask = last7Raw.map((p) => activeDaysAll.contains(p.key)).toList();

    final topList = perSeries.values.toList()
      ..sort((a, b) => b.durationSeconds.compareTo(a.durationSeconds));

    final rank = computeReaderRank(
      totalChapters: totalChapters,
      totalEpisodes: totalEpisodes,
      totalSeconds: totalSeconds,
      breakdown: breakdown,
    );

    return ReadingStatisticsSnapshot(
      period: period,
      totalSeconds: totalSeconds,
      previousPeriodSeconds: prevSeconds,
      totalPages: totalPages,
      totalChapters: totalChapters,
      totalEpisodes: totalEpisodes,
      uniqueSeriesCount: seriesKeys.length,
      uniqueSourcesCount: sourceIds.length,
      sessionCount: sessionCount,
      currentStreakDays: currentStreak,
      bestStreakDays: bestStreak,
      last7DaysStreakMask: streakMask,
      last7Days: last7,
      peakDayLabel: peakDay,
      topSeries: topList.take(10).toList(),
      mediaBreakdown: breakdown,
      rankTitle: rank.title,
      rankLevel: rank.level,
      xpProgress: rank.xpProgress,
      readerType: rank.archetype,
    );
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
    }
    _db = null;
  }
}
