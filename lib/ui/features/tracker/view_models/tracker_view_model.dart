import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../data/repositories/tracker_repository.dart';
import '../../../../data/services/app_update_service.dart';
import '../../../../data/services/local_database_service.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../../domain/models/chapter_release.dart';
import '../../../../domain/models/media_type.dart';
import '../../../../domain/models/novel.dart';
import '../../../../domain/models/scrape_result.dart';

enum LibrarySort {
  recentlyUpdated('Recently Updated'),
  mostPending('Most Pending'),
  alphabetical('A–Z');

  const LibrarySort(this.label);
  final String label;
}

class TrackerViewModel extends ChangeNotifier {
  TrackerViewModel({required this._repository});

  final TrackerRepository _repository;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  bool _isCheckingAll = false;
  bool get isCheckingAll => _isCheckingAll;

  bool _isCheckingUpdate = false;
  bool get isCheckingUpdate => _isCheckingUpdate;

  bool _isGridView = true;
  bool get isGridView => _isGridView;

  LibrarySort _librarySort = LibrarySort.recentlyUpdated;
  LibrarySort get librarySort => _librarySort;

  String _librarySearchQuery = '';
  String get librarySearchQuery => _librarySearchQuery;

  final Set<int> _checkingNovelIds = <int>{};
  bool isNovelChecking(int id) => _checkingNovelIds.contains(id);

  String? _currentCheckingLabel;
  String? get currentCheckingLabel => _currentCheckingLabel;

  List<Novel> _allNovels = const [];
  List<Novel> get allNovels => _allNovels;

  Set<String> _pinnedSourceIds = {'qidian', 'asurascans'};
  Set<String> get pinnedSourceIds => _pinnedSourceIds;

  MediaType? _libraryMediaFilter;
  MediaType? get libraryMediaFilter => _libraryMediaFilter;

  List<Novel> get novels {
    var filtered = _allNovels;
    if (_libraryMediaFilter != null) {
      filtered =
          filtered.where((n) => n.mediaType == _libraryMediaFilter).toList();
    } else {
      filtered = List<Novel>.of(filtered);
    }

    final q = _librarySearchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      filtered = filtered.where((n) {
        return n.displayName.toLowerCase().contains(q) ||
            (n.titleCn?.toLowerCase().contains(q) ?? false) ||
            (n.translatedTitle?.toLowerCase().contains(q) ?? false) ||
            (n.author?.toLowerCase().contains(q) ?? false) ||
            n.platformBadge.toLowerCase().contains(q) ||
            n.bookId.toLowerCase().contains(q);
      }).toList();
    }

