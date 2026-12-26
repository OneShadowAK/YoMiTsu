import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Result returned when streaming a comic panel into [ReaderTempCacheManager].
class ReaderPageCacheResult {
  const ReaderPageCacheResult({
    this.file,
    this.bytes,
    this.fromCache = false,
    this.compressed = false,
    this.errorMessage,
    this.errorDetails,
  });

  final File? file;
  final Uint8List? bytes;
  final bool fromCache;
  final bool compressed;
  final String? errorMessage;
  final String? errorDetails;

  bool get ok => (file != null && file!.existsSync()) || (bytes != null && bytes!.isNotEmpty);
}

/// Session-scoped temporary disk cache for `ComicReaderPage` featuring:
/// - Byte-streaming HTTP downloads with real `0.0..1.0` progress callbacks
/// - Instant cache hits for revisited panels (zero redundant network hops)
/// - Background re-encoding/compression of already-read pages behind the user
///   (JPEG q=72, capped to optimal screen width) inside
///   `<tempDir>/yomitsu_reader_cache/<sessionId>/`
/// - Guaranteed auto-purge on reader `dispose()` AND stale-directory purge on
///   app startup so zero storage bloat remains.
class ReaderTempCacheManager {
  ReaderTempCacheManager({
    String? sessionId,
    this._baseDirOverride,
    http.Client? httpClient,
    this.maxCompressedWidth = 1080,
    this.jpegQuality = 72,
  })  : sessionId = sessionId ??
            'sess_${DateTime.now().microsecondsSinceEpoch}',
        _client = httpClient ?? http.Client(),
        _ownsClient = httpClient == null;

  static const String cacheRootFolderName = 'yomitsu_reader_cache';

  final String sessionId;
  final Directory? _baseDirOverride;
  final http.Client _client;
  final bool _ownsClient;
  final int maxCompressedWidth;
  final int jpegQuality;

  Directory? _sessionDir;
  bool _disposed = false;

  final Map<String, File> _filesByUrl = {};
  final Set<String> _compressedUrls = {};
  final Set<String> _compressingUrls = {};
  final Map<String, Future<ReaderPageCacheResult>> _inflight = {};
  final Map<String, double> progressByUrl = {};

  /// Removes ALL leftover `yomitsu_reader_cache/` folders from previous
  /// crashes or terminated sessions. Safe to call on app cold start.
  static Future<void> purgeAllStaleCaches({Directory? baseDirOverride}) async {
    try {
      final rootBase = baseDirOverride ?? await getTemporaryDirectory();
      final root = Directory(p.join(rootBase.path, cacheRootFolderName));
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    } catch (_) {}
  }

  Future<Directory> ensureSessionDir() async {
    if (_sessionDir != null) return _sessionDir!;
    final base = _baseDirOverride ?? await getTemporaryDirectory();
    final dir = Directory(p.join(base.path, cacheRootFolderName, sessionId));
    await dir.create(recursive: true);
    _sessionDir = dir;
    return dir;
  }

  String _fileStemFor(String url) {
    final hash = _fnv1a64(url);
    return 'pg_$hash';
  }

  static String _fnv1a64(String input) {
    var h = 0xcbf29ce484222325;
    for (final byte in utf8.encode(input)) {
      h ^= byte;
      h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return h.toRadixString(16).padLeft(16, '0');
  }

  File? cachedFileFor(String url) {
    final f = _filesByUrl[url];
    if (f != null && f.existsSync()) return f;
    return null;
  }

  bool isCompressed(String url) => _compressedUrls.contains(url);

  /// Streams a page into the session cache directory with byte progress updates.
  /// Passing `forceRefresh: true` bypasses existing failure/cached state.
  Future<ReaderPageCacheResult> fetchPage({
    required String url,
    Map<String, String> headers = const {},
    void Function(double? progress)? onProgress,
    bool forceRefresh = false,
  }) async {
    if (_disposed) {
      return const ReaderPageCacheResult(
        errorMessage: 'Reader closed',
        errorDetails: 'Session cache already disposed.',
      );
    }

    if (!forceRefresh) {
      final hit = cachedFileFor(url);
      if (hit != null) {
        progressByUrl[url] = 1.0;
        onProgress?.call(1.0);
        return ReaderPageCacheResult(
          file: hit,
          fromCache: true,
          compressed: _compressedUrls.contains(url),
        );
      }
      final existing = _inflight[url];
      if (existing != null) return existing;
    } else {
      _filesByUrl.remove(url);
      _compressedUrls.remove(url);
      progressByUrl.remove(url);
    }

    final future = _downloadToDisk(
      url: url,
      headers: headers,
      onProgress: onProgress,
    );
    _inflight[url] = future;
    try {
      return await future;
    } finally {
      _inflight.remove(url);
    }
  }

  Future<ReaderPageCacheResult> _downloadToDisk({
    required String url,
    required Map<String, String> headers,
    void Function(double? progress)? onProgress,
  }) async {
    onProgress?.call(null); // Indeterminate "Loading..." until bytes arrive.
    try {
      final uri = Uri.tryParse(url);
      if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
        return ReaderPageCacheResult(
          errorMessage: 'Network error',
          errorDetails: 'Invalid image URL: $url',
        );
      }
      final dir = await ensureSessionDir();
      final req = http.Request('GET', uri)..headers.addAll(headers);
      final streamed = await _client.send(req).timeout(const Duration(seconds: 22));
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        return ReaderPageCacheResult(
          errorMessage: 'Network error',
          errorDetails: 'HTTP ${streamed.statusCode} ${streamed.reasonPhrase ?? ''}\nURL: $url',
        );
      }

      final total = streamed.contentLength ?? 0;
      var received = 0;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in streamed.stream.timeout(const Duration(seconds: 25))) {
        if (_disposed) {
          return const ReaderPageCacheResult(
            errorMessage: 'Cancelled',
            errorDetails: 'Reader closed while downloading panel.',
          );
        }
        builder.add(chunk);
        received += chunk.length;
        if (total > 0) {
          final frac = (received / total).clamp(0.01, 0.99);
          progressByUrl[url] = frac;
          onProgress?.call(frac);
        } else {
          // Estimate progress smoothly when server omits Content-Length.
          final est = (received / (received + 140000)).clamp(0.05, 0.95);
          progressByUrl[url] = est;
          onProgress?.call(est);
        }
      }

