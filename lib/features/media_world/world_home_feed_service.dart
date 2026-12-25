import 'package:flutter/foundation.dart';

import '../../data/services/catalogs/catalog_service.dart';
import '../../data/services/catalogs/source_registry.dart';
import '../../data/services/media_server_splitter.dart';
import '../../domain/models/novel.dart';
import '../../domain/models/reading_history_entry.dart';
import '../../domain/models/scrape_result.dart';
import '../bookmarks/global_bookmarks_store.dart';
import '../portal/media_world_kind.dart';

@immutable
class WorldHomeFeedData {
  const WorldHomeFeedData({
    required this.continueItems,
    required this.latestUpdates,
    required this.trendingItems,
    required this.bookmarkedItems,
  });

  final List<ReadingHistoryEntry> continueItems;
  final List<CatalogEntry> latestUpdates;
  final List<CatalogEntry> trendingItems;
  final List<BookmarkItem> bookmarkedItems;

  bool get isEmpty =>
      continueItems.isEmpty &&
      latestUpdates.isEmpty &&
      trendingItems.isEmpty &&
      bookmarkedItems.isEmpty;
}

/// Aggregates cached + live catalog items from the top enabled sources in any
/// Media World (`Comic`, `Novel`, `Donghua`, `Anime`, `Drama`) into 4 populated rows:
/// 1. Continue Reading / Watching
/// 2. Latest Updates (Newest First)
/// 3. Trending Across Sources
/// 4. Recently Bookmarked
class WorldHomeFeedService {
  WorldHomeFeedService({CatalogService? catalogService})
      : _catalogService = catalogService ?? CatalogService();

  final CatalogService _catalogService;
  final Map<String, ({DateTime fetchedAt, List<CatalogEntry> latest, List<CatalogEntry> trending})>
      _cache = {};

  Future<WorldHomeFeedData> loadFeed({
    required MediaWorldKind world,
    required List<ReadingHistoryEntry> allHistory,
    required List<Novel> trackedNovels,
    required bool hideAdult,
    bool forceRefresh = false,
  }) async {
    final continueItems = allHistory
        .where((h) => world.acceptsMediaType(h.mediaType, includeAdult: !hideAdult))
        .take(12)
        .toList();

    final bookmarkedItems = GlobalBookmarksStore.instance
        .byWorld(world.id)
        .where((b) => !hideAdult || !b.mediaType.isAdult)
        .take(12)
        .toList();

    final cacheKey = '${world.id}_${hideAdult ? 'safe' : 'all'}';
    final cached = _cache[cacheKey];
    List<CatalogEntry> latest = cached?.latest ?? const [];
    List<CatalogEntry> trending = cached?.trending ?? const [];

    final stale = cached == null ||
        DateTime.now().difference(cached.fetchedAt) > const Duration(minutes: 10);

    if ((forceRefresh || stale) && world != MediaWorldKind.yomitsuOneNovel) {
      final eligible = kBuiltInSources
          .where((s) => world.acceptsSource(s, hideAdult: hideAdult))
          .where((s) => !hideAdult || !s.isAdult)
          .take(2)
          .toList();

      final fetchedLatest = <CatalogEntry>[];
      final fetchedTrending = <CatalogEntry>[];

      await Future.wait(eligible.map((src) async {
        try {
          final rLatest = await _catalogService
              .fetchCatalog(source: src, sort: CatalogSort.latest, page: 1)
              .timeout(const Duration(seconds: 7));
          fetchedLatest.addAll(rLatest.entries.take(10));
        } catch (_) {}
        try {
          final rPop = await _catalogService
              .fetchCatalog(source: src, sort: CatalogSort.popular, page: 1)
              .timeout(const Duration(seconds: 7));
          fetchedTrending.addAll(rPop.entries.take(10));
        } catch (_) {}
      }));

      // Enforce chronological newest-first order (never randomized).
      latest = MediaServerSplitter.sortLatestFirst(
        fetchedLatest,
        timestampOf: (_) => null,
      );
      trending = fetchedTrending;

      if (latest.isNotEmpty || trending.isNotEmpty) {
        _cache[cacheKey] = (
          fetchedAt: DateTime.now(),
          latest: latest,
          trending: trending,
        );
      }
    }

    // Fallback to tracked library entries so offline worlds stay populated.
    if (latest.isEmpty && trackedNovels.isNotEmpty) {
      latest = trackedNovels
          .map(
            (n) => CatalogEntry(
              urlOrId: n.sourceUrl ?? n.bookId,
              canonicalId: n.bookId,
              title: n.displayName,
              subtitle: n.latestChapterTitle ?? n.sourceSiteName ?? world.shortLabel,
              coverUrl: n.coverUrl,
              mediaType: n.mediaType,
              providerType: n.providerType,
              siteName: n.sourceSiteName ?? world.shortLabel,
            ),
          )
          .toList();
    }

    return WorldHomeFeedData(
      continueItems: continueItems,
      latestUpdates: latest,
      trendingItems: trending,
      bookmarkedItems: bookmarkedItems,
    );
  }
}
