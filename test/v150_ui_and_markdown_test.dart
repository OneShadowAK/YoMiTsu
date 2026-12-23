import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:qidian_tracker_app/data/repositories/tracker_repository.dart';
import 'package:qidian_tracker_app/data/services/app_update_service.dart';
import 'package:qidian_tracker_app/data/services/local_database_service.dart';
import 'package:qidian_tracker_app/data/services/notification_service.dart';
import 'package:qidian_tracker_app/data/services/providers/universal_scraper_service.dart';
import 'package:qidian_tracker_app/domain/models/media_type.dart';
import 'package:qidian_tracker_app/ui/core/app_theme.dart';
import 'package:qidian_tracker_app/ui/core/formatted_markdown_view.dart';
import 'package:qidian_tracker_app/ui/features/tracker/view_models/tracker_view_model.dart';
import 'package:qidian_tracker_app/ui/features/tracker/views/history_tab.dart';
import 'package:qidian_tracker_app/ui/features/tracker/views/tracker_home_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _NoopNotifications extends NotificationService {}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('Markdown formatting', () {
    test('stripMarkdown removes #, *, _, backticks, and markdown link syntax', () {
      const raw =
          '## **Update** _v1.5.0_! See [`changelog`](https://github.com/OneShadowAK/YoMiTsu)';
      final stripped = stripMarkdown(raw);
      expect(stripped.contains('#'), isFalse);
      expect(stripped.contains('*'), isFalse);
      expect(stripped.contains('_'), isFalse);
      expect(stripped.contains('`'), isFalse);
      expect(stripped, contains('Update v1.5.0! See changelog'));
    });

    testWidgets(
      'FormattedMarkdownView renders headings and bullets without raw # or *',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: const Scaffold(
              body: FormattedMarkdownView(
                markdown: '### Features\n- **Fast** *reader* with `SQLite`',
              ),
            ),
          ),
        );
        expect(find.text('Features'), findsOneWidget);
        expect(find.text('SQLite'), findsOneWidget);
        expect(find.textContaining('###'), findsNothing);
        expect(find.textContaining('**'), findsNothing);
      },
    );
  });

  group('AppUpdateService cancellation & YoMiTsu asset matching', () {
    test('matches yomitsu-* release artifacts strictly by extension', () {
      final info = parseGitHubReleaseJson(
        jsonBody: '''
        {
          "tag_name": "v1.5.0",
          "body": "Notes",
          "html_url": "https://github.com/OneShadowAK/YoMiTsu/releases/tag/v1.5.0",
          "assets": [
            {"name": "yomitsu-android.apk", "browser_download_url": "https://github.com/OneShadowAK/YoMiTsu/releases/download/v1.5.0/yomitsu-android.apk"},
            {"name": "yomitsu-linux-x64.tar.gz", "browser_download_url": "https://github.com/OneShadowAK/YoMiTsu/releases/download/v1.5.0/yomitsu-linux-x64.tar.gz"}
          ]
        }''',
        currentVersion: '1.4.1',
        platform: UpdatePlatform.android,
      );
      expect(info.updateAvailable, isTrue);
      expect(info.downloadUrl, endsWith('yomitsu-android.apk'));
    });

    test('supports live download cancellation and cleans up partial files', () async {
      final tmp = await Directory.systemTemp.createTemp('yomitsu_cancel_test_');
      try {
        final ctrl = StreamController<List<int>>();
        final client = MockClient.streaming((req, bodyStream) async {
          return http.StreamedResponse(ctrl.stream, 200, contentLength: 100000);
        });
        final service = AppUpdateService(client: client);
        final states = <UpdateDownloadState>[];

        final fut = service.downloadUpdateAsset(
          const AppUpdateInfo(
            currentVersion: '1.4.1',
            latestVersion: '1.5.0',
            tagName: 'v1.5.0',
            releaseNotes: 'test',
            downloadUrl: 'https://example.com/yomitsu-android.apk',
            releasePageUrl: 'https://example.com',
            updateAvailable: true,
          ),
          targetDirectory: tmp,
          onProgress: (p) => states.add(p.state),
        );

        ctrl.add(List<int>.filled(2048, 1));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        service.cancelActiveDownload();
        ctrl.add(List<int>.filled(2048, 2));
        await ctrl.close();

        final result = await fut;
        expect(result.state, equals(UpdateDownloadState.cancelled));
        expect(Directory('${tmp.path}/yomitsu_update').existsSync(), isFalse);
      } finally {
        await tmp.delete(recursive: true);
      }
    });
  });

  group('Mobile header & 3-mode HistoryTab widget tests', () {
    testWidgets(
      'YoMiTsu header displays full title without overflow on 360dp phone width',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final tmp = Directory.systemTemp.createTempSync('yomitsu_hdr_test_');
        final db = LocalDatabaseService(
          overrideDbPath: p.join(tmp.path, 'hdr.db'),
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
          await db.setMetaValue('onboarding_completed', '1');
          await db.setMetaValue('last_seen_app_version', vm.appVersion);
          await db.setMetaValue('auto_check_updates_on_launch', '0');
          await vm.initialize();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: TrackerHomePage(viewModel: vm),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        final titleFinder = find.text('YoMiTsu');
        expect(titleFinder, findsOneWidget);
        final titleWidget = tester.widget<Text>(titleFinder);
        expect(titleWidget.overflow, equals(TextOverflow.visible));
        expect(titleWidget.softWrap, isFalse);
        expect(find.text('ヨミツ'), findsOneWidget);
        expect(find.text('Check All'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.runAsync(() async {
          await repo.dispose();
          await tmp.delete(recursive: true);
        });
      },
    );

    testWidgets(
      'HistoryTab switches cleanly across Cards, Grid, and Compact modes',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final tmp = Directory.systemTemp.createTempSync('yomitsu_hist_test_');
        final db = LocalDatabaseService(
          overrideDbPath: p.join(tmp.path, 'hist.db'),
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
          await db.upsertHistoryEntry(
            seriesKey: 'test:1',
            sourceId: 'qidian',
            mediaType: MediaType.novel,
            seriesTitle: 'The Primordial Law',
            itemTitle: 'Chapter 120: Awakening',
            itemUrl: 'https://m.qidian.com/book/1042108416/120',
            progressPercent: 64.0,
          );
          await vm.initialize();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(body: HistoryTab(viewModel: vm)),
          ),
        );
        await tester.pump();

        // Default Cards mode shows Read button & 64% progress.
        expect(find.text('Cards'), findsOneWidget);
        expect(find.text('Grid'), findsOneWidget);
        expect(find.text('Compact'), findsOneWidget);
        expect(find.text('Read'), findsOneWidget);
        expect(find.text('64%'), findsOneWidget);

        // Switch to Grid mode.
        await tester.tap(find.text('Grid'));
        await tester.pump();
        expect(find.byType(GridView), findsOneWidget);
        expect(find.text('Novel • 64%'), findsOneWidget);

        // Switch to Compact mode.
        await tester.tap(find.text('Compact'));
        await tester.pump();
        expect(find.byType(GridView), findsNothing);
        expect(find.text('64%'), findsOneWidget);

        await tester.runAsync(() async {
          await repo.dispose();
          await tmp.delete(recursive: true);
        });
      },
    );
  });
}