      final bytes = builder.takeBytes();
      if (bytes.isEmpty) {
        return ReaderPageCacheResult(
          errorMessage: 'Network error',
          errorDetails: 'Empty response body received.\nURL: $url',
        );
      }

      final ext = _detectExt(url, streamed.headers['content-type']);
      final outFile = File(p.join(dir.path, '${_fileStemFor(url)}.$ext'));
      if (!_disposed) {
        await outFile.writeAsBytes(bytes, flush: true);
        _filesByUrl[url] = outFile;
      }
      progressByUrl[url] = 1.0;
      onProgress?.call(1.0);
      return ReaderPageCacheResult(file: outFile, bytes: bytes);
    } on TimeoutException catch (e) {
      return ReaderPageCacheResult(
        errorMessage: 'Network error',
        errorDetails: 'Request timed out after 22s.\nURL: $url\n$e',
      );
    } on SocketException catch (e) {
      return ReaderPageCacheResult(
        errorMessage: 'Network error',
        errorDetails: 'SocketException: ${e.message}\nURL: $url',
      );
    } catch (e, st) {
      return ReaderPageCacheResult(
        errorMessage: 'Network error',
        errorDetails: '$e\nURL: $url\n${st.toString().split('\n').take(4).join('\n')}',
      );
    }
  }

  String _detectExt(String url, String? contentType) {
    final ct = (contentType ?? '').toLowerCase();
    if (ct.contains('webp')) return 'webp';
    if (ct.contains('png')) return 'png';
    if (ct.contains('gif')) return 'gif';
    final path = (Uri.tryParse(url)?.path ?? '').toLowerCase();
    if (path.endsWith('.webp')) return 'webp';
    if (path.endsWith('.png')) return 'png';
    if (path.endsWith('.gif')) return 'gif';
    return 'jpg';
  }

  /// Re-encodes an already-read page behind the user to a compact JPEG inside
  /// the session cache directory so scrolling back across 5+ chapters loads
  /// instantaneously from disk with minimal RAM and storage overhead.
  Future<bool> compressReadPage(String url) async {
    if (_disposed || _compressedUrls.contains(url) || _compressingUrls.contains(url)) {
      return false;
    }
    final src = cachedFileFor(url);
    if (src == null) return false;
    _compressingUrls.add(url);
    try {
      final raw = await src.readAsBytes();
      if (raw.isEmpty || raw.length < 40 * 1024) {
        _compressedUrls.add(url);
        return false;
      }
      final maxW = maxCompressedWidth;
      final qual = jpegQuality;
      final compressedBytes = await Isolate.run<Uint8List?>(() {
        final decoded = img.decodeImage(raw);
        if (decoded == null) return null;
        final resized = decoded.width > maxW
            ? img.copyResize(decoded, width: maxW, interpolation: img.Interpolation.average)
            : decoded;
        return Uint8List.fromList(img.encodeJpg(resized, quality: qual));
      });
      if (_disposed || compressedBytes == null || compressedBytes.isEmpty) {
        return false;
      }
      if (compressedBytes.length < raw.length) {
        final dir = await ensureSessionDir();
        final compactFile = File(p.join(dir.path, '${_fileStemFor(url)}_cmp.jpg'));
        await compactFile.writeAsBytes(compressedBytes, flush: true);
        _filesByUrl[url] = compactFile;
        if (src.path != compactFile.path && await src.exists()) {
          try {
            await src.delete();
          } catch (_) {}
        }
        _compressedUrls.add(url);
        return true;
      }
      _compressedUrls.add(url);
      return false;
    } catch (_) {
      return false;
    } finally {
      _compressingUrls.remove(url);
    }
  }

  /// Total bytes currently occupying disk for this reader session.
  Future<int> sessionDiskBytes() async {
    final dir = _sessionDir;
    if (dir == null || !await dir.exists()) return 0;
    var sum = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          sum += await entity.length();
        } catch (_) {}
      }
    }
    return sum;
  }

  /// Deletes the entire session folder immediately and frees HTTP resources.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _filesByUrl.clear();
    _compressedUrls.clear();
    _inflight.clear();
    progressByUrl.clear();
    if (_ownsClient) {
      _client.close();
    }
    try {
      final dir = _sessionDir;
      if (dir != null && await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
    _sessionDir = null;
  }
}
