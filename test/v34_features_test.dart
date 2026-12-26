import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomitsu/data/services/parsers/verified_parsers.dart';
import 'package:yomitsu/features/auth/social_auth_service.dart';
import 'package:yomitsu/features/home_hub/discussion_hub_tab.dart';
import 'package:yomitsu/features/yomitsu_tracker/yomitsu_tracker_page.dart';
import 'package:yomitsu/ui/core/yomitsu_toast.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('v3.4.0 Donghua Video Mirror Extractors', () {
    test('extracts DonghuaNation inline Dailymotion JSON config', () {
      const html = '''
      <script>
      {"ok":true,"provider":"dailymotion","preferred_quality":"default","video_id":"k4yxs1oZSA5ZNtNN4PM","player_id":"x1j18a"}
      </script>
      <iframe src="about:blank"></iframe>
      ''';
      final servers = decodeAnimeStreamMirrors(html, 'https://donghuanation.com/watch/test-ep-1');
      expect(servers, isNotEmpty);
      expect(
        servers.any((s) => s.url == 'https://geo.dailymotion.com/player/x1j18a.html?video=k4yxs1oZSA5ZNtNN4PM'),
        isTrue,
      );
    });

    test('extracts WowTopix data-embed/data-server and MyDonghua defaultEmbed', () {
      const wtHtml = '''
      <a href="javascript:;" data-server="Dailymotion" data-embed="PGlmcmFtZSBzcmM9Imh0dHBzOi8vd3d3LmRhaWx5bW90aW9uLmNvbS9lbWJlZC92aWRlby9rNkZwVjR2dHJwOXI0NXplTVFTIj48L2lmcmFtZT4="></a>
      ''';
      final wtServers = decodeAnimeStreamMirrors(wtHtml, 'https://wowtopix.com/test-ep-1');
      expect(wtServers, isNotEmpty);
      expect(wtServers.first.url, contains('dailymotion.com/embed/video/'));

      const mdHtml = r'''
      <script>
      const defaultEmbed = "<iframe width=\"100%\" src=\"https:\/\/animetimer.com\/embed\/sword-coming\" frameborder=\"0\"></iframe>";
      </script>
      ''';
      final mdServers = decodeAnimeStreamMirrors(mdHtml, 'https://mydonghua.com/watch/test');
      expect(mdServers, isNotEmpty);
      expect(mdServers.first.url, 'https://animetimer.com/embed/sword-coming');
    });
  });

  group('v3.4.0 SocialAuthService', () {
    test('persists Discord/Google/Telegram profiles and signs out', () async {
      final auth = SocialAuthService.instance;
      await auth.signOut();

      final tg = await auth.signInWithTelegram(username: '@shadow_reader');
      expect(tg.ok, isTrue);
      expect(auth.profile?.provider, SocialAuthProvider.telegram);
      expect(auth.profile?.handle, '@shadow_reader');

      final dc = await auth.signInWithDiscord(fallbackUsername: 'knightak');
      expect(dc.ok, isTrue);
      expect(auth.profile?.provider, SocialAuthProvider.discord);

      await auth.signOut();
      expect(auth.isSignedIn, isFalse);
    });
  });

  group('v3.4.0 UI Components', () {
    testWidgets('YoMiTsuToast displays dark rounded toast card and dismisses', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => YoMiTsuToast.show(
                  ctx,
                  'Added to YoMiTsu Tracker',
                  subtitle: 'Release alerts enabled',
                  kind: YoMiTsuToastKind.tracker,
                ),
                child: const Text('Trigger'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Trigger'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Added to YoMiTsu Tracker'), findsOneWidget);
      expect(find.text('Release alerts enabled'), findsOneWidget);
      YoMiTsuToast.dismiss();
      await tester.pumpAndSettle();
    });

    testWidgets('DiscussionHubTab shows Discord composer + expandable tray', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: DiscussionHubTab())));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('general'), findsOneWidget);
      expect(find.text('9 Online'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Photos'), findsOneWidget);
      expect(find.text('Poll'), findsOneWidget);
      expect(find.text('Thread'), findsOneWidget);
      expect(find.text('@Series'), findsOneWidget);
      expect(find.text('Files'), findsOneWidget);
    });

    testWidgets('YoMiTsuTrackerPage uses Portal top bar & hamburger drawer', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: YoMiTsuTrackerPage(onOpenPortal: () {}),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('YoMiTsu'), findsOneWidget);
      expect(find.byKey(const Key('tracker_hamburger_menu')), findsOneWidget);
      expect(find.text('Ch/Ep Logged'), findsOneWidget);
      expect(find.text('Mean Score'), findsOneWidget);

      await tester.tap(find.byKey(const Key('tracker_hamburger_menu')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Sync All Platforms'), findsOneWidget);
      expect(find.text('TRACKER SOURCES (7)'), findsOneWidget);
      expect(find.text('← Back to Portal'), findsOneWidget);
    });
  });
}
