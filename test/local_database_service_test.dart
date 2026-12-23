import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qidian_tracker_app/data/services/local_database_service.dart';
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
    tempDir = await Directory.systemTemp.createTemp('universal_tracker_db_test_');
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

  test('pre-seeds both default Qidian novels once and persists across reopen', () async {
    final initial = await db.listNovels();
    expect(initial.map((n) => n.bookId).toList(), equals(['1042108416', '1040765595']));
    expect(
      initial.map((n) => n.aliasEn).toList(),
      equals(['The Primordial Law', 'Night Without Borders']),
    );
    expect(initial.every((n) => n.providerType == ProviderType.qidian), isTrue);
    expect(await db.getDbVersion(), equals(2));

    await db.deleteNovel(initial.first.id);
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

  test('migrates legacy v1 SQLite database to v2 preserving Qidian data', () async {
    final v1Path = p.join(tempDir.path, 'legacy_v1.db');
    final raw = await databaseFactoryFfi.openDatabase(
      v1Path,
      options: OpenDatabaseOptions(
        version: 1,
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
              title_cn TEXT,
              author TEXT,
              cover_url TEXT,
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
          await d.insert('novels', {
            'book_id': '1042108416',
            'alias_en': 'The Primordial Law',
            'title_cn': '元始法则',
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
      overrideDbPath: v1Path,
      overrideFactory: databaseFactoryFfi,
    );
    await upgraded.init();
    expect(await upgraded.getDbVersion(), equals(2));

    final novels = await upgraded.listNovels();
    expect(novels.length, equals(1));
    expect(novels.first.bookId, equals('1042108416'));
    expect(novels.first.titleCn, equals('元始法则'));
    expect(novels.first.mediaType, equals(MediaType.novel));
    expect(novels.first.providerType, equals(ProviderType.qidian));
    expect(novels.first.sourceSiteName, equals('Qidian'));
    expect(novels.first.notificationsMuted, isFalse);
    expect(novels.first.sourceUrl, equals('https://m.qidian.com/book/1042108416/'));
    expect((await upgraded.listReleases()).length, equals(1));
    await upgraded.close();
  });

  test('deduplicates chapters by both (book_id, chapter_id) and (book_id, normalized_title)', () async {
    final novel = (await db.listNovels()).first;

    final first = await db.recordScrapeSuccess(
      novelId: novel.id,
      data: const ParsedNovelData(
        bookId: '1042108416',
        titleCn: '元始法则',
        author: '飞天鱼',
        coverUrl: 'https://bookcover.yuewen.com/qdbimg/349573/1042108416/600',
        latestChapterId: '948806798',
        latestChapterTitle: '第一千三百七十九章 黑暗帝符',
        latestChapterUrl: 'https://www.qidian.com/chapter/1042108416/948806798/',
        chapterCount: 1402,
        sourceUpdatedAt: '2026-12-23 03:25:16',
      ),
    );
    expect(first.release, isNotNull);
    expect(first.isBaseline, isTrue);

    final dupById = await db.recordScrapeSuccess(
      novelId: novel.id,
      data: const ParsedNovelData(
        bookId: '1042108416',
        latestChapterId: '948806798',
        latestChapterTitle: '第一千三百七十九章 黑暗帝符（修订）',
        latestChapterUrl: 'https://m.qidian.com/chapter/1042108416/948806798/',
      ),
    );
    expect(dupById.release, isNull);

    final dupByTitle = await db.recordScrapeSuccess(
      novelId: novel.id,
      data: const ParsedNovelData(
        bookId: '1042108416',
        latestChapterId: '999999999',
        latestChapterTitle: '第一千三百七十九章   黑暗帝符',
        latestChapterUrl: 'https://m.qidian.com/chapter/1042108416/999999999/',
      ),
    );
    expect(dupByTitle.release, isNull);

    final second = await db.recordScrapeSuccess(
      novelId: novel.id,
      data: const ParsedNovelData(
        bookId: '1042108416',
        latestChapterId: '948999999',
        latestChapterTitle: '第一千三百八十章 新篇章',
        latestChapterUrl: 'https://www.qidian.com/chapter/1042108416/948999999/',
        chapterCount: 1403,
      ),
    );
    expect(second.release, isNotNull);
    expect(second.isBaseline, isFalse);

    final updated = await db.updateReleaseStatus(
      second.release!.id,
      ReleaseStatus.completed,
    );
    expect(updated?.status, equals(ReleaseStatus.completed));
    expect((await db.listReleases(statusFilter: ReleaseStatus.pending)).length, equals(1));
    expect((await db.listReleases(statusFilter: ReleaseStatus.completed)).length, equals(1));
  });

  test('supports backup export/import merge, quiet hours, and per-series mute', () async {
    final added = await db.addNovel(
      urlOrId: 'https://anilist.co/anime/123456',
      aliasEn: 'Renegade Immortal',
      mediaTypeOverride: MediaType.donghua,
    );
    await db.updateNovel(added.id, notificationsMuted: true);
    final muted = await db.getNovel(added.id);
    expect(muted?.notificationsMuted, isTrue);

    final backup = await db.exportTrackedJson();

    // Import back into same DB -> all skipped as duplicates.
    final sameImport = await db.importTrackedJson(backup);
    expect(sameImport.importedCount, equals(0));
    expect(sameImport.skippedCount, equals(3));

    // Delete AniList entry and re-import -> merges cleanly without duplicating Qidian.
    await db.deleteNovel(added.id);
    final mergedImport = await db.importTrackedJson(backup);
    expect(mergedImport.importedCount, equals(1));
    expect(mergedImport.skippedCount, equals(2));

    // Quiet hours overnight span (23:00 -> 07:00)
    const settings = AppSettings(
      quietHoursEnabled: true,
      quietHoursStartHour: 23,
      quietHoursEndHour: 7,
    );
    expect(settings.isWithinQuietHours(DateTime(2026, 12, 23, 23, 30)), isTrue);
    expect(settings.isWithinQuietHours(DateTime(2026, 12, 24, 3, 0)), isTrue);
    expect(settings.isWithinQuietHours(DateTime(2026, 12, 24, 7, 0)), isFalse);
    expect(settings.isWithinQuietHours(DateTime(2026, 12, 24, 14, 0)), isFalse);
  });
}
