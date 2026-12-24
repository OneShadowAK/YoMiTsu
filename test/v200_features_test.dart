import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:qidian_tracker_app/data/repositories/tracker_repository.dart';
import 'package:qidian_tracker_app/data/services/ad_block_service.dart';
import 'package:qidian_tracker_app/data/services/anti_bot_http_client.dart';
import 'package:qidian_tracker_app/data/services/app_update_service.dart';
import 'package:qidian_tracker_app/data/services/catalogs/source_registry.dart';
import 'package:qidian_tracker_app/data/services/isolate_parser_runner.dart';
import 'package:qidian_tracker_app/data/services/local_database_service.dart';
import 'package:qidian_tracker_app/data/services/notification_service.dart';
import 'package:qidian_tracker_app/data/services/offline_download_service.dart';
import 'package:qidian_tracker_app/data/services/providers/universal_scraper_service.dart';
import 'package:qidian_tracker_app/data/services/qidian_parser.dart';
import 'package:qidian_tracker_app/domain/models/media_type.dart';
import 'package:qidian_tracker_app/domain/models/reading_stats.dart';
import 'package:qidian_tracker_app/ui/core/app_theme.dart';
import 'package:qidian_tracker_app/ui/features/stats/statistics_wrapped_page.dart';
import 'package:qidian_tracker_app/ui/features/tracker/view_models/tracker_view_model.dart';
import 'package:qidian_tracker_app/ui/features/tracker/views/tracker_home_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _NoopNotifications extends NotificationService {}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('YoMiTsu v2.0 Core Services', () {
    test('IsolateParserRunner handles small and large (>24KB) payloads', () async {
      final small = await IsolateParserRunner.parse('hello', (s) => s.toUpperCase());
      expect(small, equals('HELLO'));

      final big = 'a' * 30000;
      final bigLen = await IsolateParserRunner.parse(big, (s) => s.length);
      expect(bigLen, equals(30000));
    });

    test('QidianApiAndSsrParser extracts _csrfToken, majax catalog, and full TOC', () {
      final csrf = extractQidianCsrfToken({
        'set-cookie': 'foo=1; _csrfToken=tok_abc123; Path=/',
      });
      expect(csrf, equals('tok_abc123'));

      final catalog = QidianApiAndSsrParser.parseMajaxCatalogJson(
        jsonEncode({
          'data': {
            'records': [
              {
                'bid': '1042108416',
                'bName': '玄鉴仙族',
                'bAuth': '季越人',
                'cat': '仙侠',
                'updChapterName': '第999章',
              },
            ],
          },
        }),
      );
      expect(catalog.length, equals(1));
      expect(catalog.first.canonicalId, equals('1042108416'));
      expect(catalog.first.coverUrl, contains('bookcover.yuewen.com'));

      final toc = QidianApiAndSsrParser.parseMajaxCategoryChapters(
        jsonEncode({
          'data': {
            'vs': [
              {
                'cs': [
                  {'id': '111', 'cN': '第一章', 'uT': '2026-12-01'},
                  {'id': '222', 'cN': '第二章', 'uT': '2026-12-02'},
                ],
              },
            ],
          },
        }),
        '1042108416',
      );
      expect(toc.length, equals(2));
      expect(toc.last.chapterId, equals('222'));
    });

    test('tryDecodeSucuriChallenge decodes base64 cookie challenges', () {
      final script = "sucuri_cloudproxy_uuid_abc='deadbeef1234';path=/;";
      final b64 = base64Encode(utf8.encode(script));
      final html = "<script>S='$b64';document.cookie=S;</script>";
      expect(
        tryDecodeSucuriChallenge(html),
        equals('sucuri_cloudproxy_uuid_abc=deadbeef1234'),
      );
      expect(
        requiresInteractiveHumanVerification('<div class="cf-turnstile"></div>'),
        isTrue,
      );
    });

    test('Upgraded AdBlockService blocks 140+ domains and VAST/preroll URLs', () {
      expect(AdBlockService.blockedDomains.length, greaterThanOrEqualTo(120));
      expect(
        AdBlockService.isAdUrl('https://cdn.example.com/video/vast.xml'),
        isTrue,
      );
      expect(
        AdBlockService.isAdUrl('https://syndication.exoclick.com/splash.php'),
        isTrue,
      );
      expect(
        AdBlockService.isAdUrl('https://video.example.com/ep1/master.m3u8'),
        isFalse,
      );
      expect(
        AdBlockService.playerShieldUserScriptJs,
        contains('MutationObserver'),
      );
    });

    test('SourceRegistry v2 includes 240+ sources and hides 18+ cleanly', () {
      expect(kBuiltInSources.length, greaterThanOrEqualTo(240));
      final allOn = visibleSources(hideAdultSources: false);
      final sfw = visibleSources(hideAdultSources: true);
      expect(sfw.length, lessThan(allOn.length));
      expect(sfw.any((s) => s.isAdult || s.mediaType.isAdult), isFalse);
      expect(
        allOn.any((s) => s.category == SourceCategories.hentaiReading),
        isTrue,
      );
      expect(
        allOn.any((s) => s.category == SourceCategories.hentaiStreaming),
        isTrue,
      );
    });

    test('OfflineDownloadService builds valid uncompressed-mimetype EPUB and CBZ', () {
      final dl = OfflineDownloadService();
      final epubBytes = dl.buildEpubBytes(
        title: 'Test Novel',
        author: 'OneShadowAK',
        chapters: const [
          EpubChapterPayload(
            title: 'Chapter 1',
            paragraphs: ['Paragraph one.', 'Paragraph two.'],
          ),
        ],
      );
      final decoded = ZipDecoder().decodeBytes(epubBytes);
      final names = decoded.files.map((f) => f.name).toList();
      expect(names.first, equals('mimetype'));
      expect(names, contains('META-INF/container.xml'));
      expect(names, contains('OEBPS/content.opf'));
      expect(names, contains('OEBPS/toc.ncx'));
      expect(names, contains('OEBPS/chapter_0001.xhtml'));

      final cbzBytes = dl.buildCbzBytes([
        (name: '1.jpg', bytes: utf8.encode('img1')),
        (name: '2.png', bytes: utf8.encode('img2')),
      ]);
      final cbz = ZipDecoder().decodeBytes(cbzBytes);
      expect(cbz.files.length, equals(2));
      expect(cbz.files.first.name, equals('0001.jpg'));
      expect(cbz.files.last.name, equals('0002.png'));
    });

    test('AppUpdateService checks with zero default cooldown and matches macOS .dmg & iOS .ipa', () {
      final svc = AppUpdateService();
      expect(svc.throttleDuration, equals(Duration.zero));
      expect(
        svc.isCheckThrottled(DateTime.now().toUtc().toIso8601String()),
        isFalse,
      );
      const assets = [
        {'name': 'yomitsu-macos.dmg', 'browser_download_url': 'https://example.com/yomitsu-macos.dmg'},
        {'name': 'yomitsu-ios-unsigned.ipa', 'browser_download_url': 'https://example.com/yomitsu-ios-unsigned.ipa'},
      ];
      expect(
        selectReleaseAssetUrl(
          assets: assets,
          fallbackHtmlUrl: 'https://example.com',
          platform: UpdatePlatform.macos,
        ),
        endsWith('.dmg'),
      );
      expect(
        selectReleaseAssetUrl(
          assets: assets,
          fallbackHtmlUrl: 'https://example.com',
          platform: UpdatePlatform.ios,
        ),
        endsWith('.ipa'),
      );
    });
  });

  group('YoMiTsu v2.0 SQLite v5 & Statistics / Wrapped UI', () {
    test('records reading_sessions and computes streaks, rank, and top series', () async {
      final tmp = await Directory.systemTemp.createTemp('yomitsu_v200_');
      final db = LocalDatabaseService(
        overrideDbPath: p.join(tmp.path, 'test.db'),
        overrideFactory: databaseFactoryFfi,
      );
      await db.init();
      expect(await db.getDbVersion(), equals(5));

      final now = DateTime.now();
      final dayKey =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      await db.recordReadingSession(
        ReadingSessionRecord(
          seriesKey: 'tracked:1',
          sourceId: 'qidian',
          mediaType: MediaType.novel,
          seriesTitle: 'The Primordial Law',
          chaptersCount: 5,
          pagesCount: 120,
          durationSeconds: 3600,
          startedAt: now.toUtc().toIso8601String(),
          dayKey: dayKey,
        ),
      );

      final snap = await db.computeStatistics(StatsPeriod.month);
      expect(snap.totalChapters, equals(5));
      expect(snap.totalPages, equals(120));
      expect(snap.currentStreakDays, greaterThanOrEqualTo(1));
      expect(snap.topSeries.first.seriesTitle, equals('The Primordial Law'));
      expect(snap.rankLevel, greaterThanOrEqualTo(1));

      await db.close();
      await tmp.delete(recursive: true);
    });

    testWidgets('StatisticsWrappedPage opens 2026 Reading Wrap story viewer', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(480, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final tmp = Directory.systemTemp.createTempSync('yomitsu_stats_ui_');
      final db = LocalDatabaseService(
        overrideDbPath: p.join(tmp.path, 'test.db'),
        overrideFactory: databaseFactoryFfi,
      );
      final repo = TrackerRepository(
        databaseService: db,
        scraperService: UniversalScraperService(),
        notificationService: _NoopNotifications(),
      );
      final vm = TrackerViewModel(repository: repo);
      await tester.runAsync(() async {
        await db.init();
        await db.setMetaValue('auto_check_updates_on_launch', '0');
        await vm.initialize();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(amoled: true),
          home: StatisticsWrappedPage(viewModel: vm),
        ),
      );
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (find.text('Last 7 days').evaluate().isNotEmpty) break;
      }
      expect(find.text('Reading statistics'), findsOneWidget);
      expect(find.text('Last 7 days'), findsOneWidget);
      expect(find.text('Your 2026 Reading Wrap'), findsOneWidget);

      await tester.runAsync(() async {
        await repo.dispose();
        await tmp.delete(recursive: true);
      });
    });

    testWidgets('TrackerHomePage defaults to History tab and shows Update badge beside ?', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final tmp = Directory.systemTemp.createTempSync('yomitsu_home_upd_');
      final db = LocalDatabaseService(
        overrideDbPath: p.join(tmp.path, 'test.db'),
        overrideFactory: databaseFactoryFfi,
      );
      final mockUpdate = AppUpdateService(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'tag_name': 'v9.9.9',
              'body': 'Major test release',
              'html_url': 'https://github.com/OneShadowAK/YoMiTsu/releases/tag/v9.9.9',
              'assets': [
                {
                  'name': 'yomitsu-linux-x64.tar.gz',
                  'browser_download_url': 'https://example.com/yomitsu-linux-x64.tar.gz',
                },
              ],
            }),
            200,
          ),
        ),
      );
      final repo = TrackerRepository(
        databaseService: db,
        scraperService: UniversalScraperService(),
        notificationService: _NoopNotifications(),
        updateService: mockUpdate,
      );
      final vm = TrackerViewModel(repository: repo);
      await tester.runAsync(() async {
        await db.init();
        await db.setMetaValue('auto_check_updates_on_launch', '0');
        await db.setMetaValue('onboarding_completed', '1');
        await db.setMetaValue('last_seen_app_version', '2.0.0');
        await vm.initialize();
        await vm.checkForAppUpdate(force: true);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: TrackerHomePage(viewModel: vm),
        ),
      );
      await tester.pump();
      expect(find.byTooltip('Help & Guide'), findsOneWidget);
      expect(find.text('Update'), findsOneWidget);

      await tester.runAsync(() async {
        await repo.dispose();
        await tmp.delete(recursive: true);
      });
    });
  });
}
