import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/services/anti_bot_http_client.dart';
import '../../data/services/offline_download_service.dart';
import '../../domain/models/media_type.dart';

enum DownloadTaskStatus { queued, downloading, paused, completed, failed }

@immutable
class DownloadQueueTask {
  const DownloadQueueTask({
    required this.id,
    required this.worldId,
    required this.mediaType,
    required this.seriesKey,
    required this.seriesTitle,
    required this.itemTitle,
    required this.itemUrl,
    this.coverUrl,
    this.progress = 0.0,
    this.bytesDownloaded = 0,
    this.outputPath,
    this.status = DownloadTaskStatus.queued,
    this.error,
    required this.createdAtIso,
  });

  final String id;
  final String worldId;
  final MediaType mediaType;
  final String seriesKey;
  final String seriesTitle;
  final String itemTitle;
  final String itemUrl;
  final String? coverUrl;
  final double progress;
  final int bytesDownloaded;
  final String? outputPath;
  final DownloadTaskStatus status;
  final String? error;
  final String createdAtIso;

  DownloadQueueTask copyWith({
    double? progress,
    int? bytesDownloaded,
    String? outputPath,
    DownloadTaskStatus? status,
    String? error,
  }) =>
      DownloadQueueTask(
        id: id,
        worldId: worldId,
        mediaType: mediaType,
        seriesKey: seriesKey,
        seriesTitle: seriesTitle,
        itemTitle: itemTitle,
        itemUrl: itemUrl,
        coverUrl: coverUrl,
        progress: progress ?? this.progress,
        bytesDownloaded: bytesDownloaded ?? this.bytesDownloaded,
        outputPath: outputPath ?? this.outputPath,
        status: status ?? this.status,
        error: error,
        createdAtIso: createdAtIso,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'world_id': worldId,
        'media_type': mediaType.name,
        'series_key': seriesKey,
        'series_title': seriesTitle,
        'item_title': itemTitle,
        'item_url': itemUrl,
        'cover_url': coverUrl,
        'progress': progress,
        'bytes_downloaded': bytesDownloaded,
        'output_path': outputPath,
        'status': status.name,
        'error': error,
        'created_at': createdAtIso,
      };

  factory DownloadQueueTask.fromJson(Map<String, dynamic> m) => DownloadQueueTask(
        id: (m['id'] ?? '').toString(),
        worldId: (m['world_id'] ?? 'novel').toString(),
        mediaType: MediaType.values.firstWhere(
          (e) => e.name == m['media_type'],
          orElse: () => MediaType.novel,
        ),
        seriesKey: (m['series_key'] ?? '').toString(),
        seriesTitle: (m['series_title'] ?? '').toString(),
        itemTitle: (m['item_title'] ?? '').toString(),
        itemUrl: (m['item_url'] ?? '').toString(),
        coverUrl: m['cover_url'] as String?,
        progress: (m['progress'] as num?)?.toDouble() ?? 0.0,
        bytesDownloaded: (m['bytes_downloaded'] as num?)?.toInt() ?? 0,
        outputPath: m['output_path'] as String?,
        status: DownloadTaskStatus.values.firstWhere(
          (e) => e.name == m['status'],
          orElse: () => DownloadTaskStatus.queued,
        ),
        error: m['error'] as String?,
        createdAtIso: (m['created_at'] ?? '').toString(),
      );
}

/// Persistent download queue managing Active Queue (pause/resume/cancel + progress),
/// Downloaded Series offline library, and Storage Manager cleanup.
class DownloadQueueService extends ChangeNotifier {
  DownloadQueueService._();
  static final DownloadQueueService instance = DownloadQueueService._();

  static const _prefKey = 'v31_download_queue_json';
  final List<DownloadQueueTask> _tasks = [];
  bool _loaded = false;

  List<DownloadQueueTask> get allTasks => List.unmodifiable(_tasks);
  List<DownloadQueueTask> get activeTasks => _tasks
      .where((t) =>
          t.status == DownloadTaskStatus.queued ||
          t.status == DownloadTaskStatus.downloading ||
          t.status == DownloadTaskStatus.paused ||
          t.status == DownloadTaskStatus.failed)
      .toList();
  List<DownloadQueueTask> get completedTasks =>
      _tasks.where((t) => t.status == DownloadTaskStatus.completed).toList();

  int get totalBytesStored =>
      completedTasks.fold<int>(0, (sum, t) => sum + t.bytesDownloaded);

