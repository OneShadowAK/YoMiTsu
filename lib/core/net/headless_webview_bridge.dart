import 'dart:async';
import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../data/services/anti_bot_http_client.dart';

/// Silent off-screen WebView bridge modeled on Kotatsu-Redo's background
/// cookie/DOM solver:
/// 1. Solves Cloudflare / JS challenges silently in the background (`cf_clearance`).
/// 2. Strips third-party comment widgets (`Disqus`, `fb-comments`, etc.) and web
///    push notification scripts (`OneSignal`, `PushEngage`, `izooto`, etc.) so
///    reading/watching never triggers external website comment popups or redirects.
class HeadlessWebViewBridge {
  HeadlessWebViewBridge._();
  static final HeadlessWebViewBridge instance = HeadlessWebViewBridge._();

  static const String stripExternalCommentsAndPushJs = r'''
    (function() {
      try {
        // Override browser Notification API so third-party sites can never push popups
        if (window.Notification) {
          window.Notification.requestPermission = function() { return Promise.resolve('denied'); };
          Object.defineProperty(window.Notification, 'permission', { get: function() { return 'denied'; } });
        }
        if (navigator.serviceWorker && navigator.serviceWorker.register) {
          navigator.serviceWorker.register = function() {
            return Promise.reject(new Error('Blocked by YoMiTsu Shields'));
          };
        }
        const removeSelectors = [
          '#disqus_thread', '.disqus_thread', 'iframe[src*="disqus.com"]',
          '.fb-comments', 'iframe[src*="facebook.com/plugins/comments"]',
          '#comments', '.comments-area', '.comment-respond', '#respond',
          'script[src*="onesignal"]', 'script[src*="pushengage"]',
          'script[src*="izooto"]', 'script[src*="webpush"]',
          'script[src*="cleverpush"]', 'script[src*="subscribers.com"]',
          '.onesignal-slidedown-container', '#onesignal-slidedown-container',
          '.social-share', '.share-buttons', '.sharethis-inline-share-buttons'
        ];
        for (const sel of removeSelectors) {
          document.querySelectorAll(sel).forEach(el => el.remove());
        }
      } catch (_) {}
    })();
  ''';

  static final List<String> blockedExternalCommentAndPushHosts = const [
    'disqus.com',
    'disquscdn.com',
    'onesignal.com',
    'pushengage.com',
    'izooto.com',
    'cleverpush.com',
    'subscribers.com',
    'webpushr.com',
    'pushcrew.com',
    'gravitec.net',
    'truepush.com',
  ];

  static bool isBlockedCommentOrPushUrl(String url) {
    final low = url.toLowerCase();
    return blockedExternalCommentAndPushHosts.any((h) => low.contains(h));
  }

  /// Removes third-party comment widgets, push scripts, and social share links
  /// from raw HTML before parsing or rendering inside WebViews.
  static String sanitizeExternalHtml(String html) {
    var out = html;
    out = out.replaceAll(
      RegExp(
        r'<script[^>]+(?:onesignal|pushengage|izooto|webpush|cleverpush|disqus)[^>]*>[\s\S]*?</script>',
        caseSensitive: false,
      ),
      '',
    );
    return out;
  }

  bool get isSupported =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows;

  /// Silently loads [url] inside an invisible `HeadlessInAppWebView`, waits for
  /// Cloudflare/JS rendering to clear, stores `cf_clearance` cookies & UA in
  /// [AntiBotHttpClient.shared], and returns the rendered HTML (or `null` on timeout).
  Future<String?> solveAndFetchHtml(
    String url, {
    Duration timeout = const Duration(seconds: 16),
  }) async {
    if (!isSupported) return null;
    final completer = Completer<String?>();
    HeadlessInAppWebView? headless;
    Timer? pollTimer;
    Timer? hardTimeout;
    var done = false;

    Future<void> finish(String? html) async {
      if (done) return;
      done = true;
      pollTimer?.cancel();
      hardTimeout?.cancel();
      try {
        await headless?.dispose();
      } catch (_) {}
      if (!completer.isCompleted) completer.complete(html);
    }

    try {
      headless = HeadlessInAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(url)),
        initialSettings: InAppWebViewSettings(
          javaScriptEnabled: true,
          mediaPlaybackRequiresUserGesture: true,
          useShouldOverrideUrlLoading: true,
          userAgent: kDefaultChromeUserAgent,
        ),
        shouldOverrideUrlLoading: (_, action) async {
          final target = action.request.url?.toString() ?? '';
          if (isBlockedCommentOrPushUrl(target)) {
            return NavigationActionPolicy.CANCEL;
          }
          return NavigationActionPolicy.ALLOW;
        },
        onLoadStop: (ctrl, _) async {
          await ctrl.evaluateJavascript(source: stripExternalCommentsAndPushJs);
        },
      );
      await headless.run();

      hardTimeout = Timer(timeout, () => finish(null));
      pollTimer = Timer.periodic(const Duration(milliseconds: 900), (_) async {
        if (done) return;
        final ctrl = headless?.webViewController;
        if (ctrl == null) return;
        try {
          final titleRaw = (await ctrl.getTitle() ?? '').toLowerCase();
          final stillChallenge = titleRaw.contains('just a moment') ||
              titleRaw.contains('checking your browser') ||
              titleRaw.contains('attention required') ||
              titleRaw.contains('verify you are human');
          if (stillChallenge) return;

          final htmlRaw = await ctrl.evaluateJavascript(
            source: 'document.documentElement ? document.documentElement.outerHTML : ""',
          );
          final html = htmlRaw is String ? htmlRaw : '';
          if (html.length < 400) return;

          final cookies = await CookieManager.instance().getCookies(
            url: WebUri(url),
          );
          final uaRaw = await ctrl.evaluateJavascript(
            source: 'navigator.userAgent || ""',
          );
          final cookieHeader = cookies.map((c) => '${c.name}=${c.value}').join('; ');
          if (cookieHeader.isNotEmpty) {
            await AntiBotHttpClient.shared.saveVerifiedSession(
              urlOrDomain: url,
              cookieHeader: cookieHeader,
              userAgent: uaRaw is String ? uaRaw : null,
            );
          }
          await finish(sanitizeExternalHtml(html));
        } catch (_) {}
      });
    } catch (_) {
      await finish(null);
    }

    return completer.future;
  }
}
