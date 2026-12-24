import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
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

    test('throttles automatic update checks when explicit throttleDuration is set', () {
      final service = AppUpdateService(throttleDuration: const Duration(hours: 6));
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

    test('formats UpdateDownloadProgress labels and generates desktop updater scripts', () {
      const p1 = UpdateDownloadProgress(
        state: UpdateDownloadState.downloading,
        fraction: 0.426,
        downloadedBytes: 21 * 1024 * 1024,
        totalBytes: 50 * 1024 * 1024,
      );
      expect(p1.percentLabel, equals('43%'));
      expect(p1.sizeLabel, equals('21.0 / 50.0 MB'));

      final linuxScript = buildDesktopUpdaterScript(
        platform: UpdatePlatform.linux,
        currentPid: 12345,
        stagingDir: '/tmp/stage',
        installDir: '/opt/tracker',
        executablePath: '/opt/tracker/app',
      );
      expect(linuxScript, contains('kill -0 12345'));
      expect(linuxScript, contains('/opt/tracker/app'));

      final winScript = buildDesktopUpdaterScript(
        platform: UpdatePlatform.windows,
        currentPid: 999,
        stagingDir: r'C:\Temp\stage',
        installDir: r'C:\Apps\Tracker',
        executablePath: r'C:\Apps\Tracker\app.exe',
      );
      expect(winScript, contains('tasklist'));
      expect(winScript, contains('xcopy'));
    });

    test('extractUpdateArchive unpacks zip and blocks path traversal', () async {
      final tmp = await Directory.systemTemp.createTemp('upd_extract_test_');
      try {
        final archive = Archive()
          ..addFile(ArchiveFile('bundle/hello.txt', 5, utf8.encode('world')))
          ..addFile(ArchiveFile('../escape.txt', 4, utf8.encode('nope')));
        final zipBytes = ZipEncoder().encode(archive);
        final zipFile = File(p.join(tmp.path, 'update.zip'));
        await zipFile.writeAsBytes(zipBytes);

        final stage = Directory(p.join(tmp.path, 'stage'));
        final service = AppUpdateService();
        await service.extractUpdateArchive(archiveFile: zipFile, stagingDir: stage);
        service.close();

        expect(File(p.join(stage.path, 'bundle/hello.txt')).readAsStringSync(), equals('world'));
        expect(File(p.join(tmp.path, 'escape.txt')).existsSync(), isFalse);
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('installAndRestart rejects corrupt packages smaller than 1 MB', () async {
      final tmp = await Directory.systemTemp.createTemp('upd_corrupt_test_');
      try {
        final tinyFile = File(p.join(tmp.path, 'broken.apk'))
          ..writeAsBytesSync(List<int>.filled(4096, 0));
        final service = AppUpdateService();
        final res = await service.installAndRestart(
          downloadedFile: tinyFile,
          platform: UpdatePlatform.android,
          exitAfterLaunch: false,
        );
        service.close();
        expect(res.ok, isFalse);
        expect(res.error, contains('too small'));
        expect(tinyFile.existsSync(), isFalse);
      } finally {
        await tmp.delete(recursive: true);
      }
    });
  });
}