  bool isDownloaded(String itemUrl) => _tasks.any(
        (t) => t.itemUrl == itemUrl && t.status == DownloadTaskStatus.completed,
      );

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _tasks
          ..clear()
          ..addAll(decoded
              .whereType<Map<String, dynamic>>()
              .map(DownloadQueueTask.fromJson));
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> enqueueNovelChapter({
    required String worldId,
    required String seriesKey,
    required String seriesTitle,
    required String chapterTitle,
    required String chapterUrl,
    required List<String> paragraphs,
    String author = 'Unknown',
    String? coverUrl,
  }) async {
    await ensureLoaded();
    final id = 'dl_${DateTime.now().microsecondsSinceEpoch}';
    final task = DownloadQueueTask(
      id: id,
      worldId: worldId,
      mediaType: MediaType.novel,
      seriesKey: seriesKey,
      seriesTitle: seriesTitle,
      itemTitle: chapterTitle,
      itemUrl: chapterUrl,
      coverUrl: coverUrl,
      status: DownloadTaskStatus.downloading,
      progress: 0.25,
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    _tasks.insert(0, task);
    notifyListeners();
    try {
      final svc = OfflineDownloadService();
      final file = await svc.exportNovelEpub(
        title: '$seriesTitle - $chapterTitle',
        author: author,
        coverUrl: coverUrl,
        chapters: [EpubChapterPayload(title: chapterTitle, paragraphs: paragraphs)],
      );
      final sz = await file.length();
      _updateTask(
        id,
        task.copyWith(
          status: DownloadTaskStatus.completed,
          progress: 1.0,
          bytesDownloaded: sz,
          outputPath: file.path,
        ),
      );
    } catch (e) {
      _updateTask(
        id,
        task.copyWith(status: DownloadTaskStatus.failed, error: e.toString()),
      );
    }
  }

  Future<void> enqueueDirectFile({
    required String worldId,
    required MediaType mediaType,
    required String seriesKey,
    required String seriesTitle,
    required String itemTitle,
    required String url,
    String? coverUrl,
  }) async {
    await ensureLoaded();
    final id = 'dl_${DateTime.now().microsecondsSinceEpoch}';
    final task = DownloadQueueTask(
      id: id,
      worldId: worldId,
      mediaType: mediaType,
      seriesKey: seriesKey,
      seriesTitle: seriesTitle,
      itemTitle: itemTitle,
      itemUrl: url,
      coverUrl: coverUrl,
      status: DownloadTaskStatus.downloading,
      progress: 0.1,
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    _tasks.insert(0, task);
    notifyListeners();
    try {
      final r = await AntiBotHttpClient.shared.get(
        Uri.parse(url),
        autoSolveJsChallenges: false,
        timeout: const Duration(seconds: 30),
      );
      if (r.statusCode != 200 || r.bodyBytes.isEmpty) {
        throw HttpException('HTTP ${r.statusCode}');
      }
      final dir = await OfflineDownloadService().resolveExportDirectory();
      final ext = url.toLowerCase().contains('.mp4') ? '.mp4' : '.bin';
      final name =
          '${OfflineDownloadService.sanitizeFileName(seriesTitle)}_-_${OfflineDownloadService.sanitizeFileName(itemTitle)}$ext';
      final f = File('${dir.path}/$name');
      await f.writeAsBytes(r.bodyBytes, flush: true);
      _updateTask(
        id,
        task.copyWith(
          status: DownloadTaskStatus.completed,
          progress: 1.0,
          bytesDownloaded: r.bodyBytes.length,
          outputPath: f.path,
        ),
      );
    } catch (e) {
      _updateTask(
        id,
        task.copyWith(status: DownloadTaskStatus.failed, error: e.toString()),
      );
    }
  }

  Future<void> togglePause(String id) async {
    final idx = _tasks.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    final t = _tasks[idx];
    final next = t.status == DownloadTaskStatus.paused
        ? DownloadTaskStatus.queued
        : DownloadTaskStatus.paused;
    _updateTask(id, t.copyWith(status: next));
  }

  Future<void> cancelOrDelete(String id, {bool deleteFile = true}) async {
    final idx = _tasks.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    final t = _tasks.removeAt(idx);
    if (deleteFile && t.outputPath != null) {
      try {
        final f = File(t.outputPath!);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    await _persist();
    notifyListeners();
  }

  Future<void> clearCompleted({bool deleteFiles = true}) async {
    for (final t in completedTasks.toList()) {
      await cancelOrDelete(t.id, deleteFile: deleteFiles);
    }
  }

  void _updateTask(String id, DownloadQueueTask next) {
    final idx = _tasks.indexWhere((t) => t.id == id);
    if (idx >= 0) {
      _tasks[idx] = next;
      unawaited(_persist());
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefKey,
        jsonEncode(_tasks.map((t) => t.toJson()).toList()),
      );
    } catch (_) {}
  }
}
