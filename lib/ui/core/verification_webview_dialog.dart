import 'dart:async';
import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/anti_bot_http_client.dart';
import 'app_theme.dart';
import 'yomitsu_toast.dart';

/// Kotatsu-Redo-inspired single-session coordinator preventing duplicate captcha
/// dialogs or infinite verification loops when a host repeatedly rejects clearance.
class CaptchaSessionCoordinator {
  CaptchaSessionCoordinator._();
  static final CaptchaSessionCoordinator instance = CaptchaSessionCoordinator._();

  static const Duration failureCooldown = Duration(seconds: 45);
  static const Duration successCooldown = Duration(seconds: 12);

  final Map<String, DateTime> _recentFailureAt = {};
  final Map<String, DateTime> _recentSuccessAt = {};
  bool _active = false;

  bool get isActive => _active;

  bool canPromptForDomain(String urlOrDomain, {DateTime? now}) {
    final domain = AntiBotHttpClient.normalizeDomain(urlOrDomain);
    final ts = now ?? DateTime.now();
    final failed = _recentFailureAt[domain];
    if (failed != null && ts.difference(failed) < failureCooldown) {
      return false;
    }
    final succeeded = _recentSuccessAt[domain];
    if (succeeded != null && ts.difference(succeeded) < successCooldown) {
      return false;
    }
    return !_active;
  }

  void markStarted() => _active = true;

  void markResult(String urlOrDomain, {required bool success, DateTime? now}) {
    _active = false;
    final domain = AntiBotHttpClient.normalizeDomain(urlOrDomain);
    final ts = now ?? DateTime.now();
    if (success) {
      _recentSuccessAt[domain] = ts;
      _recentFailureAt.remove(domain);
    } else {
      _recentFailureAt[domain] = ts;
    }
  }

  void resetForTesting() {
    _active = false;
    _recentFailureAt.clear();
    _recentSuccessAt.clear();
  }
}

/// Tier 2 interactive in-app **`Verify & Unlock Source`** WebView sheet modeled on
/// Kotatsu-Redo's captcha handler:
/// - Displays a dark status pill explaining that YoMiTsu auto-returns once solved.
/// - Polls `CookieManager` (`cf_clearance` / DDoS-Guard cookies) and DOM clearance
///   every **500ms** while the user completes verification.
/// - Automatically persists cookies + `navigator.userAgent` into [AntiBotHttpClient],
///   closes the WebView, fires a dark [YoMiTsuToast] (`"Source verified! Loading content..."`),
///   and returns `true` so the caller immediately resumes loading the series/episode.
class VerificationWebViewDialog extends StatefulWidget {
  const VerificationWebViewDialog({
    super.key,
    required this.url,
    required this.sourceName,
  });

  final String url;
  final String sourceName;

  static const String guidanceText =
      'Complete verification below — YoMiTsu will automatically return you to the series once solved';

  /// Returns `true` when verified cookies were captured and saved.
  static Future<bool> show(
    BuildContext context, {
    required String url,
    required String sourceName,
  }) async {
    final coord = CaptchaSessionCoordinator.instance;
    if (coord.isActive) return false;
    coord.markStarted();
    bool verified = false;
    try {
      final res = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: const Color(0xFF0F111A),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => FractionallySizedBox(
          heightFactor: 0.90,
          child: VerificationWebViewDialog(url: url, sourceName: sourceName),
        ),
      );
      verified = res == true;
    } finally {
      coord.markResult(url, success: verified);
    }
    if (verified && context.mounted) {
      YoMiTsuToast.show(
        context,
        'Source verified! Loading content...',
        subtitle: sourceName,
        kind: YoMiTsuToastKind.success,
      );
    }
    return verified;
  }

  @override
  State<VerificationWebViewDialog> createState() =>
      _VerificationWebViewDialogState();
}

class _VerificationWebViewDialogState extends State<VerificationWebViewDialog> {
  InAppWebViewController? _webCtrl;
  Timer? _pollTimer;
  double _progress = 0;
  bool _capturing = false;
  bool _autoCaptured = false;
  String _statusText = VerificationWebViewDialog.guidanceText;

  bool get _supportsEmbeddedWebView =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows;

