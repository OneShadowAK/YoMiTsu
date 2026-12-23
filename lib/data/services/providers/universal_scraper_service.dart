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

/// Routes any tracked series to the matching tier in the provider engine:
/// 1. Qidian SSR/JSON-LD/OG
/// 2. MangaDex API
/// 3. AniList GraphQL API (auto-classifies CN anime as donghua)
/// 4. RSS/Atom/WP JSON -> SmartWebProvider (Next.js __NEXT_DATA__/__next_f + Link Ranker)
///    -> Custom CSS Selector / JSON-LD / OG fallback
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
        // If user explicitly provided a CSS selector, honor it first.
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
        // Non-WordPress fallback: try Next.js payloads + zero-config chapter link ranker.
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

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
