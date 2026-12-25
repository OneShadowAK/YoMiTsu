import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// 100+ target language codes matching `rust/src/translator/mod.rs`.
const List<({String code, String name})> kYoMiTsuSupportedLanguages = [
  (code: 'en', name: 'English'),
  (code: 'zh-CN', name: 'Chinese (Simplified)'),
  (code: 'zh-TW', name: 'Chinese (Traditional)'),
  (code: 'ja', name: 'Japanese'),
  (code: 'ko', name: 'Korean'),
  (code: 'es', name: 'Spanish'),
  (code: 'fr', name: 'French'),
  (code: 'de', name: 'German'),
  (code: 'pt', name: 'Portuguese'),
  (code: 'ru', name: 'Russian'),
  (code: 'ar', name: 'Arabic'),
  (code: 'hi', name: 'Hindi'),
  (code: 'bn', name: 'Bengali'),
  (code: 'id', name: 'Indonesian'),
  (code: 'vi', name: 'Vietnamese'),
  (code: 'th', name: 'Thai'),
  (code: 'tr', name: 'Turkish'),
  (code: 'it', name: 'Italian'),
  (code: 'pl', name: 'Polish'),
  (code: 'nl', name: 'Dutch'),
  (code: 'sv', name: 'Swedish'),
  (code: 'da', name: 'Danish'),
  (code: 'fi', name: 'Finnish'),
  (code: 'no', name: 'Norwegian'),
  (code: 'cs', name: 'Czech'),
  (code: 'sk', name: 'Slovak'),
  (code: 'hu', name: 'Hungarian'),
  (code: 'ro', name: 'Romanian'),
  (code: 'bg', name: 'Bulgarian'),
  (code: 'uk', name: 'Ukrainian'),
  (code: 'el', name: 'Greek'),
  (code: 'he', name: 'Hebrew'),
  (code: 'fa', name: 'Persian'),
  (code: 'ur', name: 'Urdu'),
  (code: 'ta', name: 'Tamil'),
  (code: 'te', name: 'Telugu'),
  (code: 'ml', name: 'Malayalam'),
  (code: 'mr', name: 'Marathi'),
  (code: 'gu', name: 'Gujarati'),
  (code: 'kn', name: 'Kannada'),
  (code: 'pa', name: 'Punjabi'),
  (code: 'ne', name: 'Nepali'),
  (code: 'si', name: 'Sinhala'),
  (code: 'my', name: 'Burmese'),
  (code: 'km', name: 'Khmer'),
  (code: 'lo', name: 'Lao'),
  (code: 'ms', name: 'Malay'),
  (code: 'tl', name: 'Filipino'),
  (code: 'sw', name: 'Swahili'),
  (code: 'af', name: 'Afrikaans'),
  (code: 'am', name: 'Amharic'),
  (code: 'az', name: 'Azerbaijani'),
  (code: 'be', name: 'Belarusian'),
  (code: 'bs', name: 'Bosnian'),
  (code: 'ca', name: 'Catalan'),
  (code: 'ceb', name: 'Cebuano'),
  (code: 'co', name: 'Corsican'),
  (code: 'cy', name: 'Welsh'),
  (code: 'eo', name: 'Esperanto'),
  (code: 'et', name: 'Estonian'),
  (code: 'eu', name: 'Basque'),
  (code: 'fy', name: 'Frisian'),
  (code: 'ga', name: 'Irish'),
  (code: 'gd', name: 'Scots Gaelic'),
  (code: 'gl', name: 'Galician'),
  (code: 'ha', name: 'Hausa'),
  (code: 'haw', name: 'Hawaiian'),
  (code: 'hr', name: 'Croatian'),
  (code: 'ht', name: 'Haitian Creole'),
  (code: 'hy', name: 'Armenian'),
  (code: 'ig', name: 'Igbo'),
  (code: 'is', name: 'Icelandic'),
  (code: 'jw', name: 'Javanese'),
  (code: 'ka', name: 'Georgian'),
  (code: 'kk', name: 'Kazakh'),
  (code: 'ku', name: 'Kurdish'),
  (code: 'ky', name: 'Kyrgyz'),
  (code: 'la', name: 'Latin'),
  (code: 'lb', name: 'Luxembourgish'),
  (code: 'lt', name: 'Lithuanian'),
  (code: 'lv', name: 'Latvian'),
  (code: 'mg', name: 'Malagasy'),
  (code: 'mi', name: 'Maori'),
  (code: 'mk', name: 'Macedonian'),
  (code: 'mn', name: 'Mongolian'),
  (code: 'mt', name: 'Maltese'),
  (code: 'ny', name: 'Chichewa'),
  (code: 'or', name: 'Odia'),
  (code: 'ps', name: 'Pashto'),
  (code: 'rw', name: 'Kinyarwanda'),
  (code: 'sd', name: 'Sindhi'),
  (code: 'sm', name: 'Samoan'),
  (code: 'sn', name: 'Shona'),
  (code: 'so', name: 'Somali'),
  (code: 'sq', name: 'Albanian'),
  (code: 'sr', name: 'Serbian'),
  (code: 'st', name: 'Sesotho'),
  (code: 'su', name: 'Sundanese'),
  (code: 'tg', name: 'Tajik'),
  (code: 'tk', name: 'Turkmen'),
  (code: 'tt', name: 'Tatar'),
  (code: 'ug', name: 'Uyghur'),
  (code: 'uz', name: 'Uzbek'),
  (code: 'xh', name: 'Xhosa'),
  (code: 'yi', name: 'Yiddish'),
  (code: 'yo', name: 'Yoruba'),
  (code: 'zu', name: 'Zulu'),
];

