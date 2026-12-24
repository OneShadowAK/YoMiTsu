import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../../domain/models/app_settings.dart';
import '../../domain/models/chapter_release.dart';
import '../../domain/models/media_type.dart';
import '../../domain/models/novel.dart';
import '../../domain/models/reading_history_entry.dart';
import '../../domain/models/reading_stats.dart';
import '../../domain/models/scrape_result.dart';
import '../services/app_update_service.dart';
import '../services/catalogs/catalog_service.dart';
import '../services/offline_download_service.dart';
import '../services/parsers/verified_parsers.dart';
import '../services/catalogs/source_registry.dart';
import '../services/local_database_service.dart';
import '../services/notification_service.dart';
import '../services/providers/universal_scraper_service.dart';
import '../services/translation_service.dart';

/// Single source of truth coordinating scraping, SQLite v3, cached CJK->EN
/// auto-translation, catalog discovery, backups, quiet hours, and app updates.
class TrackerRepository {
  TrackerRepository({
    required LocalDatabaseService databaseService,
    required UniversalScraperService scraperService,
    required NotificationService notificationService,
    AppUpdateService? updateService,
    TranslationService? translationService,
    CatalogService? catalogService,
    OfflineDownloadService? offlineDownloadService,
  })  : _db = databaseService,
        _scraper = scraperService,
        _notifications = notificationService,
        _updates = updateService ?? AppUpdateService(),
        _translator = translationService ?? TranslationService(),
        _catalog = catalogService ?? CatalogService(),
        _downloads = offlineDownloadService ?? OfflineDownloadService();

  final LocalDatabaseService _db;
  final UniversalScraperService _scraper;
  final NotificationService _notifications;
  final AppUpdateService _updates;
  final TranslationService _translator;
  final CatalogService _catalog;
  final OfflineDownloadService _downloads;
  final Random _random = Random();

  OfflineDownloadService get downloads => _downloads;

  bool _isChecking = false;
  bool get isChecking => _isChecking;

  String? get databasePath => _db.databasePath;

  Future<void> init() => _db.init();

  Future<AppSettings> loadSettings() => _db.loadSettings();

  Future<void> saveSettings(AppSettings settings) => _db.saveSettings(settings);

  Future<void> setMetaValue(String key, String value) => _db.setMetaValue(key, value);

  Future<Set<String>> getPinnedSourceIds() => _db.getPinnedSourceIds();

  Future<void> savePinnedSourceIds(Set<String> ids) => _db.savePinnedSourceIds(ids);

  Future<Set<String>> getDisabledSourceIds() => _db.getDisabledSourceIds();

  Future<void> setDisabledSourceIds(Set<String> ids) => _db.setDisabledSourceIds(ids);

  Future<void> recordReadingSession(ReadingSessionRecord session) =>
      _db.recordReadingSession(session);

  Future<ReadingStatisticsSnapshot> computeStatistics(
    StatsPeriod period, {
    Set<MediaType>? filterTypes,
  }) =>
      _db.computeStatistics(period, filterTypes: filterTypes);

  Future<List<({SourceDefinition source, List<CatalogEntry> entries})>>
      searchAcrossSources({
    required List<SourceDefinition> sources,
    required String query,
    int maxSources = 8,
  }) =>
      _catalog.searchAcrossSources(
        sources: sources,
        query: query,
        maxSources: maxSources,
      );

  Future<String> getCurrentAppVersion() => _updates.getCurrentVersion();

  Future<({List<ChangelogEntry> entries, bool usedOfflineFallback})>
      fetchReleaseHistory({String? currentVersion}) =>
          _updates.fetchReleaseHistory(overrideCurrentVersion: currentVersion);

  Future<List<Novel>> listNovels({
    bool activeOnly = false,
    MediaType? mediaTypeFilter,
  }) =>
      _db.listNovels(activeOnly: activeOnly, mediaTypeFilter: mediaTypeFilter);

  Future<Novel?> getNovel(int novelId) => _db.getNovel(novelId);

