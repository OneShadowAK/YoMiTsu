import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/config/github_config.dart';
import '../../core/storage/secure_vault.dart';

enum IssueReportType {
  brokenSource('Broken Source', 'type:broken-source'),
  bug('Bug / Glitch', 'type:bug'),
  featureRequest('Missing Feature', 'type:feature-request'),
  improvement('Improvement', 'type:improvement');

  const IssueReportType(this.label, this.githubLabel);
  final String label;
  final String githubLabel;
}

enum IssuePanelScope {
  yomitsuOneNovel('YoMiTsu One Novel', 'panel:yomitsu-one-novel'),
  novel('Novel', 'panel:novel'),
  comic('Comic', 'panel:comic'),
  anime('Anime', 'panel:anime'),
  donghua('Donghua', 'panel:donghua'),
  drama('Drama', 'panel:drama'),
  tracker('Tracker', 'panel:tracker'),
  wiki('Wiki', 'panel:wiki'),
  discussion('Discussion', 'panel:discussion'),
  general('Updater / General', 'panel:general');

  const IssuePanelScope(this.label, this.githubLabel);
  final String label;
  final String githubLabel;
}

class IssueSubmissionResult {
  const IssueSubmissionResult({
    required this.ok,
    this.issueNumber,
    this.issueUrl,
    this.screenshotUrl,
    this.usedWebFallback = false,
    this.prefilledUrl,
    this.error,
  });

  final bool ok;
  final int? issueNumber;
  final String? issueUrl;
  final String? screenshotUrl;
  final bool usedWebFallback;
  final String? prefilledUrl;
  final String? error;
}

