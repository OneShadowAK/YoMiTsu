import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qidian_tracker_app/data/services/local_database_service.dart';
import 'package:qidian_tracker_app/data/services/translation_service.dart';
import 'package:qidian_tracker_app/domain/models/app_settings.dart';
import 'package:qidian_tracker_app/domain/models/chapter_release.dart';
import 'package:qidian_tracker_app/domain/models/media_type.dart';
import 'package:qidian_tracker_app/domain/models/scrape_result.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory tempDir;
  late String dbPath;
  late LocalDatabaseService db;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('universal_tracker_v3_test_');
    dbPath = p.join(tempDir.path, 'qidian_tracker.db');
    db = LocalDatabaseService(
      overrideDbPath: dbPath,
      overrideFactory: databaseFactoryFfi,
    );
    await db.init();
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('pre-seeds defaults at schema v4 and persists across reopen', () async {
    final initial = await db.listNovels();
    expect(initial.map((n) => n.bookId).toSet(), equals({'1042108416', '1040765595'}));
    expect(await db.getDbVersion(), equals(4));

    await db.deleteNovel(initial.firstWhere((n) => n.bookId == '1042108416').id);
    await db.close();

    final reopened = LocalDatabaseService(
      overrideDbPath: dbPath,
      overrideFactory: databaseFactoryFfi,
    );
    await reopened.init();
    final afterReopen = await reopened.listNovels();
    expect(afterReopen.map((n) => n.bookId).toList(), equals(['1040765595']));
    await reopened.close();
  });

  test('migrates legacy v2 SQLite database to v3 preserving series & chapters', () async {
    final v2Path = p.join(tempDir.path, 'legacy_v2.db');
    final raw = await databaseFactoryFfi.openDatabase(
      v2Path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (d, v) async {
          await d.execute(
            'CREATE TABLE app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await d.insert('app_meta', {'key': 'initial_seed_done', 'value': '1'});
          await d.execute('''
            CREATE TABLE novels (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              book_id TEXT NOT NULL UNIQUE,
              alias_en TEXT NOT NULL DEFAULT '',
              source_url TEXT,
              media_type TEXT NOT NULL DEFAULT 'novel',
              provider_type TEXT NOT NULL DEFAULT 'qidian',
              custom_selector TEXT,
              notifications_muted INTEGER NOT NULL DEFAULT 0,
              source_site_name TEXT,
              title_cn TEXT, author TEXT, cover_url TEXT,
              latest_chapter_id TEXT, latest_chapter_title TEXT, latest_chapter_url TEXT,
              chapter_count INTEGER, source_updated_at TEXT,
              is_paused INTEGER NOT NULL DEFAULT 0, last_checked_at TEXT,
              last_status TEXT NOT NULL DEFAULT 'never', last_error_type TEXT, last_error TEXT,
              created_at TEXT NOT NULL, updated_at TEXT NOT NULL
            )
          ''');
          await d.insert('novels', {
            'book_id': '1042108416',
            'alias_en': 'The Primordial Law',
            'title_cn': '元始法则',
            'source_url': 'https://m.qidian.com/book/1042108416/',
            'source_site_name': 'Qidian',
            'created_at': '2026-01-01T00:00:00Z',
            'updated_at': '2026-01-01T00:00:00Z',
          });
          await d.execute('''
            CREATE TABLE chapter_releases (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              novel_id INTEGER NOT NULL,
              book_id TEXT NOT NULL,
              chapter_id TEXT,
              chapter_title TEXT NOT NULL,
              normalized_title TEXT NOT NULL,
              chapter_url TEXT,
              source_updated_at TEXT,
              chapter_count_snapshot INTEGER,
              is_baseline INTEGER NOT NULL DEFAULT 0,
              status TEXT NOT NULL DEFAULT 'pending',
              completed_at TEXT,
              detected_at TEXT NOT NULL,
              UNIQUE (book_id, chapter_id),
              UNIQUE (book_id, normalized_title)
            )
          ''');
          await d.insert('chapter_releases', {
            'novel_id': 1,
            'book_id': '1042108416',
            'chapter_id': '948806798',
            'chapter_title': '第一千三百七十九章 黑暗帝符',
            'normalized_title': '第一千三百七十九章 黑暗帝符',
            'detected_at': '2026-12-23T00:00:00Z',
          });
        },
      ),
    );
    await raw.close();

    final upgraded = LocalDatabaseService(
      overrideDbPath: v2Path,
      overrideFactory: databaseFactoryFfi,
    );
    await upgraded.init();
    expect(await upgraded.getDbVersion(), equals(4));

    final novel = (await upgraded.listNovels()).first;
    expect(novel.bookId, equals('1042108416'));
    expect(novel.titleCn, equals('元始法则'));
    expect(novel.genres, isEmpty);

    await upgraded.saveNovelTranslations(
      novelId: novel.id,
      translatedTitle: 'Primordial Law',
      translatedDescription: 'A cultivation epic.',
    );
    final rel = (await upgraded.listReleases(novelId: novel.id)).first;
    await upgraded.saveChapterTranslation(
      releaseId: rel.id,
      translatedTitle: 'Chapter 1379: Dark Emperor Talisman',
    );

    final refreshedNovel = await upgraded.getNovel(novel.id);
    expect(refreshedNovel?.translatedTitle, equals('Primordial Law'));
    expect(refreshedNovel?.translatedDescription, equals('A cultivation epic.'));
    final refreshedRel = (await upgraded.listReleases(novelId: novel.id)).first;
    expect(refreshedRel.bestChapterTitle, equals('Chapter 1379: Dark Emperor Talisman'));
    await upgraded.close();
  });

  test('backfills multiple chapters marking older entries as baseline and persists rich metadata', () async {
    final novel = (await db.listNovels()).firstWhere((n) => n.bookId == '1042108416');

    final first = await db.recordScrapeSuccess(
      novelId: novel.id,
      data: const ParsedNovelData(
        bookId: '1042108416',
        titleCn: '元始法则',
        description: '星空中的道城。',
        genres: ['Xuanhuan', 'Eastern Fantasy'],
        statusText: 'Ongoing',
        chapterCount: 1402,
        recentChapters: [
          RecentChapterItem(chapterId: '3', title: '第3章 三', url: 'https://www.qidian.com/chapter/1042108416/3/'),
          RecentChapterItem(chapterId: '2', title: '第2章 二', url: 'https://www.qidian.com/chapter/1042108416/2/'),
          RecentChapterItem(chapterId: '1', title: '第1章 一', url: 'https://www.qidian.com/chapter/1042108416/1/'),
        ],
      ),
    );
    expect(first.isBaseline, isTrue);
    expect(first.insertedCount, equals(3));

    final storedNovel = await db.getNovel(novel.id);
    expect(storedNovel?.description, equals('星空中的道城。'));
    expect(storedNovel?.genres, equals(['Xuanhuan', 'Eastern Fantasy']));
    expect(storedNovel?.statusText, equals('Ongoing'));

    // Next scrape brings Chapter 4 (new!) + older Chapter 0 (backfill) -> only Ch.4 is non-baseline!
    final second = await db.recordScrapeSuccess(
      novelId: novel.id,
      data: const ParsedNovelData(
        bookId: '1042108416',
        chapterCount: 1403,
        recentChapters: [
          RecentChapterItem(chapterId: '4', title: '第4章 四', url: 'https://www.qidian.com/chapter/1042108416/4/'),
          RecentChapterItem(chapterId: '3', title: '第3章 三', url: 'https://www.qidian.com/chapter/1042108416/3/'),
          RecentChapterItem(chapterId: '0', title: '序章', url: 'https://www.qidian.com/chapter/1042108416/0/'),
        ],
      ),
    );
    expect(second.isBaseline, isFalse);
    expect(second.insertedCount, equals(2));
    expect(second.release?.chapterId, equals('4'));
    expect(second.release?.isBaseline, isFalse);

    final all = await db.listReleases(novelId: novel.id);
    final ch0 = all.firstWhere((r) => r.chapterId == '0');
    expect(ch0.isBaseline, isTrue);

    final updated = await db.updateReleaseStatus(ch0.id, ReleaseStatus.completed);
    expect(updated?.status, equals(ReleaseStatus.completed));
  });

  test('TranslationService parses GTX responses and detects CJK accurately', () {
    expect(containsCjk('元始法则'), isTrue);
    expect(containsCjk('Chapter 142: Return'), isFalse);

    final sampleGtx = jsonEncode([
      [
        ['The Primordial ', '元始', null, null, 1],
        ['Law', '法则', null, null, 1],
      ],
      null,
      'zh-CN',
    ]);
    expect(parseGoogleTranslateResponse(sampleGtx), equals('The Primordial Law'));
    expect(parseGoogleTranslateResponse('not-json'), isNull);
  });

  test('supports backup export/import merge, quiet hours, and per-series mute', () async {
    final added = await db.addNovel(
      urlOrId: 'https://anilist.co/anime/123456',
      aliasEn: 'Renegade Immortal',
      mediaTypeOverride: MediaType.donghua,
    );
    await db.updateNovel(added.id, notificationsMuted: true);
    final backup = await db.exportTrackedJson();

    final sameImport = await db.importTrackedJson(backup);
    expect(sameImport.importedCount, equals(0));
    expect(sameImport.skippedCount, equals(3));

    await db.deleteNovel(added.id);
    final mergedImport = await db.importTrackedJson(backup);
    expect(mergedImport.importedCount, equals(1));
    expect(mergedImport.skippedCount, equals(2));

    const settings = AppSettings(
      quietHoursEnabled: true,
      quietHoursStartHour: 23,
      quietHoursEndHour: 7,
    );
    expect(settings.isWithinQuietHours(DateTime(2026, 12, 23, 23, 30)), isTrue);
    expect(settings.isWithinQuietHours(DateTime(2026, 12, 24, 3, 0)), isTrue);
    expect(settings.isWithinQuietHours(DateTime(2026, 12, 24, 7, 0)), isFalse);
  });

  test('persists last_seen_app_version across reload and reopen', () async {
    expect((await db.loadSettings()).lastSeenAppVersion, isNull);
    final updated = (await db.loadSettings()).copyWith(lastSeenAppVersion: '1.2.0');
    await db.saveSettings(updated);
    expect((await db.loadSettings()).lastSeenAppVersion, equals('1.2.0'));

    await db.close();
    final reopened = LocalDatabaseService(
      overrideDbPath: dbPath,
      overrideFactory: databaseFactoryFfi,
    );
    await reopened.init();
    expect((await reopened.loadSettings()).lastSeenAppVersion, equals('1.2.0'));
    await reopened.close();
  });

  test('migrates v3 -> v4, deduplicates reading_history, and persists reader/player settings', () async {
    await db.upsertHistoryEntry(
      seriesKey: '1042108416',
      sourceId: 'qidian',
      mediaType: MediaType.novel,
      seriesTitle: '元始法则',
      translatedSeriesTitle: 'The Primordial Law',
      itemTitle: '第1章',
      itemUrl: 'https://m.qidian.com/chapter/1042108416/1/',
      progressPercent: 30,
      lastOpenedAt: '2026-12-23T10:00:00Z',
    );
    await db.upsertHistoryEntry(
      seriesKey: '1042108416',
      sourceId: 'qidian',
      mediaType: MediaType.novel,
      seriesTitle: '元始法则',
      itemTitle: '第1章',
      itemUrl: 'https://m.qidian.com/chapter/1042108416/1/',
      progressPercent: 85,
      lastOpenedAt: '2026-12-23T12:00:00Z',
    );

    final history = await db.listHistory();
    expect(history.length, equals(1));
    expect(history.first.progressPercent, equals(85));
    expect(history.first.displaySeriesTitle, equals('The Primordial Law'));

    final backup = await db.exportTrackedJson();
    expect(backup, contains('"reading_history"'));

    await db.clearHistory();
    expect(await db.listHistory(), isEmpty);

    await db.importTrackedJson(backup);
    final restored = await db.listHistory();
    expect(restored.length, equals(1));

    final prefs = (await db.loadSettings()).copyWith(
      autoCheckUpdatesOnLaunch: false,
      defaultNovelTheme: 'sepia',
      defaultNovelFontSize: 22.0,
      autoTranslateChinese: false,
      defaultComicMode: 'paged',
      autoPlayNextEpisode: false,
      fastLaunchAnimation: true,
    );
    await db.saveSettings(prefs);
    final loaded = await db.loadSettings();
    expect(loaded.autoCheckUpdatesOnLaunch, isFalse);
    expect(loaded.defaultNovelTheme, equals('sepia'));
    expect(loaded.defaultNovelFontSize, equals(22.0));
    expect(loaded.autoTranslateChinese, isFalse);
    expect(loaded.defaultComicMode, equals('paged'));
    expect(loaded.autoPlayNextEpisode, isFalse);
    expect(loaded.fastLaunchAnimation, isTrue);
  });
}
