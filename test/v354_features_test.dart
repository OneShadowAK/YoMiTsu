import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomitsu/domain/models/media_type.dart';
import 'package:yomitsu/domain/models/scrape_result.dart';
import 'package:yomitsu/features/auth/social_auth_service.dart';
import 'package:yomitsu/features/comic_reader/kotatsu_reader_widgets.dart';
import 'package:yomitsu/features/comic_reader/reader_temp_cache_manager.dart';
import 'package:yomitsu/features/updates/updates_page.dart';
import 'package:yomitsu/ui/core/kotatsu_detail_scaffold.dart';
import 'package:yomitsu/ui/core/chapter_episode_list_view.dart';
import 'package:yomitsu/ui/features/tracker/views/history_tab.dart';
import 'package:yomitsu/ui/features/tracker/views/series_detail_page.dart';
import 'package:yomitsu/ui/features/tracker/view_models/tracker_view_model.dart';
import 'package:yomitsu/data/repositories/tracker_repository.dart';
import 'package:yomitsu/data/services/app_update_service.dart';
import 'package:yomitsu/data/services/local_database_service.dart';
import 'package:yomitsu/data/services/notification_service.dart';
import 'package:yomitsu/data/services/providers/universal_scraper_service.dart';
import 'package:yomitsu/data/services/translation_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<(TrackerViewModel, LocalDatabaseService)> _makeSeededVm() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final db = LocalDatabaseService(
    overrideDbPath: inMemoryDatabasePath,
    singleInstance: false,
  );
  final repo = TrackerRepository(
    databaseService: db,
    scraperService: UniversalScraperService(),
    notificationService: NotificationService(),
    updateService: AppUpdateService(),
    translationService: TranslationService(),
  );
  final vm = TrackerViewModel(repository: repo);
  await vm.initialize();
  return (vm, db);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('v3.5.4 ReaderTempCacheManager', () {
    test('streams bytes, hits disk cache, compresses read pages, and purges on dispose', () async {
      final tmp = await Directory.systemTemp.createTemp('yomitsu_cache_test_');
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      });

      // Build a large noisy synthetic PNG (>200 KB) so compression triggers.
      final rng = Random(42);
      final image = img.Image(width: 1200, height: 800);
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          image.setPixelRgb(
            x,
            y,
            ((x * 13 + y * 7) ^ rng.nextInt(32)) & 255,
            ((x * 5 + y * 17) ^ rng.nextInt(32)) & 255,
            ((x * 19 + y * 11) ^ rng.nextInt(32)) & 255,
          );
        }
      }
      final pngBytes = img.encodePng(image);

      final client = MockClient((req) async {
        return http.Response.bytes(
          pngBytes,
          200,
          headers: {'content-type': 'image/png', 'content-length': '${pngBytes.length}'},
        );
      });

      final mgr = ReaderTempCacheManager(
        sessionId: 'unit_sess_1',
        baseDirOverride: tmp,
        httpClient: client,
      );

      final seenProgress = <double?>[];
      final r1 = await mgr.fetchPage(
        url: 'https://cdn.example.com/ch1/page1.png',
        onProgress: seenProgress.add,
      );
      expect(r1.ok, isTrue);
      expect(r1.fromCache, isFalse);
      expect(seenProgress.last, 1.0);
      final beforeSize = await mgr.sessionDiskBytes();
      expect(beforeSize, greaterThan(40000));

      final r2 = await mgr.fetchPage(url: 'https://cdn.example.com/ch1/page1.png');
      expect(r2.ok, isTrue);
      expect(r2.fromCache, isTrue);

      final didCompress = await mgr.compressReadPage('https://cdn.example.com/ch1/page1.png');
      expect(didCompress, isTrue);
      final afterSize = await mgr.sessionDiskBytes();
      expect(afterSize, lessThan(beforeSize));

      final sessionDir = Directory(p.join(tmp.path, ReaderTempCacheManager.cacheRootFolderName, 'unit_sess_1'));
      expect(await sessionDir.exists(), isTrue);

      await mgr.dispose();
      expect(await sessionDir.exists(), isFalse);
    });

    test('returns clean Network error and trace on HTTP 500', () async {
      final tmp = await Directory.systemTemp.createTemp('yomitsu_cache_err_');
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      });
      final client = MockClient((_) async => http.Response('boom', 500));
      final mgr = ReaderTempCacheManager(baseDirOverride: tmp, httpClient: client);
      final res = await mgr.fetchPage(url: 'https://cdn.example.com/fail.jpg');
      expect(res.ok, isFalse);
      expect(res.errorMessage, 'Network error');
      expect(res.errorDetails, contains('HTTP 500'));
      await mgr.dispose();
    });
  });

  group('v3.5.4 Kotatsu Reader HUD & Status Widgets', () {
    testWidgets('ReaderInfoBar renders chapter, page, percent, battery, and time', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderInfoBar(
              chapterNumber: 21,
              chaptersTotal: 171,
              currentPage: 3,
              totalPages: 13,
              overallPercent: 12,
              batteryLevelOverride: 72,
              nowOverride: DateTime(2026, 12, 26, 13, 11),
            ),
          ),
        ),
      );
      expect(find.textContaining('Ch. 21/171 Pg. 3/13  12%'), findsOneWidget);
      expect(find.text('72%'), findsOneWidget);
      expect(find.text('1:11 pm'), findsOneWidget);
    });

    testWidgets('KotatsuLoadingPill shows Loading... then percentage', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: KotatsuLoadingPill(progress: null)));
      expect(find.text('Loading...'), findsOneWidget);
      await tester.pumpWidget(const MaterialApp(home: KotatsuLoadingPill(progress: 0.43)));
      expect(find.text('43%'), findsOneWidget);
    });

    testWidgets('KotatsuNetworkErrorCard exposes Try again and expandable Details', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: KotatsuNetworkErrorCard(
              details: 'SocketException: Connection timed out',
              onRetry: () => retried = true,
            ),
          ),
        ),
      );
      expect(find.text('Network error'), findsOneWidget);
      expect(find.text('SocketException: Connection timed out'), findsNothing);
      await tester.tap(find.text('Details'));
      await tester.pump();
      expect(find.text('SocketException: Connection timed out'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      expect(retried, isTrue);
    });
  });

  group('v3.5.4 Floating-Only Sheet & Detail-First Navigation', () {
    testWidgets('KotatsuDetailScaffold removes Pending check and duplicate inline grid', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: KotatsuDetailScaffold(
            title: 'Solo Test Series',
            sourceLabel: 'TestSource',
            mediaType: MediaType.comic,
            chapters: const [
              UniversalChapterItem(title: 'Chapter 1', url: 'https://example.com/1'),
              UniversalChapterItem(title: 'Chapter 2', url: 'https://example.com/2'),
            ],
            onChapterTap: (_) {},
            onPrimaryCta: () {},
            primaryCtaLabel: 'Continue • Ch. 1',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pending check'), findsNothing);
      expect(find.text('Chapter 0 of 2 (10 m)'), findsOneWidget);
      expect(find.byType(ChapterEpisodeListView), findsNothing);
      expect(find.byKey(const Key('floating_chapter_sheet_chip')), findsOneWidget);
      expect(find.text('Continue • Ch. 1'), findsOneWidget);
    });

    testWidgets('HistoryTab tap opens SeriesDetailPage instead of jumping into reader', (tester) async {
      final (vm, db) = (await tester.runAsync(_makeSeededVm))!;
      final seeded = vm.novels.first;
      await tester.runAsync(() async {
        await db.recordScrapeSuccess(
          novelId: seeded.id,
          data: ParsedNovelData(
            bookId: seeded.bookId,
            titleCn: seeded.displayName,
            latestChapterTitle: 'Chapter 7',
            latestChapterId: '7',
            latestChapterUrl: '${seeded.pageUrl}7',
            recentChapters: [
              RecentChapterItem(
                title: 'Chapter 7',
                chapterId: '7',
                url: '${seeded.pageUrl}7',
              ),
            ],
          ),
        );
        await vm.recordHistory(
          seriesKey: seeded.bookId,
          sourceId: 'qidian',
          mediaType: seeded.mediaType,
          seriesTitle: seeded.displayName,
          seriesUrl: seeded.pageUrl,
          itemTitle: 'Chapter 7',
          itemUrl: '${seeded.pageUrl}7',
          progressPercent: 60,
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(body: HistoryTab(viewModel: vm)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Details').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(SeriesDetailPage), findsOneWidget);
      vm.dispose();
    });
  });

  group('v3.5.4 UpdatesPage Deduplication & NEW Badge', () {
    testWidgets('collapses multiple drops per title into one card with NEW badge', (tester) async {
      final (vm, db) = (await tester.runAsync(_makeSeededVm))!;
      final novel = vm.novels.first;
      await tester.runAsync(() async {
        await db.recordScrapeSuccess(
          novelId: novel.id,
          data: ParsedNovelData(
            bookId: novel.bookId,
            titleCn: 'Test Novel',
            latestChapterTitle: 'Chapter 118',
            latestChapterId: '118',
            latestChapterUrl: '${novel.pageUrl}118',
            recentChapters: [
              RecentChapterItem(
                title: 'Chapter 117',
                chapterId: '117',
                url: '${novel.pageUrl}117',
              ),
              RecentChapterItem(
                title: 'Chapter 118',
                chapterId: '118',
                url: '${novel.pageUrl}118',
              ),
            ],
          ),
        );
        await vm.reloadData();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(body: UpdatesPage(viewModel: vm)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(Key('updates_series_card_${novel.id}')), findsOneWidget);
      expect(find.byKey(Key('updates_new_badge_${novel.id}')), findsOneWidget);
      expect(find.textContaining('Latest: Chapter 118'), findsOneWidget);
      await tester.tap(find.byKey(Key('updates_series_card_${novel.id}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(SeriesDetailPage), findsOneWidget);
      vm.dispose();
    });
  });

  group('v3.5.4 SocialAuthService Discord-Style Profile Persistence', () {
    test('persists display name, handle, bio, and presence status cleanly', () async {
      final auth = SocialAuthService.instance;
      await auth.ensureLoaded();
      final updated = await auth.updateLocalProfile(
        displayName: 'ShadowReader',
        handle: '@shadow_ak',
        bio: 'Reading cultivation novels & manhwa!',
        presence: UserPresenceStatus.dnd,
      );
      expect(updated.displayName, 'ShadowReader');
      expect(updated.handle, '@shadow_ak');
      expect(updated.bio, 'Reading cultivation novels & manhwa!');
      expect(updated.presence, UserPresenceStatus.dnd);
      await auth.setFluxerServerUrl('https://discussion.yomitsu.app');
      expect(auth.fluxerServerUrl, 'https://discussion.yomitsu.app');
    });
  });
}
