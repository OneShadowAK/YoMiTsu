import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pub_semver/pub_semver.dart';

import '../../core/config/github_config.dart';
import 'system_bridge.dart';

enum UpdatePlatform { android, linux, windows, macos, ios }

enum UpdateDownloadState {
  idle,
  downloading,
  cancelled,
  readyToInstall,
  installing,
  error,
}

@immutable
class UpdateDownloadProgress {
  const UpdateDownloadProgress({
    this.state = UpdateDownloadState.idle,
    this.fraction = 0.0,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.speedBytesPerSec = 0.0,
    this.filePath,
    this.errorMessage,
  });

  final UpdateDownloadState state;
  final double fraction;
  final int downloadedBytes;
  final int totalBytes;
  final double speedBytesPerSec;
  final String? filePath;
  final String? errorMessage;

  int get percent => (fraction.clamp(0.0, 1.0) * 100).round();
  String get percentLabel => '$percent%';

  String get speedLabel {
    if (speedBytesPerSec <= 0) return '';
    final mbps = speedBytesPerSec / (1024 * 1024);
    if (mbps >= 1.0) return '${mbps.toStringAsFixed(1)} MB/s';
    final kbps = speedBytesPerSec / 1024;
    return '${kbps.toStringAsFixed(0)} KB/s';
  }

  String get sizeLabel {
    final dlMb = (downloadedBytes / (1024 * 1024)).toStringAsFixed(1);
    if (totalBytes > 0) {
      final totMb = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
      return '$dlMb / $totMb MB';
    }
    return '$dlMb MB';
  }
}

