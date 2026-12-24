import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Upgraded 3-Layer Video Ad Blocker protecting `EpisodePlayerPage` across
/// Android, iOS (WKWebView), macOS (WKWebView), and Windows (WebView2):
///   - Layer 1: Network & `ContentBlocker` filter (140+ ad/pop-under/VAST/preroll/tracker
///     domains + regex path filters + CSS hide rules)
///   - Layer 2: Strict navigation & popup lock (`onCreateWindow` deny + off-host hijack block)
///   - Layer 3: Continuous DOM `MutationObserver` shield injected at `AT_DOCUMENT_START`
///     and `AT_DOCUMENT_END`
class AdBlockService {
  AdBlockService._();

  static final AdBlockService instance = AdBlockService._();

  static const String prefKey = 'video_ad_blocker_enabled';

  /// Reactive enabled flag (defaults to `true`).
  final ValueNotifier<bool> enabledNotifier = ValueNotifier<bool>(true);

  /// Live count of blocked ad requests/popups/overlays in the current player session.
  final ValueNotifier<int> blockedCountNotifier = ValueNotifier<int>(0);

  bool _loaded = false;

  /// Comprehensive ad, pop-under, VAST/preroll, crypto-miner, and tracker blocklist.
  static const List<String> blockedDomains = [
    // Google / Major Networks
    'doubleclick.net',
    'googlesyndication.com',
    'google-analytics.com',
    'googletagmanager.com',
    'googleadservices.com',
    'adservice.google.com',
    'imasdk.googleapis.com',
    'pagead2.googlesyndication.com',
    '2mdn.net',
    // Pop-under / Adult / Streaming Ad Networks
    'popads.net',
    'popcash.net',
    'propellerads.com',
    'propellerclick.com',
    'exoclick.com',
    'exosrv.com',
    'exdynsrv.com',
    'syndication.exoclick.com',
    'realsrv.com',
    'tsyndicate.com',
    'adsterra.com',
    'highperformanceformat.com',
    'highcpmgate.com',
    'highrevenuegate.com',
    'profitablegatecpm.com',
    'profitabledisplaynetwork.com',
    'trafficjunky.net',
    'trafficjunky.com',
    'trafficstars.com',
    'trafficfactory.biz',
    'juicyads.com',
    'plugrush.com',
    'ero-advertising.com',
    'adxpansion.com',
    'adspyglass.com',
    'clickaine.com',
    'clickadu.com',
    'monetag.com',
    'hilltopads.net',
    'hilltopads.com',
    'acscdn.com',
    'acint.net',
    'onclickalgo.com',
    'onclickmax.com',
    'onclickmega.com',
    'onclicksuper.com',
    'onclkds.com',
    'betterbanners.net',
    'galaksion.com',
    'adcash.com',
    'admaven.com',
    'ad-maven.com',
    'bidvertiser.com',
    'yllix.com',
    'richpush.co',
    'evadav.com',
    'pushground.com',
    'rollerads.com',
    'zeroredirect.com',
    'dtscout.com',
    'pubfuture.com',
    'bidgear.com',
    'a-ads.com',
    'bitmedia.io',
    'coinzilla.com',
    'cointraffic.io',
    'mellowads.com',
    'adkernel.com',
    'adnium.com',
    'stripchat.com',
    'chaturbate.com',
    'bongacams.com',
    'camsoda.com',
    'myfreecams.com',
    'livejasmin.com',
    'cam4.com',
    'jerkmate.com',
    'nutaku.net',
    // Native / Retargeting / Programmatic
    'mgid.com',
    'outbrain.com',
    'taboola.com',
    'revcontent.com',
    'pubmatic.com',
    'adnxs.com',
    'rubiconproject.com',
    'openx.net',
    'casalemedia.com',
    'criteo.com',
    'criteo.net',
    'adsrvr.org',
    'adroll.com',
    'serving-sys.com',
    'smartadserver.com',
    'quantserve.com',
    'scorecardresearch.com',
    'amazon-adsystem.com',
    'media.net',
    'undertone.com',
    'spotxchange.com',
    'yieldmo.com',
    'teads.tv',
    'sharethrough.com',
    'adform.net',
    'exponential.com',
    'inmobi.com',
    'unityads.unity3d.com',
    'applovin.com',
    'vungle.com',
    'ironsrc.com',
    'mopub.com',
    'moatads.com',
    'doubleverify.com',
    // Trackers / Link Shorteners / Redirectors
    'yandex.ru',
    'mc.yandex.ru',
    'histats.com',
    'whos.amung.us',
    'statcounter.com',
    'hotjar.com',
    'clarity.ms',
    'shorte.st',
    'adf.ly',
    'linkvertise.com',
    'ouo.io',
    'ouo.press',
    'exe.io',
    'fc.lc',
    'bc.vc',
    'shrinkearn.com',
    'adfly.com',
    'popmyads.com',
    'pemsrv.com',
    'magsrv.com',
    'a.magsrv.com',
    's.magsrv.com',
    'syndication.realsrv.com',
    'go.oclasrv.com',
    'go.onclasrv.com',
    'deloplen.com',
    'pushame.com',
    'notifpush.com',
    'coinhive.com',
    'crypto-loot.com',
    'jsecoin.com',
  ];