    filtered.sort((a, b) {
      return switch (_librarySort) {
        LibrarySort.recentlyUpdated => b.updatedAt.compareTo(a.updatedAt),
        LibrarySort.mostPending => b.pendingCount != a.pendingCount
            ? b.pendingCount.compareTo(a.pendingCount)
            : a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
        LibrarySort.alphabetical =>
          a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
      };
    });
    return filtered;
  }

  List<ChapterRelease> _releases = const [];
  List<ChapterRelease> get releases => _releases;

  AppSettings _settings = const AppSettings();
  AppSettings get settings => _settings;

  ReleaseStatus? _releaseStatusFilter;
  ReleaseStatus? get releaseStatusFilter => _releaseStatusFilter;

  MediaType? _releaseMediaFilter;
  MediaType? get releaseMediaFilter => _releaseMediaFilter;

  int? _releaseNovelFilterId;
  int? get releaseNovelFilterId => _releaseNovelFilterId;

  String _releaseSearchQuery = '';
  String get releaseSearchQuery => _releaseSearchQuery;

  String _appVersion = '1.2.0';
  String get appVersion => _appVersion;

  bool get shouldShowWhatsNew =>
      _settings.lastSeenAppVersion != _appVersion;

  AppUpdateInfo? _availableUpdate;
  AppUpdateInfo? get availableUpdate {
    final info = _availableUpdate;
    if (info == null || !info.updateAvailable) return null;
    if (info.latestVersion == _settings.dismissedAppUpdateVersion) return null;
    return info;
  }

  String? get databasePath => _repository.databasePath;

  int get pendingCount => _allNovels.fold<int>(0, (sum, n) => sum + n.pendingCount);
  int get activeNovelCount => _allNovels.where((n) => !n.isPaused).length;
  int get errorNovelCount => _allNovels.where((n) => n.hasError).length;

  Timer? _desktopPollTimer;
  Timer? _searchDebounce;

  bool isCanonicalIdTracked(String canonicalId) =>
      _allNovels.any((n) => n.bookId == canonicalId);

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _repository.init();
      _appVersion = await _repository.getCurrentAppVersion();
      _pinnedSourceIds = await _repository.getPinnedSourceIds();
      await reloadData();
      _restartDesktopTimerIfNeeded();
      unawaited(checkForAppUpdate(force: false));
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _restartDesktopTimerIfNeeded() {
    _desktopPollTimer?.cancel();
    _desktopPollTimer = null;
    if (!Platform.isLinux && !Platform.isWindows && !Platform.isMacOS) return;

    final interval = Duration(minutes: _settings.pollIntervalMinutes);
    _desktopPollTimer = Timer.periodic(interval, (_) {
      unawaited(checkAllActiveNovels());
      unawaited(checkForAppUpdate(force: false));
    });
  }

  Future<void> reloadData() async {
    _settings = await _repository.loadSettings();
    _allNovels = await _repository.listNovels();
    _releases = await _repository.listReleases(
      statusFilter: _releaseStatusFilter,
      mediaTypeFilter: _releaseMediaFilter,
      novelId: _releaseNovelFilterId,
      search: _releaseSearchQuery,
    );
    notifyListeners();
  }

  void toggleGridView() {
    _isGridView = !_isGridView;
    notifyListeners();
  }

  void setLibrarySort(LibrarySort sort) {
    _librarySort = sort;
    notifyListeners();
  }

  void setLibrarySearchQuery(String query) {
    _librarySearchQuery = query;
    notifyListeners();
  }

  void setLibraryMediaFilter(MediaType? mediaType) {
    _libraryMediaFilter = mediaType;
    notifyListeners();
  }

  Future<void> togglePinnedSource(String sourceId) async {
    final next = Set<String>.of(_pinnedSourceIds);
    if (!next.remove(sourceId)) {
      next.add(sourceId);
    }
    _pinnedSourceIds = next;
    await _repository.savePinnedSourceIds(next);
    notifyListeners();
  }

  Future<String?> addNovel({
    required String urlOrId,
    String aliasEn = '',
    MediaType? mediaTypeOverride,
    String? customSelector,
  }) async {
    try {
      final novel = await _repository.addNovel(
        urlOrId: urlOrId,
        aliasEn: aliasEn,
        mediaTypeOverride: mediaTypeOverride,
        customSelector: customSelector,
      );
      await reloadData();
      unawaited(checkSingleNovel(novel.id));
      return null;
    } on FormatException catch (exc) {
      return exc.message;
    } on DuplicateNovelException catch (exc) {
      return exc.toString();
    } catch (exc) {
      return 'Failed to add series: $exc';
    }
  }

  Future<void> updateSeries(
    int novelId, {
    required String aliasEn,
    required MediaType mediaType,
    String? customSelector,
  }) async {
    final trimmed = customSelector?.trim() ?? '';
    await _repository.updateNovel(
      novelId,
      aliasEn: aliasEn,
      mediaType: mediaType,
      customSelector: trimmed.isEmpty ? null : trimmed,
      clearCustomSelector: trimmed.isEmpty,
    );
    await reloadData();
  }

  Future<void> togglePause(Novel novel) async {
    await _repository.updateNovel(novel.id, isPaused: !novel.isPaused);
    await reloadData();
  }

  Future<void> toggleMute(Novel novel) async {
    await _repository.updateNovel(
      novel.id,
      notificationsMuted: !novel.notificationsMuted,
    );
    await reloadData();
  }

  Future<void> deleteNovel(int novelId) async {
    if (_releaseNovelFilterId == novelId) {
      _releaseNovelFilterId = null;
    }
    await _repository.deleteNovel(novelId);
    await reloadData();
  }

  Future<Novel?> getFreshNovel(int novelId) => _repository.getNovel(novelId);

  Future<List<ChapterRelease>> loadReleasesForSeries(
    int novelId, {
    bool newestFirst = true,
    String? search,
  }) =>
      _repository.listReleases(
        novelId: novelId,
        newestFirst: newestFirst,
        search: search,
      );

  Future<int> translateSeriesNow(int novelId, {bool force = false}) async {
    final count = await _repository.translateSeriesNow(novelId, force: force);
    await reloadData();
    return count;
  }

  Future<List<CatalogEntry>> searchMangaDex({String query = ''}) =>
      _repository.searchMangaDex(query: query);

  Future<List<CatalogEntry>> searchAniList({
    String query = '',
    bool donghuaOnly = false,
    String mediaType = 'ANIME',
  }) =>
      _repository.searchAniList(
        query: query,
        donghuaOnly: donghuaOnly,
        mediaType: mediaType,
      );

  Future<NovelCheckOutcome?> checkSingleNovel(int novelId) async {
    if (_isCheckingAll || _checkingNovelIds.contains(novelId)) return null;
    final match = _allNovels.where((n) => n.id == novelId);
    if (match.isEmpty) return null;
    final novel = match.first;

    _checkingNovelIds.add(novelId);
    _currentCheckingLabel = novel.displayName;
    notifyListeners();
    try {
      final outcome = await _repository.checkSingleNovel(
        novel,
        notifyOnBaseline: _settings.notifyOnBaseline,
      );
      await reloadData();
      return outcome;
    } finally {
      _checkingNovelIds.remove(novelId);
      _currentCheckingLabel = null;
      notifyListeners();
    }
  }

  Future<BatchCheckSummary> checkAllActiveNovels() async {
    if (_isCheckingAll) {
      return const BatchCheckSummary(
        checkedCount: 0,
        newReleaseCount: 0,
        errorCount: 0,
        outcomes: [],
      );
    }

    _isCheckingAll = true;
    notifyListeners();
    try {
      final summary = await _repository.checkAllActiveNovels(
        onProgress: (label) {
          _currentCheckingLabel = label;
          notifyListeners();
        },
      );
      await reloadData();
      return summary;
    } finally {
      _isCheckingAll = false;
      _currentCheckingLabel = null;
      notifyListeners();
    }
  }

  Future<void> setReleaseStatusFilter(ReleaseStatus? status) async {
    _releaseStatusFilter = status;
    await _refreshReleases();
  }

  Future<void> setReleaseMediaFilter(MediaType? mediaType) async {
    _releaseMediaFilter = mediaType;
    await _refreshReleases();
  }

  Future<void> setReleaseNovelFilter(int? novelId) async {
    _releaseNovelFilterId = novelId;
    await _refreshReleases();
  }

  void setReleaseSearchQuery(String query) {
    _releaseSearchQuery = query;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 220), () {
      unawaited(_refreshReleases());
    });
  }

  Future<void> _refreshReleases() async {
    _releases = await _repository.listReleases(
      statusFilter: _releaseStatusFilter,
      mediaTypeFilter: _releaseMediaFilter,
      novelId: _releaseNovelFilterId,
      search: _releaseSearchQuery,
    );
    notifyListeners();
  }

  Future<void> toggleReleaseStatus(ChapterRelease release) async {
    final next = release.status == ReleaseStatus.completed
        ? ReleaseStatus.pending
        : ReleaseStatus.completed;
    await _repository.updateReleaseStatus(release.id, next);
    await reloadData();
  }

  Future<void> updatePollInterval(int minutes) async {
    _settings = _settings.copyWith(pollIntervalMinutes: minutes);
    await _repository.saveSettings(_settings);
    _restartDesktopTimerIfNeeded();
    notifyListeners();
  }

  Future<void> setNotifyOnBaseline(bool value) async {
    _settings = _settings.copyWith(notifyOnBaseline: value);
    await _repository.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> setThemePreference(AppThemePreference pref) async {
    _settings = _settings.copyWith(themePreference: pref);
    await _repository.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> updateQuietHours({
    bool? enabled,
    int? startHour,
    int? endHour,
  }) async {
    _settings = _settings.copyWith(
      quietHoursEnabled: enabled ?? _settings.quietHoursEnabled,
      quietHoursStartHour: startHour ?? _settings.quietHoursStartHour,
      quietHoursEndHour: endHour ?? _settings.quietHoursEndHour,
    );
    await _repository.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> completeOnboarding() async {
    _settings = _settings.copyWith(onboardingCompleted: true);
    await _repository.setMetaValue('onboarding_completed', '1');
    notifyListeners();
  }

  Future<void> markCurrentVersionSeen() async {
    _settings = _settings.copyWith(lastSeenAppVersion: _appVersion);
    await _repository.setMetaValue('last_seen_app_version', _appVersion);
    notifyListeners();
  }

  Future<({List<ChangelogEntry> entries, bool usedOfflineFallback})>
      loadChangelogHistory() =>
          _repository.fetchReleaseHistory(currentVersion: _appVersion);

  Future<({String json, String filePath})> exportBackupToFile() async {
    final json = await _repository.exportBackupJson();
    Directory dir;
    try {
      dir = (await getDownloadsDirectory()) ??
          await getApplicationDocumentsDirectory();
    } catch (_) {
      dir = await getApplicationSupportDirectory();
    }
    await dir.create(recursive: true);
    final stamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final path = p.join(dir.path, 'universal_release_tracker_backup_$stamp.json');
    await File(path).writeAsString(json, flush: true);
    return (json: json, filePath: path);
  }

  Future<ImportBackupSummary> importBackupFromJson(String rawJson) async {
    final summary = await _repository.importBackupJson(rawJson);
    await reloadData();
    return summary;
  }

  Future<({AppUpdateInfo? info, String? error, bool skipped})> checkForAppUpdate({
    bool force = false,
  }) async {
    if (_isCheckingUpdate) {
      return (info: _availableUpdate, error: null, skipped: true);
    }
    _isCheckingUpdate = true;
    notifyListeners();
    try {
      final res = await _repository.checkForAppUpdate(force: force);
      if (res.info != null) {
        _availableUpdate = res.info;
        if (force) {
          _settings = _settings.copyWith(dismissedAppUpdateVersion: '');
          await _repository.setMetaValue('dismissed_app_update_version', '');
        }
      }
      _settings = await _repository.loadSettings();
      return res;
    } finally {
      _isCheckingUpdate = false;
      notifyListeners();
    }
  }

  Future<void> dismissAvailableUpdate() async {
    final version = _availableUpdate?.latestVersion;
    if (version == null || version.isEmpty) return;
    _settings = _settings.copyWith(dismissedAppUpdateVersion: version);
    await _repository.setMetaValue('dismissed_app_update_version', version);
    notifyListeners();
  }

  Future<void> sendTestNotification() => _repository.sendTestNotification();

  @override
  void dispose() {
    _desktopPollTimer?.cancel();
    _searchDebounce?.cancel();
    unawaited(_repository.dispose());
    super.dispose();
  }
}