@immutable
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.releasePageUrl,
    required this.updateAvailable,
    this.publishedAt,
    this.assetName,
    this.assetSizeBytes = 0,
  });

  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String releaseNotes;
  final String downloadUrl;
  final String releasePageUrl;
  final bool updateAvailable;
  final String? publishedAt;
  final String? assetName;
  final int assetSizeBytes;

  String get assetSizeLabel {
    if (assetSizeBytes <= 0) return '';
    return '${(assetSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

@immutable
class ChangelogEntry {
  const ChangelogEntry({
    required this.version,
    required this.tagName,
    required this.markdownBody,
    this.title,
    this.publishedAt,
    this.releaseUrl,
    this.fromLocalFallback = false,
  });

  final String version;
  final String tagName;
  final String markdownBody;
  final String? title;
  final String? publishedAt;
  final String? releaseUrl;
  final bool fromLocalFallback;
}

/// Parses a `CHANGELOG.md` document organized under `## vX.Y.Z` headings.
List<ChangelogEntry> parseChangelogMarkdown(String markdown) {
  final headingRegex = RegExp(
    r'^##\s+(v?\d+\.\d+\.\d+(?:[-+.\w]*)?)(?:\s*[—–-]\s*(.*))?$',
    multiLine: true,
  );
  final matches = headingRegex.allMatches(markdown).toList();
  if (matches.isEmpty) {
    final trimmed = markdown.trim();
    if (trimmed.isEmpty) return const [];
    return [
      ChangelogEntry(
        version: '0.0.0',
        tagName: 'Changelog',
        markdownBody: trimmed,
        fromLocalFallback: true,
      ),
    ];
  }

  final entries = <ChangelogEntry>[];
  for (var i = 0; i < matches.length; i++) {
    final m = matches[i];
    final rawTag = (m.group(1) ?? '').trim();
    final version = rawTag.replaceFirst(RegExp(r'^[vV]'), '');
    final tagName = rawTag.startsWith('v') || rawTag.startsWith('V')
        ? rawTag
        : 'v$rawTag';
    final publishedAt = m.group(2)?.trim();
    final start = m.end;
    final end = i + 1 < matches.length ? matches[i + 1].start : markdown.length;
    final body = markdown.substring(start, end).trim();
    entries.add(
      ChangelogEntry(
        version: version,
        tagName: tagName,
        title: tagName,
        publishedAt: (publishedAt != null && publishedAt.isNotEmpty)
            ? publishedAt
            : null,
        markdownBody: body.isEmpty ? 'No release notes recorded.' : body,
        releaseUrl: '${GitHubConfig.releasesPageUrl}/tag/$tagName',
        fromLocalFallback: true,
      ),
    );
  }
  return entries;
}

/// Parses the JSON array returned by GitHub's `/releases?per_page=10` endpoint.
List<ChangelogEntry> parseGitHubReleasesListJson(String jsonBody) {
  final decoded = jsonDecode(jsonBody);
  if (decoded is! List<Object?>) return const [];
  final entries = <ChangelogEntry>[];
  for (final item in decoded) {
    if (item is! Map<String, Object?>) continue;
    if (item['draft'] == true) continue;
    final tagName = (item['tag_name'] as String? ?? '').trim();
    if (tagName.isEmpty) continue;
    final version = tagName.replaceFirst(RegExp(r'^[vV]'), '');
    final name = (item['name'] as String?)?.trim();
    final body = (item['body'] as String? ?? '').trim();
    final rawDate = (item['published_at'] as String?)?.trim();
    final dateOnly = (rawDate != null && rawDate.length >= 10)
        ? rawDate.substring(0, 10)
        : rawDate;
    final htmlUrl =
        (item['html_url'] as String?) ?? '${GitHubConfig.releasesPageUrl}/tag/$tagName';
    entries.add(
      ChangelogEntry(
        version: version,
        tagName: tagName,
        title: (name != null && name.isNotEmpty) ? name : tagName,
        publishedAt: dateOnly,
        markdownBody: body.isEmpty ? 'See GitHub release page for details.' : body,
        releaseUrl: htmlUrl,
        fromLocalFallback: false,
      ),
    );
  }
  return entries;
}

Version? tryParseSemver(String raw) {
  final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
  try {
    return Version.parse(cleaned);
  } on FormatException {
    return null;
  }
}

/// Selects the best release asset URL for any of the 5 supported platforms,
/// falling back to `html_url` if no matching binary is attached.
String selectReleaseAssetUrl({
  required List<Map<String, Object?>> assets,
  required String fallbackHtmlUrl,
  UpdatePlatform? platform,
  bool isAndroid = false,
  bool isLinux = false,
}) {
  final target = platform ??
      (isAndroid
          ? UpdatePlatform.android
          : isLinux
              ? UpdatePlatform.linux
              : null);

  String? findBySuffix(List<String> suffixes, {String? nameHint}) {
    for (final suffix in suffixes) {
      for (final asset in assets) {
        final name = (asset['name'] as String? ?? '').toLowerCase();
        final url = asset['browser_download_url'] as String?;
        if (url == null || !url.startsWith('http')) continue;
        if (name.endsWith(suffix) &&
            (nameHint == null || name.contains(nameHint))) {
          return url;
        }
      }
    }
    return null;
  }

  return switch (target) {
    UpdatePlatform.android => findBySuffix(['.apk']) ?? fallbackHtmlUrl,
    UpdatePlatform.linux =>
      findBySuffix(['.tar.gz', '.tgz', '.appimage', '.pkg.tar.zst']) ?? fallbackHtmlUrl,
    UpdatePlatform.windows =>
      findBySuffix(['.exe', '.msi', '.zip'], nameHint: 'windows') ??
          findBySuffix(['.exe', '.msi', '.zip']) ??
          fallbackHtmlUrl,
    UpdatePlatform.macos =>
      findBySuffix(['.dmg'], nameHint: 'macos') ??
          findBySuffix(['.dmg']) ??
          findBySuffix(['.zip'], nameHint: 'macos') ??
          findBySuffix(['.zip']) ??
          fallbackHtmlUrl,
    UpdatePlatform.ios => findBySuffix(['.ipa']) ?? fallbackHtmlUrl,
    null => fallbackHtmlUrl,
  };
}

UpdatePlatform? currentUpdatePlatform() {
  if (Platform.isAndroid) return UpdatePlatform.android;
  if (Platform.isLinux) return UpdatePlatform.linux;
  if (Platform.isWindows) return UpdatePlatform.windows;
  if (Platform.isMacOS) return UpdatePlatform.macos;
  if (Platform.isIOS) return UpdatePlatform.ios;
  return null;
}

AppUpdateInfo parseGitHubReleaseJson({
  required String jsonBody,
  required String currentVersion,
  UpdatePlatform? platform,
  bool isAndroid = false,
  bool isLinux = false,
}) {
  final root = jsonDecode(jsonBody) as Map<String, Object?>;
  final tagName = (root['tag_name'] as String? ?? '').trim();
  final body = (root['body'] as String? ?? '').trim();
  final htmlUrl = (root['html_url'] as String?) ?? GitHubConfig.releasesPageUrl;

  final rawAssets = root['assets'];
  final assets = rawAssets is List<Object?>
      ? rawAssets.whereType<Map<String, Object?>>().toList()
      : const <Map<String, Object?>>[];

  final downloadUrl = selectReleaseAssetUrl(
    assets: assets,
    fallbackHtmlUrl: htmlUrl,
    platform: platform,
    isAndroid: isAndroid,
    isLinux: isLinux,
  );
  Map<String, Object?>? matchedAsset;
  for (final a in assets) {
    if ((a['browser_download_url'] as String?) == downloadUrl) {
      matchedAsset = a;
      break;
    }
  }
  final rawDate = (root['published_at'] as String?)?.trim();
  final publishedAt = (rawDate != null && rawDate.length >= 10)
      ? rawDate.substring(0, 10)
      : rawDate;

  final currentSem = tryParseSemver(currentVersion);
  final latestSem = tryParseSemver(tagName);
  final hasUpdate = (currentSem != null && latestSem != null)
      ? latestSem > currentSem
      : (tagName.isNotEmpty &&
          tagName.replaceFirst(RegExp(r'^[vV]'), '') != currentVersion);

  return AppUpdateInfo(
    currentVersion: currentVersion,
    latestVersion: tagName.replaceFirst(RegExp(r'^[vV]'), ''),
    tagName: tagName,
    releaseNotes: body.isEmpty ? 'See GitHub release page for details.' : body,
    downloadUrl: downloadUrl,
    releasePageUrl: htmlUrl,
    updateAvailable: hasUpdate,
    publishedAt: publishedAt,
    assetName: matchedAsset?['name'] as String?,
    assetSizeBytes: (matchedAsset?['size'] as num?)?.toInt() ?? 0,
  );
}

class AppUpdateService {
  AppUpdateService({
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
    this.throttleDuration = Duration.zero,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final Duration timeout;
  final Duration throttleDuration;

  Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version.isNotEmpty ? info.version : '2.0.0';
    } catch (_) {
      return '2.0.0';
    }
  }

  bool isCheckThrottled(String? lastCheckIso, {DateTime? now}) {
    if (lastCheckIso == null || lastCheckIso.isEmpty) return false;
    final last = DateTime.tryParse(lastCheckIso);
    if (last == null) return false;
    final current = now ?? DateTime.now().toUtc();
    return current.difference(last.toUtc()) < throttleDuration;
  }

  Future<({AppUpdateInfo? info, String? error})> checkLatestRelease({
    String? overrideCurrentVersion,
    UpdatePlatform? overridePlatform,
  }) async {
    final currentVersion = overrideCurrentVersion ?? await getCurrentVersion();
    try {
      final resp = await _client
          .get(
            Uri.parse(GitHubConfig.latestReleaseApiUrl),
            headers: {
              HttpHeaders.acceptHeader: 'application/vnd.github+json',
              HttpHeaders.cacheControlHeader: 'no-cache',
              HttpHeaders.userAgentHeader:
                  'YoMiTsu/$currentVersion (${GitHubConfig.repositoryUrl})',
            },
          )
          .timeout(timeout);

      if (resp.statusCode == 404) {
        return (
          info: AppUpdateInfo(
            currentVersion: currentVersion,
            latestVersion: currentVersion,
            tagName: 'v$currentVersion',
            releaseNotes: 'No GitHub release published yet.',
            downloadUrl: GitHubConfig.releasesPageUrl,
            releasePageUrl: GitHubConfig.releasesPageUrl,
            updateAvailable: false,
          ),
          error: null,
        );
      }
      if (resp.statusCode == 403 || resp.statusCode == 429) {
        return (
          info: null,
          error:
              'GitHub API rate limit reached (HTTP ${resp.statusCode}). Try again later.',
        );
      }
      if (resp.statusCode != 200) {
        return (
          info: null,
          error: 'GitHub API returned HTTP ${resp.statusCode}.',
        );
      }

      final parsed = parseGitHubReleaseJson(
        jsonBody: resp.body,
        currentVersion: currentVersion,
        platform: overridePlatform ?? currentUpdatePlatform(),
      );
      return (info: parsed, error: null);
    } catch (exc) {
      return (info: null, error: 'Update check failed: $exc');
    }
  }

  /// Fetches recent GitHub releases (`/releases?per_page=10`), falling back
  /// seamlessly to the bundled `CHANGELOG.md` asset when offline or rate-limited.
  Future<({List<ChangelogEntry> entries, bool usedOfflineFallback})>
      fetchReleaseHistory({
    String? overrideCurrentVersion,
    String? bundledChangelogMarkdown,
  }) async {
    final currentVersion = overrideCurrentVersion ?? await getCurrentVersion();
    try {
      final resp = await _client
          .get(
            Uri.parse(GitHubConfig.releasesListApiUrl),
            headers: {
              HttpHeaders.acceptHeader: 'application/vnd.github+json',
              HttpHeaders.cacheControlHeader: 'no-cache',
              HttpHeaders.userAgentHeader:
                  'YoMiTsu/$currentVersion (${GitHubConfig.repositoryUrl})',
            },
          )
          .timeout(timeout);

      if (resp.statusCode == 200) {
        final remote = parseGitHubReleasesListJson(resp.body);
        if (remote.isNotEmpty) {
          return (entries: remote, usedOfflineFallback: false);
        }
      }
    } catch (_) {
      // Fall through to bundled CHANGELOG.md below.
    }

    try {
      final localMd = bundledChangelogMarkdown ??
          await rootBundle.loadString('CHANGELOG.md');
      return (
        entries: parseChangelogMarkdown(localMd),
        usedOfflineFallback: true,
      );
    } catch (_) {
      return (entries: const <ChangelogEntry>[], usedOfflineFallback: true);
    }
  }

  /// True when an active download should stop gracefully at the next chunk.
  bool _cancelRequested = false;

  void cancelActiveDownload() {
    _cancelRequested = true;
  }

  /// Streams the platform release binary into a temporary directory while reporting
  /// live download fraction, percentage, and downloaded/total bytes.
  /// Supports live cancellation via [cancelActiveDownload].
  Future<UpdateDownloadProgress> downloadUpdateAsset(
    AppUpdateInfo info, {
    void Function(UpdateDownloadProgress progress)? onProgress,
    Directory? targetDirectory,
    bool Function()? isCancelled,
  }) async {
    _cancelRequested = false;
    final uri = Uri.tryParse(info.downloadUrl);
    if (uri == null || !uri.hasScheme) {
      const err = UpdateDownloadProgress(
        state: UpdateDownloadState.error,
        errorMessage: 'Invalid update download URL.',
      );
      onProgress?.call(err);
      return err;
    }

    IOSink? sink;
    Directory? updatesDir;
    try {
      final baseDir = targetDirectory ?? await getTemporaryDirectory();
      updatesDir = Directory(p.join(baseDir.path, 'yomitsu_update'));
      await updatesDir.create(recursive: true);

      final rawName = uri.pathSegments.isNotEmpty
          ? uri.pathSegments.last
          : 'yomitsu-${info.latestVersion}';
      final safeName = rawName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final destFile = File(p.join(updatesDir.path, safeName));
      if (destFile.existsSync()) {
        await destFile.delete();
      }

      final req = http.Request('GET', uri)
        ..headers[HttpHeaders.userAgentHeader] =
            'YoMiTsu/${info.currentVersion} (${GitHubConfig.repositoryUrl})';
      final response = await _client.send(req).timeout(const Duration(minutes: 2));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final fail = UpdateDownloadProgress(
          state: UpdateDownloadState.error,
          errorMessage: 'Download failed (HTTP ${response.statusCode}).',
        );
        onProgress?.call(fail);
        return fail;
      }

      final total = response.contentLength ?? 0;
      var received = 0;
      final startedAtMs = DateTime.now().millisecondsSinceEpoch;
      var lastEmitMs = 0;
      final out = destFile.openWrite();
      sink = out;

      onProgress?.call(
        UpdateDownloadProgress(
          state: UpdateDownloadState.downloading,
          fraction: 0.0,
          downloadedBytes: 0,
          totalBytes: total,
          speedBytesPerSec: 0.0,
        ),
      );

      await for (final chunk in response.stream) {
        if (_cancelRequested || (isCancelled?.call() ?? false)) {
          await out.close();
          sink = null;
          if (updatesDir.existsSync()) {
            await updatesDir.delete(recursive: true);
          }
          const cancelled = UpdateDownloadProgress(
            state: UpdateDownloadState.cancelled,
            errorMessage: 'Update download cancelled.',
          );
          onProgress?.call(cancelled);
          return cancelled;
        }
        out.add(chunk);
        received += chunk.length;
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        if (nowMs - lastEmitMs >= 80 || (total > 0 && received >= total)) {
          lastEmitMs = nowMs;
          final elapsedSec = ((nowMs - startedAtMs) / 1000.0).clamp(0.05, 3600.0);
          final frac = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
          onProgress?.call(
            UpdateDownloadProgress(
              state: UpdateDownloadState.downloading,
              fraction: frac,
              downloadedBytes: received,
              totalBytes: total,
              speedBytesPerSec: received / elapsedSec,
            ),
          );
        }
      }

      await out.flush();
      await out.close();
      sink = null;

      if (received < 1024) {
        if (destFile.existsSync()) await destFile.delete();
        final err = UpdateDownloadProgress(
          state: UpdateDownloadState.error,
          errorMessage: 'Downloaded file was empty or incomplete ($received bytes). Please retry.',
        );
        onProgress?.call(err);
        return err;
      }

      final done = UpdateDownloadProgress(
        state: UpdateDownloadState.readyToInstall,
        fraction: 1.0,
        downloadedBytes: received,
        totalBytes: total > 0 ? total : received,
        filePath: destFile.path,
      );
      onProgress?.call(done);
      return done;
    } catch (exc) {
      await sink?.close();
      // Remove any partial/corrupt download file so retries always start clean.
      try {
        final dir = updatesDir ??
            Directory(
              p.join(
                (targetDirectory ?? await getTemporaryDirectory()).path,
                'yomitsu_update',
              ),
            );
        if (dir.existsSync()) {
          await dir.delete(recursive: true);
        }
      } catch (_) {}
      final err = UpdateDownloadProgress(
        state: UpdateDownloadState.error,
        errorMessage: 'Download interrupted: $exc. Partial file cleaned up; please retry.',
      );
      onProgress?.call(err);
      return err;
    }
  }

  /// Extracts a downloaded `.tar.gz` or `.zip` archive into [stagingDir],
  /// guarding against path traversal entries.
  Future<Directory> extractUpdateArchive({
    required File archiveFile,
    required Directory stagingDir,
  }) async {
    if (stagingDir.existsSync()) {
      await stagingDir.delete(recursive: true);
    }
    await stagingDir.create(recursive: true);

    final bytes = await archiveFile.readAsBytes();
    final lower = archiveFile.path.toLowerCase();
    final Archive archive;
    if (lower.endsWith('.tar.gz') || lower.endsWith('.tgz')) {
      final tarBytes = GZipDecoder().decodeBytes(bytes);
      archive = TarDecoder().decodeBytes(tarBytes);
    } else if (lower.endsWith('.zip')) {
      archive = ZipDecoder().decodeBytes(bytes);
    } else {
      throw FormatException('Unsupported update archive format: ${archiveFile.path}');
    }

    final rootNorm = p.normalize(stagingDir.absolute.path);
    for (final entry in archive) {
      final targetPath = p.normalize(p.join(rootNorm, entry.name));
      if (!p.isWithin(rootNorm, targetPath) && targetPath != rootNorm) {
        continue; // ignore zip-slip path traversal entries
      }
      if (entry.isFile) {
        final outFile = File(targetPath);
        await outFile.parent.create(recursive: true);
        final content = entry.content as List<int>;
        await outFile.writeAsBytes(content, flush: true);
      } else {
        await Directory(targetPath).create(recursive: true);
      }
    }
    return stagingDir;
  }

  /// Triggers OS-native install/restart after a package finishes downloading.
  /// Returns `(ok: true, error: null)` on success. On desktop platforms, exits
  /// cleanly after spawning the detached updater script when [exitAfterLaunch] is true.
  Future<({bool ok, String? error})> installAndRestart({
    required File downloadedFile,
    UpdatePlatform? platform,
    bool exitAfterLaunch = true,
    int minPackageBytes = 1024 * 1024, // 1 MB integrity guard
  }) async {
    if (!downloadedFile.existsSync()) {
      return (ok: false, error: 'Downloaded update file is missing. Please download again.');
    }
    final sizeBytes = await downloadedFile.length();
    if (sizeBytes < minPackageBytes) {
      try {
        await downloadedFile.delete();
      } catch (_) {}
      return (
        ok: false,
        error:
            'Downloaded package is too small (${(sizeBytes / 1024).toStringAsFixed(1)} KB) and may be corrupt. Please re-download.',
      );
    }

    final target = platform ?? currentUpdatePlatform();
    if (target == UpdatePlatform.android) {
      final res = await SystemBridge.installApk(downloadedFile.path);
      return (ok: res.ok, error: res.error);
    }
    if (target == UpdatePlatform.ios) {
      return (
        ok: false,
        error: 'iOS unsigned IPAs must be installed via AltStore/SideStore/Sideloadly.',
      );
    }
    if (target == null) {
      return (ok: false, error: 'Unsupported platform for self-update.');
    }

    try {
      final tempDir = await getTemporaryDirectory();
      final lowerPath = downloadedFile.path.toLowerCase();
      final isMacDmg = target == UpdatePlatform.macos && lowerPath.endsWith('.dmg');
      var payloadDir = Directory(p.join(tempDir.path, 'universal_release_tracker_stage'));

      if (!isMacDmg) {
        await extractUpdateArchive(archiveFile: downloadedFile, stagingDir: payloadDir);

        // Linux tarball wraps files in `bundle/` — locate inner root if present.
        final nestedBundle = Directory(p.join(payloadDir.path, 'bundle'));
        if (nestedBundle.existsSync()) {
          payloadDir = nestedBundle;
        } else if (target == UpdatePlatform.macos) {
          final appDir = payloadDir
              .listSync()
              .whereType<Directory>()
              .where((d) => d.path.endsWith('.app'))
              .toList();
          if (appDir.isNotEmpty) payloadDir = appDir.first;
        }
      }

      final executablePath = Platform.resolvedExecutable;
      final installDir = target == UpdatePlatform.macos
          ? File(executablePath).parent.parent.parent.path
          : File(executablePath).parent.path;

      final scriptExt = target == UpdatePlatform.windows ? 'bat' : 'sh';
      final scriptFile = File(
        p.join(tempDir.path, 'yomitsu_apply_update.$scriptExt'),
      );
      final scriptContent = buildDesktopUpdaterScript(
        platform: target,
        currentPid: pid,
        stagingDir: isMacDmg ? downloadedFile.path : payloadDir.path,
        installDir: installDir,
        executablePath: executablePath,
        isMacDmg: isMacDmg,
      );
      await scriptFile.writeAsString(scriptContent, flush: true);

      if (target == UpdatePlatform.windows) {
        await Process.start(
          'cmd',
          ['/c', scriptFile.path],
          mode: ProcessStartMode.detached,
        );
      } else {
        await Process.run('chmod', ['+x', scriptFile.path]);
        await Process.start(
          'sh',
          [scriptFile.path],
          mode: ProcessStartMode.detached,
        );
      }

      if (exitAfterLaunch) {
        // Give the detached shell/batch script a beat to start before terminating.
        await Future<void>.delayed(const Duration(milliseconds: 250));
        exit(0);
      }
      return (ok: true, error: null);
    } catch (exc) {
      return (ok: false, error: 'Failed to apply update: $exc');
    }
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

/// Generates a detached `.sh` (Linux/macOS) or `.bat` (Windows) self-update script
/// that waits for [currentPid] to exit, replaces files in [installDir] with
/// [stagingDir], and relaunches [executablePath].
String buildDesktopUpdaterScript({
  required UpdatePlatform platform,
  required int currentPid,
  required String stagingDir,
  required String installDir,
  required String executablePath,
  bool isMacDmg = false,
}) {
  if (platform == UpdatePlatform.windows) {
    final escStage = stagingDir.replaceAll('"', '');
    final escInstall = installDir.replaceAll('"', '');
    final escExe = executablePath.replaceAll('"', '');
    return '''@echo off
setlocal
:waitloop
tasklist /FI "PID eq $currentPid" 2>NUL | find "$currentPid" >NUL
if "%ERRORLEVEL%"=="0" (
  timeout /t 1 /nobreak >NUL
  goto waitloop
)
xcopy /E /Y /I "$escStage\\*" "$escInstall\\" >NUL
start "" "$escExe"
rmdir /S /Q "$escStage" >NUL 2>&1
del "%~f0" >NUL 2>&1
''';
  }

  String shQuote(String s) => "'${s.replaceAll("'", "'\\''")}'";
  final qStage = shQuote(stagingDir);
  final qInstall = shQuote(installDir);
  final qExe = shQuote(executablePath);

  if (platform == UpdatePlatform.macos) {
    if (isMacDmg) {
      return '''#!/bin/sh
set -e
while kill -0 $currentPid 2>/dev/null; do sleep 0.3; done
MOUNT_POINT="/Volumes/YoMiTsu_Update_\$\$"
hdiutil attach $qStage -mountpoint "\$MOUNT_POINT" -nobrowse -quiet
APP_SRC="\$MOUNT_POINT/YoMiTsu.app"
DEST=$qInstall
if [ ! -d "\$DEST" ]; then DEST="/Applications/YoMiTsu.app"; fi
rm -rf "\$DEST"
cp -R "\$APP_SRC" "\$DEST"
xattr -cr "\$DEST" || true
hdiutil detach "\$MOUNT_POINT" -quiet || true
rm -f $qStage
open -n "\$DEST" || (nohup $qExe >/dev/null 2>&1 &)
rm -f "\$0"
''';
    }
    return '''#!/bin/sh
set -e
while kill -0 $currentPid 2>/dev/null; do sleep 0.3; done
rm -rf $qInstall
cp -R $qStage $qInstall
xattr -cr $qInstall || true
open -n $qInstall || (nohup $qExe >/dev/null 2>&1 &)
rm -rf $qStage
rm -f "\$0"
''';
  }

  return '''#!/bin/sh
set -e
while kill -0 $currentPid 2>/dev/null; do sleep 0.3; done
cp -Rf $qStage/. $qInstall/
chmod +x $qExe || true
nohup $qExe >/dev/null 2>&1 &
rm -rf $qStage
rm -f "\$0"
''';
}
