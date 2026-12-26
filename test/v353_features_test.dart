import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yomitsu/data/services/app_update_service.dart';
import 'package:yomitsu/data/services/local_database_service.dart';
import 'package:yomitsu/domain/models/media_type.dart';
import 'package:yomitsu/features/updates/app_update_controller.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('v3.5.3 History Deduplication (SQLite v6)', () {
    test('upserting 5 chapters of the same series produces strictly 1 card (latest)', () async {
      final db = LocalDatabaseService(
        overrideDbPath: inMemoryDatabasePath,
        overrideFactory: databaseFactoryFfi,
        singleInstance: false,
      );
      await db.init();
      expect(await db.getDbVersion(), 6);

      for (final (ch, pct, ts) in const [
        ('Chapter 1', 7.0, '2026-12-26T01:00:00Z'),
        ('Chapter 2', 53.0, '2026-12-26T02:00:00Z'),
        ('Chapter 4', 45.0, '2026-12-26T03:00:00Z'),
        ('Chapter 5', 13.0, '2026-12-26T04:00:00Z'),
        ('Chapter 8', 100.0, '2026-12-26T05:00:00Z'),
      ]) {
        await db.upsertHistoryEntry(
          seriesKey: 'the-challenger',
          sourceId: 'asurascans',
          mediaType: MediaType.comic,
          seriesTitle: 'The Challenger',
          itemTitle: ch,
          itemUrl: 'https://asuracomic.net/ch/$ch',
          progressPercent: pct,
          lastOpenedAt: ts,
        );
      }

      final rows = await db.listHistory();
      expect(rows.length, 1);
      expect(rows.first.seriesTitle, 'The Challenger');
      expect(rows.first.itemTitle, 'Chapter 8');
      expect(rows.first.progressPercent, 100.0);
      await db.close();
    });
  });

  group('v3.5.3 HeaderUpdateButton & AppUpdateController', () {
    tearDown(() => AppUpdateController.instance.setUpdateForTesting(null));

    testWidgets('hides when up-to-date and shows badge when update available', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: HeaderUpdateButton())),
      );
      expect(find.byKey(const Key('header_update_available_btn')), findsNothing);

      AppUpdateController.instance.setUpdateForTesting(
        const AppUpdateInfo(
          currentVersion: '3.5.2',
          latestVersion: '3.5.3',
          tagName: 'v3.5.3',
          releaseNotes: 'Fixes',
          downloadUrl: 'https://example.com/yomitsu.apk',
          releasePageUrl: 'https://example.com',
          updateAvailable: true,
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('header_update_available_btn')), findsOneWidget);
    });
  });

  group('v3.5.3 Architecture & Workflow Integrity', () {
    test('locales_config.xml, AndroidManifest & MainActivity native locale picker exist', () {
      expect(File('android/app/src/main/res/xml/locales_config.xml').existsSync(), isTrue);
      expect(
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
        contains('android:localeConfig="@xml/locales_config"'),
      );
      expect(
        File('android/app/src/main/kotlin/com/qidiantracker/qidian_tracker_app/MainActivity.kt').readAsStringSync(),
        contains('ACTION_APP_LOCALE_SETTINGS'),
      );
    });

    test('custom Discussion servers stay isolated and 12h health workflow is scheduled', () {
      final disc = File('lib/features/home_hub/discussion_hub_tab.dart').readAsStringSync();
      expect(disc, contains("if (_activeServerId == 'yomitsu')"));

      final wf = File('.github/workflows/source-health-12h.yml').readAsStringSync();
      expect(wf, contains("cron: '0 */12 * * *'"));
      expect(wf, contains('scripts/report_source_health.py'));
    });

    test('default seed novels auto-track The Primordial Law & Night Without Borders', () {
      final db = File('lib/data/services/local_database_service.dart').readAsStringSync();
      expect(db, contains('1042108416'));
      expect(db, contains('The Primordial Law'));
      expect(db, contains('1040765595'));
      expect(db, contains('Night Without Borders'));
    });
  });
}
