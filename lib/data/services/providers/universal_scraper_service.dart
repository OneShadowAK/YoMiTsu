import 'package:http/http.dart' as http;

import '../../../domain/models/media_type.dart';
import '../../../domain/models/novel.dart';
import '../../../domain/models/scrape_result.dart';
import '../qidian_scraper_service.dart';
import 'anilist_provider.dart';
import 'custom_html_provider.dart';
import 'mangadex_provider.dart';
import 'rss_provider.dart';
import 'smart_web_provider.dart';

/// Routes any tracked series to the matching provider backend and exposes live
/// catalog discovery for MangaDex & AniList.
class UniversalScraperService {
  UniversalScraperService({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null {
    _qidian = QidianScraperService(client: _client);
    _mangadex = MangaDexProvider(client: _client);
    _anilist = AniListProvider(client: _client);
    _rss = RssProvider(client: _client);
    _smart = SmartWebProvider(client: _client);
    _custom = CustomHtmlProvider(client: _client);
  }

  final http.Client _client;
  final bool _ownsClient;
  late final QidianScraperService _qidian;
  late final MangaDexProvider _mangadex;
  late final AniListProvider _anilist;
  late final RssProvider _rss;
  late final SmartWebProvider _smart;
  late final CustomHtmlProvider _custom;

  Future<ScrapeResult> fetchSeries(Novel novel) async {
    switch (novel.providerType) {
      case ProviderType.qidian:
        return _qidian.fetchBook(novel.bookId);
      case ProviderType.mangadex:
        return _mangadex.fetch(novel.bookId, novel.pageUrl);
      case ProviderType.anilist:
        return _anilist.fetch(novel.bookId, novel.pageUrl);
      case ProviderType.custom:
        if (novel.customSelector != null && novel.customSelector!.trim().isNotEmpty) {
          return _custom.fetch(
            bookId: novel.bookId,
            sourceUrl: novel.pageUrl,
            customSelector: novel.customSelector,
          );
        }
        final smartRes = await _smart.fetch(
          bookId: novel.bookId,
          sourceUrl: novel.pageUrl,
        );
        if (smartRes.ok) return smartRes;
        return _custom.fetch(
          bookId: novel.bookId,
          sourceUrl: novel.pageUrl,
        );
      case ProviderType.rss:
        final attempt = await _rss.tryFetch(novel.bookId, novel.pageUrl);
        if (attempt.result != null) return attempt.result!;
        final smartRes = await _smart.fetch(
          bookId: novel.bookId,
          sourceUrl: novel.pageUrl,
          preloadedHtml: attempt.initialHtml,
        );
        if (smartRes.ok) return smartRes;
        return _custom.fetch(
          bookId: novel.bookId,
          sourceUrl: novel.pageUrl,
          customSelector: novel.customSelector,
          preloadedHtml: attempt.initialHtml,
        );
    }
  }

  Future<List<CatalogEntry>> searchMangaDex({String query = ''}) =>
      _mangadex.searchCatalog(query: query);

  Future<List<CatalogEntry>> searchAniList({
    String query = '',
    bool donghuaOnly = false,
    String mediaType = 'ANIME',
  }) =>
      _anilist.searchCatalog(
        query: query,
        donghuaOnly: donghuaOnly,
        mediaType: mediaType,
      );

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