  Future<Novel> addNovel({
    required String urlOrId,
    String aliasEn = '',
    MediaType? mediaTypeOverride,
    String? customSelector,
  }) =>
      _db.addNovel(
        urlOrId: urlOrId,
        aliasEn: aliasEn,
        mediaTypeOverride: mediaTypeOverride,
        customSelector: customSelector,
      );

  Future<Novel?> updateNovel(
    int novelId, {
    String? aliasEn,
    bool? isPaused,
    bool? notificationsMuted,
    MediaType? mediaType,
    String? customSelector,
    bool clearCustomSelector = false,
  }) =>
      _db.updateNovel(
        novelId,
        aliasEn: aliasEn,
        isPaused: isPaused,
        notificationsMuted: notificationsMuted,
        mediaType: mediaType,
        customSelector: customSelector,
        clearCustomSelector: clearCustomSelector,
      );

  Future<bool> deleteNovel(int novelId) => _db.deleteNovel(novelId);

  Future<List<ChapterRelease>> listReleases({
    ReleaseStatus? statusFilter,
    MediaType? mediaTypeFilter,
    int? novelId,
    String? search,
    bool newestFirst = true,
  }) =>
      _db.listReleases(
        statusFilter: statusFilter,
        mediaTypeFilter: mediaTypeFilter,
        novelId: novelId,
        search: search,
        newestFirst: newestFirst,
      );

  Future<ChapterRelease?> updateReleaseStatus(
    int releaseId,
    ReleaseStatus status,
  ) =>
      _db.updateReleaseStatus(releaseId, status);

  Future<String> exportBackupJson() => _db.exportTrackedJson();

  Future<ImportBackupSummary> importBackupJson(String rawJson) =>
      _db.importTrackedJson(rawJson);

  Future<List<CatalogEntry>> searchMangaDex({String query = ''}) =>
      _scraper.searchMangaDex(query: query);

  Future<List<CatalogEntry>> searchAniList({
    String query = '',
    bool donghuaOnly = false,
    String mediaType = 'ANIME',
  }) =>
      _scraper.searchAniList(
        query: query,
        donghuaOnly: donghuaOnly,
        mediaType: mediaType,
      );

  Future<CatalogResult> fetchCatalog({
    required SourceDefinition source,
    String query = '',
    CatalogSort sort = CatalogSort.popular,
    String? genre,
    int page = 1,
  }) =>
      _catalog.fetchCatalog(
        source: source,
        query: query,
        sort: sort,
        genre: genre,
        page: page,
      );

  Future<SeriesDetailPayload> fetchSeriesDetailAndChapters({
    required SourceDefinition source,
    required CatalogEntry entry,
  }) =>
      _catalog.fetchSeriesDetailAndChapters(source: source, entry: entry);

  Future<NovelChapterContent> fetchNovelChapter(String url) =>
      _catalog.fetchNovelChapter(url);

  Future<ComicChapterPages> fetchComicPages(String url, {String? chapterId}) =>
      _catalog.fetchComicPages(url, chapterId: chapterId);

  Future<List<VideoStreamSource>> fetchVideoStreams(String url) =>
      _catalog.fetchVideoStreams(url);

  Future<String?> translateTextToEnglish(String text) =>
      _translator.translateToEnglish(text);

  Future<List<ReadingHistoryEntry>> listHistory({
    MediaType? mediaTypeFilter,
    String? search,
  }) =>
      _db.listHistory(mediaTypeFilter: mediaTypeFilter, search: search);

  Future<void> upsertHistoryEntry({
    required String seriesKey,
    required String sourceId,
    required MediaType mediaType,
    required String seriesTitle,
    String? translatedSeriesTitle,
    String? coverUrl,
    String? seriesUrl,
    required String itemTitle,
    String? translatedItemTitle,
    required String itemUrl,
    double progressPercent = 0.0,
  }) =>
      _db.upsertHistoryEntry(
        seriesKey: seriesKey,
        sourceId: sourceId,
        mediaType: mediaType,
        seriesTitle: seriesTitle,
        translatedSeriesTitle: translatedSeriesTitle,
        coverUrl: coverUrl,
        seriesUrl: seriesUrl,
        itemTitle: itemTitle,
        translatedItemTitle: translatedItemTitle,
        itemUrl: itemUrl,
        progressPercent: progressPercent,
      );

