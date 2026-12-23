import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

final RegExp _cjkRe = RegExp(r'[\u4e00-\u9fff\u3040-\u30ff\uac00-\ud7af]');

/// Returns `true` when [text] contains Chinese, Japanese, or Korean characters.
bool containsCjk(String? text) {
  if (text == null || text.isEmpty) return false;
  return _cjkRe.hasMatch(text);
}

/// Pure parser for Google Translate `translate_a/single?client=gtx` JSON arrays.
String? parseGoogleTranslateResponse(String jsonBody) {
  final Object? decoded;
  try {
    decoded = jsonDecode(jsonBody);
  } on FormatException {
    return null;
  }
  if (decoded is! List<Object?> || decoded.isEmpty) return null;
  final segments = decoded.first;
  if (segments is! List<Object?>) return null;

  final buffer = StringBuffer();
  for (final seg in segments) {
    if (seg is List<Object?> && seg.isNotEmpty && seg.first is String) {
      buffer.write(seg.first! as String);
    }
  }
  final out = buffer.toString().trim();
  return out.isEmpty ? null : out;
}

/// Lightweight cached-friendly auto-translator using Google Translate GTX endpoint
/// with graceful offline fallback and batching.
class TranslationService {
  TranslationService({
    http.Client? client,
    this.timeout = const Duration(seconds: 12),
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final Duration timeout;

  Future<String?> translateToEnglish(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    if (!containsCjk(trimmed)) return trimmed;

    final clamped = trimmed.length > 2400 ? trimmed.substring(0, 2400) : trimmed;
    try {
      final uri = Uri.https(
        'translate.googleapis.com',
        '/translate_a/single',
        {
          'client': 'gtx',
          'sl': 'auto',
          'tl': 'en',
          'dt': 't',
          'q': clamped,
        },
      );
      final resp = await _client.get(
        uri,
        headers: {
          HttpHeaders.userAgentHeader: 'UniversalReleaseTracker/1.2',
          HttpHeaders.acceptHeader: 'application/json',
        },
      ).timeout(timeout);
      if (resp.statusCode != 200) return null;
      return parseGoogleTranslateResponse(resp.body);
    } catch (_) {
      return null;
    }
  }

  /// Translates a batch of short chapter/episode titles safely, returning a list
  /// aligned with [items] (`null` for any entry that could not be translated).
  Future<List<String?>> translateBatch(List<String> items) async {
    if (items.isEmpty) return const [];
    final results = List<String?>.filled(items.length, null);

    // Collect only indices that actually contain CJK characters.
    final pendingIndices = <int>[];
    for (var i = 0; i < items.length; i++) {
      final text = items[i].trim();
      if (text.isEmpty) continue;
      if (!containsCjk(text)) {
        results[i] = text;
      } else {
        pendingIndices.add(i);
      }
    }
    if (pendingIndices.isEmpty) return results;

    const batchSize = 12;
    for (var start = 0; start < pendingIndices.length; start += batchSize) {
      if (start > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 220));
      }
      final chunkIndices = pendingIndices.sublist(
        start,
        (start + batchSize).clamp(0, pendingIndices.length),
      );
      final joined = chunkIndices
          .map((idx) => items[idx].replaceAll('\n', ' ').trim())
          .join('\n');

      final translated = await translateToEnglish(joined);
      if (translated == null) continue;

      final lines = translated.split('\n').map((l) => l.trim()).toList();
      if (lines.length == chunkIndices.length) {
        for (var j = 0; j < chunkIndices.length; j++) {
          if (lines[j].isNotEmpty) {
            results[chunkIndices[j]] = lines[j];
          }
        }
      } else {
        // Fallback line-by-line if Google collapsed/expanded newlines.
        for (final idx in chunkIndices) {
          final single = await translateToEnglish(items[idx]);
          results[idx] = single;
          await Future<void>.delayed(const Duration(milliseconds: 120));
        }
      }
    }
    return results;
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
