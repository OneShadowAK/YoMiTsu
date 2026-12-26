import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomitsu/data/services/app_update_service.dart';
import 'package:yomitsu/features/feedback/github_feedback_reporter_page.dart';
import 'package:yomitsu/features/feedback/github_issue_reporter_service.dart';
import 'package:yomitsu/features/portal/panel_status_notice_card.dart';
import 'package:yomitsu/features/updates/in_app_update_card.dart';

void main() {
  group('v3.5.1 PanelStatusNoticeCard', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('shows once per panel per version and never auto-repeats', (tester) async {
      late BuildContext capturedCtx;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) {
                capturedCtx = ctx;
                return const PanelStatusInfoPill(panel: YoMiTsuPanelId.drama);
              },
            ),
          ),
        ),
      );

      late Future<bool> firstFuture;
      firstFuture = PanelStatusNoticeCard.maybeShowOnce(
        capturedCtx,
        YoMiTsuPanelId.drama,
        appVersion: '3.5.1',
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('YoMiTsu Drama Status'), findsOneWidget);
      expect(find.text('WORKING & VERIFIED'), findsOneWidget);
      expect(find.text('DEGRADED / VERIFICATION-GATED'), findsOneWidget);
      expect(find.text('LIMITATIONS & TIPS'), findsOneWidget);

      await tester.tap(find.byKey(const Key('panel_status_got_it_drama')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(await firstFuture, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('panel_status_seen_3.5.1_drama'), isTrue);

      // Second auto-check returns false and does not reopen the dialog
      final second = await PanelStatusNoticeCard.maybeShowOnce(
        capturedCtx,
        YoMiTsuPanelId.drama,
        appVersion: '3.5.1',
      );
      expect(second, isFalse);

      // Manual (i) pill still reopens it (runAsync lets PackageInfo fallback settle cleanly)
      await tester.tap(find.byKey(const Key('panel_status_info_drama')));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.text('YoMiTsu Drama Status'), findsOneWidget);
    });
  });

  group('v3.5.1 GitHubIssueReporterService & Page', () {
    test('builds labels, markdown body with screenshot & diagnostics, and prefilled URL', () async {
      final labels = GitHubIssueReporterService.buildLabels(
        type: IssueReportType.brokenSource,
        panel: IssuePanelScope.drama,
      );
      expect(labels, ['type:broken-source', 'panel:drama', 'source:in-app-report']);

      final body = GitHubIssueReporterService.buildIssueMarkdownBody(
        type: IssueReportType.brokenSource,
        panel: IssuePanelScope.drama,
        affectedSource: 'DramaHQ',
        description: 'Episode list shows empty after redirect.',
        includeDiagnostics: true,
        appVersion: '3.5.1',
        platformName: 'android',
        screenshotUrl: 'https://raw.githubusercontent.com/YoMitsuApp/YoMiTsu/main/.github/issue-attachments/test.png',
        errorTrace: 'HTTP 403 challenge',
      );
      expect(body, contains('**Affected Source:** DramaHQ'));
      expect(body, contains('![Screenshot](https://raw.githubusercontent.com/YoMitsuApp/YoMiTsu/main/.github/issue-attachments/test.png)'));
      expect(body, contains('App Version:** `v3.5.1`'));
      expect(body, contains('HTTP 403 challenge'));

      final url = GitHubIssueReporterService.buildPrefilledIssueUrl(
        title: '[Drama] DramaHQ broken',
        body: body,
        labels: labels,
      );
      expect(url.host, 'github.com');
      expect(url.path, '/YoMiTsuApp/YoMiTsu/issues/new');
      expect(url.queryParameters['labels'], 'type:broken-source,panel:drama,source:in-app-report');
    });

    testWidgets('GitHubFeedbackReporterPage renders form controls cleanly', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const MaterialApp(
          home: GitHubFeedbackReporterPage(
            initialPanel: IssuePanelScope.drama,
            initialType: IssueReportType.brokenSource,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Report Issue / Feedback'), findsOneWidget);
      expect(find.byKey(const Key('report_type_brokenSource')), findsOneWidget);
      expect(find.byKey(const Key('report_pick_screenshot_btn')), findsOneWidget);
      expect(find.byKey(const Key('report_diagnostics_toggle')), findsOneWidget);
      expect(find.byKey(const Key('report_submit_btn')), findsOneWidget);
    });
  });

  group('v3.5.1 InAppUpdateCard & AppUpdateService metadata', () {
    test('parses published_at, asset size, and formats download speed label', () {
      final raw = jsonEncode({
        'tag_name': 'v3.5.1',
        'published_at': '2026-12-26T05:00:00Z',
        'html_url': 'https://github.com/YoMitsuApp/YoMiTsu/releases/tag/v3.5.1',
        'body': '## Highlights\n- In-app OTA updater',
        'assets': [
          {
            'name': 'yomitsu-android.apk',
            'size': 95917509,
            'browser_download_url':
                'https://github.com/YoMitsuApp/YoMiTsu/releases/download/v3.5.1/yomitsu-android.apk',
          }
        ],
      });
      final info = parseGitHubReleaseJson(
        jsonBody: raw,
        currentVersion: '3.5.0',
        platform: UpdatePlatform.android,
      );
      expect(info.updateAvailable, isTrue);
      expect(info.publishedAt, '2026-12-26');
      expect(info.assetName, 'yomitsu-android.apk');
      expect(info.assetSizeLabel, '91.5 MB');

      const progMb = UpdateDownloadProgress(
        state: UpdateDownloadState.downloading,
        speedBytesPerSec: 8.2 * 1024 * 1024,
      );
      expect(progMb.speedLabel, '8.2 MB/s');

      const progKb = UpdateDownloadProgress(
        state: UpdateDownloadState.downloading,
        speedBytesPerSec: 512 * 1024,
      );
      expect(progKb.speedLabel, '512 KB/s');
    });

    testWidgets('InAppUpdateCard shows version transition, size, date & OTA button', (tester) async {
      const info = AppUpdateInfo(
        currentVersion: '3.5.0',
        latestVersion: '3.5.1',
        tagName: 'v3.5.1',
        publishedAt: '2026-12-26',
        assetName: 'yomitsu-linux-x64.tar.gz',
        assetSizeBytes: 27888430,
        releaseNotes: '### Features\n- Per-panel status cards\n- True in-app OTA restart',
        downloadUrl: 'https://github.com/YoMitsuApp/YoMiTsu/releases/download/v3.5.1/yomitsu-linux-x64.tar.gz',
        releasePageUrl: 'https://github.com/YoMitsuApp/YoMiTsu/releases/tag/v3.5.1',
        updateAvailable: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: InAppUpdateCard(info: info, onLater: () {}),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('v3.5.0 → v3.5.1'), findsOneWidget);
      expect(find.text('2026-12-26'), findsOneWidget);
      expect(find.text('Size: 26.6 MB'), findsOneWidget);
      expect(find.text('Download & Install Update'), findsOneWidget);
    });
  });
}
