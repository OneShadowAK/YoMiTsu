import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:qidian_tracker_app/data/services/catalogs/catalog_service.dart';
import 'package:qidian_tracker_app/data/services/catalogs/source_registry.dart';
import 'package:qidian_tracker_app/data/services/html_image_extractor.dart';
import 'package:qidian_tracker_app/data/services/parsers/verified_parsers.dart';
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
        equals('https://asurascans.com/'),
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
    test('HtmlImageExtractor prefers lazy attributes, highest-res srcset, and filters 1x1 pixels', () {
      const html = '''
        <div>
          <img class="p1" src="data:image/gif;base64,R0lGODlhAQABAIAAAP///wAAACH5BAEAAAAALAAAAAABAAEAAAICRAEAOw==" data-lazy-src="//cdn.example.org/cover-hd.webp" />
          <img class="p2" srcset="/img/sm.jpg 300w, /img/lg.jpg 1200w" src="/img/1x1.gif" />
          <img class="p3" data-original="https://cdn.example.org/orig.png" src="/img/placeholder.png" />
        </div>
      ''';
      final p1 = _extractImgAttr(html, '.p1', 'https://site.example/manga/');
      final p2 = _extractImgAttr(html, '.p2', 'https://site.example/manga/');
      final p3 = _extractImgAttr(html, '.p3', 'https://site.example/manga/');
      expect(p1, equals('https://cdn.example.org/cover-hd.webp'));
      expect(p2, equals('https://site.example/img/lg.jpg'));
      expect(p3, equals('https://cdn.example.org/orig.png'));
    });

    test('verified parsers decode AsuraScans API, FlameComics API, WeebCentral HTMX, KissKH, AJAX TOC, and ts_reader.run', () {
      final asuraJson = jsonEncode({
        'data': [
          {
            'slug': 'solo-leveling',
            'title': 'Solo Leveling',
            'cover': 'https://cdn.asura.test/sl.webp',
            'latest_chapter': 200,
            'status': 'Ongoing',
          },
        ],
      });
      final asura = parseAsuraScansApiList(asuraJson);
      expect(asura.length, equals(1));
      expect(asura.first.canonicalId, equals('asura:solo-leveling'));

      final asuraChaps = parseAsuraScansApiChapters(
        jsonEncode({
          'data': [
            {'number': 200, 'title': 'Finale'},
          ],
        }),
        'solo-leveling',
      );
      expect(asuraChaps.first.url, equals('https://asurascans.com/comics/solo-leveling/chapter/200'));

      final flame = parseFlameComicsApiList(
        jsonEncode([
          {'series_id': 77, 'title': 'Omniscient Reader', 'cover': 'thumb.png', 'status': 'Ongoing'},
        ]),
      );
      expect(flame.first.urlOrId, equals('https://flamecomics.xyz/series/77'));

      final kiss = parseKissKhListJson(
        jsonEncode({
          'data': [
            {'id': 42, 'title': 'Joy of Life', 'episodesCount': 46, 'thumbnail': 'https://img.kiss.test/j.jpg'},
          ],
        }),
      );
      expect(kiss.first.canonicalId, equals('kisskh:42'));

      const ajaxHtml = '<select><option value="/book/ch-1">Chapter 1</option><option value="/book/ch-2">Chapter 2</option></select>';
      final toc = parseAjaxChapterListHtml(ajaxHtml, 'https://allnovel.org/my-book.html');
      expect(toc.length, equals(2));
      expect(toc.last.url, equals('https://allnovel.org/book/ch-2'));

      const tsHtml = '<script>ts_reader.run({"sources":[{"images":["https://img.ts/1.webp","https://img.ts/2.webp"]}]});</script>';
      final tsImgs = parseMangaStreamReaderImages(tsHtml, 'https://arenascan.com/ch-1/');
      expect(tsImgs, equals(['https://img.ts/1.webp', 'https://img.ts/2.webp']));
    });

    test('decodeAnimeStreamMirrors decodes WordPress select.mirror base64 iframes', () {
      final dmIframe = base64Encode(utf8.encode('<iframe src="https://www.dailymotion.com/embed/video/x9demo"></iframe>'));
      final okIframe = base64Encode(utf8.encode('<iframe src="https://ok.ru/videoembed/123456"></iframe>'));
      final html = '''
        <select class="mirror">
          <option value="">Select Video Server</option>
          <option value="$dmIframe">Dailymotion HD</option>
          <option value="$okIframe">Ok.ru</option>
        </select>
        <div class="server-item" data-video="https://streamwish.to/e/abc">StreamWish</div>
      ''';
      final servers = decodeAnimeStreamMirrors(html, 'https://animexin.dev/ep-1/');
      expect(servers.length, equals(3));
      expect(servers[0].label, equals('Dailymotion HD'));
      expect(servers[0].url, equals('https://www.dailymotion.com/embed/video/x9demo'));
      expect(servers[1].label, equals('Ok.ru'));
      expect(servers[2].url, equals('https://streamwish.to/e/abc'));
    });
  });
}

String? _extractImgAttr(String html, String sel, String baseUrl) {
  final doc = html_parser.parse(html);
  return HtmlImageExtractor.extractFromElement(doc.querySelector(sel), baseUrl);
}
