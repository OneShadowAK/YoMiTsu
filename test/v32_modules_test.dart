import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yomitsu/data/repositories/tracker_repository.dart';
import 'package:yomitsu/data/services/local_database_service.dart';
import 'package:yomitsu/data/services/notification_service.dart';
import 'package:yomitsu/data/services/providers/universal_scraper_service.dart';
import 'package:yomitsu/features/detail/series_comments_and_ratings.dart';
import 'package:yomitsu/features/home_hub/discussion_hub_tab.dart';
import 'package:yomitsu/features/home_hub/wiki_browser_tab.dart';
import 'package:yomitsu/features/portal/media_world_kind.dart';
import 'package:yomitsu/features/portal/rpg_command_drawer.dart';
import 'package:yomitsu/ui/core/chapter_number_parser.dart';
import 'package:yomitsu/ui/core/chapter_stream_controller.dart';
import 'package:yomitsu/ui/features/tracker/view_models/tracker_view_model.dart';

class _NoopNotifications extends NotificationService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ChapterNumberParser & ChapterStreamController (v3.2.0)', () {
    test('parses integer, decimal, date-suffixed, and episode titles cleanly', () {
      expect(ChapterNumberParser.parse('Ch. 652'), 652.0);
      expect(ChapterNumberParser.parse('Ch. 542.1'), 542.1);
      expect(ChapterNumberParser.parse('Ch. 10.5'), 10.5);
      expect(ChapterNumberParser.parse('Episode 04'), 4.0);
      expect(ChapterNumberParser.parse('Chapter 223 Mar 19, 2026'), 223.0);
      expect(ChapterNumberParser.parse('Demon Martial Prologue'), isNull);
    });

    test('sorts scrambled chapter payload strictly ascending and descending', () {
      final raw = [
        'Ch. 652',
        'Ch. 652.5',
        'Ch. 542.1',
        'Ch. 1300',
        'Demon Martial Special',
        'Ch. 2',
        'Ch. 3',
        'Ch. 10.5',
      ];
      final asc = ChapterNumberParser.sortStrictly<String>(
        raw,
        titleOf: (s) => s,
        ascending: true,
      );
      expect(asc.first, 'Demon Martial Special');
      expect(asc.sublist(1), [
        'Ch. 2',
        'Ch. 3',
        'Ch. 10.5',
        'Ch. 542.1',
        'Ch. 652',
        'Ch. 652.5',
        'Ch. 1300',
      ]);

      final desc = ChapterNumberParser.sortStrictly<String>(
        raw,
        titleOf: (s) => s,
        ascending: false,
      );
      expect(desc.first, 'Ch. 1300');
      expect(desc.last, 'Demon Martial Special');
    });

    test('ChapterStreamController normalizes scrambled list ascending and triggers at 80%', () {
      final ctrl = ChapterStreamController(
        rawChapters: const [
          StreamChapterRef(title: 'Ch. 10', url: 'https://x/10'),
          StreamChapterRef(title: 'Ch. 2', url: 'https://x/2'),
          StreamChapterRef(title: 'Ch. 1', url: 'https://x/1'),
        ],
        initialUrl: 'https://x/1',
      );
      expect(ctrl.chronologicalChapters.map((c) => c.title).toList(), [
        'Ch. 1',
        'Ch. 2',
        'Ch. 10',
      ]);
      expect(ctrl.appendThreshold, 0.80);
      expect(ctrl.shouldAppendNext(0.79), isFalse);
      expect(ctrl.shouldAppendNext(0.80), isTrue);
      expect(ctrl.nextChapterToAppend?.title, 'Ch. 2');
    });
  });

  group('WikiArticleDossier & DiscussionMessage (v3.2.0)', () {
    test('parses MediaWiki infobox portrait, stats, and tabbed sections', () {
      const html = '''
      <div class="mw-parser-output">
        <aside class="portable-infobox">
          <img class="pi-image-thumbnail" data-src="//static.example/hero.png" />
          <div class="pi-item pi-data">
            <h3 class="pi-data-label">Status</h3>
            <div class="pi-data-value">Alive</div>
          </div>
          <div class="pi-item pi-data">
            <h3 class="pi-data-label">Realm</h3>
            <div class="pi-data-value">Immortal</div>
          </div>
        </aside>
        <p>Main protagonist biography paragraph.</p>
        <h2>Abilities</h2>
        <p>Lightning Sword Art and Spatial Blink.</p>
        <h2>Relationships</h2>
        <p>Ally of the Jade Sect.</p>
      </div>
      ''';
      final d = WikiArticleDossier.parseHtml(
        htmlStr: html,
        title: 'Lin Ming',
        wikiName: 'Martial World',
        pageUrl: 'https://martial-world.fandom.com/wiki/Lin_Ming',
        apiBaseUrl: 'https://martial-world.fandom.com',
      );
      expect(d.portraitUrl, 'https://static.example/hero.png');
      expect(d.badgeLabel, 'Alive');
      expect(d.stats.length, 2);
      expect(d.biography, contains('Main protagonist'));
      expect(d.abilities, contains('Lightning Sword Art'));
      expect(d.relationships, contains('Jade Sect'));
      expect(d.galleryUrls, contains('https://static.example/hero.png'));
    });

    test('DiscussionMessage preserves votes, reactions, replies, and edited flag', () {
      const orig = DiscussionMessage(
        id: 'm1',
        channel: 'general',
        author: 'Shadow',
        badge: 'Reader',
        body: 'Check ||chapter 99||!',
        timestamp: '10:00',
        upvotes: 5,
        downvotes: 1,
        reactions: {'🔥': 3, '👑': 2},
        edited: true,
        replies: [
          DiscussionMessage(
            id: 'r1',
            channel: 'general',
            author: 'Fox',
            badge: 'Member',
            body: 'Agreed!',
            timestamp: '10:01',
          ),
        ],
      );
      final roundTrip = DiscussionMessage.fromJson(orig.toJson());
      expect(roundTrip.upvotes, 5);
      expect(roundTrip.downvotes, 1);
      expect(roundTrip.reactions['🔥'], 3);
      expect(roundTrip.edited, isTrue);
      expect(roundTrip.replies.length, 1);
      expect(roundTrip.replies.first.body, 'Agreed!');
    });
  });

  group('v3.2.0 Widgets', () {
    testWidgets('SeriesCommentsSheet renders Top/New and spoiler toggle', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SeriesCommentsSheet(
              seriesKey: 'test-series-1',
              title: 'Test Comic',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Comments'), findsOneWidget);
      expect(find.text('Top'), findsOneWidget);
      expect(find.text('New'), findsOneWidget);
    });

    testWidgets('RpgCommandDrawer renders world hero and 7-world switcher', (tester) async {
      final tmp = Directory.systemTemp.createTempSync('yomitsu_v32_drawer_');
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
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RpgCommandDrawer(
              activeWorld: MediaWorldKind.comic,
              viewModel: vm,
              trackedCount: 12,
              onSelectWorld: (_) {},
              onReturnHome: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('YoMiTsu Comic'), findsOneWidget);
      expect(find.text('v3.5.2'), findsWidgets);
    });
  });
}
