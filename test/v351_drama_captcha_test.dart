import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yomitsu/features/drama/drama_scraper_plugin.dart';
import 'package:yomitsu/ui/core/verification_webview_dialog.dart';

void main() {
  group('v3.5.1 Drama URL Scraper & Download Pills Polish', () {
    test('detects Drama URLs across live mirrors and rejects search terms', () {
      expect(DramaScraperPlugin.isLikelyDramaUrl('https://kisskh.is/Drama/Example'), isTrue);
      expect(DramaScraperPlugin.isLikelyDramaUrl('https://wxx.dramacool.com.tr/drama-detail/foo'), isTrue);
      expect(DramaScraperPlugin.isLikelyDramaUrl('https://myasiantv.here/show/bar'), isTrue);
      expect(DramaScraperPlugin.isLikelyDramaUrl('https://onlykdrama.love/series-name/'), isTrue);
      expect(DramaScraperPlugin.isLikelyDramaUrl('https://asianc.id/drama-detail/abc'), isTrue);
      expect(DramaScraperPlugin.isLikelyDramaUrl('goblin korean drama'), isFalse);
    });

    testWidgets('DramaDownloadPill renders quality, format, and host cleanly', (tester) async {
      const link = DramaDownloadLink(
        url: 'https://hubcloud.example/dl/ep1.mkv',
        label: 'Episode 1 1080P MKV HubCloud',
        quality: '1080P',
        format: 'MKV',
        hostLabel: 'HubCloud',
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: DramaDownloadPill(link: link)),
          ),
        ),
      );
      expect(find.textContaining('1080P'), findsOneWidget);
      expect(find.textContaining('MKV'), findsOneWidget);
      expect(find.textContaining('HubCloud'), findsOneWidget);
    });
  });

  group('v3.5.1 CaptchaSessionCoordinator & Zero Update Browser Redirects', () {
    tearDown(() => CaptchaSessionCoordinator.instance.resetForTesting());

    test('enforces single-session lock and cooldown windows', () {
      final coord = CaptchaSessionCoordinator.instance;
      coord.resetForTesting();
      final t0 = DateTime.utc(2026, 12, 26, 10, 0, 0);

      expect(coord.canPromptForDomain('https://dramaday.me/foo', now: t0), isTrue);
      coord.markStarted();
      expect(coord.isActive, isTrue);
      expect(coord.canPromptForDomain('https://dramahq.tv/bar', now: t0), isFalse);

      coord.markResult('https://dramaday.me/foo', success: false, now: t0);
      expect(coord.canPromptForDomain('https://dramaday.me/baz', now: t0.add(const Duration(seconds: 20))), isFalse);
      expect(coord.canPromptForDomain('https://dramaday.me/baz', now: t0.add(const Duration(seconds: 46))), isTrue);

      coord.markResult('https://dramaday.me/foo', success: true, now: t0);
      expect(coord.canPromptForDomain('https://dramaday.me/baz', now: t0.add(const Duration(seconds: 5))), isFalse);
      expect(coord.canPromptForDomain('https://dramaday.me/baz', now: t0.add(const Duration(seconds: 15))), isTrue);
    });

    test('updater UI files contain zero external browser redirects', () {
      for (final rel in const [
        'lib/features/home_hub/check_for_updates_page.dart',
        'lib/features/updates/in_app_update_card.dart',
        'lib/ui/features/tracker/views/tracker_home_page.dart',
      ]) {
        final content = File(rel).readAsStringSync();
        expect(
          content.contains('LaunchMode.externalApplication'),
          isFalse,
          reason: '$rel must stay inside the in-app OTA updater',
        );
      }
    });
  });
}