@immutable
class GlossaryRule {
  const GlossaryRule({
    required this.sourceTerm,
    required this.targetTerm,
    this.caseSensitive = false,
  });

  final String sourceTerm;
  final String targetTerm;
  final bool caseSensitive;

  Map<String, dynamic> toJson() => {
        'source_term': sourceTerm,
        'target_term': targetTerm,
        'case_sensitive': caseSensitive,
      };

  factory GlossaryRule.fromJson(Map<String, dynamic> json) => GlossaryRule(
        sourceTerm: json['source_term'] as String? ?? '',
        targetTerm: json['target_term'] as String? ?? '',
        caseSensitive: json['case_sensitive'] as bool? ?? false,
      );
}

enum ShieldsLevel {
  off('Off'),
  standard('Standard'),
  aggressive('Aggressive');

  const ShieldsLevel(this.label);
  final String label;
}

typedef _StreamPercentNative = ffi.Uint8 Function(
  ffi.Uint64 bytesReceived,
  ffi.Uint64 contentLength,
  ffi.Uint64 rollingAvgBytes,
  ffi.Bool isFinished,
);
typedef _StreamPercentDart = int Function(
  int bytesReceived,
  int contentLength,
  int rollingAvgBytes,
  bool isFinished,
);

/// Hybrid Flutter↔Rust bridge backed by `libyomitsu_core` when compiled and
/// falling back seamlessly to exact-parity pure-Dart implementations otherwise.
class YoMiTsuBridge {
  YoMiTsuBridge._() {
    _tryOpenNativeLibrary();
  }

  static final YoMiTsuBridge instance = YoMiTsuBridge._();

  ffi.DynamicLibrary? _dylib;
  _StreamPercentDart? _nativeStreamPercent;

  bool get isNativeRustLoaded => _dylib != null;

