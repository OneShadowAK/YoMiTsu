import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/anti_bot_http_client.dart';
import 'app_theme.dart';

/// Modal in-app WebView dialog allowing the user to interactively complete a
/// site verification / Turnstile check once. On completion, extracts session
/// cookies (`cf_clearance`) and `navigator.userAgent` into [AntiBotHttpClient]
/// so subsequent HTTP catalog, chapter, and episode requests proceed seamlessly.
class VerificationWebViewDialog extends StatefulWidget {
  const VerificationWebViewDialog({
    super.key,
    required this.url,
    required this.sourceName,
  });

  final String url;
  final String sourceName;

  /// Opens the verification modal and returns `true` when verified cookies were captured.
  static Future<bool> show(
    BuildContext context, {
    required String url,
    required String sourceName,
  }) async {
    final res = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF0F111A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.88,
        child: VerificationWebViewDialog(url: url, sourceName: sourceName),
      ),
    );
    return res == true;
  }

  @override
  State<VerificationWebViewDialog> createState() =>
      _VerificationWebViewDialogState();
}

class _VerificationWebViewDialogState extends State<VerificationWebViewDialog> {
  InAppWebViewController? _webCtrl;
  double _progress = 0;
  bool _capturing = false;
  bool _autoCaptured = false;
  String _statusText = 'Complete the site verification below, then tap Done.';

  bool get _supportsEmbeddedWebView =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows;

  Future<void> _captureAndClose({bool manual = true}) async {
    if (_capturing) return;
    final ctrl = _webCtrl;
    if (ctrl == null) {
      Navigator.of(context).pop(false);
      return;
    }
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
    if (_autoCaptured || _webCtrl == null) return;
    try {
      final titleRaw = await _webCtrl!.getTitle() ?? '';
      final htmlRaw = await _webCtrl!.evaluateJavascript(
        source: 'document.documentElement ? document.documentElement.innerText.slice(0, 600) : ""',
      );
      final combined = '$titleRaw ${htmlRaw is String ? htmlRaw : ''}'.toLowerCase();
      final stillBlocked = combined.contains('just a moment') ||
          combined.contains('checking your browser') ||
          combined.contains('attention required') ||
          combined.contains('verify you are human');

      final cookies = await CookieManager.instance().getCookies(
        url: WebUri(widget.url),
      );
      final hasClearance = cookies.any((c) => c.name == 'cf_clearance');
      if (hasClearance && !stillBlocked && mounted) {
        _autoCaptured = true;
        setState(() => _statusText = 'Verification complete! Saving session…');
        await _captureAndClose(manual: false);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Row(
            children: [
              const Icon(Icons.verified_user_outlined, color: AppTheme.amberGlow),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Verify ${widget.sourceName}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                      ),
                    ),
                    Text(
                      _statusText,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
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
        if (_progress < 1.0 && _supportsEmbeddedWebView)
          LinearProgressIndicator(value: _progress > 0 ? _progress : null),
        const Divider(height: 1),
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
