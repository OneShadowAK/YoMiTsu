import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Metadata for bundled YoMiTsu interface languages.
class YoMiTsuLanguageOption {
  const YoMiTsuLanguageOption({
    required this.code,
    required this.nativeName,
    required this.englishName,
    this.isRtl = false,
  });

  final String code;
  final String nativeName;
  final String englishName;
  final bool isRtl;

  Locale get locale => Locale(code);
}

/// Offline-first JSON dictionary cache for device locales outside the 16 bundled
/// `.arb` files. Translates UI strings once via the keyless Google Translate
/// endpoint, persists the JSON per locale code in [SharedPreferences], and
/// serves cached translations offline on all subsequent launches.
class DynamicUiLocaleCache {
  DynamicUiLocaleCache({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  static const String _prefix = 'dynamic_ui_locale_cache_';
  final http.Client _client;
  final bool _ownsClient;
  final Map<String, Map<String, String>> _mem = {};

  void close() {
    if (_ownsClient) _client.close();
  }

  Future<Map<String, String>> loadCached(String localeCode) async {
    final code = localeCode.toLowerCase();
    if (_mem.containsKey(code)) return _mem[code]!;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_prefix$code');
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final map = decoded.map((k, v) => MapEntry(k, v.toString()));
      _mem[code] = map;
      return map;
    } catch (_) {
      return const {};
    }
  }

  Future<Map<String, String>> translateAndCache({
    required String localeCode,
    required Map<String, String> sourceStrings,
  }) async {
    final code = localeCode.toLowerCase();
    final existing = Map<String, String>.from(await loadCached(code));
    final missing = sourceStrings.entries
        .where((e) => !existing.containsKey(e.key) || existing[e.key]!.isEmpty)
        .toList();
    if (missing.isEmpty) return existing;

    final translated = Map<String, String>.from(existing);
    for (final entry in missing) {
      try {
        final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
          'client': 'gtx',
          'sl': 'en',
          'tl': code,
          'dt': 't',
          'q': entry.value,
        });
        final resp = await _client.get(uri).timeout(const Duration(seconds: 6));
        if (resp.statusCode == 200) {
          final parsed = jsonDecode(resp.body);
          if (parsed is List && parsed.isNotEmpty && parsed.first is List) {
            final buf = StringBuffer();
            for (final seg in (parsed.first as List)) {
              if (seg is List && seg.isNotEmpty && seg.first != null) {
                buf.write(seg.first.toString());
              }
            }
            final out = buf.toString().trim();
            translated[entry.key] = out.isNotEmpty ? out : entry.value;
            continue;
          }
        }
      } catch (_) {}
      translated[entry.key] = entry.value;
    }

    _mem[code] = translated;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_prefix$code', jsonEncode(translated));
    return translated;
  }
}

/// Reactive controller managing YoMiTsu's App Language (`Follow Device (Auto)`
/// or manual override across 16 bundled `.arb` locales + dynamic locale cache).
class LocaleController extends ChangeNotifier {
  LocaleController._();
  static final LocaleController instance = LocaleController._();

  static const String _prefKey = 'yomitsu_app_locale_override';

  static const List<YoMiTsuLanguageOption> bundledLanguages = [
    YoMiTsuLanguageOption(code: 'en', nativeName: 'English', englishName: 'English'),
    YoMiTsuLanguageOption(code: 'hi', nativeName: 'हिन्दी', englishName: 'Hindi'),
    YoMiTsuLanguageOption(code: 'ne', nativeName: 'नेपाली', englishName: 'Nepali'),
    YoMiTsuLanguageOption(code: 'bn', nativeName: 'বাংলা', englishName: 'Bengali'),
    YoMiTsuLanguageOption(code: 'pa', nativeName: 'ਪੰਜਾਬੀ', englishName: 'Punjabi'),
    YoMiTsuLanguageOption(code: 'gu', nativeName: 'ગુજરાતી', englishName: 'Gujarati'),
    YoMiTsuLanguageOption(code: 'or', nativeName: 'ଓଡ଼ିଆ', englishName: 'Odia'),
    YoMiTsuLanguageOption(code: 'ta', nativeName: 'தமிழ்', englishName: 'Tamil'),
    YoMiTsuLanguageOption(code: 'ml', nativeName: 'മലയാളം', englishName: 'Malayalam'),
    YoMiTsuLanguageOption(code: 'id', nativeName: 'Bahasa Indonesia', englishName: 'Indonesian'),
    YoMiTsuLanguageOption(code: 'es', nativeName: 'Español', englishName: 'Spanish'),
    YoMiTsuLanguageOption(code: 'pt', nativeName: 'Português', englishName: 'Portuguese'),
    YoMiTsuLanguageOption(code: 'ru', nativeName: 'Русский', englishName: 'Russian'),
    YoMiTsuLanguageOption(code: 'ar', nativeName: 'العربية', englishName: 'Arabic', isRtl: true),
    YoMiTsuLanguageOption(code: 'zh', nativeName: '中文', englishName: 'Chinese'),
    YoMiTsuLanguageOption(code: 'ja', nativeName: '日本語', englishName: 'Japanese'),
    YoMiTsuLanguageOption(code: 'ko', nativeName: '한국어', englishName: 'Korean'),
    YoMiTsuLanguageOption(code: 'fr', nativeName: 'Français', englishName: 'French'),
    YoMiTsuLanguageOption(code: 'de', nativeName: 'Deutsch', englishName: 'German'),
    YoMiTsuLanguageOption(code: 'tr', nativeName: 'Türkçe', englishName: 'Turkish'),
    YoMiTsuLanguageOption(code: 'vi', nativeName: 'Tiếng Việt', englishName: 'Vietnamese'),
    YoMiTsuLanguageOption(code: 'th', nativeName: 'ไทย', englishName: 'Thai'),
    YoMiTsuLanguageOption(code: 'it', nativeName: 'Italiano', englishName: 'Italian'),
    YoMiTsuLanguageOption(code: 'ca', nativeName: 'Català', englishName: 'Catalan'),
    YoMiTsuLanguageOption(code: 'cs', nativeName: 'Čeština', englishName: 'Czech'),
    YoMiTsuLanguageOption(code: 'et', nativeName: 'Eesti', englishName: 'Estonian'),
    YoMiTsuLanguageOption(code: 'hr', nativeName: 'Hrvatski', englishName: 'Croatian'),
    YoMiTsuLanguageOption(code: 'fil', nativeName: 'Filipino', englishName: 'Filipino'),
  ];