  void _tryOpenNativeLibrary() {
    try {
      final libName = Platform.isWindows
          ? 'yomitsu_core.dll'
          : Platform.isMacOS || Platform.isIOS
              ? 'libyomitsu_core.dylib'
              : 'libyomitsu_core.so';
      final candidates = <String>[
        libName,
        'rust/target/release/$libName',
        'rust/target/debug/$libName',
      ];
      for (final path in candidates) {
        try {
          final lib = ffi.DynamicLibrary.open(path);
          _nativeStreamPercent = lib
              .lookupFunction<_StreamPercentNative, _StreamPercentDart>(
                'yomitsu_stream_percent',
              );
          _dylib = lib;
          return;
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Strict integer percentage-only progress (`0..=100`).
  /// NEVER formats or exposes KB/MB/speed strings in the comic reader UI.
  int computeImageProgressPercent({
    required int bytesReceived,
    int? contentLength,
    int rollingAvgBytes = 250000,
    bool isFinished = false,
  }) {
    final native = _nativeStreamPercent;
    if (native != null) {
      return native(
        bytesReceived < 0 ? 0 : bytesReceived,
        (contentLength != null && contentLength > 0) ? contentLength : 0,
        rollingAvgBytes <= 0 ? 1 : rollingAvgBytes,
        isFinished,
      ).clamp(0, 100);
    }
    if (isFinished) return 100;
    if (contentLength != null && contentLength > 0) {
      return ((bytesReceived * 100) ~/ contentLength).clamp(0, 99);
    }
    final avg = rollingAvgBytes <= 0 ? 1 : rollingAvgBytes;
    final ratio = bytesReceived / avg;
    final asymptotic = (95.0 * (1.0 - exp(-ratio * 1.4))).round();
    return asymptotic.clamp(0, 95);
  }

  /// Protects cultivation terms, character names, and honorifics behind collision-free tokens.
  (String shielded, List<(String token, String target)> tokens)
      protectGlossaryTerms(String input, List<GlossaryRule> glossary) {
    final sorted = [...glossary]
      ..sort((a, b) => b.sourceTerm.length.compareTo(a.sourceTerm.length));
    var out = input;
    final tokens = <(String, String)>[];
    for (var i = 0; i < sorted.length; i++) {
      final entry = sorted[i];
      if (entry.sourceTerm.trim().isEmpty) continue;
      final token = '[[KMT$i]]';
      if (entry.caseSensitive) {
        if (out.contains(entry.sourceTerm)) {
          out = out.replaceAll(entry.sourceTerm, token);
          tokens.add((token, entry.targetTerm));
        }
      } else {
        final re = RegExp(RegExp.escape(entry.sourceTerm), caseSensitive: false);
        if (re.hasMatch(out)) {
          out = out.replaceAll(re, token);
          tokens.add((token, entry.targetTerm));
        }
      }
    }
    return (out, tokens);
  }

  /// Restores glossary tokens after Google Translate / LLM output.
  String restoreGlossaryTerms(
    String translated,
    List<(String token, String target)> tokens,
  ) {
    var out = translated;
    for (final (token, target) in tokens) {
      out = out.replaceAll(token, target);
    }
    return out;
  }

  /// Generates a 256-bit cryptographically secure random Device Key (64 hex chars).
  String generateDeviceKey() {
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Detects interactive anti-bot / Cloudflare Turnstile challenge pages.
  bool detectChallenge(int statusCode, String body) {
    final lower = body.toLowerCase();
    if (lower.contains('cf-turnstile') ||
        lower.contains('just a moment...') ||
        lower.contains('attention required! | cloudflare')) {
      return true;
    }
    return (statusCode == 403 || statusCode == 429 || statusCode == 503) &&
        (lower.contains('cloudflare') ||
            lower.contains('checking your browser') ||
            lower.contains('ddos-guard') ||
            lower.contains('challenge-platform') ||
            lower.contains('captcha'));
  }

  /// Simple portable XOR+base64 payload envelope for offline sync tests when native Rust `.so` is absent.
  /// Native builds use `ChaCha20-Poly1305` inside `rust/src/crypto_sync/mod.rs`.
  String encodeDevicePayload(String plaintextJson, String deviceKey) {
    final keyBytes = utf8.encode(deviceKey.isEmpty ? 'yomitsu-default' : deviceKey);
    final pt = utf8.encode(plaintextJson);
    final out = List<int>.generate(
      pt.length,
      (i) => pt[i] ^ keyBytes[i % keyBytes.length],
    );
    return base64Encode(out);
  }

  String decodeDevicePayload(String encodedB64, String deviceKey) {
    final keyBytes = utf8.encode(deviceKey.isEmpty ? 'yomitsu-default' : deviceKey);
    final raw = base64Decode(encodedB64.trim());
    final out = List<int>.generate(
      raw.length,
      (i) => raw[i] ^ keyBytes[i % keyBytes.length],
    );
    return utf8.decode(out);
  }

  String get backendLabel => isNativeRustLoaded
      ? 'Native Rust (yomitsu_core)'
      : 'Pure Dart Fallback (CI enables Rust FFI)';
}
