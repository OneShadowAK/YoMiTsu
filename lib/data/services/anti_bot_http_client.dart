import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Shared realistic desktop/mobile browser headers used across YoMiTsu scrapers.
const String kDefaultChromeUserAgent =
    'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

/// Exception thrown when an upstream host responds with an interactive
/// Cloudflare Turnstile / JS challenge so UI layers can prompt [VerificationWebViewDialog].
class CloudflareChallengeException implements Exception {
  const CloudflareChallengeException({
    required this.url,
    required this.statusCode,
    required this.message,
  });

  final String url;
  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

/// Detects Cloudflare Turnstile / JS verification responses cleanly.
bool isCloudflareChallengeResponse({
  required int statusCode,
  required String body,
  Map<String, String> headers = const {},
}) {
  final cfMitigated = headers.entries
      .firstWhere(
        (e) => e.key.toLowerCase() == 'cf-mitigated',
        orElse: () => const MapEntry('', ''),
      )
      .value
      .toLowerCase();
  if (cfMitigated.contains('challenge')) return true;

  final sample = body.length > 16000 ? body.substring(0, 16000) : body;
  final lower = sample.toLowerCase();

  final hasMarker = lower.contains('cf-turnstile') ||
      lower.contains('cf-browser-verification') ||
      lower.contains('challenge-platform') ||
      lower.contains('just a moment...') ||
      lower.contains('attention required! | cloudflare') ||
      lower.contains('checking your browser') ||
      lower.contains('enable javascript and cookies to continue');

  if (hasMarker) return true;
  if ((statusCode == 403 || statusCode == 503 || statusCode == 429) &&
      (lower.contains('cloudflare') || lower.contains('ddos-guard'))) {
    return true;
  }
  return false;
}

/// Pure-Dart decoder for Sucuri CloudProxy base64 JS cookie challenges (`S='...'`).
/// Returns a `name=value` cookie pair when detected, or `null` otherwise.
String? tryDecodeSucuriChallenge(String html) {
  final m = RegExp(
    r"S\s*=\s*'([A-Za-z0-9+/=]{16,})'",
  ).firstMatch(html);
  if (m == null) return null;
  if (!html.toLowerCase().contains('sucuri_cloudproxy') &&
      !html.toLowerCase().contains('document.cookie')) {
    return null;
  }
  try {
    final decoded = utf8.decode(base64.decode(m.group(1)!), allowMalformed: true);
    // Pattern inside decoded Sucuri script: `sucuri_cloudproxy_uuid_...='...'` or `name=value;path=/`
    final direct = RegExp(
      r'''(sucuri_cloudproxy_[a-zA-Z0-9_]+)\s*=\s*['"]?([a-zA-Z0-9_-]+)''',
    ).firstMatch(decoded);
    if (direct != null) {
      return '${direct.group(1)}=${direct.group(2)}';
    }
    final assigned = RegExp(
      r"document\.cookie\s*=\s*'([^'=]+)=([^';]+)",
    ).firstMatch(decoded);
    if (assigned != null) {
      return '${assigned.group(1)}=${assigned.group(2)}';
    }
  } catch (_) {}
  return null;
}

/// Detects whether an HTML body presents an explicit human-only interactive
/// CAPTCHA widget (Turnstile checkbox / reCAPTCHA / hCaptcha) that must be
/// surfaced to the user via `VerificationWebViewDialog`.
bool requiresInteractiveHumanVerification(String html) {
  final lower = html.toLowerCase();
  return lower.contains('cf-turnstile') ||
      lower.contains('g-recaptcha') ||
      lower.contains('h-captcha') ||
      lower.contains('tcaptcha.js') ||
      lower.contains('verify you are human');
}

/// Centralized HTTP client with persistent per-domain cookies (`cf_clearance`),
/// learned browser `User-Agent` strings, realistic Chrome `Sec-CH-UA` headers,
/// and per-source `Referer` injection.
class AntiBotHttpClient {
  AntiBotHttpClient({http.Client? innerClient})
      : _client = innerClient ?? http.Client(),
        _ownsClient = innerClient == null;

  static const String _cookiesPrefKey = 'antibot_domain_cookies_v1';
  static const String _uaPrefKey = 'antibot_domain_ua_v1';

  /// Singleton shared across scrapers, catalog pages, and `RefererAwareNetworkImage`.
  static final AntiBotHttpClient shared = AntiBotHttpClient();

  final http.Client _client;
  final bool _ownsClient;