  static final Set<String> bundledCodes =
      bundledLanguages.map((l) => l.code).toSet();

  static List<Locale> get supportedLocales =>
      bundledLanguages.map((l) => l.locale).toList();

  static bool isRtlCode(String? code) =>
      code == 'ar' || code == 'ur' || code == 'fa' || code == 'he';

  String? _overrideCode; // null = Follow Device Language (Auto)
  bool _loaded = false;
  Map<String, String> _dynamicDict = const {};
  final DynamicUiLocaleCache dynamicCache = DynamicUiLocaleCache();

  String? get overrideCode => _overrideCode;
  bool get isAuto => _overrideCode == null || _overrideCode!.isEmpty;
  Map<String, String> get dynamicDict => _dynamicDict;

  /// Current `MaterialApp.locale` override (`null` lets Flutter follow device locale).
  Locale? get effectiveLocale {
    final code = _overrideCode;
    if (code == null || code.isEmpty) return null;
    if (bundledCodes.contains(code)) return Locale(code);
    return const Locale('en'); // dynamic dictionary overlays translated keys on top
  }

  /// Device-reported preferred locales from platform dispatcher.
  List<Locale> get deviceLocales =>
      WidgetsBinding.instance.platformDispatcher.locales;

  String get currentLabel {
    if (isAuto) {
      final dev = deviceLocales.isNotEmpty ? deviceLocales.first.languageCode : 'en';
      final match = bundledLanguages.where((l) => l.code == dev);
      final name = match.isNotEmpty ? match.first.nativeName : dev.toUpperCase();
      return 'Follow Device ($name)';
    }
    final match = bundledLanguages.where((l) => l.code == _overrideCode);
    if (match.isNotEmpty) return match.first.nativeName;
    return _overrideCode!.toUpperCase();
  }

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    _overrideCode = (saved != null && saved.trim().isNotEmpty) ? saved.trim() : null;
    if (_overrideCode != null && !bundledCodes.contains(_overrideCode)) {
      _dynamicDict = await dynamicCache.loadCached(_overrideCode!);
    }
    notifyListeners();
  }

  Future<void> setLocaleCode(
    String? code, {
    Map<String, String>? fallbackEnglishStrings,
  }) async {
    final cleaned = (code != null && code.trim().isNotEmpty)
        ? code.trim().toLowerCase()
        : null;
    _overrideCode = cleaned;
    final prefs = await SharedPreferences.getInstance();
    if (cleaned == null) {
      await prefs.remove(_prefKey);
      _dynamicDict = const {};
    } else {
      await prefs.setString(_prefKey, cleaned);
      if (!bundledCodes.contains(cleaned)) {
        _dynamicDict = await dynamicCache.loadCached(cleaned);
        if (_dynamicDict.isEmpty && fallbackEnglishStrings != null) {
          _dynamicDict = await dynamicCache.translateAndCache(
            localeCode: cleaned,
            sourceStrings: fallbackEnglishStrings,
          );
        }
      } else {
        _dynamicDict = const {};
      }
    }
    notifyListeners();
  }

  /// Resolves a key from [dynamicDict] when using a non-bundled device locale,
  /// otherwise returns [arbFallback].
  String resolve(String key, String arbFallback) {
    final v = _dynamicDict[key];
    return (v != null && v.isNotEmpty) ? v : arbFallback;
  }

  void resetForTesting() {
    _overrideCode = null;
    _loaded = false;
    _dynamicDict = const {};
  }
}
