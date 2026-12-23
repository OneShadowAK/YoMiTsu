import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qidian_tracker_app/data/services/catalogs/catalog_service.dart';
import 'package:qidian_tracker_app/data/services/catalogs/source_registry.dart';
import 'package:qidian_tracker_app/ui/core/cover_image.dart';

void main() {
  group('SourceRegistry & Halftone Banners', () {
    test('defines all 5 categories and every source has a generated PNG banner', () {
      final categories = kBuiltInSources.map((s) => s.category).toSet();
      expect(
        categories,
        containsAll([
          SourceCategories.novels,
          SourceCategories.comics,
          SourceCategories.donghuaAnime,
          SourceCategories.drama,
          SourceCategories.videoMembership,
        ]),
      );
      expect(kBuiltInSources.length, greaterThanOrEqualTo(28));
      for (final src in kBuiltInSources) {
        final f = File(src.bannerAsset);
        expect(f.existsSync(), isTrue, reason: 'Missing banner: ${src.bannerAsset}');
      }
    });
  });

  group('Catalog, Reader & Player Parsers', () {
    test('parseRoyalRoadCatalogHtml extracts titles, covers, and URLs', () {
      const html = '''
        <div class="fiction-list-item">
          <img data-src="https://img.rr.test/cover.jpg" />
          <h2 class="fiction-title"><a href="/fiction/21220/mol">Mother of Learning</a></h2>
          <div class="stats">4.8 ★ • 108 Chapters</div>
        </div>
      ''';
      final items = parseRoyalRoadCatalogHtml(html, 'https://www.royalroad.com/fictions/best-rated');
      expect(items.length, equals(1));
      expect(items.first.title, equals('Mother of Learning'));
      expect(items.first.urlOrId, equals('https://www.royalroad.com/fiction/21220/mol'));
      expect(items.first.coverUrl, equals('https://img.rr.test/cover.jpg'));
    });

    test('parseNovelChapterHtml strips scripts/ads and extracts clean paragraphs', () {
      const html = '''
        <html><body>
          <script>alert("ad")</script>
          <div class="chapter-content">
            <h1>Chapter 1: Dawn</h1>
            <div class="ads">BUY COINS NOW</div>
            <p>First sentence of the story.</p>
            <p>Second sentence of the story.</p>
          </div>
          <a href="/ch/2">Next Chapter</a>
        </body></html>
      ''';
      final ch = parseNovelChapterHtml(html, 'https://novel.example/ch/1');
      expect(ch.title, contains('Chapter 1'));
      expect(ch.paragraphs, equals(['First sentence of the story.', 'Second sentence of the story.']));
      expect(ch.nextUrl, equals('https://novel.example/ch/2'));
    });

    test('parseComicChapterHtml extracts ordered reader images skipping logos', () {
      const html = '''
        <div id="readerarea">
          <img src="/assets/logo.png" />
          <img data-src="https://cdn.comic.test/p1.webp" />
          <img src="https://cdn.comic.test/p2.webp" />
        </div>
      ''';
      final pages = parseComicChapterHtml(html, 'https://comic.test/ch/1');
      expect(
        pages.imageUrls,
        equals(['https://cdn.comic.test/p1.webp', 'https://cdn.comic.test/p2.webp']),
      );
    });

    test('parseVideoStreamsHtml detects HLS/MP4 direct streams and iframe embeds', () {
      const html = '''
        <script>const src = "https://cdn.video.test/ep1/master.m3u8?token=abc";</script>
        <iframe src="https://embed.host.test/player/123"></iframe>
        <iframe src="https://ads.tracker.test/banner"></iframe>
      ''';
      final streams = parseVideoStreamsHtml(html, 'https://donghua.test/ep/1');
      expect(streams.any((s) => s.isDirectStream && s.url.contains('master.m3u8')), isTrue);
      expect(streams.any((s) => !s.isDirectStream && s.url.contains('embed.host.test')), isTrue);
      expect(streams.any((s) => s.url.contains('ads.tracker.test')), isFalse);
    });

    test('parseYouTubeRssEntries and parseDailymotionApiJson parse video feeds', () {
      const rss = '''
        <feed xmlns="http://www.w3.org/2005/Atom" xmlns:media="http://search.yahoo.com/mrss/">
          <entry>
            <title>Audiobook Ch 1</title>
            <link rel="alternate" href="https://www.youtube.com/watch?v=abc123" />
            <author><name>Reader Channel</name></author>
            <media:group><media:thumbnail url="https://i.ytimg.com/vi/abc123/hqdefault.jpg" /></media:group>
          </entry>
        </feed>
      ''';
      final yt = parseYouTubeRssEntries(rss);
      expect(yt.length, equals(1));
      expect(yt.first.title, equals('Audiobook Ch 1'));
      expect(yt.first.coverUrl, contains('abc123'));

      final dmJson = jsonEncode({
        'list': [
          {
            'id': 'x9abc',
            'title': 'Donghua Episode 5',
            'url': 'https://www.dailymotion.com/video/x9abc',
            'thumbnail_480_url': 'https://s1.dmcdn.net/v/x9abc.jpg',
            'owner.screenname': 'Studio',
          },
        ],
      });
      final dm = parseDailymotionApiJson(dmJson);
      expect(dm.length, equals(1));
      expect(dm.first.canonicalId, equals('dm:x9abc'));
    });

    test('buildCoverHeaders sets hotlink-safe Referer for Qidian, AsuraScans, AnimeXin, and DonghuaStream', () {
      expect(
        buildCoverHeaders('https://bookcover.yuewen.com/qdbimg/349573/1042108416/600', sourceUrl: 'https://m.qidian.com/book/1042108416/')['Referer'],
        equals('https://m.qidian.com/'),
      );
      expect(
        buildCoverHeaders('https://gg.asuracomic.net/storage/media/1/cover.webp')['Referer'],
        equals('https://asuracomic.net/'),
      );
      expect(
        buildCoverHeaders('https://animexin.dev/wp-content/uploads/poster.jpg')['Referer'],
        equals('https://animexin.dev/'),
      );
      expect(
        buildCoverHeaders('https://donghuastream.org/wp-content/uploads/poster.jpg')['Referer'],
        equals('https://donghuastream.org/'),
      );
    });
  });
}
