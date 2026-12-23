import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qidian_tracker_app/data/services/qidian_parser.dart';
import 'package:qidian_tracker_app/domain/models/scrape_result.dart';

void main() {
  group('parseQidianBookId', () {
    test('accepts numeric IDs and www/m/info Qidian URLs', () {
      expect(parseQidianBookId('1042108416'), equals('1042108416'));
      expect(parseQidianBookId('  1040765595  '), equals('1040765595'));
      expect(
        parseQidianBookId('https://www.qidian.com/book/1042108416/'),
        equals('1042108416'),
      );
      expect(
        parseQidianBookId('https://m.qidian.com/book/1042108416/'),
        equals('1042108416'),
      );
      expect(
        parseQidianBookId('https://m.qidian.com/book/1040765595.html?from=share'),
        equals('1040765595'),
      );
      expect(
        parseQidianBookId('https://book.qidian.com/info/1040765595/'),
        equals('1040765595'),
      );
    });

    test('rejects invalid URLs and non-IDs', () {
      expect(() => parseQidianBookId(''), throwsFormatException);
      expect(() => parseQidianBookId('123'), throwsFormatException);
      expect(() => parseQidianBookId('not-a-url'), throwsFormatException);
      expect(
        () => parseQidianBookId('https://example.com/book/1042108416/'),
        throwsFormatException,
      );
    });
  });

  group('parseQidianMobileHtml', () {
    test('extracts SSR JSON with JSON-LD 600px cover and ISO timestamp', () {
      final ssr = jsonEncode({
        'pageContext': {
          'pageProps': {
            'pageData': {
              'cTCnt': 1402,
              'bookInfo': {
                'bookId': 1042108416,
                'bookName': '元始法则',
                'authorName': '飞天鱼',
                'updChapterName': '第一千三百七十九章 黑暗帝符',
                'updChapterId': 948806798,
                'updChapterUrl': '//www.qidian.com/chapter/1042108416/948806798/',
                'updTime': '16小时前',
              },
              'recentChapters': [
                {
                  'cN': '第一千三百七十九章 黑暗帝符',
                  'id': 948806798,
                  'uT': '2026-12-23 03:25:16',
                },
              ],
            },
          },
        },
      });
      final ld = jsonEncode({
        '@context': 'https://schema.org',
        '@graph': [
          {
            '@type': 'Book',
            'name': '元始法则',
            'image': 'https://bookcover.yuewen.com/qdbimg/349573/1042108416/600',
            'author': {'@type': 'Person', 'name': '飞天鱼'},
          },
        ],
      });
      final html = '''
      <html><head>
        <meta name="description" content="飞天鱼创作的玄幻小说《元始法则》，已更新1402章，最新章节：第一千三百七十九章 黑暗帝符。">
        <meta property="og:title" content="元始法则">
        <meta property="og:image" content="//bookcover.yuewen.com/qdbimg/349573/1042108416/180">
        <meta property="og:novel:author" content="飞天鱼">
        <meta property="og:novel:update_time" content="2026-12-23 03:25:16">
        <script type="application/ld+json">$ld</script>
        <script id="vite-plugin-ssr_pageContext">$ssr</script>
      </head><body></body></html>
      ''';

      final parsed = parseQidianMobileHtml(html, '1042108416');
      expect(parsed.bookId, equals('1042108416'));
      expect(parsed.titleCn, equals('元始法则'));
      expect(parsed.author, equals('飞天鱼'));
      expect(
        parsed.coverUrl,
        equals('https://bookcover.yuewen.com/qdbimg/349573/1042108416/600'),
      );
      expect(parsed.latestChapterId, equals('948806798'));
      expect(parsed.latestChapterTitle, equals('第一千三百七十九章 黑暗帝符'));
      expect(
        parsed.latestChapterUrl,
        equals('https://www.qidian.com/chapter/1042108416/948806798/'),
      );
      expect(parsed.chapterCount, equals(1402));
      expect(parsed.sourceUpdatedAt, equals('2026-12-23 03:25:16'));
    });

    test('falls back cleanly to JSON-LD and OpenGraph meta tags', () {
      const html = '''
      <html><head>
        <meta name="description" content="辰东创作的玄幻小说《夜无疆》，已更新892章，最新章节：第886章 订婚。">
        <meta property="og:title" content="夜无疆">
        <meta property="og:novel:author" content="辰东">
        <meta property="og:image" content="//bookcover.yuewen.com/qdbimg/349573/1040765595/180">
        <meta property="og:novel:latest_chapter_name" content="第886章 订婚">
        <meta property="og:novel:latest_chapter_url" content="//m.qidian.com/chapter/1040765595/946133986/">
        <meta property="og:novel:update_time" content="2026-12-10 02:19:51">
      </head><body></body></html>
      ''';

      final parsed = parseQidianMobileHtml(html, '1040765595');
      expect(parsed.titleCn, equals('夜无疆'));
      expect(parsed.author, equals('辰东'));
      expect(
        parsed.coverUrl,
        equals('https://bookcover.yuewen.com/qdbimg/349573/1040765595/180'),
      );
      expect(parsed.latestChapterId, equals('946133986'));
      expect(parsed.latestChapterTitle, equals('第886章 订婚'));
      expect(
        parsed.latestChapterUrl,
        equals('https://m.qidian.com/chapter/1040765595/946133986/'),
      );
      expect(parsed.chapterCount, equals(892));
      expect(parsed.sourceUpdatedAt, equals('2026-12-10 02:19:51'));
    });
  });

  group('detectBlockReason', () {
    test('detects HTTP 429, rate-limit text, and CAPTCHA/WAF pages', () {
      expect(
        detectBlockReason('<html></html>', statusCode: 429)?.$1,
        equals(ScrapeErrorType.rateLimited),
      );
      expect(
        detectBlockReason('<body>访问过于频繁，请稍后再试</body>', statusCode: 200)?.$1,
        equals(ScrapeErrorType.rateLimited),
      );
      expect(
        detectBlockReason('<script src="https://ssl.captcha.qq.com/TCaptcha.js"></script>')?.$1,
        equals(ScrapeErrorType.wafChallenge),
      );
      expect(
        detectBlockReason('<html></html>', statusCode: 202)?.$1,
        equals(ScrapeErrorType.wafChallenge),
      );
      expect(
        detectBlockReason('<meta property="og:novel:book_name" content="元始法则">', statusCode: 200),
        isNull,
      );
    });
  });
}