/// Submits bug, broken-source, and feature reports straight to `YoMitsuApp/YoMiTsu`
/// with optional screenshot attachment upload to `.github/issue-attachments/`.
///
/// Security note: no GitHub token is ever hardcoded into the client binary.
/// Direct API creation uses either:
/// - `--dart-define=YOMITSU_ISSUE_RELAY_URL=...` (optional backend relay), or
/// - `--dart-define=YOMITSU_ISSUE_TOKEN=...`, or
/// - an optional user-supplied token stored encrypted inside [SecureVault].
/// When unauthenticated, returns a pre-filled GitHub `issues/new` URL fallback.
class GitHubIssueReporterService {
  GitHubIssueReporterService({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  static const String secureTokenKey = 'github_issue_reporter_token';
  static const String _envToken = String.fromEnvironment('YOMITSU_ISSUE_TOKEN');
  static const String _envRelayUrl = String.fromEnvironment('YOMITSU_ISSUE_RELAY_URL');

  final http.Client _client;
  final bool _ownsClient;

  void close() {
    if (_ownsClient) _client.close();
  }

  static Future<String> resolveVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) return info.version;
    } catch (_) {}
    return '3.5.1';
  }

  static Future<String?> loadConfiguredToken() async {
    if (_envToken.trim().isNotEmpty) return _envToken.trim();
    try {
      final stored = await SecureVault.instance.read(secureTokenKey);
      if (stored != null && stored.trim().isNotEmpty) return stored.trim();
    } catch (_) {}
    return null;
  }

  static Future<void> saveUserToken(String token) async {
    try {
      if (token.trim().isEmpty) {
        await SecureVault.instance.delete(secureTokenKey);
      } else {
        await SecureVault.instance.write(secureTokenKey, token.trim());
      }
    } catch (_) {}
  }

  static List<String> buildLabels({
    required IssueReportType type,
    required IssuePanelScope panel,
  }) =>
      [type.githubLabel, panel.githubLabel, 'source:in-app-report'];

  static String buildIssueMarkdownBody({
    required IssueReportType type,
    required IssuePanelScope panel,
    required String description,
    String? affectedSource,
    bool includeDiagnostics = true,
    String? appVersion,
    String? platformName,
    String? errorTrace,
    String? screenshotUrl,
    bool hasUnuploadedLocalScreenshot = false,
  }) {
    final buf = StringBuffer()
      ..writeln('### Report Summary')
      ..writeln('- **Type:** ${type.label}')
      ..writeln('- **Affected Panel:** ${panel.label}');
    if (affectedSource != null && affectedSource.trim().isNotEmpty) {
      buf.writeln('- **Affected Source:** ${affectedSource.trim()}');
    }
    buf
      ..writeln()
      ..writeln('### Description')
      ..writeln(description.trim());

    if (screenshotUrl != null && screenshotUrl.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('### Screenshot')
        ..writeln('![Screenshot]($screenshotUrl)');
    } else if (hasUnuploadedLocalScreenshot) {
      buf
        ..writeln()
        ..writeln('### Screenshot')
        ..writeln('_(Attach your selected screenshot file here before submitting on GitHub.)_');
    }

    if (includeDiagnostics) {
      final ver = appVersion ?? '3.5.1';
      final os = platformName ?? Platform.operatingSystem;
      buf
        ..writeln()
        ..writeln('### Diagnostics')
        ..writeln('- **App Version:** `v$ver`')
        ..writeln('- **Platform:** `$os`');
      if (errorTrace != null && errorTrace.trim().isNotEmpty) {
        buf
          ..writeln()
          ..writeln('```text')
          ..writeln(errorTrace.trim())
          ..writeln('```');
      }
    }
    buf
      ..writeln()
      ..writeln('---')
      ..writeln('_Submitted via YoMiTsu in-app Feedback Reporter._');
    return buf.toString();
  }

  static Uri buildPrefilledIssueUrl({
    required String title,
    required String body,
    required List<String> labels,
  }) {
    return Uri.https(
      'github.com',
      '/${GitHubConfig.owner}/${GitHubConfig.repo}/issues/new',
      {
        'title': title.trim(),
        'body': body,
        'labels': labels.join(','),
      },
    );
  }

  Future<String?> uploadScreenshotToGitHub({
    required List<int> bytes,
    required String fileName,
    required String token,
  }) async {
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final stamp = DateTime.now().toUtc().millisecondsSinceEpoch;
    final repoPath = '.github/issue-attachments/${stamp}_$safeName';
    final apiUri = Uri.parse(
      'https://api.github.com/repos/${GitHubConfig.owner}/${GitHubConfig.repo}/contents/$repoPath',
    );
    final resp = await _client
        .put(
          apiUri,
          headers: {
            HttpHeaders.authorizationHeader: 'Bearer $token',
            HttpHeaders.acceptHeader: 'application/vnd.github+json',
            HttpHeaders.contentTypeHeader: 'application/json',
            HttpHeaders.userAgentHeader: 'YoMiTsu-IssueReporter/3.5.1',
          },
          body: jsonEncode({
            'message': 'chore(issues): attach screenshot $safeName',
            'content': base64Encode(bytes),
          }),
        )
        .timeout(const Duration(seconds: 30));
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final content = decoded['content'] as Map<String, dynamic>?;
      final downloadUrl = content?['download_url']?.toString();
      if (downloadUrl != null && downloadUrl.isNotEmpty) return downloadUrl;
      return 'https://raw.githubusercontent.com/${GitHubConfig.owner}/${GitHubConfig.repo}/main/$repoPath';
    }
    return null;
  }

  Future<IssueSubmissionResult> submitIssue({
    required IssueReportType type,
    required IssuePanelScope panel,
    required String title,
    required String description,
    String? affectedSource,
    bool includeDiagnostics = true,
    String? errorTrace,
    List<int>? screenshotBytes,
    String? screenshotFileName,
    String? overrideToken,
  }) async {
    final version = await resolveVersion();
    final labels = buildLabels(type: type, panel: panel);
    final formattedTitle = '[${panel.label}] ${title.trim()}';
    final token = (overrideToken?.trim().isNotEmpty == true)
        ? overrideToken!.trim()
        : await loadConfiguredToken();

    // 1. Optional backend relay URL
    if (_envRelayUrl.trim().isNotEmpty && (token == null || token.isEmpty)) {
      try {
        final resp = await _client
            .post(
              Uri.parse(_envRelayUrl.trim()),
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({
                'title': formattedTitle,
                'labels': labels,
                'type': type.name,
                'panel': panel.name,
                'affected_source': affectedSource,
                'description': description,
                'include_diagnostics': includeDiagnostics,
                'app_version': version,
                'platform': Platform.operatingSystem,
                'error_trace': errorTrace,
                if (screenshotBytes != null)
                  'screenshot_base64': base64Encode(screenshotBytes),
                'screenshot_name': ?screenshotFileName,
              }),
            )
            .timeout(const Duration(seconds: 30));
        if (resp.statusCode >= 200 && resp.statusCode < 300) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          return IssueSubmissionResult(
            ok: true,
            issueNumber: data['number'] as int?,
            issueUrl: data['html_url']?.toString(),
            screenshotUrl: data['screenshot_url']?.toString(),
          );
        }
      } catch (_) {
        // Fall back cleanly below.
      }
    }

    // 2. Direct GitHub REST API (when user or build configured a token)
    if (token != null && token.isNotEmpty) {
      try {
        String? uploadedScreenshotUrl;
        if (screenshotBytes != null && screenshotBytes.isNotEmpty) {
          uploadedScreenshotUrl = await uploadScreenshotToGitHub(
            bytes: screenshotBytes,
            fileName: screenshotFileName ?? 'screenshot.png',
            token: token,
          );
        }
        final body = buildIssueMarkdownBody(
          type: type,
          panel: panel,
          description: description,
          affectedSource: affectedSource,
          includeDiagnostics: includeDiagnostics,
          appVersion: version,
          errorTrace: errorTrace,
          screenshotUrl: uploadedScreenshotUrl,
          hasUnuploadedLocalScreenshot:
              screenshotBytes != null && uploadedScreenshotUrl == null,
        );
        final issueResp = await _client
            .post(
              Uri.parse(
                'https://api.github.com/repos/${GitHubConfig.owner}/${GitHubConfig.repo}/issues',
              ),
              headers: {
                HttpHeaders.authorizationHeader: 'Bearer $token',
                HttpHeaders.acceptHeader: 'application/vnd.github+json',
                HttpHeaders.contentTypeHeader: 'application/json',
                HttpHeaders.userAgentHeader: 'YoMiTsu-IssueReporter/$version',
              },
              body: jsonEncode({
                'title': formattedTitle,
                'body': body,
                'labels': labels,
              }),
            )
            .timeout(const Duration(seconds: 25));

        if (issueResp.statusCode == 201 || issueResp.statusCode == 200) {
          final json = jsonDecode(issueResp.body) as Map<String, dynamic>;
          return IssueSubmissionResult(
            ok: true,
            issueNumber: json['number'] as int?,
            issueUrl: json['html_url']?.toString(),
            screenshotUrl: uploadedScreenshotUrl,
          );
        }
        final prefilled = buildPrefilledIssueUrl(
          title: formattedTitle,
          body: body,
          labels: labels,
        );
        return IssueSubmissionResult(
          ok: false,
          usedWebFallback: true,
          prefilledUrl: prefilled.toString(),
          error: 'GitHub API HTTP ${issueResp.statusCode}. Prepared pre-filled web form instead.',
        );
      } catch (e) {
        final body = buildIssueMarkdownBody(
          type: type,
          panel: panel,
          description: description,
          affectedSource: affectedSource,
          includeDiagnostics: includeDiagnostics,
          appVersion: version,
          errorTrace: errorTrace,
          hasUnuploadedLocalScreenshot: screenshotBytes != null,
        );
        final prefilled = buildPrefilledIssueUrl(
          title: formattedTitle,
          body: body,
          labels: labels,
        );
        return IssueSubmissionResult(
          ok: false,
          usedWebFallback: true,
          prefilledUrl: prefilled.toString(),
          error: 'Direct submit failed ($e). Prepared pre-filled web form instead.',
        );
      }
    }

    // 3. Unauthenticated pre-filled GitHub issues/new URL fallback
    final body = buildIssueMarkdownBody(
      type: type,
      panel: panel,
      description: description,
      affectedSource: affectedSource,
      includeDiagnostics: includeDiagnostics,
      appVersion: version,
      errorTrace: errorTrace,
      hasUnuploadedLocalScreenshot: screenshotBytes != null,
    );
    final prefilled = buildPrefilledIssueUrl(
      title: formattedTitle,
      body: body,
      labels: labels,
    );
    return IssueSubmissionResult(
      ok: true,
      usedWebFallback: true,
      prefilledUrl: prefilled.toString(),
    );
  }
}
