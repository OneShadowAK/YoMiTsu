import 'package:flutter/foundation.dart';

import 'chapter_number_parser.dart';

class ChapterIsolateRequest {
  const ChapterIsolateRequest({
    required this.titles,
    required this.urls,
    required this.completedUrls,
    required this.query,
    required this.ascending,
  });

  final List<String> titles;
  final List<String> urls;
  final List<String> completedUrls;
  final String query;
  final bool ascending;
}

class ChapterIsolateResult {
  const ChapterIsolateResult({
    required this.orderedIndices,
    required this.readUrlSet,
  });

  final List<int> orderedIndices;
  final Set<String> readUrlSet;
}

ChapterIsolateResult _prepareChaptersWorker(ChapterIsolateRequest req) {
  final readSet = req.completedUrls.toSet();
  final q = req.query.trim().toLowerCase();
  final seen = <String>{};
  final indices = <int>[];
  for (var i = 0; i < req.titles.length; i++) {
    final url = req.urls[i];
    if (!seen.add(url)) continue;
    if (q.isNotEmpty && !req.titles[i].toLowerCase().contains(q)) continue;
    indices.add(i);
  }
  final sorted = ChapterNumberParser.sortStrictly(
    indices,
    titleOf: (idx) => req.titles[idx],
    ascending: req.ascending,
  );
  return ChapterIsolateResult(orderedIndices: sorted, readUrlSet: readSet);
}

/// Offloads sorting (`Asc`/`Desc`), deduplication, filtering, and `O(1)` read-set
/// construction to a background isolate whenever chapter count exceeds 150.
Future<ChapterIsolateResult> prepareChapterListAsync(ChapterIsolateRequest req) {
  if (req.titles.length > 150) {
    return compute(_prepareChaptersWorker, req);
  }
  return Future.value(_prepareChaptersWorker(req));
}

class SubtitleCue {
  const SubtitleCue({
    required this.startMs,
    required this.endMs,
    required this.text,
  });

  final int startMs;
  final int endMs;
  final String text;
}

int _parseSrtTimestampMs(String raw) {
  final m = RegExp(r'(\d+):(\d+):(\d+)[,.](\d+)').firstMatch(raw.trim());
  if (m == null) return 0;
  final h = int.tryParse(m.group(1) ?? '0') ?? 0;
  final min = int.tryParse(m.group(2) ?? '0') ?? 0;
  final s = int.tryParse(m.group(3) ?? '0') ?? 0;
  final msRaw = (m.group(4) ?? '0').padRight(3, '0').substring(0, 3);
  final ms = int.tryParse(msRaw) ?? 0;
  return (((h * 60 + min) * 60) + s) * 1000 + ms;
}

List<SubtitleCue> _parseSubtitlesWorker(String raw) {
  final normalized = raw.replaceAll('\r\n', '\n').trim();
  if (normalized.isEmpty) return const [];
  final blocks = normalized.split(RegExp(r'\n{2,}'));
  final cues = <SubtitleCue>[];
  for (final block in blocks) {
    final lines = block.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (lines.length < 2) continue;
    final timingIdx = lines.indexWhere((l) => l.contains('-->'));
    if (timingIdx < 0 || timingIdx + 1 >= lines.length) continue;
    final parts = lines[timingIdx].split('-->');
    if (parts.length != 2) continue;
    final text = lines.sublist(timingIdx + 1).join('\n');
    cues.add(
      SubtitleCue(
        startMs: _parseSrtTimestampMs(parts[0]),
        endMs: _parseSrtTimestampMs(parts[1]),
        text: text,
      ),
    );
  }
  return cues;
}

/// Parses SRT/VTT subtitle text in a background isolate to prevent player ANRs.
Future<List<SubtitleCue>> parseSubtitlesAsync(String raw) =>
    compute(_parseSubtitlesWorker, raw);
