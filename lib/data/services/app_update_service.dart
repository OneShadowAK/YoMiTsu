import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pub_semver/pub_semver.dart';

import '../../core/github_config.dart';

enum UpdatePlatform { android, linux, windows, macos, ios }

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
  });

  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String releaseNotes;
  final String downloadUrl;
  final String releasePageUrl;
  final bool updateAvailable;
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
      findBySuffix(['.tar.gz', '.appimage', '.pkg.tar.zst']) ?? fallbackHtmlUrl,
    UpdatePlatform.windows =>
      findBySuffix(['.exe', '.zip'], nameHint: 'windows') ??
          findBySuffix(['.exe', '.zip']) ??
          fallbackHtmlUrl,
    UpdatePlatform.macos =>
      findBySuffix(['.dmg', '.zip'], nameHint: 'macos') ??
          findBySuffix(['.dmg', '.zip']) ??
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
  );
}

class AppUpdateService {
  AppUpdateService({
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
    this.throttleDuration = const Duration(hours: 6),
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final Duration timeout;
  final Duration throttleDuration;

  Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version.isNotEmpty ? info.version : '1.2.0';
    } catch (_) {
      return '1.2.0';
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
              HttpHeaders.userAgentHeader:
                  'UniversalReleaseTracker/$currentVersion (${GitHubConfig.repositoryUrl})',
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
              HttpHeaders.userAgentHeader:
                  'UniversalReleaseTracker/$currentVersion (${GitHubConfig.repositoryUrl})',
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

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
