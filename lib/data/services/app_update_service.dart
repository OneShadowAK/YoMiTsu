import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pub_semver/pub_semver.dart';

import '../../core/github_config.dart';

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

/// Strips a leading `v`/`V` prefix and parses semver safely.
Version? tryParseSemver(String raw) {
  final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
  try {
    return Version.parse(cleaned);
  } on FormatException {
    return null;
  }
}

/// Selects the best platform release asset URL, falling back to `html_url`.
String selectReleaseAssetUrl({
  required List<Map<String, Object?>> assets,
  required String fallbackHtmlUrl,
  required bool isAndroid,
  required bool isLinux,
}) {
  String? findBySuffix(List<String> suffixes) {
    for (final suffix in suffixes) {
      for (final asset in assets) {
        final name = (asset['name'] as String? ?? '').toLowerCase();
        final url = asset['browser_download_url'] as String?;
        if (name.endsWith(suffix) && url != null && url.startsWith('http')) {
          return url;
        }
      }
    }
    return null;
  }

  if (isAndroid) {
    return findBySuffix(['.apk']) ?? fallbackHtmlUrl;
  }
  if (isLinux) {
    return findBySuffix(['.tar.gz', '.appimage', '.pkg.tar.zst']) ?? fallbackHtmlUrl;
  }
  return fallbackHtmlUrl;
}

/// Pure parser for GitHub Releases `/releases/latest` JSON responses.
AppUpdateInfo parseGitHubReleaseJson({
  required String jsonBody,
  required String currentVersion,
  required bool isAndroid,
  required bool isLinux,
}) {
  final root = jsonDecode(jsonBody) as Map<String, Object?>;
  final tagName = (root['tag_name'] as String? ?? '').trim();
  final body = (root['body'] as String? ?? '').trim();
  final htmlUrl =
      (root['html_url'] as String?) ?? GitHubConfig.releasesPageUrl;

  final rawAssets = root['assets'];
  final assets = rawAssets is List<Object?>
      ? rawAssets.whereType<Map<String, Object?>>().toList()
      : const <Map<String, Object?>>[];

  final downloadUrl = selectReleaseAssetUrl(
    assets: assets,
    fallbackHtmlUrl: htmlUrl,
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

/// Queries GitHub Releases to check for newer Android/Linux app builds.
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
      return info.version.isNotEmpty ? info.version : '1.0.0';
    } catch (_) {
      return '1.0.0';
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
    bool? overrideIsAndroid,
    bool? overrideIsLinux,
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
          error: 'GitHub API rate limit reached (HTTP ${resp.statusCode}). Try again later.',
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
        isAndroid: overrideIsAndroid ?? Platform.isAndroid,
        isLinux: overrideIsLinux ?? Platform.isLinux,
      );
      return (info: parsed, error: null);
    } catch (exc) {
      return (info: null, error: 'Update check failed: $exc');
    }
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
