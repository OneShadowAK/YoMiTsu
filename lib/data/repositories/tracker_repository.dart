import 'dart:async';
import 'dart:math';

import '../../domain/models/app_settings.dart';
import '../../domain/models/chapter_release.dart';
import '../../domain/models/media_type.dart';
import '../../domain/models/novel.dart';
import '../../domain/models/scrape_result.dart';
import '../services/app_update_service.dart';
import '../services/local_database_service.dart';
import '../services/notification_service.dart';
import '../services/providers/universal_scraper_service.dart';

/// Single source of truth coordinating multi-provider scraping, SQLite v2,
/// quiet hours, per-series mute, backup/restore, app updates, and native alerts.
class TrackerRepository {
  TrackerRepository({
    required LocalDatabaseService databaseService,
    required UniversalScraperService scraperService,
    required NotificationService notificationService,
    AppUpdateService? updateService,
  })  : _db = databaseService,
        _scraper = scraperService,
        _notifications = notificationService,
        _updates = updateService ?? AppUpdateService();

  final LocalDatabaseService _db;
  final UniversalScraperService _scraper;
  final NotificationService _notifications;
  final AppUpdateService _updates;
  final Random _random = Random();

  bool _isChecking = false;
  bool get isChecking => _isChecking;

  String? get databasePath => _db.databasePath;

  Future<void> init() => _db.init();

  Future<AppSettings> loadSettings() => _db.loadSettings();

  Future<void> saveSettings(AppSettings settings) => _db.saveSettings(settings);

  Future<void> setMetaValue(String key, String value) => _db.setMetaValue(key, value);

  Future<String> getCurrentAppVersion() => _updates.getCurrentVersion();

  Future<List<Novel>> listNovels({
    bool activeOnly = false,
    MediaType? mediaTypeFilter,
  }) =>
      _db.listNovels(activeOnly: activeOnly, mediaTypeFilter: mediaTypeFilter);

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
  }) =>
      _db.listReleases(
        statusFilter: statusFilter,
        mediaTypeFilter: mediaTypeFilter,
        novelId: novelId,
        search: search,
      );

  Future<ChapterRelease?> updateReleaseStatus(
    int releaseId,
    ReleaseStatus status,
  ) =>
      _db.updateReleaseStatus(releaseId, status);

  Future<String> exportBackupJson() => _db.exportTrackedJson();

  Future<ImportBackupSummary> importBackupJson(String rawJson) =>
      _db.importTrackedJson(rawJson);

  Future<NovelCheckOutcome> checkSingleNovel(
    Novel novel, {
    bool notifyOnBaseline = false,
    AppSettings? cachedSettings,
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
        await _notifications.showNewChapterNotification(
          novel: freshNovel,
          release: release,
        );
        notified = true;
      } catch (_) {
        // Notification failure should never abort tracking persistence.
      }
    }

    return NovelCheckOutcome(
      novelId: novel.id,
      bookId: novel.bookId,
      ok: true,
      newRelease: release,
      isBaseline: persisted.isBaseline,
      notified: notified,
    );
  }

  /// Polls all unpaused series sequentially with brief randomized jitter.
  Future<BatchCheckSummary> checkAllActiveNovels({
    void Function(String bookId)? onProgress,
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

  /// Checks GitHub Releases (throttled to every 6h unless [force] is true).
  /// Fires a one-time native OS notification if a newer version is found.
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
    await _db.close();
  }
}
