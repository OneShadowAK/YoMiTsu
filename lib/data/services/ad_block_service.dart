import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 3-Layer Video Ad Blocker protecting `EpisodePlayerPage` across Anime, Donghua,
/// and Drama streams:
///   - Layer 1: Network & `ContentBlocker` filter (ad/pop-under/tracker domains + CSS hide rules)
///   - Layer 2: Popup & redirect hijack lock (`onCreateWindow` deny + off-host hijack block)
///   - Layer 3: Injected player shield JS (`AT_DOCUMENT_START`)
class AdBlockService {
  AdBlockService._();

  static final AdBlockService instance = AdBlockService._();

  static const String prefKey = 'video_ad_blocker_enabled';

  /// Reactive enabled flag (defaults to `true`).
  final ValueNotifier<bool> enabledNotifier = ValueNotifier<bool>(true);

  /// Live count of blocked ad requests/popups in the current player session.
  final ValueNotifier<int> blockedCountNotifier = ValueNotifier<int>(0);

  bool _loaded = false;

  /// Comprehensive ad, pop-under, redirect, and tracker domain blocklist.
  static const List<String> blockedDomains = [
    'doubleclick.net',
    'googlesyndication.com',
    'google-analytics.com',
    'googletagmanager.com',
    'googleadservices.com',
    'popads.net',
    'popcash.net',
    'propellerads.com',
    'exoclick.com',
    'exosrv.com',
    'adsterra.com',
    'highperformanceformat.com',
    'highcpmgate.com',
    'trafficjunky.net',
    'trafficjunky.com',
    'juicyads.com',
    'mgid.com',
    'outbrain.com',
    'taboola.com',
    'pubmatic.com',
    'adnxs.com',
    'monetag.com',
    'hilltopads.net',
    'acscdn.com',
    'onclickalgo.com',
    'onclickmax.com',
    'betterbanners.net',
    'profitablegatecpm.com',
    'tsyndicate.com',
    'realsrv.com',
    'a-ads.com',
    'yandex.ru',
    'mc.yandex.ru',
    'histats.com',
    'whos.amung.us',
    'shorte.st',
    'adf.ly',
  ];

  static const String cssHideSelector =
      '.ads, .ad, .ad-banner, .ad-box, .ad-container, .popup-ad, .popunder, '
      'ins.adsbygoogle, div[id*="ad-"], div[class*="ad-overlay"], '
      'div[id*="popup"], div[class*="anti-adblock"], iframe[src*="ads"]';

