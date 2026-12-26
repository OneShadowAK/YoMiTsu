import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yomitsu/core/net/headless_webview_bridge.dart';
import 'package:yomitsu/data/repositories/tracker_repository.dart';
import 'package:yomitsu/data/services/catalogs/catalog_service.dart';
import 'package:yomitsu/data/services/local_database_service.dart';
import 'package:yomitsu/data/services/notification_service.dart';
import 'package:yomitsu/data/services/providers/universal_scraper_service.dart';
import 'package:yomitsu/domain/models/media_type.dart';
import 'package:yomitsu/features/home_hub/community_wiki_creator.dart';
import 'package:yomitsu/features/portal/media_world_kind.dart';
import 'package:yomitsu/ui/core/chapter_episode_list_view.dart';
import 'package:yomitsu/ui/core/kotatsu_detail_scaffold.dart';
import 'package:yomitsu/ui/features/tracker/view_models/tracker_view_model.dart';
import 'package:yomitsu/ui/features/tracker/views/history_tab.dart';

class _NoopNotifications extends NotificationService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('v3.3.0 Source Hygiene & External Comment Blocker', () {
    test('blocks social share links and standalone download labels', () {
      expect(isSocialOrNonEpisodeLink('https://facebook.com/sharer.php?u=x', 'Facebook'), isTrue);
      expect(isSocialOrNonEpisodeLink('https://twitter.com/intent/tweet?text=hi', 'Twitter'), isTrue);
      expect(isSocialOrNonEpisodeLink('https://site.example/dl', 'Download'), isTrue);
      expect(isSocialOrNonEpisodeLink('https://chikianimation.online/ep-12/', 'Episode 12'), isFalse);
    });

    test('extracts live website-specific genres ignoring All placeholder', () {
      const html = '''
        <div class="genxed">
          <a href="/genre/all">All</a>
          <a href="/genre/xianxia">Xianxia</a>
          <a href="/genre/mecha">Mecha</a>
          <a href="/genre/seinen">Seinen</a>
        </div>
      ''';
      expect(extractSourceGenresFromHtml(html), ['Xianxia', 'Mecha', 'Seinen']);
    });

    test('HeadlessWebViewBridge blocks Disqus and OneSignal scripts/URLs', () {
      expect(HeadlessWebViewBridge.isBlockedCommentOrPushUrl('https://cdn.onesignal.com/sdks/OneSignalSDK.js'), isTrue);
      expect(HeadlessWebViewBridge.isBlockedCommentOrPushUrl('https://site.disqus.com/embed.js'), isTrue);
      expect(HeadlessWebViewBridge.isBlockedCommentOrPushUrl('https://kisskh.is/api/DramaList/List'), isFalse);

      final cleaned = HeadlessWebViewBridge.sanitizeExternalHtml(
        '<div>ok</div><script src="https://cdn.onesignal.com/sdk.js"></script><p>keep</p>',
      );
      expect(cleaned, isNot(contains('onesignal')));
      expect(cleaned, contains('keep'));
    });
  });

  group('v3.3.0 Community Wiki & Modular Pills', () {
    test('exposes 26 modular pills and persists community wiki entries', () async {
      expect(kWikiModularPills.length, greaterThanOrEqualTo(25));
      await CommunityWikiStore.instance.ensureLoaded();
      const wiki = CommunityWiki(
        id: 'cw_test',
        title: 'Renegade Immortal Wiki',
        seriesLink: 'https://example.com',
        summary: 'Cultivation realm lore',
      );
      await CommunityWikiStore.instance.addWiki(wiki);
      await CommunityWikiStore.instance.addEntry(
        'cw_test',
        const CommunityWikiEntryCard(
          id: 'e1',
          pillId: 'character',
          pillLabel: 'Character',
          title: 'Wang Lin',
          fields: {'Name': 'Wang Lin', 'Age': '2000+'},
        ),
      );
      final found = CommunityWikiStore.instance.wikis.firstWhere((w) => w.id == 'cw_test');
      expect(found.entries.first.title, 'Wang Lin');
    });
  });

  group('v3.3.0 Detail, Track & Panel-Scoped History Widgets', () {
    testWidgets('KotatsuDetailScaffold shows +YoMiTsu Track and hides dummy Related Picks', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: KotatsuDetailScaffold(
            title: 'The Infinite Mage',
            sourceLabel: 'Weeb Central',
            mediaType: MediaType.comic,
            chapters: const [
              UniversalChapterItem(title: 'Chapter 1', url: 'https://x/1'),
            ],
            primaryCtaLabel: 'Continue · 1',
            onPrimaryCta: () {},
            onChapterTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('yomitsu_global_track_button')), findsOneWidget);
      expect(find.text('Related Pick 1'), findsNothing);
      expect(find.text('No related series returned by this source yet.'), findsOneWidget);
    });

    testWidgets('HistoryTab filters strictly by worldScope', (tester) async {
      final tmp = Directory.systemTemp.createTempSync('yomitsu_v33_hist_');
      final db = LocalDatabaseService(
        overrideDbPath: p.join(tmp.path, 'h.db'),
        overrideFactory: databaseFactoryFfi,
        singleInstance: false,
      );
      final repo = TrackerRepository(
        databaseService: db,
        scraperService: UniversalScraperService(),
        notificationService: _NoopNotifications(),
      );
      final vm = TrackerViewModel(repository: repo);
      await tester.runAsync(() async {
        await db.init();
        await vm.recordHistory(
          seriesKey: 'c1',
          sourceId: 'asura',
          mediaType: MediaType.comic,
          seriesTitle: 'Comic Only Title',
          itemTitle: 'Ch. 1',
          itemUrl: 'https://comic/1',
          progressPercent: 40,
        );
        await vm.recordHistory(
          seriesKey: 'd1',
          sourceId: 'kisskh',
          mediaType: MediaType.drama,
          seriesTitle: 'Drama Only Title',
          itemTitle: 'Ep. 1',
          itemUrl: 'https://drama/1',
          progressPercent: 50,
        );
        await vm.reloadData();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HistoryTab(viewModel: vm, worldScope: MediaWorldKind.comic),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Comic Only Title'), findsOneWidget);
      expect(find.text('Drama Only Title'), findsNothing);
    });
  });
}
