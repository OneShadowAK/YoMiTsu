import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:qidian_tracker_app/data/repositories/tracker_repository.dart';
import 'package:qidian_tracker_app/data/services/ad_block_service.dart';
import 'package:qidian_tracker_app/data/services/anti_bot_http_client.dart';
import 'package:qidian_tracker_app/data/services/app_update_service.dart';
import 'package:qidian_tracker_app/data/services/catalogs/catalog_service.dart';
import 'package:qidian_tracker_app/data/services/catalogs/source_registry.dart';
import 'package:qidian_tracker_app/data/services/local_database_service.dart';
import 'package:qidian_tracker_app/data/services/notification_service.dart';
import 'package:qidian_tracker_app/data/services/parsers/verified_parsers.dart';
import 'package:qidian_tracker_app/data/services/providers/anilist_provider.dart';
import 'package:qidian_tracker_app/data/services/providers/universal_scraper_service.dart';
import 'package:qidian_tracker_app/domain/models/media_type.dart';
import 'package:qidian_tracker_app/ui/core/app_theme.dart';
import 'package:qidian_tracker_app/ui/core/chapter_episode_list_view.dart';
import 'package:qidian_tracker_app/ui/core/kotatsu_detail_scaffold.dart';
import 'package:qidian_tracker_app/ui/features/tracker/view_models/tracker_view_model.dart';
import 'package:qidian_tracker_app/ui/features/tracker/views/comic_reader_page.dart';
import 'package:qidian_tracker_app/ui/features/tracker/views/episode_player_page.dart';
import 'package:qidian_tracker_app/ui/features/tracker/views/history_tab.dart';
import 'package:qidian_tracker_app/ui/features/tracker/views/novel_reader_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _NoopNotifications extends NotificationService {}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('AdBlockService (3-Layer Video Ad Blocker)', () {
    test('blocks known ad/pop-under domains and off-host redirects while allowing embed host', () {
      expect(AdBlockService.isAdUrl('https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js'), isTrue);
      expect(AdBlockService.isAdUrl('https://sub.popads.net/popunder'), isTrue);
      expect(AdBlockService.isAdUrl('https://www.dailymotion.com/embed/video/x9abc'), isFalse);

      expect(
        AdBlockService.shouldAllowNavigation(
          targetUrl: 'https://www.dailymotion.com/embed/video/x9abc',
          allowedHost: 'dailymotion.com',
        ),
        isTrue,
      );
      expect(
        AdBlockService.shouldAllowNavigation(
          targetUrl: 'https://evil-popunder.example/redirect',
          allowedHost: 'dailymotion.com',
        ),
        isFalse,
      );
      expect(
        AdBlockService.shouldAllowNavigation(
          targetUrl: 'https://cdn.stream.test/ep1/master.m3u8',
          allowedHost: 'dailymotion.com',
        ),
        isTrue,
      );
      expect(AdBlockService.playerShieldUserScriptJs, contains('window'));
      expect(AdBlockService.playerShieldUserScriptJs, contains('beforeunload'));
      expect(AdBlockService.playerShieldUserScriptJs, contains('disable your adblocker'));
    });
  });

  group('AntiBotHttpClient', () {
    test('persists verified cookies/UA per domain and detects Cloudflare challenges', () async {
      SharedPreferences.setMockInitialValues({});
      final client = AntiBotHttpClient();
      await client.saveVerifiedSession(
        urlOrDomain: 'https://www.royalroad.com/fictions/best-rated',
        cookieHeader: 'cf_clearance=abc123; session=xyz',
        userAgent: 'CustomVerifiedUA/131',
      );
      final headers = client.buildHeaders('https://royalroad.com/fiction/21220/');
      expect(headers['Cookie'], contains('cf_clearance=abc123'));
      expect(headers['User-Agent'], equals('CustomVerifiedUA/131'));
      expect(headers['Sec-CH-UA'], contains('Chromium'));

      expect(
        isCloudflareChallengeResponse(
          statusCode: 403,
          body: '<title>Just a moment...</title>',
          headers: const {'cf-mitigated': 'challenge'},
        ),
        isTrue,
      );
      expect(
        isCloudflareChallengeResponse(
          statusCode: 200,
          body: '<html><body>Normal catalog page</body></html>',
        ),
        isFalse,
      );
    });
  });

  group('Fixed sources & v1.6.0 parsers', () {
    test('AnimeXin & DonghuaStream use fixed ?page={p} pagination URLs', () {
      expect(findSourceById('animexin')?.browseUrl, contains('?page={p}'));
      expect(findSourceById('donghuastream')?.browseUrl, contains('?page={p}'));
      expect(kBuiltInSources.length, greaterThanOrEqualTo(240));
    });

    test('Wuxia.click extracts CDN covers from __NEXT_DATA__ and skips blur-2xl backdrop', () {
      final html = '''
        <script id="__NEXT_DATA__" type="application/json">
        ${jsonEncode({
          'props': {
            'pageProps': {
              'novels': [
                {
                  'slug': 'my-vampire-system',
                  'title': 'My Vampire System',
                  'coverUrl': 'https://cdn.wuxiaworld.eu/covers/v1/8046cbb1a2ccfb58-480.webp',
                  'chapterCount': 2545,
                },
              ],
            },
          },
        })}
        </script>
      ''';
      final items = parseWuxiaClickCatalogHtml(html, 'https://wuxia.click/');
      expect(items.length, equals(1));
      expect(items.first.title, equals('My Vampire System'));
      expect(items.first.coverUrl, contains('cdn.wuxiaworld.eu'));
    });

    test('AniList searchCatalogPaged sends valid variables and parses hasNextPage', () async {
      final mockClient = MockClient((req) async {
        final payload = jsonDecode(req.body) as Map<String, Object?>;
        final vars = payload['variables'] as Map<String, Object?>;
        expect(vars['country'], equals('CN'));
        expect(vars['page'], equals(2));
        return http.Response(
          jsonEncode({
            'data': {
              'Page': {
                'pageInfo': {'hasNextPage': true},
                'media': [
                  {
                    'id': 126403,
                    'type': 'ANIME',
                    'countryOfOrigin': 'CN',
                    'status': 'RELEASING',
                    'title': {'english': 'Link Click', 'romaji': 'Shiguang Dailiren'},
                    'coverImage': {'large': 'https://s4.anilist.co/lc.jpg'},
                    'episodes': 11,
                  },
                ],
              },
            },
          }),
          200,
        );
      });
      final provider = AniListProvider(client: mockClient);
      final res = await provider.searchCatalogPaged(donghuaOnly: true, page: 2);
      expect(res.hasNextPage, isTrue);
      expect(res.entries.single.title, equals('Link Click'));
      expect(res.entries.single.mediaType, equals(MediaType.donghua));
    });

    test('macOS prefers .dmg asset and updater script mounts hdiutil', () {
      final info = parseGitHubReleaseJson(
        jsonBody: jsonEncode({
          'tag_name': 'v1.6.0',
          'body': 'Notes',
          'html_url': 'https://github.com/OneShadowAK/YoMiTsu/releases/tag/v1.6.0',
          'assets': [
            {
              'name': 'yomitsu-macos.dmg',
              'browser_download_url':
                  'https://github.com/OneShadowAK/YoMiTsu/releases/download/v1.6.0/yomitsu-macos.dmg',
            },
          ],
        }),
        currentVersion: '1.5.0',
        platform: UpdatePlatform.macos,
      );
      expect(info.downloadUrl, endsWith('yomitsu-macos.dmg'));

      final script = buildDesktopUpdaterScript(
        platform: UpdatePlatform.macos,
        currentPid: 42,
        stagingDir: '/tmp/yomitsu-macos.dmg',
        installDir: '/Applications/YoMiTsu.app',
        executablePath: '/Applications/YoMiTsu.app/Contents/MacOS/YoMiTsu',
        isMacDmg: true,
      );
      expect(script, contains('hdiutil attach'));
      expect(script, contains('xattr -cr'));
    });

    test('altstore-source.json exists and matches YoMiTsu bundle ID', () {
      final f = File('altstore-source.json');
      expect(f.existsSync(), isTrue);
      final j = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
      final apps = j['apps'] as List<Object?>;
      final app = apps.first as Map<String, Object?>;
      expect(app['bundleIdentifier'], equals('com.qidiantracker.qidianTrackerApp'));
    });
  });

  group('v1.6.0 Widget Tests', () {
    testWidgets('ChapterEpisodeListView toggles Asc/Desc and List/Grid/Icon modes', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final items = const [
        UniversalChapterItem(title: 'Chapter 3', url: 'https://a/3'),
        UniversalChapterItem(title: 'Chapter 2', url: 'https://a/2'),
        UniversalChapterItem(title: 'Chapter 1', url: 'https://a/1'),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ChapterEpisodeListView(
                items: items,
                mediaType: MediaType.comic,
                onItemTap: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Desc'), findsOneWidget);
      await tester.tap(find.text('Desc'));
      await tester.pump();
      expect(find.text('Asc'), findsOneWidget);

      await tester.tap(find.byTooltip('Grid'));
      await tester.pump();
      expect(find.text('Ch. 1'), findsOneWidget);

      await tester.tap(find.byTooltip('Icon'));
      await tester.pump();
      expect(find.byType(GridView), findsOneWidget);
    });

    testWidgets('KotatsuDetailScaffold renders metadata card, split CTA, and genres', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: KotatsuDetailScaffold(
            title: 'The Regressed Mercenary',
            sourceLabel: 'AsuraScans',
            mediaType: MediaType.comic,
            author: 'Gold Haeng',
            statusText: 'Ongoing',
            rating: 4.8,
            description: 'Ghislain Perdium started a great war to avenge his family.',
            genres: const ['Fantasy', 'Action'],
            chapters: const [
              UniversalChapterItem(title: 'Chapter 1', url: 'https://x/1'),
            ],
            primaryCtaLabel: 'Continue · 1',
            onPrimaryCta: () {},
            onChapterTap: (_) {},
          ),
        ),
      );
      await tester.pump();
      expect(find.text('The Regressed Mercenary'), findsOneWidget);
      expect(find.text('Favourite this'), findsOneWidget);
      expect(find.text('4.8'), findsOneWidget);
      expect(find.text('AsuraScans'), findsOneWidget);
      expect(find.text('Continue · 1'), findsOneWidget);
    });

    testWidgets('EpisodePlayerPage renders compact Server Dropdown and AdBlock shield', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final tmp = Directory.systemTemp.createTempSync('yomitsu_player_test_');
      final db = LocalDatabaseService(
        overrideDbPath: p.join(tmp.path, 'p.db'),
        overrideFactory: databaseFactoryFfi,
      );
      final mockCatalog = CatalogService(
        client: MockClient((req) async {
          final dm = base64Encode(utf8.encode('<iframe src="https://dailymotion.com/embed/video/x1"></iframe>'));
          final ok = base64Encode(utf8.encode('<iframe src="https://ok.ru/videoembed/2"></iframe>'));
          return http.Response(
            '<select class="mirror"><option value="$dm">Dailymotion AX</option><option value="$ok">Ok.ru</option></select>',
            200,
          );
        }),
      );
      final repo = TrackerRepository(
        databaseService: db,
        scraperService: UniversalScraperService(),
        notificationService: _NoopNotifications(),
        catalogService: mockCatalog,
      );
      final vm = TrackerViewModel(repository: repo);
      await tester.runAsync(() async {
        await db.init();
        await db.setMetaValue('auto_check_updates_on_launch', '0');
        await vm.initialize();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: EpisodePlayerPage(
            viewModel: vm,
            seriesKey: 'ax:1',
            sourceId: 'animexin',
            mediaType: MediaType.donghua,
            seriesTitle: 'Renegade Immortal',
            initialTitle: 'Episode 47',
            initialUrl: 'https://animexin.dev/ep-47/',
            episodes: const [
              ViewerChapterItem(title: 'Episode 47', url: 'https://animexin.dev/ep-47/'),
            ],
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(DropdownButtonFormField<int>), findsOneWidget);
      expect(find.byIcon(Icons.shield), findsOneWidget);

      await tester.runAsync(() async {
        await repo.dispose();
        await tmp.delete(recursive: true);
      });
    });

    testWidgets('ComicReaderPage and NovelReaderPage open Kotatsu reading settings sheets', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final tmp = Directory.systemTemp.createTempSync('yomitsu_readers_test_');
      final db = LocalDatabaseService(
        overrideDbPath: p.join(tmp.path, 'r.db'),
        overrideFactory: databaseFactoryFfi,
      );
      final mockCatalog = CatalogService(
        client: MockClient((req) async => http.Response('<html><body><div class="chapter-content"><p>${'Story paragraph. ' * 20}</p></div></body></html>', 200)),
      );
      final repo = TrackerRepository(
        databaseService: db,
        scraperService: UniversalScraperService(),
        notificationService: _NoopNotifications(),
        catalogService: mockCatalog,
      );
      final vm = TrackerViewModel(repository: repo);
      await tester.runAsync(() async {
        await db.init();
        await db.setMetaValue('auto_check_updates_on_launch', '0');
        await vm.initialize();
      });

      // Comic Reading Settings sheet
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: ComicReaderPage(
            viewModel: vm,
            seriesKey: 'c:1',
            sourceId: 'asurascans',
            seriesTitle: 'Test Comic',
            initialTitle: 'Chapter 1',
            initialUrl: 'https://example.com/c1',
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump();
      await tester.tap(find.byTooltip('Comic reading settings'));
      await tester.pumpAndSettle();
      expect(find.text('Read mode'), findsOneWidget);
      expect(find.text('Webtoon'), findsOneWidget);
      expect(find.text('Color correction'), findsOneWidget);

      // Novel Reading Settings sheet (mount fresh Navigator via UniqueKey)
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.dark(),
          home: NovelReaderPage(
            viewModel: vm,
            seriesKey: 'n:1',
            sourceId: 'qidian',
            seriesTitle: 'Test Novel',
            initialTitle: 'Chapter 1',
            initialUrl: 'https://example.com/n1',
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump();
      await tester.tap(find.text('Aa'));
      await tester.pumpAndSettle();
      expect(find.text('Follow app'), findsOneWidget);
      expect(find.text('First-line indent'), findsOneWidget);
      expect(find.text('Seamless next chapter'), findsOneWidget);

      await tester.runAsync(() async {
        await repo.dispose();
        await tmp.delete(recursive: true);
      });
    });
  });
}
