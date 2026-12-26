import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../core/config/github_config.dart';

class SourceTelemetrySnapshot {
  const SourceTelemetrySnapshot({
    required this.id,
    required this.status,
    required this.httpStatus,
    required this.latencyMs,
    required this.totalTitles,
    required this.contentVisible,
    required this.checkedAt,
    required this.diagnosis,
    required this.repairNote,
    required this.activeMirrorUrl,
  });

  final String id;
  final String status; // live | slow | challenge | offline
  final int httpStatus;
  final int latencyMs;
  final int totalTitles;
  final bool contentVisible;
  final String checkedAt;
  final String diagnosis;
  final String repairNote;
  final String activeMirrorUrl;

  factory SourceTelemetrySnapshot.fromJson(Map<String, dynamic> src) {
    final t = (src['telemetry'] as Map<String, dynamic>?) ?? const {};
    return SourceTelemetrySnapshot(
      id: src['id'] as String? ?? '',
      status: t['status'] as String? ?? 'unknown',
      httpStatus: (t['http_status'] as num?)?.toInt() ?? 0,
      latencyMs: (t['latency_ms'] as num?)?.toInt() ?? 0,
      totalTitles: (t['total_titles'] as num?)?.toInt() ?? 0,
      contentVisible: t['content_visible'] as bool? ?? false,
      checkedAt: t['checked_at'] as String? ?? '',
      diagnosis: t['diagnosis'] as String? ?? '',
      repairNote: t['repair_note'] as String? ?? '',
      activeMirrorUrl: src['browse_url'] as String? ?? '',
    );
  }
}

/// Loads `sources_bundle.json` (bundled offline-first + live OTA sync from `yomitsu-parsers`).
class OtaSourcesService {
  OtaSourcesService._();
  static final OtaSourcesService instance = OtaSourcesService._();

  final Map<String, SourceTelemetrySnapshot> _telemetryById = {};
  List<Map<String, dynamic>> _sources = const [];
  List<Map<String, dynamic>> get sources => _sources;
  String bundleVersion = '3.5.3';
  String generatedAt = 'bundled';
  int sourceCount = 0;
  int liveCount = 0;
  int slowCount = 0;
  int challengeCount = 0;
  int offlineCount = 0;
  bool _loaded = false;

  SourceTelemetrySnapshot? telemetryFor(String sourceId) =>
      _telemetryById[sourceId];

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = await rootBundle.loadString('assets/sources_bundle.json');
      _applyBundleJson(raw);
    } catch (_) {}
  }

  Future<bool> refreshFromOta() async {
    try {
      final resp = await http
          .get(
            Uri.parse(GitHubConfig.otaSourcesBundleUrl),
            headers: const {'User-Agent': 'YoMiTsu/3.0'},
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200 && resp.body.contains('"sources"')) {
        _applyBundleJson(resp.body);
        return true;
      }
    } catch (_) {}
    return false;
  }

  void _applyBundleJson(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    bundleVersion = map['bundle_version'] as String? ?? '3.0.0';
    generatedAt = map['generated_at'] as String? ?? '';
    final summary = (map['summary'] as Map<String, dynamic>?) ?? const {};
    liveCount = (summary['live'] as num?)?.toInt() ?? 0;
    slowCount = (summary['slow'] as num?)?.toInt() ?? 0;
    challengeCount = (summary['challenge'] as num?)?.toInt() ?? 0;
    offlineCount = (summary['offline'] as num?)?.toInt() ?? 0;
    final sources = (map['sources'] as List<dynamic>?) ?? const [];
    _sources = sources.whereType<Map<String, dynamic>>().toList();
    _telemetryById.clear();
    for (final item in sources) {
      if (item is Map<String, dynamic>) {
        final snap = SourceTelemetrySnapshot.fromJson(item);
        if (snap.id.isNotEmpty) {
          _telemetryById[snap.id] = snap;
        }
      }
    }
    sourceCount = _telemetryById.length;
  }
}
