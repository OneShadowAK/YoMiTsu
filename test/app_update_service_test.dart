import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qidian_tracker_app/data/services/app_update_service.dart';

void main() {
  group('AppUpdateService', () {
    final sampleRelease = jsonEncode({
      'tag_name': 'v1.2.0',
      'body': '- Added Donghua tracking\n- Fixed tray icon',
      'html_url': 'https://github.com/OneShadowAK/universal-release-tracker/releases/tag/v1.2.0',
      'assets': [
        {
          'name': 'universal-release-tracker-android.apk',
          'browser_download_url':
              'https://github.com/OneShadowAK/universal-release-tracker/releases/download/v1.2.0/universal-release-tracker-android.apk',
        },
        {
          'name': 'universal-release-tracker-linux-x64.tar.gz',
          'browser_download_url':
              'https://github.com/OneShadowAK/universal-release-tracker/releases/download/v1.2.0/universal-release-tracker-linux-x64.tar.gz',
        },
      ],
    });

    test('detects newer semver release and picks Android .apk asset', () {
      final info = parseGitHubReleaseJson(
        jsonBody: sampleRelease,
        currentVersion: '1.0.0',
        isAndroid: true,
        isLinux: false,
      );
      expect(info.updateAvailable, isTrue);
      expect(info.latestVersion, equals('1.2.0'));
      expect(info.downloadUrl, endsWith('.apk'));
    });

    test('picks Linux .tar.gz asset and falls back to html_url when missing', () {
      final linuxInfo = parseGitHubReleaseJson(
        jsonBody: sampleRelease,
        currentVersion: '1.1.0',
        isAndroid: false,
        isLinux: true,
      );
      expect(linuxInfo.updateAvailable, isTrue);
      expect(linuxInfo.downloadUrl, endsWith('.tar.gz'));

      final noAssets = jsonEncode({
        'tag_name': 'v1.0.0',
        'body': 'Initial release',
        'html_url': 'https://github.com/OneShadowAK/universal-release-tracker/releases/tag/v1.0.0',
        'assets': <Object>[],
      });
      final upToDate = parseGitHubReleaseJson(
        jsonBody: noAssets,
        currentVersion: '1.0.0',
        isAndroid: true,
        isLinux: false,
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
  });
}