  static final RegExp adPathRegex = RegExp(
    r'(/vast(?:[./?_]|$)|/preroll|/midroll|/popunder|/pop-under|/pagead/|/adserver|/ad_server|/clicktrack|/adv/|ad_unit=|zoneid=|aff_id=|bannerid=|pop_under|doubleclick|exoclick)',
    caseSensitive: false,
  );

  static const String cssHideSelector =
      '.ads, .ad, .ad-banner, .ad-box, .ad-container, .ad-wrapper, .popup-ad, '
      '.popunder, .sponsor-banner, .floating-ad, .sticky-ad, ins.adsbygoogle, '
      'div[id*="ad-"], div[id*="ad_"], div[class*="ad-overlay"], '
      'div[id*="popup"], div[class*="anti-adblock"], iframe[src*="ads"], '
      'iframe[src*="exoclick"], iframe[src*="popads"], iframe[src*="adsterra"]';

  /// Layer 3: Continuous DOM `MutationObserver` Shield JS injected at
  /// `AT_DOCUMENT_START` and `AT_DOCUMENT_END`.
  static const String playerShieldUserScriptJs = r'''
(function() {
  if (window.__yomitsuShieldActive) return;
  window.__yomitsuShieldActive = true;
  try {
    function notifyBlocked(n) {
      try {
        if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
          window.flutter_inappwebview.callHandler('yomitsuAdBlocked', n || 1);
        }
      } catch (_) {}
    }

    // 1. Neutralize popup windows, hijacks & unload traps.
    const noop = function() { notifyBlocked(1); return null; };
    try {
      Object.defineProperty(window, 'open', { value: noop, writable: false, configurable: true });
    } catch (_) { window.open = noop; }
    window.alert = function() { return undefined; };
    window.confirm = function() { return false; };
    window.prompt = function() { return null; };
    window.onbeforeunload = null;
    window.addEventListener('beforeunload', function(e) {
      e.stopImmediatePropagation();
    }, true);

    // 2. Continuously remove transparent high-z-index click-trap overlays,
    // fake close buttons, and anti-adblock modals covering <video>/<iframe>.
    function stripOverlays() {
      let removed = 0;
      const vw = window.innerWidth || 360;
      const vh = window.innerHeight || 640;
      const nodes = document.querySelectorAll('div, a, section, aside, span');
      for (let i = 0; i < nodes.length; i++) {
        const el = nodes[i];
        if (!el || !el.parentNode) continue;
        if (el.querySelector && el.querySelector('video, iframe')) continue;
        const st = window.getComputedStyle(el);
        const z = parseInt(st.zIndex, 10) || 0;
        const pos = st.position;
        if (z >= 900 && (pos === 'fixed' || pos === 'absolute')) {
          const op = parseFloat(st.opacity);
          const bg = st.backgroundColor || '';
          const rect = el.getBoundingClientRect();
          const covers = rect.width >= vw * 0.45 && rect.height >= vh * 0.35;
          const transparent = op <= 0.15 || bg === 'transparent' || bg === 'rgba(0, 0, 0, 0)';
          if (covers && transparent) {
            el.remove();
            removed++;
            continue;
          }
          const txt = (el.innerText || '').toLowerCase();
          if (
            txt.includes('disable your adblocker') ||
            txt.includes('adblock detected') ||
            txt.includes('turn off adblock') ||
            txt.includes('please disable adblock') ||
            txt.includes('close ad') ||
            txt.includes('skip ad in')
          ) {
            el.remove();
            removed++;
          }
        }
      }

      const adNodes = document.querySelectorAll(
        '.ads, .ad-banner, .popup-ad, .popunder, .floating-ad, .sticky-ad, ins.adsbygoogle, iframe[src*="ads"], iframe[src*="exoclick"], iframe[src*="popads"]'
      );
      for (let j = 0; j < adNodes.length; j++) {
        adNodes[j].remove();
        removed++;
      }
      if (removed > 0) notifyBlocked(removed);
    }

    // 3. Cancel blank-target redirect clicks outside explicit controls.
    document.addEventListener('click', function(e) {
      const a = e.target && e.target.closest ? e.target.closest('a[target="_blank"], a[href*="pop"], a[href*="aff_id="]') : null;
      if (a && !a.closest('.allow-external')) {
        e.preventDefault();
        e.stopPropagation();
        notifyBlocked(1);
      }
    }, true);

    // 4. Observe DOM mutations continuously to crush late-injected overlays.
    const startObserver = function() {
      stripOverlays();
      try {
        const obs = new MutationObserver(function() {
          stripOverlays();
        });
        obs.observe(document.documentElement || document.body, {
          childList: true,
          subtree: true,
        });
      } catch (_) {}
    };

    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', startObserver);
    } else {
      startObserver();
    }
    setInterval(stripOverlays, 1500);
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

  /// Layer 1 check: returns `true` when [url] matches a known ad/pop-under/VAST/tracker domain or path.
  static bool isAdUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    for (final blocked in blockedDomains) {
      if (host == blocked || host.endsWith('.$blocked')) {
        return true;
      }
    }
    return adPathRegex.hasMatch(url);
  }

  /// Layer 2 check: allows navigation only when disabled OR URL belongs to the
  /// active embed/video host (or direct media asset) and is not an ad URL.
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

  /// Builds WKWebView/WebView2/Android WebView compatible Layer 1 `ContentBlocker` rules.
  List<ContentBlocker> buildContentBlockers() {
    if (!enabledNotifier.value) return const [];
    return [
      for (final d in blockedDomains)
        ContentBlocker(
          trigger: ContentBlockerTrigger(urlFilter: '.*${RegExp.escape(d)}.*'),
          action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
        ),
      ContentBlocker(
        trigger: ContentBlockerTrigger(
          urlFilter: '.*(/vast|/preroll|/midroll|/popunder|/adserver|/pagead/).*',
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
  }

  /// Builds Layer 3 `UserScript`s injected at both `AT_DOCUMENT_START` and `AT_DOCUMENT_END`.
  UnmodifiableListView<UserScript> buildInitialUserScripts() {
    if (!enabledNotifier.value) return UnmodifiableListView<UserScript>(const []);
    return UnmodifiableListView<UserScript>([
      UserScript(
        source: playerShieldUserScriptJs,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: false,
      ),
      UserScript(
        source: playerShieldUserScriptJs,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
        forMainFrameOnly: false,
      ),
    ]);
  }
}