  final Map<String, String> _domainCookies = <String, String>{};
  final Map<String, String> _domainUserAgents = <String, String>{};
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawCookies = prefs.getString(_cookiesPrefKey);
      if (rawCookies != null && rawCookies.isNotEmpty) {
        final decoded = jsonDecode(rawCookies);
        if (decoded is Map<String, Object?>) {
          decoded.forEach((k, v) {
            if (v is String && v.isNotEmpty) _domainCookies[k] = v;
          });
        }
      }
      final rawUa = prefs.getString(_uaPrefKey);
      if (rawUa != null && rawUa.isNotEmpty) {
        final decoded = jsonDecode(rawUa);
        if (decoded is Map<String, Object?>) {
          decoded.forEach((k, v) {
            if (v is String && v.isNotEmpty) _domainUserAgents[k] = v;
          });
        }
      }
    } catch (_) {
      // Ignore storage errors in unit tests without platform bindings.
    }
  }

  static String normalizeDomain(String urlOrHost) {
    final parsed = Uri.tryParse(urlOrHost);
    final rawHost = (parsed != null && parsed.host.isNotEmpty)
        ? parsed.host
        : urlOrHost;
    return rawHost.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  }

  String? cookieHeaderFor(String url) {
    final domain = normalizeDomain(url);
    final exact = _domainCookies[domain];
    if (exact != null && exact.isNotEmpty) return exact;
    for (final entry in _domainCookies.entries) {
      if (domain.endsWith('.${entry.key}') && entry.value.isNotEmpty) {
        return entry.value;
      }
    }
    return null;
  }

  String userAgentFor(String url) {
    final domain = normalizeDomain(url);
    return _domainUserAgents[domain] ?? kDefaultChromeUserAgent;
  }

  bool hasVerifiedCookie(String url) {
    final c = cookieHeaderFor(url) ?? '';
    return c.isNotEmpty;
  }

  /// Stores cookies (e.g. `cf_clearance=...; session=...`) and optional `navigator.userAgent`
  /// captured after the user completes an interactive in-app WebView check.
  Future<void> saveVerifiedSession({
    required String urlOrDomain,
    required String cookieHeader,
    String? userAgent,
  }) async {
    await ensureLoaded();
    final domain = normalizeDomain(urlOrDomain);
    final cleanCookies = cookieHeader.trim();
    if (domain.isEmpty) return;

    if (cleanCookies.isNotEmpty) {
      final merged = _mergeCookieStrings(_domainCookies[domain], cleanCookies);
      _domainCookies[domain] = merged;
    }
    if (userAgent != null && userAgent.trim().isNotEmpty) {
      _domainUserAgents[domain] = userAgent.trim();
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cookiesPrefKey, jsonEncode(_domainCookies));
      await prefs.setString(_uaPrefKey, jsonEncode(_domainUserAgents));
    } catch (_) {}
  }

  Future<void> clearDomain(String urlOrDomain) async {
    await ensureLoaded();
    final domain = normalizeDomain(urlOrDomain);
    _domainCookies.remove(domain);
    _domainUserAgents.remove(domain);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cookiesPrefKey, jsonEncode(_domainCookies));
      await prefs.setString(_uaPrefKey, jsonEncode(_domainUserAgents));
    } catch (_) {}
  }

  String _mergeCookieStrings(String? existing, String incoming) {
    final map = <String, String>{};
    for (final src in [existing ?? '', incoming]) {
      for (final part in src.split(';')) {
        final trimmed = part.trim();
        final eq = trimmed.indexOf('=');
        if (eq > 0) {
          map[trimmed.substring(0, eq).trim()] =
              trimmed.substring(eq + 1).trim();
        }
      }
    }
    return map.entries.map((e) => '${e.key}=${e.value}').join('; ');
  }

  Map<String, String> buildHeaders(
    String url, {
    String? referer,
    Map<String, String>? extra,
  }) {
    final uri = Uri.tryParse(url);
    final origin = (uri != null && uri.hasScheme && uri.host.isNotEmpty)
        ? '${uri.scheme}://${uri.host}/'
        : '';
    final cookie = cookieHeaderFor(url);
    final ua = userAgentFor(url);
    final isMobileUa = ua.toLowerCase().contains('android') ||
        ua.toLowerCase().contains('mobile');

    return {
      'User-Agent': ua,
      'Accept':
          'text/html,application/xhtml+xml,application/xml;q=0.9,application/json;q=0.8,*/*;q=0.7',
      'Accept-Language': 'en-US,en;q=0.9,zh-CN;q=0.8',
      'Sec-CH-UA':
          '"Google Chrome";v="131", "Chromium";v="131", "Not_A Brand";v="24"',
      'Sec-CH-UA-Mobile': isMobileUa ? '?1' : '?0',
      'Sec-CH-UA-Platform': isMobileUa ? '"Android"' : '"Linux"',
      if ((referer ?? origin).isNotEmpty) 'Referer': referer ?? origin,
      if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
      ...?extra,
    };
  }

  Future<http.Response> get(
    Uri uri, {
    String? referer,
    Map<String, String>? extraHeaders,
    Duration timeout = const Duration(seconds: 18),
    bool autoSolveJsChallenges = true,
  }) async {
    await ensureLoaded();
    var resp = await _client
        .get(
          uri,
          headers: buildHeaders(
            uri.toString(),
            referer: referer,
            extra: extraHeaders,
          ),
        )
        .timeout(timeout);
    _captureSetCookie(uri.toString(), resp.headers);

    if (autoSolveJsChallenges) {
      // 1. Pure-Dart Sucuri CloudProxy cookie challenge retry.
      final sucuriCookie = tryDecodeSucuriChallenge(resp.body);
      if (sucuriCookie != null) {
        await saveVerifiedSession(
          urlOrDomain: uri.toString(),
          cookieHeader: sucuriCookie,
        );
        resp = await _client
            .get(
              uri,
              headers: buildHeaders(
                uri.toString(),
                referer: referer,
                extra: extraHeaders,
              ),
            )
            .timeout(timeout);
        _captureSetCookie(uri.toString(), resp.headers);
      } else if (isCloudflareChallengeResponse(
            statusCode: resp.statusCode,
            body: resp.body,
            headers: resp.headers,
          ) &&
          !requiresInteractiveHumanVerification(resp.body)) {
        // 2. Non-interactive JS cookie pass via background HeadlessInAppWebView (up to 8s).
        final ok = await tryHeadlessJsChallenge(uri.toString());
        if (ok) {
          resp = await _client
              .get(
                uri,
                headers: buildHeaders(
                  uri.toString(),
                  referer: referer,
                  extra: extraHeaders,
                ),
              )
              .timeout(timeout);
          _captureSetCookie(uri.toString(), resp.headers);
        }
      }
    }
    return resp;
  }

  /// Runs a hidden `HeadlessInAppWebView` (up to 8s) on Android/iOS/macOS/Windows
  /// to let non-interactive JS cookies settle automatically without interrupting
  /// the user. Never solves or bypasses interactive human CAPTCHAs/Turnstile.
  Future<bool> tryHeadlessJsChallenge(
    String url, {
    Duration maxWait = const Duration(seconds: 8),
  }) async {
    if (!(Platform.isAndroid ||
        Platform.isIOS ||
        Platform.isMacOS ||
        Platform.isWindows)) {
      return false;
    }
    HeadlessInAppWebView? headless;
    final completer = Completer<bool>();
    Timer? timeoutTimer;
    try {
      headless = HeadlessInAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(url)),
        initialSettings: InAppWebViewSettings(
          javaScriptEnabled: true,
          domStorageEnabled: true,
          useShouldOverrideUrlLoading: false,
          mediaPlaybackRequiresUserGesture: true,
        ),
        onLoadStop: (ctrl, _) async {
          if (completer.isCompleted) return;
          try {
            final htmlRaw = await ctrl.evaluateJavascript(
              source: 'document.documentElement ? document.documentElement.outerHTML : ""',
            );
            final htmlStr = htmlRaw is String ? htmlRaw : '';
            if (isCloudflareChallengeResponse(statusCode: 200, body: htmlStr) ||
                requiresInteractiveHumanVerification(htmlStr)) {
              return;
            }
            final cookieList = await CookieManager.instance().getCookies(
              url: WebUri(url),
            );
            final uaRaw = await ctrl.evaluateJavascript(
              source: 'navigator.userAgent || ""',
            );
            final docCookieRaw = await ctrl.evaluateJavascript(
              source: 'document.cookie || ""',
            );
            final merged = <String>[
              for (final c in cookieList) '${c.name}=${c.value}',
              if (docCookieRaw is String && docCookieRaw.trim().isNotEmpty)
                docCookieRaw.trim(),
            ].join('; ');
            if (merged.isNotEmpty) {
              await saveVerifiedSession(
                urlOrDomain: url,
                cookieHeader: merged,
                userAgent: uaRaw is String ? uaRaw : null,
              );
              if (!completer.isCompleted) completer.complete(true);
            }
          } catch (_) {}
        },
      );

      timeoutTimer = Timer(maxWait, () {
        if (!completer.isCompleted) completer.complete(false);
      });
      await headless.run();
      return await completer.future;
    } catch (_) {
      return false;
    } finally {
      timeoutTimer?.cancel();
      try {
        await headless?.dispose();
      } catch (_) {}
    }
  }

  Future<http.Response> post(
    Uri uri, {
    String? referer,
    Map<String, String>? extraHeaders,
    Object? body,
    Duration timeout = const Duration(seconds: 18),
  }) async {
    await ensureLoaded();
    final resp = await _client
        .post(
          uri,
          headers: buildHeaders(
            uri.toString(),
            referer: referer,
            extra: extraHeaders,
          ),
          body: body,
        )
        .timeout(timeout);
    _captureSetCookie(uri.toString(), resp.headers);
    return resp;
  }

  void _captureSetCookie(String url, Map<String, String> headers) {
    final rawSetCookie = headers['set-cookie'] ?? headers['Set-Cookie'];
    if (rawSetCookie == null || rawSetCookie.isEmpty) return;
    final domain = normalizeDomain(url);
    final pairs = <String>[];
    // Split on comma only when starting a new cookie name=value (not Expires=Wed, ...)
    for (final segment in rawSetCookie.split(RegExp(r',(?=\s*[^;=,\s]+=)'))) {
      final firstPart = segment.split(';').first.trim();
      if (firstPart.contains('=')) {
        pairs.add(firstPart);
      }
    }
    if (pairs.isNotEmpty) {
      _domainCookies[domain] =
          _mergeCookieStrings(_domainCookies[domain], pairs.join('; '));
    }
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}