  Future<bool> deleteHistoryEntry(int historyId) =>
      _db.deleteHistoryEntry(historyId);

  Future<void> clearHistory() => _db.clearHistory();

  Future<int> getDatabaseSizeBytes() => _db.getDatabaseSizeBytes();

  void cancelUpdateDownload() => _updates.cancelActiveDownload();

  Future<UpdateDownloadProgress> downloadUpdateAsset(
    AppUpdateInfo info, {
    void Function(UpdateDownloadProgress progress)? onProgress,
  }) =>
      _updates.downloadUpdateAsset(info, onProgress: onProgress);

  Future<({bool ok, String? error})> installAndRestartUpdate(String filePath) =>
      _updates.installAndRestart(downloadedFile: File(filePath));

  /// Translates CJK title, synopsis, and chapter titles for [novelId] and caches them in SQLite.
  Future<int> translateSeriesNow(int novelId, {bool force = false}) async {
    final novel = await _db.getNovel(novelId);
    if (novel == null) return 0;

    var translatedCount = 0;
    String? nextTitle;
    String? nextDesc;

    if (novel.titleCn != null &&
        containsCjk(novel.titleCn) &&
        (force || novel.translatedTitle == null || novel.translatedTitle!.isEmpty)) {
      nextTitle = await _translator.translateToEnglish(novel.titleCn!);
      if (nextTitle != null) translatedCount++;
    }
    if (novel.description != null &&
        containsCjk(novel.description) &&
        (force ||
            novel.translatedDescription == null ||
            novel.translatedDescription!.isEmpty)) {
      nextDesc = await _translator.translateToEnglish(novel.description!);
      if (nextDesc != null) translatedCount++;
    }
    if (nextTitle != null || nextDesc != null) {
      await _db.saveNovelTranslations(
        novelId: novelId,
        translatedTitle: nextTitle,
        translatedDescription: nextDesc,
      );
    }

    final releases = await _db.listReleases(novelId: novelId, newestFirst: true);
    final targets = releases
        .where(
          (r) =>
              containsCjk(r.chapterTitle) &&
              (force || r.translatedTitle == null || r.translatedTitle!.isEmpty),
        )
        .toList();
    if (targets.isNotEmpty) {
      final batchOut = await _translator.translateBatch(
        targets.map((r) => r.chapterTitle).toList(),
      );
      for (var i = 0; i < targets.length; i++) {
        final tr = batchOut[i];
        if (tr != null && tr.isNotEmpty) {
          await _db.saveChapterTranslation(
            releaseId: targets[i].id,
            translatedTitle: tr,
          );
          translatedCount++;
        }
      }
    }
    return translatedCount;
  }

