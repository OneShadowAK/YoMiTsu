import 'dart:convert';

import 'package:xml/xml.dart';

import 'yomitsu_tracker_models.dart';

/// Universal import/export codecs for `YoMiTsu Tracker`:
/// MyAnimeList XML (`.xml`), AniList JSON, CSV (`.csv`), and YoMiTsu Backup JSON (`.json`).
abstract final class TrackerImportExport {
  static String exportYoMiTsuJson(List<YoMiTsuTrackerEntry> entries) {
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'yomitsu_yomitsu_backup',
      'version': 1,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'entries': entries.map((e) => e.toJson()).toList(),
    });
  }

  static String exportAniListJson(List<YoMiTsuTrackerEntry> entries) {
    return const JsonEncoder.withIndent('  ').convert({
      'data': {
        'MediaListCollection': {
          'lists': [
            {
              'name': 'YoMiTsu Tracker Export',
              'entries': entries
                  .map(
                    (e) => {
                      'status': switch (e.status) {
                        YoMiTsuTrackerStatus.completed => 'COMPLETED',
                        YoMiTsuTrackerStatus.planToStart => 'PLANNING',
                        YoMiTsuTrackerStatus.onHold => 'PAUSED',
                        YoMiTsuTrackerStatus.dropped => 'DROPPED',
                        YoMiTsuTrackerStatus.rewatchingRereading => 'REPEATING',
                        _ => 'CURRENT',
                      },
                      'progress': e.progress,
                      'score': (e.score10 * 10).round(),
                      'repeat': e.rewatchCount,
                      'notes': e.diaryNotes,
                      'media': {
                        'title': {'romaji': e.title},
                        'chapters': e.unitLabel == 'Ch' ? e.totalUnits : null,
                        'episodes': e.unitLabel == 'Ep' ? e.totalUnits : null,
                      },
                    },
                  )
                  .toList(),
            },
          ],
        },
      },
    });
  }

  static String exportMalXml(List<YoMiTsuTrackerEntry> entries) {
    final builder = XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="UTF-8"');
    builder.element('myanimelist', nest: () {
      builder.element('myinfo', nest: () {
        builder.element('user_export_type', nest: '1');
        builder.element('user_total_entries', nest: '${entries.length}');
      });
      for (final e in entries) {
        builder.element('anime', nest: () {
          builder.element('series_title', nest: e.title);
          builder.element('series_episodes', nest: '${e.totalUnits}');
          builder.element('my_watched_episodes', nest: '${e.progress}');
          builder.element('my_score', nest: '${e.score10.round()}');
          builder.element('my_status', nest: e.status.label);
          builder.element('my_times_watched', nest: '${e.rewatchCount}');
          builder.element('my_comments', nest: e.diaryNotes);
        });
      }
    });
    return builder.buildDocument().toXmlString(pretty: true);
  }

  static String exportCsv(List<YoMiTsuTrackerEntry> entries) {
    String esc(String s) => '"${s.replaceAll('"', '""')}"';
    final buf = StringBuffer()
      ..writeln('id,title,world,status,progress,total,unit,score10,rewatches,shelves,notes');
    for (final e in entries) {
      buf.writeln([
        esc(e.id),
        esc(e.title),
        esc(e.worldId),
        esc(e.status.dbValue),
        e.progress,
        e.totalUnits,
        esc(e.unitLabel),
        e.score10.toStringAsFixed(1),
        e.rewatchCount,
        esc(e.shelves.join('|')),
        esc(e.diaryNotes),
      ].join(','));
    }
    return buf.toString();
  }

  static List<YoMiTsuTrackerEntry> importAny(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('<')) {
      return _importMalXml(trimmed);
    }
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      return _importJson(trimmed);
    }
    return _importCsv(trimmed);
  }

  static List<YoMiTsuTrackerEntry> _importJson(String raw) {
    final decoded = jsonDecode(raw);
    final now = DateTime.now().toUtc().toIso8601String();
    if (decoded is Map<String, dynamic> && decoded['entries'] is List) {
      return (decoded['entries'] as List<dynamic>)
          .map((e) => YoMiTsuTrackerEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    if (decoded is Map<String, dynamic> && decoded['data'] is Map) {
      final lists = (((decoded['data'] as Map)['MediaListCollection']
              as Map?)?['lists'] as List<dynamic>?) ??
          const [];
      final out = <YoMiTsuTrackerEntry>[];
      for (final lst in lists) {
        final items = ((lst as Map)['entries'] as List<dynamic>?) ?? const [];
        for (final item in items) {
          final m = item as Map<String, dynamic>;
          final media = (m['media'] as Map<String, dynamic>?) ?? const {};
          final title = ((media['title'] as Map?)?['romaji'] as String?) ?? 'Untitled';
          final isEp = media['episodes'] != null;
          out.add(
            YoMiTsuTrackerEntry(
              id: 'al-${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}',
              title: title,
              worldId: isEp ? 'anime' : 'comic',
              progress: (m['progress'] as num?)?.toInt() ?? 0,
              totalUnits: ((isEp ? media['episodes'] : media['chapters']) as num?)?.toInt() ?? 0,
              unitLabel: isEp ? 'Ep' : 'Ch',
              score10: ((m['score'] as num?)?.toDouble() ?? 0) / 10.0,
              rewatchCount: (m['repeat'] as num?)?.toInt() ?? 0,
              diaryNotes: m['notes'] as String? ?? '',
              linkedPlatforms: const {'anilist'},
              updatedAtIso: now,
            ),
          );
        }
      }
      return out;
    }
    return const [];
  }

  static List<YoMiTsuTrackerEntry> _importMalXml(String raw) {
    final doc = XmlDocument.parse(raw);
    final now = DateTime.now().toUtc().toIso8601String();
    final out = <YoMiTsuTrackerEntry>[];
    for (final node in doc.findAllElements('anime')) {
      final title = node.getElement('series_title')?.innerText.trim() ?? 'Untitled';
      final total = int.tryParse(node.getElement('series_episodes')?.innerText.trim() ?? '') ?? 0;
      final prog = int.tryParse(node.getElement('my_watched_episodes')?.innerText.trim() ?? '') ?? 0;
      final score = double.tryParse(node.getElement('my_score')?.innerText.trim() ?? '') ?? 0.0;
      out.add(
        YoMiTsuTrackerEntry(
          id: 'mal-${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}',
          title: title,
          worldId: 'anime',
          progress: prog,
          totalUnits: total,
          unitLabel: 'Ep',
          score10: score.clamp(0.0, 10.0),
          linkedPlatforms: const {'mal'},
          updatedAtIso: now,
        ),
      );
    }
    return out;
  }

  static List<YoMiTsuTrackerEntry> _importCsv(String raw) {
    final lines = raw.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
    if (lines.length <= 1) return const [];
    final now = DateTime.now().toUtc().toIso8601String();
    final out = <YoMiTsuTrackerEntry>[];
    for (final line in lines.skip(1)) {
      final cols = _parseCsvLine(line);
      if (cols.length < 5) continue;
      out.add(
        YoMiTsuTrackerEntry(
          id: cols[0],
          title: cols[1],
          worldId: cols[2],
          status: YoMiTsuTrackerStatus.fromDb(cols[3]),
          progress: int.tryParse(cols[4]) ?? 0,
          totalUnits: cols.length > 5 ? (int.tryParse(cols[5]) ?? 0) : 0,
          unitLabel: cols.length > 6 && cols[6].isNotEmpty ? cols[6] : 'Ch',
          score10: cols.length > 7 ? (double.tryParse(cols[7]) ?? 0.0) : 0.0,
          rewatchCount: cols.length > 8 ? (int.tryParse(cols[8]) ?? 0) : 0,
          shelves: cols.length > 9 && cols[9].isNotEmpty ? cols[9].split('|') : const [],
          diaryNotes: cols.length > 10 ? cols[10] : '',
          updatedAtIso: now,
        ),
      );
    }
    return out;
  }

  static List<String> _parseCsvLine(String line) {
    final out = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == ',' && !inQuotes) {
        out.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    out.add(buf.toString());
    return out;
  }
}
