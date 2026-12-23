import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qidian_tracker_app/data/services/app_update_service.dart';

void main() {
  group('AppUpdateService (5-platform asset matching)', () {
    final sampleRelease = jsonEncode({
      'tag_name': 'v1.3.0',
      'body': '- Kotatsu UI overhaul\n- Windows, macOS & iOS builds',
      'html_url': 'https://github.com/OneShadowAK/universal-release-tracker/releases/tag/v1.3.0',
      'assets': [
        {
          'name': 'universal-release-tracker-android.apk',
          'browser_download_url':
              'https://github.com/OneShadowAK/universal-release-tracker/releases/download/v1.3.0/universal-release-tracker-android.apk',
        },
        {
          'name': 'universal-release-tracker-linux-x64.tar.gz',
          'browser_download_url':
              'https://github.com/OneShadowAK/universal-release-tracker/releases/download/v1.3.0/universal-release-tracker-linux-x64.tar.gz',
        },
        {
          'name': 'universal-release-tracker-windows-x64.zip',
          'browser_download_url':
              'https://github.com/OneShadowAK/universal-release-tracker/releases/download/v1.3.0/universal-release-tracker-windows-x64.zip',
        },
        {
          'name': 'universal-release-tracker-macos-universal.zip',
          'browser_download_url':
              'https://github.com/OneShadowAK/universal-release-tracker/releases/download/v1.3.0/universal-release-tracker-macos-universal.zip',
        },
        {
          'name': 'universal-release-tracker-ios-unsigned.ipa',
          'browser_download_url':
              'https://github.com/OneShadowAK/universal-release-tracker/releases/download/v1.3.0/universal-release-tracker-ios-unsigned.ipa',
        },
      ],
    });

    test('picks the right asset for all 5 platforms', () {
      expect(
        parseGitHubReleaseJson(
          jsonBody: sampleRelease,
          currentVersion: '1.2.0',
          platform: UpdatePlatform.android,
        ).downloadUrl,
        endsWith('.apk'),
      );
      expect(
        parseGitHubReleaseJson(
          jsonBody: sampleRelease,
          currentVersion: '1.2.0',
          platform: UpdatePlatform.linux,
        ).downloadUrl,
        endsWith('.tar.gz'),
      );
      expect(
        parseGitHubReleaseJson(
          jsonBody: sampleRelease,
          currentVersion: '1.2.0',
          platform: UpdatePlatform.windows,
        ).downloadUrl,
        endsWith('windows-x64.zip'),
      );
      expect(
        parseGitHubReleaseJson(
          jsonBody: sampleRelease,
          currentVersion: '1.2.0',
          platform: UpdatePlatform.macos,
        ).downloadUrl,
        endsWith('macos-universal.zip'),
      );
      expect(
        parseGitHubReleaseJson(
          jsonBody: sampleRelease,
          currentVersion: '1.2.0',
          platform: UpdatePlatform.ios,
        ).downloadUrl,
        endsWith('.ipa'),
      );
    });

    test('falls back to html_url when no matching asset exists', () {
      final noAssets = jsonEncode({
        'tag_name': 'v1.2.0',
        'body': 'Release',
        'html_url': 'https://github.com/OneShadowAK/universal-release-tracker/releases/tag/v1.2.0',
        'assets': <Object>[],
      });
      final upToDate = parseGitHubReleaseJson(
        jsonBody: noAssets,
        currentVersion: '1.2.0',
        platform: UpdatePlatform.android,
      );
      expect(upToDate.updateAvailable, isFalse);
      expect(upToDate.downloadUrl, equals(upToDate.releasePageUrl));
    });

    test('throttles automatic update checks to every 6 hours', () {
      final service = AppUpdateService();
      final now = DateTime.utc(2026, 12, 23, 12, 0, 0);
      expect(
        service.isCheckThrottled(
          now.subtract(const Duration(hours: 2)).toIso8601String(),
          now: now,
        ),
        isTrue,
      );
      expect(
        service.isCheckThrottled(
          now.subtract(const Duration(hours: 7)).toIso8601String(),
          now: now,
        ),
        isFalse,
      );
      expect(service.isCheckThrottled(null, now: now), isFalse);
      service.close();
    });

    test('parses bundled CHANGELOG.md sections accurately', () {
      const md = '''
# Changelog

## v1.2.0 — 2026-12-23

### ✨ New Features
- Added Series Detail page
- Added auto-translation

### 🎨 UI & Design
- Regenerated full-scale icons

## v1.1.0 — 2026-12-22

### 🐛 Fixes & Improvements
- Permanent APK signing
''';
      final parsed = parseChangelogMarkdown(md);
      expect(parsed.length, equals(2));
      expect(parsed.first.tagName, equals('v1.2.0'));
      expect(parsed.first.version, equals('1.2.0'));
      expect(parsed.first.publishedAt, equals('2026-12-23'));
      expect(parsed.first.fromLocalFallback, isTrue);
      expect(parsed.first.markdownBody, contains('Added Series Detail page'));
      expect(parsed.last.tagName, equals('v1.1.0'));
    });

    test('parses GitHub releases list JSON and skips drafts', () {
      final listJson = jsonEncode([
        {
          'tag_name': 'v1.3.0-draft',
          'draft': true,
          'body': 'WIP',
        },
        {
          'tag_name': 'v1.2.0',
          'name': 'Release v1.2.0',
          'draft': false,
          'published_at': '2026-12-23T15:00:00Z',
          'html_url':
              'https://github.com/OneShadowAK/universal-release-tracker/releases/tag/v1.2.0',
          'body': '### ✨ New Features\n- Kotatsu UI',
        },
      ]);
      final parsed = parseGitHubReleasesListJson(listJson);
      expect(parsed.length, equals(1));
      expect(parsed.first.tagName, equals('v1.2.0'));
      expect(parsed.first.publishedAt, equals('2026-12-23'));
      expect(parsed.first.fromLocalFallback, isFalse);
      expect(parsed.first.markdownBody, contains('Kotatsu UI'));
    });
  });
}