  Future<NovelCheckOutcome> checkSingleNovel(
    Novel novel, {
    bool notifyOnBaseline = false,
    AppSettings? cachedSettings,
    bool autoTranslate = true,
  }) async {
    final settings = cachedSettings ?? await _db.loadSettings();
    final result = await _scraper.fetchSeries(novel);
    if (!result.ok || result.data == null) {
      final errType = result.errorType ?? ScrapeErrorType.networkError;
      final errMsg = result.errorMessage ?? 'Failed to fetch source.';
      await _db.recordScrapeError(
        novelId: novel.id,
        errorType: errType,
        errorMessage: errMsg,
      );
      return NovelCheckOutcome(
        novelId: novel.id,
        bookId: novel.bookId,
        ok: false,
        errorType: errType,
        errorMessage: errMsg,
      );
    }

    final persisted = await _db.recordScrapeSuccess(
      novelId: novel.id,
      data: result.data!,
    );

    if (autoTranslate &&
        (containsCjk(result.data!.titleCn) ||
            containsCjk(result.data!.description) ||
            containsCjk(result.data!.latestChapterTitle))) {
      try {
        await translateSeriesNow(novel.id, force: false);
      } catch (_) {
        // Offline translation failure should never block tracking.
      }
    }

    var notified = false;
    final release = persisted.release;
    final freshNovel = (await _db.getNovel(novel.id)) ?? novel;
    final quietNow = settings.isWithinQuietHours(DateTime.now());
    final canNotify = release != null &&
        (!persisted.isBaseline || notifyOnBaseline) &&
        !freshNovel.notificationsMuted &&
        !quietNow;

    if (canNotify) {
      try {
        final refreshedReleases = await _db.listReleases(novelId: novel.id);
        final matched = refreshedReleases.where((r) => r.id == release.id);
        final notifyRelease = matched.isNotEmpty ? matched.first : release;
        await _notifications.showNewChapterNotification(
          novel: freshNovel,
          release: notifyRelease,
        );
        notified = true;
      } catch (_) {}
    }

    return NovelCheckOutcome(
      novelId: novel.id,
      bookId: novel.bookId,
      ok: true,
      newRelease: release,
      newReleaseCount: persisted.insertedCount,
      isBaseline: persisted.isBaseline,
      notified: notified,
    );
  }

  Future<BatchCheckSummary> checkAllActiveNovels({
    void Function(String label)? onProgress,
    bool withJitter = true,
  }) async {
    if (_isChecking) {
      return const BatchCheckSummary(
        checkedCount: 0,
        newReleaseCount: 0,
        errorCount: 0,
        outcomes: [],
      );
    }

    _isChecking = true;
    final outcomes = <NovelCheckOutcome>[];
    try {
      final settings = await _db.loadSettings();
      final novels = await _db.listNovels(activeOnly: true);
      for (var i = 0; i < novels.length; i++) {
        if (i > 0 && withJitter) {
          final delayMs = 400 + _random.nextInt(900);
          await Future<void>.delayed(Duration(milliseconds: delayMs));
        }
        final novel = novels[i];
        onProgress?.call(novel.displayName);
        final outcome = await checkSingleNovel(
          novel,
          notifyOnBaseline: settings.notifyOnBaseline,
          cachedSettings: settings,
        );
        outcomes.add(outcome);
      }
      await _db.setLastGlobalCheckAt(DateTime.now().toUtc().toIso8601String());
    } finally {
      _isChecking = false;
    }

    return BatchCheckSummary(
      checkedCount: outcomes.length,
      newReleaseCount: outcomes.where((o) => o.newRelease != null).length,
      errorCount: outcomes.where((o) => !o.ok).length,
      outcomes: outcomes,
    );
  }

  Future<({AppUpdateInfo? info, String? error, bool skipped})> checkForAppUpdate({
    bool force = false,
  }) async {
    final settings = await _db.loadSettings();
    if (!force && _updates.isCheckThrottled(settings.lastAppUpdateCheckAt)) {
      return (info: null, error: null, skipped: true);
    }

    final result = await _updates.checkLatestRelease();
    await _db.setMetaValue(
      'last_app_update_check_at',
      DateTime.now().toUtc().toIso8601String(),
    );

    final info = result.info;
    if (info != null &&
        info.updateAvailable &&
        info.latestVersion != settings.lastNotifiedAppVersion &&
        !settings.isWithinQuietHours(DateTime.now())) {
      try {
        await _notifications.showAppUpdateNotification(info);
        await _db.setMetaValue('last_notified_app_version', info.latestVersion);
      } catch (_) {}
    }

    return (info: info, error: result.error, skipped: false);
  }

  Future<void> sendTestNotification() async {
    final novels = await _db.listNovels();
    final sample = novels.isNotEmpty ? novels.first.displayName : null;
    await _notifications.showTestNotification(sampleNovelTitle: sample);
  }

  Future<void> dispose() async {
    _scraper.close();
    _updates.close();
    _translator.close();
    _catalog.close();
    await _db.close();
  }
}
