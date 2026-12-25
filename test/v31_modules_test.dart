import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yomitsu/data/services/catalogs/catalog_service.dart';
import 'package:yomitsu/data/services/media_server_splitter.dart';
import 'package:yomitsu/features/portal/media_world_kind.dart';
import 'package:yomitsu/ui/core/chapter_stream_controller.dart';

void main() {
  test('all 7 illustrated portal PNG artworks exist on disk', () {
    for (final w in MediaWorldKind.values) {
      final f = File(w.portalAssetPath);
      expect(f.existsSync(), isTrue, reason: 'Missing ${w.portalAssetPath}');
      expect(f.lengthSync(), greaterThan(10000));
    }
  });

  test('MediaServerSplitter separates stream servers from download mirrors', () {
    final res = MediaServerSplitter.split(const [
      VideoStreamSource(
        label: 'Dailymotion HD',
        url: 'https://www.dailymotion.com/embed/video/x123',
        isDirectStream: false,
      ),
      VideoStreamSource(
        label: 'Google Drive 1080p',
        url: 'https://drive.google.com/file/d/abc/view',
        isDirectStream: false,
      ),
      VideoStreamSource(
        label: 'Direct HLS',
        url: 'https://cdn.example.com/stream/master.m3u8',
        isDirectStream: true,
      ),
      VideoStreamSource(
        label: 'Terabox Mirror',
        url: 'https://terabox.com/s/123',
        isDirectStream: false,
      ),
    ]);
    expect(res.streamServers.length, 2);
    expect(res.downloadLinks.length, 3); // Drive + Terabox + Direct HLS
    expect(
      res.streamServers.any((s) => s.url.contains('drive.google.com')),
      isFalse,
    );
    expect(
      res.streamServers.any((s) => s.url.contains('terabox.com')),
      isFalse,
    );
  });

  test('ChapterStreamController normalizes Desc chapters and checks 85% trigger', () {
    final ctrl = ChapterStreamController(
      rawChapters: const [
        StreamChapterRef(title: 'Chapter 3', url: 'https://ex.com/3'),
        StreamChapterRef(title: 'Chapter 2', url: 'https://ex.com/2'),
        StreamChapterRef(title: 'Chapter 1', url: 'https://ex.com/1'),
      ],
      initialUrl: 'https://ex.com/1',
    );
    expect(ctrl.chronologicalChapters.first.title, 'Chapter 1');
    expect(ctrl.chronologicalChapters.last.title, 'Chapter 3');
    expect(ctrl.shouldAppendNext(0.50), isFalse);
    expect(ctrl.shouldAppendNext(0.86), isTrue);
    expect(ctrl.nextChapterToAppend?.title, 'Chapter 2');
  });

  test('sortLatestFirst orders newest timestamps first, falling back to DOM order', () {
    final items = [
      (name: 'older', ts: DateTime.utc(2026, 1, 1), dom: 0),
      (name: 'newest', ts: DateTime.utc(2026, 12, 1), dom: 1),
      (name: 'no_ts_a', ts: null, dom: 2),
      (name: 'no_ts_b', ts: null, dom: 3),
    ];
    final sorted = MediaServerSplitter.sortLatestFirst(
      items,
      timestampOf: (e) => e.ts,
      domOrderOf: (e) => e.dom,
    );
    expect(sorted.map((e) => e.name).toList(), [
      'newest',
      'older',
      'no_ts_a',
      'no_ts_b',
    ]);
  });
}
