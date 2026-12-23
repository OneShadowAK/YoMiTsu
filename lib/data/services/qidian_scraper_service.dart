import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../../domain/models/scrape_result.dart';
import 'qidian_parser.dart';

/// Lightweight HTTP-only Qidian scraper targeting `m.qidian.com/book/<id>/`.
/// No headless browser required.
class QidianScraperService {
  QidianScraperService({
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final Duration timeout;
  final Random _random = Random();

  static const List<String> _mobileUserAgents = [
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
    'Mozilla/5.0 (Linux; Android 15; SM-S928B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/132.0.0.0 Mobile Safari/537.36',
    'Mozilla/5.0 (Linux; Android 14; OnePlus 12) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36',
  ];

  Future<ScrapeResult> fetchBook(String bookId) async {
    final uri = Uri.parse('https://m.qidian.com/book/$bookId/');
    final userAgent = _mobileUserAgents[_random.nextInt(_mobileUserAgents.length)];

    try {
      final response = await _client
          .get(
            uri,
            headers: {
              HttpHeaders.userAgentHeader: userAgent,
              HttpHeaders.acceptHeader:
                  'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
              HttpHeaders.acceptLanguageHeader: 'zh-CN,zh;q=0.9,en;q=0.7',
              'Cache-Control': 'no-cache',
            },
          )
          .timeout(timeout);

      final block = detectBlockReason(response.body, statusCode: response.statusCode);
      if (block != null) {
        return ScrapeResult.failure(
          errorType: block.$1,
          errorMessage: block.$2,
          statusCode: response.statusCode,
        );
      }

      if (response.statusCode != 200) {
        return ScrapeResult.failure(
          errorType: ScrapeErrorType.networkError,
          errorMessage: 'Unexpected HTTP status ${response.statusCode} from m.qidian.com.',
          statusCode: response.statusCode,
        );
      }

      final parsed = parseQidianMobileHtml(response.body, bookId);
      if (parsed.titleCn == null && parsed.latestChapterTitle == null) {
        return ScrapeResult.failure(
          errorType: ScrapeErrorType.parseError,
          errorMessage:
              'Page loaded (HTTP 200) but no book title or latest chapter could be extracted.',
          statusCode: response.statusCode,
        );
      }
      return ScrapeResult.success(parsed, statusCode: response.statusCode);
    } on TimeoutException {
      return ScrapeResult.failure(
        errorType: ScrapeErrorType.timeout,
        errorMessage: 'Request to m.qidian.com timed out after ${timeout.inSeconds}s.',
      );
    } on SocketException catch (exc) {
      return ScrapeResult.failure(
        errorType: ScrapeErrorType.networkError,
        errorMessage: 'Network error: ${exc.message}',
      );
    } on http.ClientException catch (exc) {
      return ScrapeResult.failure(
        errorType: ScrapeErrorType.networkError,
        errorMessage: 'HTTP client error: ${exc.message}',
      );
    } catch (exc) {
      return ScrapeResult.failure(
        errorType: ScrapeErrorType.parseError,
        errorMessage: 'Unexpected scrape error: $exc',
      );
    }
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
