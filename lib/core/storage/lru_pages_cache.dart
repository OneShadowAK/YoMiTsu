import 'dart:collection';
import 'dart:typed_data';

import '../bridge/komitsu_bridge.dart';

enum PreloadPolicy {
  always('Always'),
  wifiOnly('Only on Wi-Fi'),
  never('Never');

  const PreloadPolicy(this.label);
  final String label;
}

/// Bounded **ephemeral LRU Temporary Pages Cache** for the Comic Reader.
///
/// Design invariant: reading NEVER permanently downloads chapters to disk.
/// Permanent offline `.cbz` saves occur only when the user explicitly taps Download.
class LruPagesCache {
  LruPagesCache({this.maxBytes = 96 * 1024 * 1024});

  final int maxBytes;
  final LinkedHashMap<String, Uint8List> _entries = LinkedHashMap();
  int _usedBytes = 0;

  int preloadNextChapters = 1; // 0 (Off) .. 3 (Next 3)
  PreloadPolicy preloadPolicy = PreloadPolicy.wifiOnly;

  int get entryCount => _entries.length;
  int get usedBytes => _usedBytes;

  Uint8List? get(String url) {
    final bytes = _entries.remove(url);
    if (bytes == null) return null;
    // Move to most-recently-used tail.
    _entries[url] = bytes;
    return bytes;
  }

  void put(String url, Uint8List bytes) {
    if (bytes.length > maxBytes) return;
    final prev = _entries.remove(url);
    if (prev != null) {
      _usedBytes -= prev.length;
    }
    _entries[url] = bytes;
    _usedBytes += bytes.length;
    while (_usedBytes > maxBytes && _entries.isNotEmpty) {
      final oldestKey = _entries.keys.first;
      final oldest = _entries.remove(oldestKey);
      if (oldest != null) {
        _usedBytes -= oldest.length;
      }
    }
  }

  /// Computes percentage-only (`0..=100`) integer progress for a page download.
  int percentFor({
    required int received,
    int? contentLength,
    int rollingAvgBytes = 250000,
    bool finished = false,
  }) {
    return KomitsuBridge.instance.computeImageProgressPercent(
      bytesReceived: received,
      contentLength: contentLength,
      rollingAvgBytes: rollingAvgBytes,
      isFinished: finished,
    );
  }

  void clear() {
    _entries.clear();
    _usedBytes = 0;
  }
}