  @override
  void initState() {
    super.initState();
    if (_supportsEmbeddedWebView) {
      _pollTimer = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => _checkIfCleared(),
      );
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _captureAndClose({bool manual = true}) async {
    if (_capturing) return;
    final ctrl = _webCtrl;
    if (ctrl == null) {
      Navigator.of(context).pop(false);
      return;
    }
    _pollTimer?.cancel();
    setState(() => _capturing = true);
    try {
      final cookieList = await CookieManager.instance().getCookies(
        url: WebUri(widget.url),
      );
      final docCookieRaw = await ctrl.evaluateJavascript(
        source: 'document.cookie || ""',
      );
      final uaRaw = await ctrl.evaluateJavascript(
        source: 'navigator.userAgent || ""',
      );

      final cookieParts = <String>[
        for (final c in cookieList) '${c.name}=${c.value}',
        if (docCookieRaw is String && docCookieRaw.trim().isNotEmpty)
          docCookieRaw.trim(),
      ];
      final combined = cookieParts.join('; ');
      final ua = uaRaw is String ? uaRaw : null;

      await AntiBotHttpClient.shared.saveVerifiedSession(
        urlOrDomain: widget.url,
        cookieHeader: combined,
        userAgent: ua,
      );

      if (!mounted) return;
      if (combined.isNotEmpty || manual) {
        Navigator.of(context).pop(combined.isNotEmpty);
      } else {
        setState(() => _capturing = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _capturing = false;
          _statusText = 'Could not read session cookies yet. Try again after the page finishes loading.';
        });
      }
    }
  }

  Future<void> _checkIfCleared() async {
    if (_autoCaptured || _capturing || _webCtrl == null || !mounted) return;
    try {
      final titleRaw = await _webCtrl!.getTitle() ?? '';
      final htmlRaw = await _webCtrl!.evaluateJavascript(
        source: 'document.documentElement ? document.documentElement.innerText.slice(0, 600) : ""',
      );
      final combined = '$titleRaw ${htmlRaw is String ? htmlRaw : ''}'.toLowerCase();
      final stillBlocked = combined.contains('just a moment') ||
          combined.contains('checking your browser') ||
          combined.contains('attention required') ||
          combined.contains('verify you are human') ||
          combined.contains('ddos-guard');

      final cookies = await CookieManager.instance().getCookies(
        url: WebUri(widget.url),
      );
      final hasClearance = cookies.any(
        (c) =>
            c.name == 'cf_clearance' ||
            c.name.startsWith('__ddg1') ||
            c.name.startsWith('__ddg2') ||
            c.name.startsWith('__ddg8'),
      );
      if (hasClearance && !stillBlocked && mounted) {
        _autoCaptured = true;
        setState(() => _statusText = 'Verification complete! Saving session & returning…');
        await _captureAndClose(manual: false);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
          child: Row(
            children: [
              const Icon(Icons.lock_open_rounded, color: AppTheme.amberGlow, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Verify & Unlock Source • ${widget.sourceName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: _capturing ? null : () => _captureAndClose(manual: true),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
        // Dark status pill matching Kotatsu-Redo guidance spec
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF161923),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF2D3348)),
            ),
            child: Row(
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF00E5FF),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _statusText,
                    style: const TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_progress < 1.0 && _supportsEmbeddedWebView)
          LinearProgressIndicator(value: _progress > 0 ? _progress : null),
        const Divider(height: 1, color: Colors.white12),
        Expanded(
          child: _supportsEmbeddedWebView
              ? InAppWebView(
                  initialUrlRequest: URLRequest(url: WebUri(widget.url)),
                  initialSettings: InAppWebViewSettings(
                    javaScriptEnabled: true,
                    domStorageEnabled: true,
                    thirdPartyCookiesEnabled: true,
                    userAgent: AntiBotHttpClient.shared.userAgentFor(widget.url),
                  ),
                  onWebViewCreated: (ctrl) => _webCtrl = ctrl,
                  onProgressChanged: (_, p) {
                    if (mounted) setState(() => _progress = p / 100.0);
                  },
                  onLoadStop: (_, _) => _checkIfCleared(),
                )
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.public, size: 48, color: AppTheme.amberGlow),
                        const SizedBox(height: 12),
                        const Text(
                          'Embedded WebView verification runs natively on Android, iOS, macOS, and Windows.\n'
                          'On Linux desktop, open this page in your browser to inspect it.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: () {
                            final uri = Uri.tryParse(widget.url);
                            if (uri != null) {
                              launchUrl(uri, mode: LaunchMode.externalApplication);
                            }
                          },
                          icon: const Icon(Icons.open_in_new),
                          label: const Text('Open in Browser'),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
