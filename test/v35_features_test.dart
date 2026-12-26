import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yomitsu/features/drama/drama_scraper_plugin.dart';
import 'package:yomitsu/ui/core/verification_webview_dialog.dart';

void main() {
  group('v3.5.0 DramaScraperPlugin', () {
    test('detects pasted Drama URLs accurately', () {
      expect(DramaScraperPlugin.isLikelyDramaUrl('https://asianc.id/drama-detail/squid-game'), isTrue);
      expect(DramaScraperPlugin.isLikelyDramaUrl('squid game season 3'), isFalse);
      expect(DramaScraperPlugin.isLikelyDramaUrl('ftp://example.com'), isFalse);
    });

    test('classifies download links with quality, format, and host while skipping junk', () {
      final hub = DramaScraperPlugin.classifyDownload(
        '1080p MKV HubCloud',
        'https://hubcloud.mov/video/abc123',
      );
      expect(hub, isNotNull);
      expect(hub!.quality, '1080P');
      expect(hub.format, 'MKV');
      expect(hub.hostLabel, 'HubCloud');
      expect(hub.pillText, '1080P • MKV • HubCloud');

      final direct = DramaScraperPlugin.classifyDownload(
        'Direct 720p',
        'https://cdn.example.org/ep1_720p.mp4',
      );
      expect(direct, isNotNull);
      expect(direct!.isDirectFile, isTrue);
      expect(direct.quality, '720P');
      expect(direct.format, 'MP4');

      expect(
        DramaScraperPlugin.classifyDownload('How To Download', 'https://onlykdrama.love/episodes/how-to-download/'),
        isNull,
      );
      expect(
        DramaScraperPlugin.classifyDownload('1080p', 'https://onlykdrama.love/genres/1080p/'),
        isNull,
      );
    });

    test('parses Drama HTML metadata, sorted episodes, and download links', () {
      const html = '''
      <html>
        <head>
          <meta property="og:image" content="https://cdn.example.org/poster.jpg" />
          <meta name="description" content="An epic 2026 drama story." />
        </head>
        <body>
          <h1>Test Drama (2026)</h1>
          <div class="status">Ongoing</div>
          <div class="genres"><a href="/genre/action">Action</a></div>
          <ul class="list-episode-item">
            <li><a href="/test-drama-episode-2.html">Episode 2</a></li>
            <li><a href="/test-drama-episode-1.html">Episode 1</a></li>
          </ul>
          <a href="https://mega.nz/file/xyz123">Download 1080p MP4 Mega</a>
        </body>
      </html>
      ''';
      final parsed = DramaScraperPlugin.parseSeriesHtml(
        html,
        'https://asianc.id/drama-detail/test-drama',
      );
      expect(parsed.title, 'Test Drama (2026)');
      expect(parsed.releaseYear, '2026');
      expect(parsed.status, 'Ongoing');
      expect(parsed.genres, contains('Action'));
      expect(parsed.episodes.length, 2);
      expect(parsed.episodes.first.title, 'Episode 1');
      expect(parsed.seriesDownloadLinks.length, 1);
      expect(parsed.seriesDownloadLinks.first.hostLabel, 'Mega');
    });

    testWidgets('DramaDownloadPill renders quality, format, and host', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DramaDownloadPill(
              link: DramaDownloadLink(
                label: '1080p MKV',
                url: 'https://hubcloud.mov/video/test',
                quality: '1080P',
                format: 'MKV',
                hostLabel: 'HubCloud',
              ),
            ),
          ),
        ),
      );
      expect(find.text('1080P • MKV • HubCloud'), findsOneWidget);
    });
  });

  group('v3.5.0 CaptchaSessionCoordinator & Verify & Unlock Source', () {
    test('enforces single session and failure cooldown like Kotatsu-Redo', () {
      final coord = CaptchaSessionCoordinator.instance;
      coord.resetForTesting();
      final t0 = DateTime(2026, 12, 26, 9, 0, 0);

      expect(coord.canPromptForDomain('https://dramaday.me/', now: t0), isTrue);
      coord.markStarted();
      expect(coord.canPromptForDomain('https://dramaday.me/', now: t0), isFalse);

      coord.markResult('https://dramaday.me/', success: false, now: t0);
      expect(
        coord.canPromptForDomain('https://dramaday.me/', now: t0.add(const Duration(seconds: 20))),
        isFalse,
      );
      expect(
        coord.canPromptForDomain('https://dramaday.me/', now: t0.add(const Duration(seconds: 50))),
        isTrue,
      );
    });

    testWidgets('VerificationWebViewDialog renders header and guidance status pill', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VerificationWebViewDialog(
              url: 'https://dramaday.me/',
              sourceName: 'DramaDay',
            ),
          ),
        ),
      );
      expect(find.text('Verify & Unlock Source • DramaDay'), findsOneWidget);
      expect(find.text(VerificationWebViewDialog.guidanceText), findsOneWidget);
    });
  });
}
