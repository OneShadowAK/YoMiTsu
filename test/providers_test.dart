import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qidian_tracker_app/data/services/providers/anilist_provider.dart';
import 'package:qidian_tracker_app/data/services/providers/custom_html_provider.dart';
import 'package:qidian_tracker_app/data/services/providers/mangadex_provider.dart';
import 'package:qidian_tracker_app/data/services/providers/rss_provider.dart';
import 'package:qidian_tracker_app/data/services/providers/series_identifier.dart';
import 'package:qidian_tracker_app/data/services/providers/smart_web_provider.dart';
import 'package:qidian_tracker_app/domain/models/media_type.dart';

void main() {
  group('classifySeriesInput', () {
    test('detects Qidian, MangaDex, AniList, RSS, and custom CSS sites', () {
      final q = classifySeriesInput('1042108416');
      expect(q.providerType, equals(ProviderType.qidian));
      expect(q.mediaType, equals(MediaType.novel));
      expect(q.canonicalId, equals('1042108416'));

      final md = classifySeriesInput(
        'https://mangadex.org/title/a96676e5-8ae2-425e-b549-7f15dd34a6d8/some-manga',
      );
      expect(md.providerType, equals(ProviderType.mangadex));
      expect(md.mediaType, equals(MediaType.comic));
      expect(md.canonicalId, equals('mangadex:a96676e5-8ae2-425e-b549-7f15dd34a6d8'));

      final al = classifySeriesInput('https://anilist.co/anime/16498/attack-on-titan');
      expect(al.providerType, equals(ProviderType.anilist));
      expect(al.mediaType, equals(MediaType.anime));
      expect(al.canonicalId, equals('anilist:anime:16498'));

      final rr = classifySeriesInput('https://www.royalroad.com/fiction/21220/mother-of-learning');
      expect(rr.providerType, equals(ProviderType.rss));
      expect(rr.mediaType, equals(MediaType.novel));
      expect(rr.siteName, equals('Royal Road'));

      final custom = classifySeriesInput(
        'https://example-scans.org/series/my-story',
        customSelector: '.chapters li:first-child a',
      );
      expect(custom.providerType, equals(ProviderType.custom));
    });
  });

  group('MangaDex parser', () {
    test('extracts title, author, cover URL, chapter number/title, and link', () {
      const uuid = 'a96676e5-8ae2-425e-b549-7f15dd34a6d8';
      final mangaJson = jsonEncode({
        'data': {
          'id': uuid,
          'attributes': {
            'title': {'en': 'Sample Comic'},
          },
          'relationships': [
            {
              'type': 'author',
              'attributes': {'name': 'Jane Author'},
            },
            {
              'type': 'cover_art',
              'attributes': {'fileName': 'cover123.jpg'},
            },
          ],
        },
      });
      final feedJson = jsonEncode({
        'data': [
          {
            'id': 'chap-uuid-999',
            'attributes': {
              'chapter': '42',
              'title': 'Into the Abyss',
              'publishAt': '2026-12-20T10:00:00+00:00',
            },
          },
        ],
      });

      final parsed = parseMangaDexResponses(
        bookId: 'mangadex:$uuid',
        uuid: uuid,
        mangaJsonBody: mangaJson,
        feedJsonBody: feedJson,
      );
      expect(parsed.titleCn, equals('Sample Comic'));
      expect(parsed.author, equals('Jane Author'));
      expect(
        parsed.coverUrl,
        equals('https://uploads.mangadex.org/covers/$uuid/cover123.jpg.512.jpg'),
      );
      expect(parsed.latestChapterId, equals('chap-uuid-999'));
      expect(parsed.latestChapterTitle, equals('Ch. 42 — Into the Abyss'));
      expect(parsed.latestChapterUrl, equals('https://mangadex.org/chapter/chap-uuid-999'));
      expect(parsed.chapterCount, equals(42));
      expect(parsed.mediaType, equals(MediaType.comic));
    });
  });

  group('AniList GraphQL parser', () {
    test('auto-classifies Chinese anime entries as donghua and computes aired episode', () {
      final jsonBody = jsonEncode({
        'data': {
          'Media': {
            'id': 123456,
            'type': 'ANIME',
            'format': 'ONA',
            'countryOfOrigin': 'CN',
            'title': {'english': 'Renegade Immortal', 'romaji': 'Xian Ni'},
            'coverImage': {'large': 'https://img.anilist.co/cover.jpg'},
            'episodes': 76,
            'nextAiringEpisode': {'episode': 65, 'airingAt': 1798000000},
          },
        },
      });

      final parsed = parseAniListResponse(
        bookId: 'anilist:anime:123456',
        sourceUrl: 'https://anilist.co/anime/123456',
        jsonBody: jsonBody,
      );
      expect(parsed.mediaType, equals(MediaType.donghua));
      expect(parsed.titleCn, equals('Renegade Immortal'));
      expect(parsed.latestChapterId, equals('ep:64'));
      expect(parsed.latestChapterTitle, equals('Episode 64'));
      expect(parsed.chapterCount, equals(64));
      expect(parsed.coverUrl, equals('https://img.anilist.co/cover.jpg'));
    });

    test('classifies Japanese anime as anime and uses total chapters for manga', () {
      final animeBody = jsonEncode({
        'data': {
          'Media': {
            'id': 99,
            'type': 'ANIME',
            'format': 'TV',
            'countryOfOrigin': 'JP',
            'title': {'romaji': 'Frieren'},
            'coverImage': {'medium': 'https://img.anilist.co/f.jpg'},
            'episodes': 28,
            'nextAiringEpisode': null,
          },
        },
      });
      final anime = parseAniListResponse(
        bookId: 'anilist:anime:99',
        sourceUrl: 'https://anilist.co/anime/99',
        jsonBody: animeBody,
      );
      expect(anime.mediaType, equals(MediaType.anime));
      expect(anime.latestChapterTitle, equals('Episode 28'));

      final mangaBody = jsonEncode({
        'data': {
          'Media': {
            'id': 100,
            'type': 'MANGA',
            'format': 'MANGA',
            'countryOfOrigin': 'KR',
            'title': {'english': 'Solo Example'},
            'coverImage': {'large': 'https://img.anilist.co/m.jpg'},
            'chapters': 200,
          },
        },
      });
      final manga = parseAniListResponse(
        bookId: 'anilist:manga:100',
        sourceUrl: 'https://anilist.co/manga/100',
        jsonBody: mangaBody,
      );
      expect(manga.mediaType, equals(MediaType.comic));
      expect(manga.latestChapterTitle, equals('Chapter 200'));
    });
  });

  group('Universal RSS / Atom / WordPress / Custom HTML parsers', () {
    test('discovers alternate RSS link and parses RSS 2.0 XML', () {
      const html = '''
      <html><head>
        <link rel="alternate" type="application/rss+xml" href="/fiction/feed.xml" />
      </head></html>
      ''';
      expect(
        discoverFeedUrlFromHtml(html, 'https://www.royalroad.com/fiction/123'),
        equals('https://www.royalroad.com/fiction/feed.xml'),
      );

      const rssXml = '''
      <?xml version="1.0" encoding="UTF-8"?>
      <rss version="2.0"><channel>
        <title>Royal Road Story</title>
        <item>
          <title>Chapter 55: Dawn</title>
          <link>https://www.royalroad.com/chapter/55</link>
          <guid>rr-ch-55</guid>
          <pubDate>Tue, 22 Dec 2026 10:00:00 GMT</pubDate>
        </item>
      </channel></rss>
      ''';
      final parsed = parseRssOrAtomXml(
        bookId: 'rss:abc',
        xmlBody: rssXml,
        feedUrl: 'https://www.royalroad.com/fiction/feed.xml',
      );
      expect(parsed?.titleCn, equals('Royal Road Story'));
      expect(parsed?.latestChapterTitle, equals('Chapter 55: Dawn'));
      expect(parsed?.latestChapterId, equals('rr-ch-55'));
      expect(parsed?.latestChapterUrl, equals('https://www.royalroad.com/chapter/55'));
    });

    test('parses Atom XML and WordPress REST posts JSON', () {
      const atomXml = '''
      <feed xmlns="http://www.w3.org/2005/Atom">
        <title>Channel Updates</title>
        <entry>
          <id>yt:video:xyz</id>
          <title>Episode 12 Trailer</title>
          <link rel="alternate" href="https://youtube.com/watch?v=xyz" />
          <published>2026-12-23T08:00:00Z</published>
        </entry>
      </feed>
      ''';
      final atom = parseRssOrAtomXml(
        bookId: 'rss:yt',
        xmlBody: atomXml,
        feedUrl: 'https://www.youtube.com/feeds/videos.xml',
      );
      expect(atom?.latestChapterId, equals('yt:video:xyz'));
      expect(atom?.latestChapterUrl, equals('https://youtube.com/watch?v=xyz'));

      final wpJson = jsonEncode([
        {
          'id': 881,
          'link': 'https://scans.example/ch-101/',
          'title': {'rendered': 'Chapter 101 &amp; Beyond'},
          'date_gmt': '2026-12-23T09:00:00',
        },
      ]);
      final wp = parseWordPressPostsJson(
        bookId: 'rss:wp',
        jsonBody: wpJson,
        sourceUrl: 'https://scans.example/wp-json/wp/v2/posts',
      );
      expect(wp?.latestChapterId, equals('wp:881'));
      expect(wp?.latestChapterTitle, equals('Chapter 101 & Beyond'));
    });

    test('extracts via custom CSS selector and falls back to OpenGraph', () {
      const html = '''
      <html><head>
        <meta property="og:title" content="Custom Series" />
        <meta property="og:site_name" content="ExampleScans" />
        <meta property="og:image" content="https://example.org/cover.jpg" />
      </head><body>
        <ul class="chapters">
          <li><a href="/read/chapter-77">Chapter 77 - Return</a></li>
        </ul>
      </body></html>
      ''';
      final withSelector = parseCustomSiteHtml(
        bookId: 'custom:1',
        html: html,
        sourceUrl: 'https://example.org/series/foo',
        customSelector: '.chapters li:first-child a',
      );
      expect(withSelector.titleCn, equals('Custom Series'));
      expect(withSelector.latestChapterTitle, equals('Chapter 77 - Return'));
      expect(withSelector.latestChapterUrl, equals('https://example.org/read/chapter-77'));
      expect(withSelector.coverUrl, equals('https://example.org/cover.jpg'));
      expect(withSelector.sourceSiteName, equals('ExampleScans'));
    });
  });

  group('SmartWebProvider (Next.js & zero-config chapter link ranker)', () {
    test('extracts highest chapter and cover from __NEXT_DATA__ JSON', () {
      final nextData = jsonEncode({
        'props': {
          'pageProps': {
            'series': {
              'name': 'Reincarnation Chronicles',
              'slug': 'reincarnation-chronicles',
              'cover': 'https://cdn.example.net/covers/reinc.webp',
              'chapters': [
                {'id': 1, 'number': 1, 'title': 'Prologue', 'slug': 'chapter-1'},
                {
                  'id': 88,
                  'number': 88,
                  'title': 'Storm Breaker',
                  'slug': 'chapter-88',
                  'created_at': '2026-12-23T06:00:00Z',
                },
              ],
            },
          },
        },
      });
      final html = '''
      <html><head>
        <script id="__NEXT_DATA__" type="application/json">$nextData</script>
      </head><body></body></html>
      ''';

      final parsed = parseSmartWebHtml(
        bookId: 'rss:next1',
        html: html,
        sourceUrl: 'https://asuracomic.net/series/reincarnation-chronicles',
      );
      expect(parsed, isNotNull);
      expect(parsed!.titleCn, equals('Reincarnation Chronicles'));
      expect(parsed.coverUrl, equals('https://cdn.example.net/covers/reinc.webp'));
      expect(parsed.chapterCount, equals(88));
      expect(parsed.latestChapterTitle, equals('Chapter 88 — Storm Breaker'));
      expect(
        parsed.latestChapterUrl,
        equals('https://asuracomic.net/series/reincarnation-chronicles/chapter-88'),
      );
    });

    test('extracts structured chapters from Next.js App Router __next_f flight chunks', () {
      final flightPayload = jsonEncode(
        '1a:{"seriesName":"Nano Machine","cover":"https://gg.asuracomic.net/cover.png","chapters":['
        '{"id":10,"number":1,"name":"Chapter 1","slug":"chapter/1","created_at":"2024-01-01"},'
        '{"id":245,"number":245,"name":"Chapter 245","slug":"chapter/245","created_at":"2026-12-22"}'
        ']}',
      );
      final html = '''
      <html><head>
        <meta property="og:site_name" content="AsuraScans" />
      </head><body>
        <script>self.__next_f.push([1,$flightPayload])</script>
      </body></html>
      ''';

      final parsed = parseSmartWebHtml(
        bookId: 'rss:asura',
        html: html,
        sourceUrl: 'https://asuracomic.net/series/nano-machine-1234',
      );
      expect(parsed, isNotNull);
      expect(parsed!.titleCn, equals('Nano Machine'));
      expect(parsed.coverUrl, equals('https://gg.asuracomic.net/cover.png'));
      expect(parsed.chapterCount, equals(245));
      expect(parsed.latestChapterTitle, equals('Chapter 245'));
      expect(parsed.sourceSiteName, equals('AsuraScans'));
    });

    test('ranks AsuraScans-style HTML chapter links and resolves relative URLs', () {
      const html = '''
      <html><head>
        <meta property="og:title" content="Star-Embracing Swordmaster" />
        <meta name="twitter:image" content="/assets/poster.jpg" />
      </head><body>
        <a href="/series/star-sword/chapter/1">Chapter 1</a>
        <a href="/series/star-sword/chapter/99">Chapter 99</a>
        <a href="/series/star-sword/chapter/142">Chapter 142</a>
        <a href="/series/star-sword/chapter/142.5">Chapter 142.5 Side Story</a>
        <a href="/comments/chapter/999">Comments</a>
        <a href="/login">Login</a>
      </body></html>
      ''';

      final parsed = parseSmartWebHtml(
        bookId: 'rss:rank',
        html: html,
        sourceUrl: 'https://asuracomic.net/series/star-sword',
      );
      expect(parsed, isNotNull);
      expect(parsed!.titleCn, equals('Star-Embracing Swordmaster'));
      expect(parsed.coverUrl, equals('https://asuracomic.net/assets/poster.jpg'));
      expect(parsed.chapterCount, equals(142));
      expect(parsed.latestChapterTitle, contains('142.5'));
      expect(
        parsed.latestChapterUrl,
        equals('https://asuracomic.net/series/star-sword/chapter/142.5'),
      );
      expect(parsed.recentChapters.length, equals(4));
      expect(parsed.recentChapters.first.chapterNumber, equals(142.5));
      expect(parsed.recentChapters.last.chapterNumber, equals(1));
    });
  });
}