  /// Layer 3: JS shield injected at `AT_DOCUMENT_START`.
  static const String playerShieldUserScriptJs = r'''
(function() {
  try {
    // 1. Neutralize popup windows and redirect hijacks.
    const noop = function() { return null; };
    Object.defineProperty(window, 'open', { value: noop, writable: false, configurable: true });
    window.alert = noop;
    window.confirm = function() { return false; };
    window.prompt = noop;
    window.onbeforeunload = null;
    window.addEventListener('beforeunload', function(e) {
      e.stopImmediatePropagation();
    }, true);

    // 2. Strip invisible high-z-index click-trap overlays above <video>/<iframe> elements.
    function stripOverlays() {
      const nodes = document.querySelectorAll('div, a, section');
      for (let i = 0; i < nodes.length; i++) {
        const el = nodes[i];
        if (!el || el.querySelector('video, iframe')) continue;
        const st = window.getComputedStyle(el);
        const z = parseInt(st.zIndex, 10) || 0;
        if (z >= 999) {
          const op = parseFloat(st.opacity);
          const pos = st.position;
          const full = (pos === 'fixed' || pos === 'absolute') &&
            el.offsetWidth >= window.innerWidth * 0.5 &&
            el.offsetHeight >= window.innerHeight * 0.4;
          if (full && (op <= 0.15 || st.backgroundColor === 'rgba(0, 0, 0, 0)' || st.backgroundColor === 'transparent')) {
            el.remove();
          }
          // Hide common anti-adblock modals.
          const txt = (el.innerText || '').toLowerCase();
          if (txt.includes('disable your adblocker') || txt.includes('adblock detected') || txt.includes('turn off adblock')) {
            el.style.display = 'none';
          }
        }
      }
      // Hide ad tags aggressively.
      document.querySelectorAll('.ads, .ad-banner, .popup-ad, ins.adsbygoogle').forEach(function(n) {
        n.style.display = 'none';
      });
    }

    document.addEventListener('click', function(e) {
      const a = e.target && e.target.closest ? e.target.closest('a[target="_blank"]') : null;
      if (a && !a.closest('.allow-external')) {
        e.preventDefault();
        e.stopPropagation();
      }
    }, true);

    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', stripOverlays);
    } else {
      stripOverlays();
    }
    setInterval(stripOverlays, 1200);
  } catch (_) {}
})();
''';

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      enabledNotifier.value = prefs.getBool(prefKey) ?? true;
    } catch (_) {}
  }

  Future<void> setEnabled(bool enabled) async {
    enabledNotifier.value = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefKey, enabled);
    } catch (_) {}
  }

  void resetSessionCounter() {
    blockedCountNotifier.value = 0;
  }

  void recordBlocked([int count = 1]) {
    blockedCountNotifier.value += count;
  }

  /// Layer 1 check: returns `true` when [url] matches a known ad/pop-under/tracker domain.
  static bool isAdUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    final full = url.toLowerCase();
    for (final blocked in blockedDomains) {
      if (host == blocked || host.endsWith('.$blocked')) {
        return true;
      }
    }
    if (full.contains('/popunder') ||
        full.contains('/pagead/') ||
        full.contains('/adserver') ||
        full.contains('doubleclick') ||
        full.contains('ad_unit=')) {
      return true;
    }
    return false;
  }

  /// Layer 2 check: allows navigation only when enabled=false OR URL is on the
  /// active embed/video host (or direct media asset) and not an ad domain.
  static bool shouldAllowNavigation({
    required String targetUrl,
    required String allowedHost,
    bool adBlockEnabled = true,
  }) {
    if (!adBlockEnabled) return true;
    if (isAdUrl(targetUrl)) return false;

    final lower = targetUrl.toLowerCase();
    if (lower.startsWith('about:blank') || lower.startsWith('data:')) {
      return true;
    }
    if (lower.contains('.m3u8') || lower.contains('.mp4')) return true;

    final targetHost = Uri.tryParse(targetUrl)?.host.toLowerCase() ?? '';
    final cleanAllowed = allowedHost.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    if (cleanAllowed.isEmpty || targetHost.isEmpty) return true;

    return targetHost == cleanAllowed ||
        targetHost.endsWith('.$cleanAllowed') ||
        cleanAllowed.endsWith('.$targetHost');
  }

  /// Builds native `flutter_inappwebview` Layer 1 `ContentBlocker` rules.
  List<ContentBlocker> buildContentBlockers() {
    if (!enabledNotifier.value) return const [];
    final rules = <ContentBlocker>[
      for (final d in blockedDomains)
        ContentBlocker(
          trigger: ContentBlockerTrigger(
            urlFilter: '.*${RegExp.escape(d)}.*',
          ),
          action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
        ),
      ContentBlocker(
        trigger: ContentBlockerTrigger(urlFilter: '.*'),
        action: ContentBlockerAction(
          type: ContentBlockerActionType.CSS_DISPLAY_NONE,
          selector: cssHideSelector,
        ),
      ),
    ];
    return rules;
  }

  /// Builds Layer 3 `UserScript` injected at `AT_DOCUMENT_START`.
  UnmodifiableListView<UserScript> buildInitialUserScripts() {
    if (!enabledNotifier.value) return UnmodifiableListView<UserScript>(const []);
    return UnmodifiableListView<UserScript>([
      UserScript(
        source: playerShieldUserScriptJs,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: false,
      ),
    ]);
  }
}
