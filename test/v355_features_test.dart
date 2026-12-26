import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomitsu/core/config/github_config.dart';
import 'package:yomitsu/core/widgets/illustrated_pill.dart';
import 'package:yomitsu/domain/models/media_type.dart';
import 'package:yomitsu/features/auth/social_auth_service.dart';
import 'package:yomitsu/features/detail/series_comments_and_ratings.dart';
import 'package:yomitsu/ui/core/chapter_episode_list_view.dart';
import 'package:yomitsu/ui/core/chapter_list_isolate.dart';
import 'package:yomitsu/ui/core/kotatsu_detail_scaffold.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('v3.5.5 OAuth PKCE & Telegram Invite Sync', () {
    test('generatePkcePair creates valid RFC 7636 S256 verifier and challenge', () {
      final pair = SocialAuthService.generatePkcePair();
      expect(pair.verifier.length, greaterThanOrEqualTo(43));
      expect(pair.challenge.contains('='), isFalse);
      expect(pair.challenge, isNot(equals(pair.verifier)));
    });

    test('handleCallbackUri surfaces provider error diagnostics', () async {
      final res = await SocialAuthService.instance.handleCallbackUri(
        Uri.parse('yomitsu://auth/callback?error=access_denied&error_description=User+denied'),
      );
      expect(res, isNotNull);
      expect(res!.ok, isFalse);
      expect(res.error, contains('User denied'));
    });

    test('GitHubConfig uses rotated Telegram invite link', () {
      expect(GitHubConfig.telegramCommunityUrl, 'https://t.me/+QL-ESawMITQ0M2I1');
      final readme = File('README.md').readAsStringSync();
      expect(readme, contains('https://t.me/+QL-ESawMITQ0M2I1'));
      expect(readme, isNot(contains('ayCxpz7ovjQ0NWRl')));
    });
  });

  group('v3.5.5 Infinite Nested Reply Threads (A -> B -> C -> D)', () {
    testWidgets('SeriesCommentsSheet renders nested reply buttons, @Parent pill & collapse', (tester) async {
      SharedPreferences.setMockInitialValues({
        'v32_comments_test_series':
            '[{"id":"a","author":"Alice","body":"Root note","created_at":"Now","likes":1,"dislikes":0,"is_spoiler":false,"replies":[{"id":"b","author":"Bob","body":"First reply","created_at":"Now","parent_id":"a","reply_to_author":"Alice","parent_quote":"Root note","likes":0,"dislikes":0,"is_spoiler":false,"replies":[{"id":"c","author":"Carol","body":"Deep reply","created_at":"Now","parent_id":"b","reply_to_author":"Bob","parent_quote":"First reply","likes":0,"dislikes":0,"is_spoiler":false,"replies":[]}]}]}]',
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(
            body: SeriesCommentsSheet(
              seriesKey: 'test_series',
              title: 'Nested Test',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Root note'), findsOneWidget);
      expect(find.text('First reply'), findsOneWidget);
      expect(find.text('Deep reply'), findsOneWidget);
      // Every level has a Reply button (A, B, C -> 3 buttons).
      expect(find.text('Reply'), findsNWidgets(3));
      expect(find.textContaining('@Alice'), findsOneWidget);
      expect(find.textContaining('@Bob'), findsOneWidget);

      // Collapse root replies and verify count.
      await tester.tap(find.text('Hide replies').first);
      await tester.pumpAndSettle();
      expect(find.text('Deep reply'), findsNothing);
      expect(find.text('View 2 replies'), findsOneWidget);
    });
  });

  group('v3.5.5 Kotatsu Detail Metadata, Duration & Draggable Sheet', () {
    testWidgets('renders full metadata with estimated duration and expandable sheet', (tester) async {
      final chapters = List.generate(
        171,
        (i) => UniversalChapterItem(
          title: 'Chapter ${i + 1}',
          url: 'https://example.com/ch/${i + 1}',
          isCompleted: i < 21,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: KotatsuDetailScaffold(
            title: 'Level Up Test',
            sourceLabel: 'AsuraComic',
            mediaType: MediaType.comic,
            chapters: chapters,
            genres: const ['Action', 'Adventure', 'Fantasy'],
            onChapterTap: (_) {},
            onPrimaryCta: () {},
            primaryCtaLabel: 'Continue • 21',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Author'), findsOneWidget);
      expect(find.text('State'), findsOneWidget);
      expect(find.text('Ongoing'), findsOneWidget);
      expect(find.text('Chapter 21 of 171 (14 h 15 m)'), findsOneWidget);
      expect(find.text('12%'), findsOneWidget);

      // Expand floating sheet via single tap on chevron button.
      await tester.tap(find.byKey(const Key('expand_floating_chapters_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detail_sheet_sort_toggle')), findsOneWidget);
      expect(find.byKey(const Key('detail_sheet_search_field')), findsOneWidget);
    });
  });

  group('v3.5.5 Isolate Helpers & Illustrated Pills', () {
    test('prepareChapterListAsync handles >150 chapters with dedup & sort', () async {
      final titles = List.generate(220, (i) => 'Chapter ${220 - i}');
      final urls = List.generate(220, (i) => 'https://example.com/${220 - i}');
      // Add duplicate URL
      titles.add('Chapter 5');
      urls.add('https://example.com/5');
      final res = await prepareChapterListAsync(
        ChapterIsolateRequest(
          titles: titles,
          urls: urls,
          completedUrls: const ['https://example.com/1', 'https://example.com/2'],
          query: '',
          ascending: true,
        ),
      );
      expect(res.orderedIndices.length, 220);
      expect(titles[res.orderedIndices.first], 'Chapter 1');
      expect(titles[res.orderedIndices.last], 'Chapter 220');
      expect(res.readUrlSet.contains('https://example.com/2'), isTrue);
    });

    test('parseSubtitlesAsync parses SRT cues cleanly', () async {
      const srt = '''
1
00:00:01,000 --> 00:00:03,500
Dao Heart Steady

2
00:00:04,000 --> 00:00:06,250
Breakthrough incoming!
''';
      final cues = await parseSubtitlesAsync(srt);
      expect(cues.length, 2);
      expect(cues.first.startMs, 1000);
      expect(cues.first.endMs, 3500);
      expect(cues.last.text, 'Breakthrough incoming!');
    });

    testWidgets('IllustratedPill & IllustratedSortBar render active states', (tester) async {
      var selectedSort = 'latest';
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, setSt) => Column(
                children: [
                  IllustratedSortBar<String>(
                    options: const [
                      IllustratedSortOption(value: 'popular', label: 'Popular'),
                      IllustratedSortOption(value: 'latest', label: 'Latest'),
                      IllustratedSortOption(value: 'oldest', label: 'Oldest'),
                    ],
                    selected: selectedSort,
                    onChanged: (v) => setSt(() => selectedSort = v),
                  ),
                  const IllustratedPill(label: 'All', selected: true),
                  const IllustratedPill(label: 'Action'),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.tap(find.text('Oldest'));
      await tester.pump();
      expect(selectedSort, 'oldest');
      expect(find.byIcon(Icons.auto_awesome_rounded), findsOneWidget);
      expect(find.byIcon(Icons.flash_on_rounded), findsOneWidget);
    });
  });
}
