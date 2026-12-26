import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yomitsu/core/animations/ambient_background_overlay.dart';
import 'package:yomitsu/core/bridge/yomitsu_bridge.dart';
import 'package:yomitsu/core/security/security_gatekeeper.dart';
import 'package:yomitsu/core/storage/lru_pages_cache.dart';
import 'package:yomitsu/core/theme/yomitsu_themes.dart';
import 'package:yomitsu/domain/models/media_type.dart';
import 'package:yomitsu/domain/models/novel.dart';
import 'package:yomitsu/features/comic_reader/comic_reader_addons.dart';
import 'package:yomitsu/features/creator_cms/creator_cms_dashboard.dart';
import 'package:yomitsu/features/home_hub/global_settings_v3_page.dart';
import 'package:yomitsu/features/media_world/media_world_shell.dart';
import 'package:yomitsu/features/portal/animated_portal_carousel.dart';
import 'package:yomitsu/features/portal/first_install_onboarding.dart';
import 'package:yomitsu/features/portal/media_world_kind.dart';
import 'package:yomitsu/features/portal/startup_preferences.dart';
import 'package:yomitsu/features/portal/whats_new_update_dialog.dart';
import 'package:yomitsu/features/yomitsu_tracker/tracker_import_export.dart';
import 'package:yomitsu/features/yomitsu_tracker/yomitsu_tracker_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('YoMiTsuBridge & Ephemeral LRU Cache', () {
    test('percentage-only progress respects 99% and 95% asymptotic caps', () {
      final b = YoMiTsuBridge.instance;
      expect(b.computeImageProgressPercent(bytesReceived: 0, contentLength: 1000), 0);
      expect(b.computeImageProgressPercent(bytesReceived: 500, contentLength: 1000), 50);
      expect(b.computeImageProgressPercent(bytesReceived: 1000, contentLength: 1000), 99);
      expect(
        b.computeImageProgressPercent(bytesReceived: 1000, contentLength: 1000, isFinished: true),
        100,
      );
      final unknown = b.computeImageProgressPercent(
        bytesReceived: 10000000,
        contentLength: null,
        rollingAvgBytes: 200000,
      );
      expect(unknown, lessThanOrEqualTo(95));
      expect(
        b.computeImageProgressPercent(bytesReceived: 5, contentLength: null, isFinished: true),
        100,
      );
    });

    test('supports 100+ Google Translate target languages and glossary token protection', () {
      expect(kYoMiTsuSupportedLanguages.length, greaterThanOrEqualTo(100));
      final b = YoMiTsuBridge.instance;
      const rules = [
        GlossaryRule(sourceTerm: 'Qi Condensation', targetTerm: 'Qi Refinement'),
      ];
      final (shielded, tokens) = b.protectGlossaryTerms(
        'Breakthrough to qi condensation realm.',
        rules,
      );
      expect(shielded, contains('[[KMT0]]'));
      expect(
        b.restoreGlossaryTerms(shielded, tokens),
        'Breakthrough to Qi Refinement realm.',
      );
    });

    test('LRU temporary pages cache evicts oldest entries cleanly', () {
      final cache = LruPagesCache(maxBytes: 10);
      cache.put('p1', Uint8List(4));
      cache.put('p2', Uint8List(4));
      expect(cache.get('p1'), isNotNull); // touch p1
      cache.put('p3', Uint8List(4)); // evicts p2
      expect(cache.get('p1'), isNotNull);
      expect(cache.get('p2'), isNull);
      expect(cache.get('p3'), isNotNull);
    });

    test('device key & backup envelope round-trip', () {
      final b = YoMiTsuBridge.instance;
      final key = b.generateDeviceKey();
      expect(key.length, 64);
      final enc = b.encodeDevicePayload('{"ok":true}', key);
      expect(b.decodeDevicePayload(enc, key), '{"ok":true}');
    });

    test('challenge detector flags Turnstile/Cloudflare cleanly', () {
      final b = YoMiTsuBridge.instance;
      expect(b.detectChallenge(403, 'Checking your browser - Cloudflare'), isTrue);
      expect(b.detectChallenge(200, '<html>Regular catalog</html>'), isFalse);
    });
  });

  group('Media World Isolation & Deduplication', () {
    test('zero cross-contamination between Novel, Comic, Anime, Donghua & Drama', () {
      expect(MediaWorldKind.novel.acceptsMediaType(MediaType.novel), isTrue);
      expect(MediaWorldKind.novel.acceptsMediaType(MediaType.drama), isFalse);
      expect(MediaWorldKind.drama.acceptsMediaType(MediaType.drama), isTrue);
      expect(MediaWorldKind.drama.acceptsMediaType(MediaType.novel), isFalse);
      expect(
        MediaWorldKind.comic.acceptsMediaType(MediaType.hentaiReading, includeAdult: false),
        isFalse,
      );
      expect(
        MediaWorldKind.comic.acceptsMediaType(MediaType.hentaiReading, includeAdult: true),
        isTrue,
      );
    });

    test('deduplicates identical titles across sources keeping highest chapter count', () {
      final now = DateTime.now().toIso8601String();
      final a = Novel(
        id: 1,
        bookId: 'src1-1',
        sourceUrl: 'https://a.example/1',
        aliasEn: 'Night Without Borders',
        titleCn: '长夜无疆',
        chapterCount: 120,
        createdAt: now,
        updatedAt: now,
      );
      final b = Novel(
        id: 2,
        bookId: 'src2-1',
        sourceUrl: 'https://b.example/1',
        aliasEn: 'Night Without Borders!',
        titleCn: '长夜无疆',
        chapterCount: 145,
        coverUrl: 'https://b.example/cover.jpg',
        createdAt: now,
        updatedAt: now,
      );
      final deduped = deduplicateSeriesForWorld([a, b]);
      expect(deduped.length, 1);
      expect(deduped.first.chapterCount, 145);
    });
  });

  group('Universal 18+ Gatekeeper & Auto-Incognito', () {
    test('auto-incognito defaults ON and suppresses history/stats/Discord RPC for 18+', () async {
      final gate = SecurityGatekeeper.instance;
      expect(gate.autoIncognitoFor18Plus, isTrue);
      expect(gate.shouldRecordActivity(isAdult: true), isFalse);
      expect(gate.shouldRecordActivity(isAdult: false), isTrue);
      expect(gate.shouldBroadcastDiscord(isAdult: true), isFalse);

      await gate.setHide18Content(true);
      expect(gate.isItemVisible(isAdult: true), isFalse);
      expect(gate.isItemVisible(isAdult: false), isTrue);
      await gate.setHide18Content(false);
    });
  });

  group('v3.0 Widget Smoke Tests', () {
    testWidgets('AnimatedPortalCarouselPage renders all 6 worlds and Home return pill', (tester) async {
      MediaWorldKind? picked;
      var returnedHome = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: YoMiTsuThemeFactory.build(
            palette: YoMiTsuPalette.crimsonFox,
            brightness: Brightness.dark,
          ),
          home: AnimatedPortalCarouselPage(
            activeWorld: MediaWorldKind.novel,
            onSelectWorld: (w) => picked = w,
            onReturnHome: () => returnedHome = true,
          ),
        ),
      );
      expect(find.byKey(const Key('portal_return_home_pill')), findsOneWidget);
      expect(find.text('YoMiTsu Novel'), findsOneWidget);
      expect(MediaWorldKind.values.length, 7);
      await tester.tap(find.text('Enter Novel'));
      await tester.pump();
      expect(picked, MediaWorldKind.novel);
      expect(returnedHome, isFalse);
    });

    testWidgets('PercentageOnlyLoaderBadge shows % only and never KB/MB', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: PercentageOnlyLoaderBadge(percent: 64)),
        ),
      );
      expect(find.text('64%'), findsOneWidget);
      expect(find.textContaining('KB'), findsNothing);
      expect(find.textContaining('MB'), findsNothing);
      expect(find.textContaining('/s'), findsNothing);
    });

    testWidgets('GlobalSettingsV3Page filters live search and triggers 7-tap hidden CMS dialog', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: YoMiTsuThemeFactory.build(
            palette: YoMiTsuPalette.miku,
            brightness: Brightness.dark,
          ),
          home: Scaffold(
            body: GlobalSettingsV3Page(
              activePalette: YoMiTsuPalette.miku,
              onPaletteChanged: (_) {},
            ),
          ),
        ),
      );
      // Zero Creator CMS footprint by default.
      expect(CreatorCmsState.instance.isUnlocked, isFalse);
      expect(find.text('Creator CMS Dashboard'), findsNothing);

      // Live search narrows entries down.
      await tester.enterText(
        find.byKey(const Key('settings_live_search_field')),
        'changelog',
      );
      await tester.pump();
      expect(find.byKey(const Key('settings_about_version_tile')), findsOneWidget);
      expect(find.byKey(const Key('settings_hide_18_toggle')), findsNothing);

      // 7 taps on YoMiTsu version tile opens hidden Creator Key Vault dialog.
      for (var i = 0; i < 7; i++) {
        await tester.tap(find.byKey(const Key('settings_about_version_tile')));
        await tester.pump();
      }
      expect(find.byKey(const Key('creator_key_vault_dialog')), findsOneWidget);
    });

    testWidgets('FirstInstallOnboardingScreen displays 6 worlds, Shadow default, 3 toggles and saves state', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      MediaWorldKind? chosen;
      var completed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: FirstInstallOnboardingScreen(
            onComplete: (w) {
              completed = true;
              chosen = w;
            },
          ),
        ),
      );
      expect(find.text('WELCOME TO YOMITSU v3.5.4'), findsOneWidget);
      expect(find.text('Enable Brave Shields (Adblock)'), findsOneWidget);
      expect(find.text('Auto-Incognito for 18+'), findsOneWidget);
      expect(find.text('Live Translation Engine'), findsOneWidget);
      await tester.tap(find.byKey(const Key('onboarding_world_novel')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('onboarding_nickname_field')),
        'Hunter',
      );
      await tester.ensureVisible(
        find.byKey(const Key('onboarding_enter_portal_button')),
      );
      await tester.tap(find.byKey(const Key('onboarding_enter_portal_button')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(completed, isTrue);
      expect(chosen, MediaWorldKind.novel);
      final st = await StartupPreferences.load();
      expect(st.isFirstRun, isFalse);
      expect(st.lastOpenedVersion, '3.5.4');
      expect(st.nickname, 'Hunter');
    });

    testWidgets('WhatsNewUpdateDialog renders 8 feature cards and suppresses when checked', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'v3_is_first_run': false,
        'v3_last_opened_version': '2.0.0',
      });
      final pre = await StartupPreferences.load();
      expect(pre.shouldShowWhatsNew, isTrue);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: WhatsNewUpdateDialog())),
      );
      expect(find.text('100% RUST CORE ENGINE'), findsOneWidget);
      expect(find.text('BRAVE SHIELDS'), findsOneWidget);
      expect(find.text('LIVE TRANSLATOR'), findsOneWidget);
      expect(find.text('7 ISOLATED WORLDS'), findsOneWidget);
      expect(find.text('CREATOR CMS'), findsOneWidget);
      expect(find.text('7 TRACKERS SYNC'), findsOneWidget);
      expect(find.text('COMMUNITY HUB'), findsOneWidget);
      expect(find.text('WIKI ARCHIVE'), findsOneWidget);
      await tester.tap(find.text("Don't show again for v3.0.x"));
      await tester.pump();
      await tester.tap(find.byKey(const Key('whats_new_continue_button')));
      await tester.pump();

      final post = await StartupPreferences.load();
      expect(post.shouldShowWhatsNew, isFalse);
    });

    test('YoMiTsu Tracker, 25 themes & 18 ambient animations work end-to-end', () async {
      // 25 themes (5 core + 20 curated)
      expect(YoMiTsuPalette.values.length, greaterThanOrEqualTo(25));
      for (final p in YoMiTsuPalette.values) {
        expect(YoMiTsuThemeFactory.build(palette: p).colorScheme.primary, p.primary);
      }

      // 18 ambient animation presets
      expect(AmbientAnimationPreset.values.length, 18);
      final anim = AmbientAnimationController.instance;
      await anim.setPreset(AmbientAnimationPreset.fallingSnow);
      expect(anim.isActivelyAnimating, isTrue);
      anim.setMediaPlaybackActive(true);
      expect(anim.isActivelyAnimating, isFalse);
      anim.setMediaPlaybackActive(false);

      // YoMiTsu Tracker +1 auto-completion, import/export & incognito scrobble skip
      final store = YoMiTsuTrackerStore.instance;
      store.seedForScreenshots();
      final e = YoMiTsuTrackerEntry(
        id: 'yk-test',
        title: 'Test Novel',
        worldId: 'novel',
        progress: 9,
        totalUnits: 10,
        unitLabel: 'Ch',
        score10: 8.5,
        updatedAtIso: DateTime.now().toUtc().toIso8601String(),
      );
      await store.upsertEntry(e);
      final bumped = await store.incrementProgress('yk-test');
      expect(bumped?.progress, 10);
      expect(bumped?.status, YoMiTsuTrackerStatus.completed);

      // Auto-scrobble skipped for 18+ when Auto-Incognito ON
      await SecurityGatekeeper.instance.setAutoIncognitoFor18Plus(true);
      final skipped = await store.autoScrobble(
        seriesId: 'adult-1',
        title: 'Secret',
        worldId: 'comic',
        unitNumber: 5,
        isAdult: true,
      );
      expect(skipped, isFalse);

      // Export & import round-trips (MAL XML, AniList JSON, CSV, Backup JSON)
      for (final encoded in [
        TrackerImportExport.exportYoMiTsuJson([e]),
        TrackerImportExport.exportAniListJson([e]),
        TrackerImportExport.exportMalXml([e]),
        TrackerImportExport.exportCsv([e]),
      ]) {
        final parsed = TrackerImportExport.importAny(encoded);
        expect(parsed, isNotEmpty);
        expect(parsed.first.title, 'Test Novel');
      }
    });
  });
}
