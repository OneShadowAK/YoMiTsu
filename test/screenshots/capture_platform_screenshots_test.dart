import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomitsu/core/animations/ambient_background_overlay.dart';
import 'package:yomitsu/core/theme/yomitsu_themes.dart';
import 'package:yomitsu/features/home_hub/global_settings_v3_page.dart';
import 'package:yomitsu/features/portal/animated_portal_carousel.dart';
import 'package:yomitsu/features/portal/media_world_kind.dart';
import 'package:yomitsu/features/yomitsu_tracker/tracker_series_inspector.dart';
import 'package:yomitsu/features/yomitsu_tracker/yomitsu_tracker_models.dart';
import 'package:yomitsu/features/yomitsu_tracker/yomitsu_tracker_page.dart';

Future<void> _loadFontsForGoldens() async {
  // Load bundled system/Flutter Roboto + MaterialIcons fonts if present on host.
  final candidates = <(String, String)>[
    ('Roboto', '/home/avanonex/development/flutter/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf'),
    ('MaterialIcons', '/home/avanonex/development/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
  ];
  for (final (family, path) in candidates) {
    final file = File(path);
    if (file.existsSync()) {
      final bytes = file.readAsBytesSync();
      final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    }
  }
}

Widget _wrapPlatform({
  required TargetPlatform platform,
  required Widget child,
  YoMiTsuPalette palette = YoMiTsuPalette.celestialXianxia,
  AmbientAnimationPreset ambient = AmbientAnimationPreset.off,
  bool showIosBar = false,
}) {
  final baseTheme = YoMiTsuThemeFactory.build(
    palette: palette,
    brightness: palette.defaultBrightness,
  );
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: baseTheme.copyWith(
      platform: platform,
      textTheme: baseTheme.textTheme.apply(fontFamily: 'Roboto'),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ),
    home: AmbientBackgroundOverlay(
      overridePreset: ambient,
      overrideDensity: AmbientDensity.medium,
      fixedPhase: 0.35,
      child: showIosBar
          ? Stack(
              children: [
                child,
                const Positioned(
                  top: 6,
                  left: 20,
                  right: 20,
                  child: IgnorePointer(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('9:41', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700, decoration: TextDecoration.none)),
                        Icon(Icons.wifi, color: Colors.white, size: 14),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  bottom: 6,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 120,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white54,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            )
          : child,
    ),
  );
}

Future<void> _capture(
  WidgetTester tester, {
  required Size size,
  required Widget widget,
  required String goldenPath,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(widget);
  await tester.runAsync(() async {
    final ctx = tester.element(find.byType(MaterialApp));
    for (final w in MediaWorldKind.values) {
      await precacheImage(AssetImage(w.portalAssetPath), ctx);
    }
    await precacheImage(const AssetImage('assets/yomitsu_mascot.png'), ctx);
    await precacheImage(const AssetImage('assets/app_icon.png'), ctx);
  });
  await tester.pump(const Duration(milliseconds: 220));
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(goldenPath));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'panel_status_seen_3.5.3_tracker': true,
    });
    await _loadFontsForGoldens();
    YoMiTsuTrackerStore.instance.seedForScreenshots();
  });

  // ---------------------------------------------------------------------------
  // Android (412x915)
  // ---------------------------------------------------------------------------
  testWidgets('android_portal_hub', (tester) async {
    await _capture(
      tester,
      size: const Size(412, 915),
      widget: _wrapPlatform(
        platform: TargetPlatform.android,
        palette: YoMiTsuPalette.abyssalVoid,
        ambient: AmbientAnimationPreset.constellationNetwork,
        child: AnimatedPortalCarouselPage(
          activeWorld: MediaWorldKind.yomitsuTracker,
          onSelectWorld: (_) {},
          onReturnHome: () {},
        ),
      ),
      goldenPath: '../../assets/screenshots/android/android_portal_hub.png',
    );
  });

  testWidgets('android_yomitsu_tracker', (tester) async {
    await _capture(
      tester,
      size: const Size(412, 915),
      widget: _wrapPlatform(
        platform: TargetPlatform.android,
        palette: YoMiTsuPalette.celestialXianxia,
        ambient: AmbientAnimationPreset.fallingSnow,
        child: const YoMiTsuTrackerPage(),
      ),
      goldenPath: '../../assets/screenshots/android/android_yomitsu_tracker.png',
    );
  });

  testWidgets('android_themes_animations', (tester) async {
    await _capture(
      tester,
      size: const Size(412, 915),
      widget: _wrapPlatform(
        platform: TargetPlatform.android,
        palette: YoMiTsuPalette.tokyoNightStorm,
        ambient: AmbientAnimationPreset.fallingSnow,
        child: Scaffold(
          appBar: AppBar(title: const Text('Settings • Themes & FX')),
          body: GlobalSettingsV3Page(
            activePalette: YoMiTsuPalette.tokyoNightStorm,
            onPaletteChanged: (_) {},
          ),
        ),
      ),
      goldenPath: '../../assets/screenshots/android/android_themes_animations.png',
    );
  });

  // ---------------------------------------------------------------------------
  // iOS (430x932)
  // ---------------------------------------------------------------------------
  testWidgets('ios_portal_hub', (tester) async {
    await _capture(
      tester,
      size: const Size(430, 932),
      widget: _wrapPlatform(
        platform: TargetPlatform.iOS,
        showIosBar: true,
        palette: YoMiTsuPalette.sakuraBlossom,
        ambient: AmbientAnimationPreset.sakuraBlossoms,
        child: AnimatedPortalCarouselPage(
          activeWorld: MediaWorldKind.comic,
          onSelectWorld: (_) {},
          onReturnHome: () {},
        ),
      ),
      goldenPath: '../../assets/screenshots/ios/ios_portal_hub.png',
    );
  });

  testWidgets('ios_yomitsu_tracker', (tester) async {
    await _capture(
      tester,
      size: const Size(430, 932),
      widget: _wrapPlatform(
        platform: TargetPlatform.iOS,
        showIosBar: true,
        palette: YoMiTsuPalette.jadeImmortal,
        ambient: AmbientAnimationPreset.sakuraBlossoms,
        child: const YoMiTsuTrackerPage(),
      ),
      goldenPath: '../../assets/screenshots/ios/ios_yomitsu_tracker.png',
    );
  });

  // ---------------------------------------------------------------------------
  // macOS (1440x900)
  // ---------------------------------------------------------------------------
  testWidgets('macos_yomitsu_tracker', (tester) async {
    await _capture(
      tester,
      size: const Size(1440, 900),
      widget: _wrapPlatform(
        platform: TargetPlatform.macOS,
        palette: YoMiTsuPalette.celestialXianxia,
        ambient: AmbientAnimationPreset.goldenFireflies,
        child: const YoMiTsuTrackerPage(showSidebarAlways: true),
      ),
      goldenPath: '../../assets/screenshots/macos/macos_yomitsu_tracker.png',
    );
  });

  testWidgets('macos_portal_worlds', (tester) async {
    await _capture(
      tester,
      size: const Size(1440, 900),
      widget: _wrapPlatform(
        platform: TargetPlatform.macOS,
        palette: YoMiTsuPalette.abyssalVoid,
        ambient: AmbientAnimationPreset.auroraBorealisRibbons,
        child: AnimatedPortalCarouselPage(
          activeWorld: MediaWorldKind.yomitsuTracker,
          onSelectWorld: (_) {},
          onReturnHome: () {},
        ),
      ),
      goldenPath: '../../assets/screenshots/macos/macos_portal_worlds.png',
    );
  });

  // ---------------------------------------------------------------------------
  // Windows (1366x768)
  // ---------------------------------------------------------------------------
  testWidgets('windows_portal_hub', (tester) async {
    await _capture(
      tester,
      size: const Size(1366, 768),
      widget: _wrapPlatform(
        platform: TargetPlatform.windows,
        palette: YoMiTsuPalette.nordArctic,
        ambient: AmbientAnimationPreset.fallingSnow,
        child: AnimatedPortalCarouselPage(
          activeWorld: MediaWorldKind.novel,
          onSelectWorld: (_) {},
          onReturnHome: () {},
        ),
      ),
      goldenPath: '../../assets/screenshots/windows/windows_portal_hub.png',
    );
  });

  testWidgets('windows_yomitsu_tracker', (tester) async {
    final sample = YoMiTsuTrackerStore.instance.entries.firstWhere(
      (e) => e.id == 'yk-solo-leveling',
      orElse: () => YoMiTsuTrackerStore.instance.entries.first,
    );
    await _capture(
      tester,
      size: const Size(1366, 768),
      widget: _wrapPlatform(
        platform: TargetPlatform.windows,
        palette: YoMiTsuPalette.celestialXianxia,
        ambient: AmbientAnimationPreset.constellationNetwork,
        child: Scaffold(
          backgroundColor: const Color(0xFF070B14),
          body: Row(
            children: [
              const Expanded(flex: 3, child: YoMiTsuTrackerPage()),
              SizedBox(
                width: 440,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: TrackerSeriesInspector(
                    entry: sample,
                    onSave: (_) {},
                    onDelete: () {},
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      goldenPath: '../../assets/screenshots/windows/windows_yomitsu_tracker.png',
    );
  });

  // ---------------------------------------------------------------------------
  // Linux (1366x768)
  // ---------------------------------------------------------------------------
  testWidgets('linux_portal_hub', (tester) async {
    await _capture(
      tester,
      size: const Size(1366, 768),
      widget: _wrapPlatform(
        platform: TargetPlatform.linux,
        palette: YoMiTsuPalette.catppuccinMocha,
        ambient: AmbientAnimationPreset.spiritQiOrbs,
        child: AnimatedPortalCarouselPage(
          activeWorld: MediaWorldKind.donghua,
          onSelectWorld: (_) {},
          onReturnHome: () {},
        ),
      ),
      goldenPath: '../../assets/screenshots/linux/linux_portal_hub.png',
    );
  });

  testWidgets('linux_yomitsu_tracker', (tester) async {
    await _capture(
      tester,
      size: const Size(1366, 768),
      widget: _wrapPlatform(
        platform: TargetPlatform.linux,
        palette: YoMiTsuPalette.celestialXianxia,
        ambient: AmbientAnimationPreset.fallingSnow,
        child: const YoMiTsuTrackerPage(showSidebarAlways: true),
      ),
      goldenPath: '../../assets/screenshots/linux/linux_yomitsu_tracker.png',
    );
  });
}
