import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/animations/ambient_background_overlay.dart';
import '../../core/bridge/yomitsu_bridge.dart';
import '../../core/config/github_config.dart';
import '../../core/security/security_gatekeeper.dart';
import '../../core/theme/yomitsu_themes.dart';
import '../../data/services/catalogs/source_registry.dart';
import '../../domain/models/media_type.dart';
import '../../domain/models/novel.dart';
import '../../domain/models/scrape_result.dart';
import '../../ui/core/cover_image.dart';
import '../../ui/features/stats/statistics_wrapped_page.dart';
import '../../ui/features/tracker/view_models/tracker_view_model.dart';
import '../../ui/features/tracker/views/history_tab.dart';
import '../../ui/features/tracker/views/releases_tab.dart';
import '../../ui/features/tracker/views/series_detail_page.dart';
import '../../ui/features/tracker/views/source_catalog_page.dart';
import '../bookmarks/global_bookmarks_page.dart';
import '../bookmarks/global_bookmarks_store.dart';
import '../comic_reader/comic_reader_addons.dart';
import '../creator_cms/creator_cms_dashboard.dart';
import '../drama/drama_scraper_plugin.dart';
import '../downloads/download_queue_service.dart';
import '../downloads/offline_downloads_page.dart';
import '../home_hub/check_for_updates_page.dart';
import '../home_hub/ota_sources_service.dart';
import '../novel_reader/novel_translator_sheet.dart';
import '../portal/animated_portal_carousel.dart';
import '../portal/media_world_kind.dart';
import '../portal/panel_status_notice_card.dart';
import '../portal/rpg_command_drawer.dart';
import '../trackers/trackers_sync_page.dart';
import '../updates/app_update_controller.dart';
import '../video_player/shields_panel.dart';
import 'world_home_feed_service.dart';
import '../../ui/core/yomitsu_toast.dart';

enum WorldHomeLayout { card, compactGrid, list }

/// Deduplicates novels/series across multiple sources by normalizing title strings,
/// keeping the entry with the highest chapter count (or cover art presence).
List<Novel> deduplicateSeriesForWorld(List<Novel> items) {
  final byKey = <String, Novel>{};
  for (final n in items) {
    final norm = (n.aliasEn.isNotEmpty ? n.aliasEn : (n.titleCn ?? n.bookId))
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fff]+'), '');
    final key = norm.isEmpty ? n.bookId : norm;
    final prev = byKey[key];
    if (prev == null) {
      byKey[key] = n;
      continue;
    }
    final prevCount = prev.chapterCount ?? 0;
    final curCount = n.chapterCount ?? 0;
    if (curCount > prevCount ||
        ((prev.coverUrl == null || prev.coverUrl!.isEmpty) &&
            (n.coverUrl != null && n.coverUrl!.isNotEmpty))) {
      byKey[key] = n;
    }
  }
  return byKey.values.toList();
}

/// Isolated Media World Shell (zero cross-contamination between the 6 worlds).
/// Bottom bar hosts 6 slots flanking the center Animated Circular Portal:
///   Home | Sources (Series) | History | [Portal] | Feed | Statistics | Settings
class MediaWorldShell extends StatefulWidget {
  const MediaWorldShell({
    super.key,
    required this.world,
    required this.viewModel,
    required this.onSwitchWorld,
    required this.onReturnHome,
  });

  final MediaWorldKind world;
  final TrackerViewModel viewModel;
  final ValueChanged<MediaWorldKind> onSwitchWorld;
  final VoidCallback onReturnHome;

  @override
  State<MediaWorldShell> createState() => _MediaWorldShellState();
}

class _MediaWorldShellState extends State<MediaWorldShell> {
  final _searchCtrl = TextEditingController();
  int _tabIdx = 0; // 0=Home, 1=Sources, 2=History, 3=Feed, 4=Stats, 5=Settings
  WorldHomeLayout _layout = WorldHomeLayout.compactGrid;
  double _gridColumns = 3;
  int _comicSourceSubTab = 0; // 0=General, 1=18+
  List<Map<String, dynamic>> _originals = const [];
  bool _loadingOriginals = false;
  final WorldHomeFeedService _feedService = WorldHomeFeedService();
  WorldHomeFeedData? _homeFeed;
  bool _loadingFeed = false;

  // Panel-scoped settings state
  String _novelTargetLang = 'en';
  bool _novelBilingual = false;
  List<GlossaryRule> _novelGlossary = const [];
  String _comicTargetLang = 'en';
  bool _comicOsbSfx = true;
  bool _comicCleaningOnly = false;
  String _comicFontPack = 'Komika Hand';
  String _comicExternalUrl = '';
  int _comicPreloadChapters = 1;
  bool _comicEinkMode = false;
  List<TapZoneAction> _tapZones = const [
    TapZoneAction.prevPage,
    TapZoneAction.toggleHud,
    TapZoneAction.nextPage,
    TapZoneAction.prevPage,
    TapZoneAction.toggleHud,
    TapZoneAction.nextPage,
    TapZoneAction.prevPage,
    TapZoneAction.translate,
    TapZoneAction.nextPage,
  ];
  final List<String> _hiddenHashes = [];
  double _playbackSpeed = 1.0;
  String _videoResolution = 'Auto';
  String _externalPlayer = 'In-App Player';
  String _novelFontFamily = 'Serif';
  double _novelFontSize = 16.0;
  String _novelReaderTheme = 'Dark Slate';
  double _ttsRate = 1.0;
  double _ttsPitch = 1.0;
  bool _ttsAutoAdvance = true;
  bool _seamlessScroll = true;
  int _preloadPages = 5;

  @override
  void initState() {
    super.initState();
    OtaSourcesService.instance.ensureLoaded();
    GlobalBookmarksStore.instance.ensureLoaded();
    DownloadQueueService.instance.ensureLoaded();
    _loadPanelPrefs();
    if (widget.world == MediaWorldKind.yomitsuOneNovel) {
      _loadOriginalsCatalog();
    }
    _refreshHomeFeed();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      PanelStatusNoticeCard.maybeShowOnce(context, _panelIdForWorld(widget.world));
    });
  }

  YoMiTsuPanelId _panelIdForWorld(MediaWorldKind w) => switch (w) {
        MediaWorldKind.yomitsuOneNovel => YoMiTsuPanelId.yomitsuOneNovel,
        MediaWorldKind.novel => YoMiTsuPanelId.novel,
        MediaWorldKind.comic => YoMiTsuPanelId.comic,
        MediaWorldKind.anime => YoMiTsuPanelId.anime,
        MediaWorldKind.donghua => YoMiTsuPanelId.donghua,
        MediaWorldKind.drama => YoMiTsuPanelId.drama,
        MediaWorldKind.yomitsuTracker => YoMiTsuPanelId.tracker,
      };

  Future<void> _loadPanelPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _novelTargetLang = prefs.getString('v32_novel_lang') ?? 'en';
      _novelBilingual = prefs.getBool('v32_novel_bilingual') ?? false;
      _novelFontFamily = prefs.getString('v32_novel_font') ?? 'Serif';
      _novelFontSize = prefs.getDouble('v32_novel_font_size') ?? 16.0;
      _novelReaderTheme = prefs.getString('v32_novel_theme') ?? 'Dark Slate';
      _ttsRate = prefs.getDouble('v32_tts_rate') ?? 1.0;
      _ttsPitch = prefs.getDouble('v32_tts_pitch') ?? 1.0;
      _ttsAutoAdvance = prefs.getBool('v32_tts_auto_advance') ?? true;
      _comicTargetLang = prefs.getString('v32_comic_lang') ?? 'en';
      _comicPreloadChapters = prefs.getInt('v32_comic_preload_ch') ?? 1;
      _comicEinkMode = prefs.getBool('v32_comic_eink') ?? false;
      _seamlessScroll = prefs.getBool('v31_seamless_scroll') ?? true;
      _preloadPages = prefs.getInt('v31_preload_pages') ?? 5;
      _playbackSpeed = prefs.getDouble('v32_video_speed') ?? 1.0;
      _videoResolution = prefs.getString('v32_video_res') ?? 'Auto';
      _externalPlayer = prefs.getString('v32_ext_player') ?? 'In-App Player';
    });
  }

  Future<void> _openSeriesByRef({
    required String? url,
    required String title,
    required MediaType mediaType,
  }) async {
    final cleanUrl = (url ?? '').trim();
    Novel? existing;
    final normTitle = title.trim().toLowerCase();
    for (final n in widget.viewModel.novels) {
      if ((cleanUrl.isNotEmpty && n.sourceUrl == cleanUrl) ||
          (normTitle.isNotEmpty && n.displayName.trim().toLowerCase() == normTitle)) {
        existing = n;
        break;
      }
    }
    if (existing == null && cleanUrl.isNotEmpty) {
      final err = await widget.viewModel.addNovel(
        urlOrId: cleanUrl,
        aliasEn: title,
        mediaTypeOverride: mediaType,
      );
      if (err != null && mounted) {
        YoMiTsuToast.show(context, err);
      }
      await widget.viewModel.reloadData();
      for (final n in widget.viewModel.novels) {
        if (n.sourceUrl == cleanUrl ||
            n.displayName.trim().toLowerCase() == normTitle) {
          existing = n;
          break;
        }
      }
    }
    if (!mounted) return;
    if (existing != null) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => SeriesDetailPage(
            novelId: existing!.id,
            viewModel: widget.viewModel,
          ),
        ),
      );
      return;
    }
    // Always fall back to CatalogSeriesDetailPage so tapping ANY Home card opens cleanly!
    final fallbackSrc = kBuiltInSources.firstWhere(
      (s) =>
          (cleanUrl.isNotEmpty &&
              s.browseUrl.isNotEmpty &&
              Uri.tryParse(s.browseUrl)?.host == Uri.tryParse(cleanUrl)?.host) ||
          widget.world.acceptsSource(s, hideAdult: SecurityGatekeeper.instance.hide18Content),
      orElse: () => kBuiltInSources.first,
    );
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CatalogSeriesDetailPage(
          source: fallbackSrc,
          entry: CatalogEntry(
            urlOrId: cleanUrl.isNotEmpty ? cleanUrl : fallbackSrc.browseUrl,
            canonicalId: cleanUrl.isNotEmpty ? cleanUrl : title,
            title: title,
            mediaType: mediaType,
            providerType: ProviderType.custom,
            siteName: fallbackSrc.bannerTitle,
          ),
          viewModel: widget.viewModel,
        ),
      ),
    );
  }

  Future<void> _refreshHomeFeed({bool force = false}) async {
    setState(() => _loadingFeed = true);
    try {
      final hideAdult = SecurityGatekeeper.instance.hide18Content;
      final feed = await _feedService.loadFeed(
        world: widget.world,
        allHistory: widget.viewModel.history,
        trackedNovels: widget.viewModel.novels,
        hideAdult: hideAdult,
        forceRefresh: force,
      );
      if (mounted) setState(() => _homeFeed = feed);
    } catch (_) {}
    if (mounted) setState(() => _loadingFeed = false);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadOriginalsCatalog() async {
    setState(() => _loadingOriginals = true);
    try {
      final resp = await http
          .get(
            Uri.parse(GitHubConfig.originalsCatalogUrl),
            headers: const {'User-Agent': 'YoMiTsu/3.0'},
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final list = (data['series'] as List<dynamic>?) ?? const [];
        if (mounted) {
          setState(
            () => _originals = list.whereType<Map<String, dynamic>>().toList(),
          );
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loadingOriginals = false);
  }

  void _openPortal() {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        pageBuilder: (_, _, _) => AnimatedPortalCarouselPage(
          activeWorld: widget.world,
          onSelectWorld: widget.onSwitchWorld,
          onReturnHome: widget.onReturnHome,
        ),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.world;
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.viewModel,
        SecurityGatekeeper.instance,
        CreatorCmsState.instance,
      ]),
      builder: (context, _) {
        final hideAdult = SecurityGatekeeper.instance.hide18Content;
        final q = _searchCtrl.text.trim().toLowerCase();
        final worldNovels = deduplicateSeriesForWorld(
          widget.viewModel.novels
              .where(
                (n) => w.acceptsMediaType(
                  n.mediaType,
                  includeAdult: !hideAdult,
                ),
              )
              .where((n) {
            if (q.isEmpty) return true;
            return n.displayName.toLowerCase().contains(q) ||
                (n.titleCn ?? '').toLowerCase().contains(q);
          }).toList(),
        );

        final body = switch (_tabIdx) {
          0 => _buildWorldHome(worldNovels),
          1 => _buildWorldSources(hideAdult, q),
          2 => HistoryTab(viewModel: widget.viewModel, worldScope: w),
          3 => ReleasesTab(viewModel: widget.viewModel, worldScope: w),
          4 => StatisticsWrappedPage(viewModel: widget.viewModel),
          _ => _buildPanelSettings(),
        };

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 12,
            title: Row(
              children: [
                Icon(w.icon, color: w.accent, size: 22),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    MediaQuery.sizeOf(context).width < 460
                        ? w.shortLabel
                        : w.title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (val) {
                        if (widget.world == MediaWorldKind.drama &&
                            DramaScraperPlugin.isLikelyDramaUrl(val)) {
                          DramaScraperPlugin.openInspectDialog(
                            context,
                            viewModel: widget.viewModel,
                            initialUrl: val,
                          );
                        }
                      },
                      decoration: InputDecoration(
                        hintText: widget.world == MediaWorldKind.drama
                            ? 'Search Drama or paste URL...'
                            : 'Search ${w.shortLabel}...',
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        contentPadding: EdgeInsets.zero,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              const HeaderUpdateButton(),
              PanelStatusInfoPill(panel: _panelIdForWorld(w)),
              Builder(
                builder: (ctx) => IconButton(
                  icon: const Icon(Icons.menu_rounded),
                  tooltip: '${w.shortLabel} Menu',
                  onPressed: () => Scaffold.of(ctx).openEndDrawer(),
                ),
              ),
            ],
          ),
          endDrawer: RpgCommandDrawer(
            activeWorld: w,
            viewModel: widget.viewModel,
            trackedCount: worldNovels.length,
            onSelectWorld: widget.onSwitchWorld,
            onReturnHome: widget.onReturnHome,
            onOpenHistory: () => setState(() => _tabIdx = 2),
            onOpenFeed: () => setState(() => _tabIdx = 3),
            onOpenSources: () => setState(() => _tabIdx = 1),
            onOpenSettings: () => setState(() => _tabIdx = 5),
          ),
          body: body,
          bottomNavigationBar: _WorldBottomBar(
            world: w,
            activeIndex: _tabIdx,
            onSelectTab: (idx) => setState(() => _tabIdx = idx),
            onOpenPortal: _openPortal,
          ),
        );
      },
    );
  }

  Widget _buildWorldHome(List<Novel> items) {
    final w = widget.world;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              SegmentedButton<WorldHomeLayout>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: WorldHomeLayout.card,
                    icon: Icon(Icons.view_agenda_outlined, size: 16),
                  ),
                  ButtonSegment(
                    value: WorldHomeLayout.compactGrid,
                    icon: Icon(Icons.grid_view_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: WorldHomeLayout.list,
                    icon: Icon(Icons.view_list_rounded, size: 16),
                  ),
                ],
                selected: {_layout},
                onSelectionChanged: (s) => setState(() => _layout = s.first),
              ),
              if (_layout == WorldHomeLayout.compactGrid) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Slider(
                    min: 2,
                    max: 5,
                    divisions: 3,
                    value: _gridColumns,
                    label: '${_gridColumns.round()} cols',
                    onChanged: (v) => setState(() => _gridColumns = v),
                  ),
                ),
              ],
            ],
          ),
        ),
        if ((w == MediaWorldKind.yomitsuOneNovel && _loadingOriginals) ||
            _loadingFeed)
          const LinearProgressIndicator(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _refreshHomeFeed(force: true),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
              children: [
                if (_homeFeed != null && _homeFeed!.continueItems.isNotEmpty) ...[
                  _sectionHeader('Continue Reading / Watching', Icons.play_circle_outline_rounded, w.accent),
                  SizedBox(
                    height: 158,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _homeFeed!.continueItems.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, idx) {
                        final h = _homeFeed!.continueItems[idx];
                        return SizedBox(
                          width: 108,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _openSeriesByRef(
                              url: h.seriesUrl,
                              title: h.seriesTitle,
                              mediaType: h.mediaType,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: CoverNetworkImage(
                                    url: h.coverUrl,
                                    title: h.seriesTitle,
                                    mediaType: h.mediaType,
                                    sourceUrl: h.seriesUrl,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  h.seriesTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (_homeFeed != null && _homeFeed!.latestUpdates.isNotEmpty) ...[
                  _sectionHeader('Latest Updates (Newest First)', Icons.new_releases_rounded, w.accent),
                  SizedBox(
                    height: 178,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _homeFeed!.latestUpdates.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, idx) {
                        final c = _homeFeed!.latestUpdates[idx];
                        return SizedBox(
                          width: 116,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _openSeriesByRef(
                              url: c.urlOrId,
                              title: c.title,
                              mediaType: c.mediaType,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: CoverNetworkImage(
                                    url: c.coverUrl,
                                    title: c.title,
                                    mediaType: c.mediaType,
                                    sourceUrl: c.urlOrId,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  c.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  c.siteName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 10, color: Colors.white60),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (_homeFeed != null && _homeFeed!.trendingItems.isNotEmpty) ...[
                  _sectionHeader('Trending Across Sources', Icons.local_fire_department_rounded, w.accent),
                  SizedBox(
                    height: 172,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _homeFeed!.trendingItems.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, idx) {
                        final c = _homeFeed!.trendingItems[idx];
                        return SizedBox(
                          width: 112,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _openSeriesByRef(
                              url: c.urlOrId,
                              title: c.title,
                              mediaType: c.mediaType,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: CoverNetworkImage(
                                    url: c.coverUrl,
                                    title: c.title,
                                    mediaType: c.mediaType,
                                    sourceUrl: c.urlOrId,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  c.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (_homeFeed != null && _homeFeed!.bookmarkedItems.isNotEmpty) ...[
                  _sectionHeader('Recently Bookmarked', Icons.bookmark_rounded, w.accent),
                  SizedBox(
                    height: 158,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _homeFeed!.bookmarkedItems.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, idx) {
                        final b = _homeFeed!.bookmarkedItems[idx];
                        return SizedBox(
                          width: 108,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _openSeriesByRef(
                              url: b.seriesUrl,
                              title: b.seriesTitle,
                              mediaType: b.mediaType,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: CoverNetworkImage(
                                    url: b.coverUrl,
                                    title: b.seriesTitle,
                                    mediaType: b.mediaType,
                                    sourceUrl: b.seriesUrl,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  b.seriesTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (items.isNotEmpty) ...[
                  _sectionHeader('Tracked in ${w.shortLabel} (${items.length})', w.icon, w.accent),
                  if (_layout == WorldHomeLayout.compactGrid)
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: _gridColumns.round(),
                        childAspectRatio: 0.66,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                      ),
                      itemCount: items.length,
                      itemBuilder: (_, idx) => _WorldPosterCard(
                        novel: items[idx],
                        viewModel: widget.viewModel,
                      ),
                    )
                  else
                    Column(
                      children: items
                          .map(
                            (n) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: SizedBox(
                                  width: 44,
                                  height: 60,
                                  child: CoverNetworkImage(
                                    url: n.coverUrl,
                                    title: n.displayName,
                                    mediaType: n.mediaType,
                                    sourceUrl: n.sourceUrl,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                title: Text(
                                  n.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                subtitle: Text(
                                  n.latestChapterTitle ?? n.sourceSiteName ?? w.shortLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => SeriesDetailPage(
                                      novelId: n.id,
                                      viewModel: widget.viewModel,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                ] else if (_homeFeed == null || _homeFeed!.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No ${w.shortLabel} titles cached yet.\nPull down to load live ${w.shortLabel} feeds or tap ${w.sourcesTabLabel} below.',
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _sectionHeader(String title, IconData icon, Color accent) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 17, color: accent),
          const SizedBox(width: 6),
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  Widget _buildWorldSources(bool hideAdult, String query) {
    final w = widget.world;
    if (w == MediaWorldKind.yomitsuOneNovel) {
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: ListTile(
              leading: Icon(w.icon, color: w.accent),
              title: const Text('YoMiTsu Originals Feed'),
              subtitle: Text('${GitHubConfig.owner}/${GitHubConfig.originalsRepo}'),
              trailing: IconButton(
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _loadOriginalsCatalog,
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (_originals.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Originals catalog loads from GitHub when online.',
                textAlign: TextAlign.center,
              ),
            )
          else
            ..._originals.map(
              (s) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.auto_stories_rounded),
                  title: Text(s['title'] as String? ?? 'Untitled'),
                  subtitle: Text(s['latest_chapter'] as String? ?? ''),
                ),
              ),
            ),
        ],
      );
    }

    final allWorldSources = kBuiltInSources
        .where((s) => w.acceptsSource(s, hideAdult: hideAdult))
        .where((s) => query.isEmpty || s.name.toLowerCase().contains(query))
        .where((s) {
      if (w != MediaWorldKind.comic) return true;
      return _comicSourceSubTab == 0 ? !s.isAdult : s.isAdult;
    }).toList();

    return Column(
      children: [
        if (w == MediaWorldKind.drama)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                key: const Key('inspect_drama_url_button'),
                onPressed: () => DramaScraperPlugin.openInspectDialog(
                  context,
                  viewModel: widget.viewModel,
                ),
                icon: const Icon(Icons.travel_explore_rounded, size: 18),
                label: const Text('Inspect Drama URL (Metadata, Streams & Downloads)'),
              ),
            ),
          ),
        if (w == MediaWorldKind.comic && !hideAdult)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('General')),
                ButtonSegment(value: 1, label: Text('18+')),
              ],
              selected: {_comicSourceSubTab},
              onSelectionChanged: (s) =>
                  setState(() => _comicSourceSubTab = s.first),
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: allWorldSources.length,
            itemBuilder: (_, idx) {
              final src = allWorldSources[idx];
              final tel = OtaSourcesService.instance.telemetryFor(src.id);
              final status = tel?.status ?? 'live';
              final statusColor = switch (status) {
                'live' => const Color(0xFF10B981),
                'slow' => const Color(0xFFF59E0B),
                'challenge' => const Color(0xFF38BDF8),
                _ => const Color(0xFFEF4444),
              };
              final statusLabel = switch (status) {
                'live' => 'Live',
                'slow' => 'Slow',
                'challenge' => 'Verify',
                _ => 'Offline',
              };
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: statusColor.withValues(alpha: 0.16),
                    child: Icon(Icons.public_rounded, color: statusColor, size: 20),
                  ),
                  title: Text(
                    src.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${tel != null && tel.totalTitles > 0 ? '${tel.totalTitles} titles • ' : ''}'
                    '${(tel?.contentVisible ?? false) ? 'Content OK' : (tel?.diagnosis ?? src.subtitle)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: statusColor.withValues(alpha: 0.16),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: statusColor,
                      ),
                    ),
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => SourceCatalogPage(
                        source: src,
                        viewModel: widget.viewModel,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _settingsHudCard({
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.14),
            const Color(0xFF121622),
          ],
        ),
        border: Border.all(color: accent.withValues(alpha: 0.34)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: accent.withValues(alpha: 0.18),
              border: Border.all(color: accent.withValues(alpha: 0.45)),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: Colors.white.withValues(alpha: 0.7)),
          ),
          trailing: trailing ?? const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      ),
    );
  }

  Widget _settingsSectionHeader(String label, Color accent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 14,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.1,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }

  void _openNovelTypographySheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xFF121622),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSt) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Typography & Reader Theme',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: ['Serif', 'Sans-Serif', 'Monospace', 'Lora', 'Merriweather']
                    .map(
                      (f) => ChoiceChip(
                        label: Text(f),
                        selected: _novelFontFamily == f,
                        onSelected: (_) async {
                          setSt(() => _novelFontFamily = f);
                          setState(() => _novelFontFamily = f);
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setString('v32_novel_font', f);
                        },
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('Font size'),
                  Expanded(
                    child: Slider(
                      min: 12,
                      max: 26,
                      divisions: 14,
                      value: _novelFontSize,
                      label: '${_novelFontSize.round()} sp',
                      onChanged: (v) async {
                        setSt(() => _novelFontSize = v);
                        setState(() => _novelFontSize = v);
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setDouble('v32_novel_font_size', v);
                      },
                    ),
                  ),
                  Text('${_novelFontSize.round()}'),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['Paper', 'Sepia', 'Dark Slate', 'AMOLED Pure Black']
                    .map(
                      (t) => ChoiceChip(
                        label: Text(t),
                        selected: _novelReaderTheme == t,
                        onSelected: (_) async {
                          setSt(() => _novelReaderTheme = t);
                          setState(() => _novelReaderTheme = t);
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setString('v32_novel_theme', t);
                        },
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openTtsSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xFF121622),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSt) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Text-to-Speech (YoMiTsu-TTS)',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const SizedBox(width: 72, child: Text('Speed')),
                  Expanded(
                    child: Slider(
                      min: 0.5,
                      max: 2.0,
                      divisions: 6,
                      value: _ttsRate,
                      onChanged: (v) async {
                        setSt(() => _ttsRate = v);
                        setState(() => _ttsRate = v);
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setDouble('v32_tts_rate', v);
                      },
                    ),
                  ),
                  Text('${_ttsRate.toStringAsFixed(2)}x'),
                ],
              ),
              Row(
                children: [
                  const SizedBox(width: 72, child: Text('Pitch')),
                  Expanded(
                    child: Slider(
                      min: 0.5,
                      max: 1.5,
                      divisions: 10,
                      value: _ttsPitch,
                      onChanged: (v) async {
                        setSt(() => _ttsPitch = v);
                        setState(() => _ttsPitch = v);
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setDouble('v32_tts_pitch', v);
                      },
                    ),
                  ),
                  Text(_ttsPitch.toStringAsFixed(1)),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-advance to next chapter'),
                subtitle: const Text('Uses native system voices / Linux espeak-ng'),
                value: _ttsAutoAdvance,
                onChanged: (v) async {
                  setSt(() => _ttsAutoAdvance = v);
                  setState(() => _ttsAutoAdvance = v);
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('v32_tts_auto_advance', v);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openAmbientSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF121622),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        minChildSize: 0.45,
        expand: false,
        builder: (_, sc) => ListenableBuilder(
          listenable: AmbientAnimationController.instance,
          builder: (_, _) {
            final anim = AmbientAnimationController.instance;
            return ListView(
              controller: sc,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    '18 Ambient Background FX',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  subtitle: Text('Active: ${anim.preset.label}'),
                  value: anim.enabled,
                  onChanged: anim.setEnabled,
                ),
                const SizedBox(height: 8),
                AmbientAnimationPreviewCard(preset: anim.preset, density: anim.density),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: AmbientAnimationPreset.values
                      .map(
                        (p) => ChoiceChip(
                          avatar: Icon(p.icon, size: 15),
                          label: Text(p.label, style: const TextStyle(fontSize: 11.5)),
                          selected: anim.preset == p,
                          onSelected: (_) => anim.setPreset(p),
                        ),
                      )
                      .toList(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _openExternalPlayerSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xFF121622),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Preferred Video Player',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              RadioGroup<String>(
                groupValue: _externalPlayer,
                onChanged: (v) async {
                  if (v == null) return;
                  setState(() => _externalPlayer = v);
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('v32_ext_player', v);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final opt in ['In-App Player', 'MPV', 'VLC', 'MX Player'])
                      RadioListTile<String>(
                        title: Text(opt),
                        value: opt,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openThemesInfoSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xFF121622),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Appearance & ${YoMiTsuPalette.values.length} Themes',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            const Text(
              'Switch global palettes and AMOLED Pure Black from YoMiTsu Home → Settings → Appearance.',
              style: TextStyle(fontSize: 12.5, color: Colors.white70),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: YoMiTsuPalette.values
                  .take(10)
                  .map(
                    (p) => Chip(
                      avatar: CircleAvatar(backgroundColor: p.primary, radius: 7),
                      label: Text(p.label, style: const TextStyle(fontSize: 11)),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPanelSettings() {
    final w = widget.world;
    final gate = SecurityGatekeeper.instance;
    final anim = AmbientAnimationController.instance;
    final dl = DownloadQueueService.instance;
    final ota = OtaSourcesService.instance;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
      children: [
        // RPG World Settings Hero Banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: [
                w.accent.withValues(alpha: 0.24),
                const Color(0xFF121622),
              ],
            ),
            border: Border.all(color: w.accent.withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: w.accent.withValues(alpha: 0.22),
                  border: Border.all(color: w.accent.withValues(alpha: 0.6)),
                ),
                child: Icon(w.icon, color: w.accent, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${w.title} Settings',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${ota.liveCount} live / ${ota.sourceCount} OTA sources • ${YoMiTsuBridge.instance.backendLabel}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        _settingsSectionHeader('${w.shortLabel} Engine & Reader', w.accent),

        if (w == MediaWorldKind.novel || w == MediaWorldKind.yomitsuOneNovel) ...[
          _settingsHudCard(
            icon: Icons.translate_rounded,
            accent: const Color(0xFF00E5FF),
            title: 'Google Translate & Glossary (100+ languages)',
            subtitle: 'Target: $_novelTargetLang • Bilingual: ${_novelBilingual ? "ON" : "OFF"} • ${_novelGlossary.length} rules',
            onTap: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => NovelTranslatorSheet(
                targetLanguage: _novelTargetLang,
                bilingualMode: _novelBilingual,
                glossary: _novelGlossary,
                onApply: ({
                  required String targetLanguage,
                  required bool bilingualMode,
                  required List<GlossaryRule> glossary,
                }) async {
                  setState(() {
                    _novelTargetLang = targetLanguage;
                    _novelBilingual = bilingualMode;
                    _novelGlossary = glossary;
                  });
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('v32_novel_lang', targetLanguage);
                  await prefs.setBool('v32_novel_bilingual', bilingualMode);
                },
              ),
            ),
          ),
          _settingsHudCard(
            icon: Icons.font_download_rounded,
            accent: const Color(0xFF8B5CF6),
            title: 'Typography & Reader Themes',
            subtitle: '$_novelFontFamily • ${_novelFontSize.round()} sp • $_novelReaderTheme',
            onTap: _openNovelTypographySheet,
          ),
          _settingsHudCard(
            icon: Icons.record_voice_over_rounded,
            accent: const Color(0xFF10B981),
            title: 'Text-to-Speech (YoMiTsu-TTS)',
            subtitle: 'Speed ${_ttsRate.toStringAsFixed(2)}x • Pitch ${_ttsPitch.toStringAsFixed(1)} • Auto-next: ${_ttsAutoAdvance ? "ON" : "OFF"}',
            onTap: _openTtsSettingsSheet,
          ),
          _settingsHudCard(
            icon: Icons.book_rounded,
            accent: const Color(0xFFFFB300),
            title: 'EPUB Export & Offline Library',
            subtitle: 'Build spec-compliant .epub archives incl. translated chapters',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const OfflineDownloadsPage()),
            ),
          ),
          if (w == MediaWorldKind.yomitsuOneNovel &&
              CreatorCmsState.instance.isUnlocked)
            _settingsHudCard(
              icon: Icons.admin_panel_settings_rounded,
              accent: const Color(0xFFE8C068),
              title: 'Creator CMS Dashboard',
              subtitle: 'Publish original chapters directly to yomitsu-originals',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const CreatorCmsDashboard()),
              ),
            ),
        ] else if (w == MediaWorldKind.comic) ...[
          _settingsHudCard(
            icon: Icons.translate_rounded,
            accent: const Color(0xFF00E5FF),
            title: 'Comic Translator & Auto-Translate HUD',
            subtitle: 'Instant 1-tap overlay • Target: $_comicTargetLang • Font: $_comicFontPack',
            onTap: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => ComicTranslatorHudSheet(
                targetLanguage: _comicTargetLang,
                includeOsbSfx: _comicOsbSfx,
                cleaningOnly: _comicCleaningOnly,
                holdToPeekOriginal: true,
                fontPack: _comicFontPack,
                externalServerUrl: _comicExternalUrl,
                onApply: ({
                  required String targetLanguage,
                  required bool includeOsbSfx,
                  required bool cleaningOnly,
                  required bool holdToPeekOriginal,
                  required String fontPack,
                  required String externalServerUrl,
                }) async {
                  setState(() {
                    _comicTargetLang = targetLanguage;
                    _comicOsbSfx = includeOsbSfx;
                    _comicCleaningOnly = cleaningOnly;
                    _comicFontPack = fontPack;
                    _comicExternalUrl = externalServerUrl;
                  });
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('v32_comic_lang', targetLanguage);
                },
              ),
            ),
          ),
          _settingsHudCard(
            icon: Icons.grid_3x3_rounded,
            accent: const Color(0xFF8B5CF6),
            title: '3×3 Tap-Zone Editor',
            subtitle: 'Customize previous/next/HUD/translate tap actions per region',
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => TapZoneEditorDialog(
                initialZones: _tapZones,
                onSave: (z) => setState(() => _tapZones = z),
              ),
            ),
          ),
          _settingsHudCard(
            icon: Icons.visibility_off_rounded,
            accent: const Color(0xFFF43F5E),
            title: 'Hidden Images Manager (Thumb Erase)',
            subtitle: '${_hiddenHashes.length} hidden panel(s) across chapters',
            onTap: () => showModalBottomSheet<void>(
              context: context,
              builder: (_) => HiddenImagesManagerSheet(
                hiddenHashes: _hiddenHashes,
                onRestore: (h) => setState(() => _hiddenHashes.remove(h)),
                onClearAll: () => setState(_hiddenHashes.clear),
                onResetGestureTutorial: () => Navigator.pop(context),
              ),
            ),
          ),
          _settingsHudCard(
            icon: Icons.memory_rounded,
            accent: const Color(0xFF38BDF8),
            title: 'Ephemeral Preload Cache',
            subtitle: 'Preload next $_comicPreloadChapters ch • N+$_preloadPages pages lookahead',
            trailing: DropdownButton<int>(
              value: _comicPreloadChapters,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: 0, child: Text('Off')),
                DropdownMenuItem(value: 1, child: Text('Next 1')),
                DropdownMenuItem(value: 2, child: Text('Next 2')),
                DropdownMenuItem(value: 3, child: Text('Next 3')),
              ],
              onChanged: (v) async {
                final val = v ?? 1;
                setState(() => _comicPreloadChapters = val);
                final prefs = await SharedPreferences.getInstance();
                await prefs.setInt('v32_comic_preload_ch', val);
              },
            ),
          ),
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: const Color(0xFF121622),
              border: Border.all(color: Colors.white12),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Seamless Next Chapter (80% Auto-Next)',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    value: _seamlessScroll,
                    onChanged: (v) async {
                      setState(() => _seamlessScroll = v);
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool('v31_seamless_scroll', v);
                    },
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('E-Ink Display Mode',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    value: _comicEinkMode,
                    onChanged: (v) async {
                      setState(() => _comicEinkMode = v);
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool('v32_comic_eink', v);
                    },
                  ),
                ],
              ),
            ),
          ),
        ] else ...[
          _settingsHudCard(
            icon: Icons.shield_rounded,
            accent: const Color(0xFFF97316),
            title: 'Brave / Floorp Shields & Ad Blocker',
            subtitle: 'Off / Standard / Aggressive, scriptlets & EasyList filters',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const ShieldsSettingsPage()),
            ),
          ),
          _settingsHudCard(
            icon: Icons.speed_rounded,
            accent: const Color(0xFF00E5FF),
            title: 'Default Playback Speed',
            subtitle: 'Applies automatically inside the episode player',
            trailing: DropdownButton<double>(
              value: _playbackSpeed,
              underline: const SizedBox.shrink(),
              items: const [0.75, 1.0, 1.25, 1.5, 2.0]
                  .map((s) => DropdownMenuItem(value: s, child: Text('${s}x')))
                  .toList(),
              onChanged: (v) async {
                final val = v ?? 1.0;
                setState(() => _playbackSpeed = val);
                final prefs = await SharedPreferences.getInstance();
                await prefs.setDouble('v32_video_speed', val);
              },
            ),
          ),
          _settingsHudCard(
            icon: Icons.hd_rounded,
            accent: const Color(0xFF8B5CF6),
            title: 'Preferred Resolution',
            subtitle: 'Streams stay strictly separated from download links',
            trailing: DropdownButton<String>(
              value: _videoResolution,
              underline: const SizedBox.shrink(),
              items: const ['Auto', '1080p', '720p']
                  .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                  .toList(),
              onChanged: (v) async {
                final val = v ?? 'Auto';
                setState(() => _videoResolution = val);
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('v32_video_res', val);
              },
            ),
          ),
          _settingsHudCard(
            icon: Icons.open_in_new_rounded,
            accent: const Color(0xFF10B981),
            title: 'External Player Fallback',
            subtitle: 'Active: $_externalPlayer (MPV / VLC / MX Player)',
            onTap: _openExternalPlayerSheet,
          ),
        ],

        _settingsSectionHeader('Global Hub & Privacy Vault', const Color(0xFF00E5FF)),

        Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: const Color(0xFF121622),
            border: Border.all(color: Colors.white12),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.visibility_off_rounded,
                      color: Color(0xFFF43F5E)),
                  title: const Text('Hide 18+ Content',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  subtitle: const Text('Removes 18+ sources & history everywhere'),
                  value: gate.hide18Content,
                  onChanged: gate.setHide18Content,
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.policy_rounded,
                      color: Color(0xFFF59E0B)),
                  title: const Text('Auto-Incognito for 18+',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  subtitle: const Text('Zero history, stats or RPC for 18+'),
                  value: gate.autoIncognitoFor18Plus,
                  onChanged: gate.setAutoIncognitoFor18Plus,
                ),
              ],
            ),
          ),
        ),

        _settingsHudCard(
          icon: Icons.palette_rounded,
          accent: const Color(0xFFE879F9),
          title: 'Appearance & ${YoMiTsuPalette.values.length} Themes',
          subtitle: 'Inspect global palettes & AMOLED Pure Black',
          onTap: _openThemesInfoSheet,
        ),
        _settingsHudCard(
          icon: Icons.auto_awesome_rounded,
          accent: const Color(0xFF00E5FF),
          title: '18 Ambient Background FX',
          subtitle: anim.enabled ? '${anim.preset.label} • ${anim.density.label}' : 'Off',
          onTap: _openAmbientSheet,
        ),
        _settingsHudCard(
          icon: Icons.bookmark_rounded,
          accent: const Color(0xFFFFB300),
          title: 'Global Bookmarks & Folders',
          subtitle: 'Cross-world saved titles & chapters',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => GlobalBookmarksPage(viewModel: widget.viewModel),
            ),
          ),
        ),
        _settingsHudCard(
          icon: Icons.download_for_offline_rounded,
          accent: const Color(0xFF38BDF8),
          title: 'Downloads & Storage',
          subtitle: '${dl.completedTasks.length} offline • ${dl.activeTasks.length} queued',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const OfflineDownloadsPage()),
          ),
        ),
        _settingsHudCard(
          icon: Icons.sync_lock_rounded,
          accent: const Color(0xFFE8C068),
          title: 'Trackers & Backup',
          subtitle: '7 platforms (AniList, MAL, Kitsu, Shikimori, ComicK, MangaBaka, Hardcover)',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const TrackersSyncPage()),
          ),
        ),
        _settingsHudCard(
          icon: Icons.system_update_rounded,
          accent: const Color(0xFF10B981),
          title: 'Check for Updates',
          subtitle: 'YoMiTsu v3.5.3 • In-app OTA updater & changelog',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const CheckForUpdatesPage()),
          ),
        ),
      ],
    );
  }
}

class _WorldPosterCard extends StatelessWidget {
  const _WorldPosterCard({required this.novel, required this.viewModel});
  final Novel novel;
  final TrackerViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => SeriesDetailPage(novelId: novel.id, viewModel: viewModel),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CoverNetworkImage(
              url: novel.coverUrl,
              title: novel.displayName,
              mediaType: novel.mediaType,
              sourceUrl: novel.sourceUrl,
              borderRadius: BorderRadius.circular(14),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xCC000000)],
                ),
              ),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Text(
                novel.displayName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorldBottomBar extends StatelessWidget {
  const _WorldBottomBar({
    required this.world,
    required this.activeIndex,
    required this.onSelectTab,
    required this.onOpenPortal,
  });

  final MediaWorldKind world;
  final int activeIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onOpenPortal;

  @override
  Widget build(BuildContext context) {
    Widget item(int idx, IconData icon, String label) {
      final selected = idx == activeIndex;
      final color = selected ? world.accent : Colors.white60;
      return Expanded(
        child: InkWell(
          onTap: () => onSelectTab(idx),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            item(0, Icons.home_rounded, 'Home'),
            item(1, Icons.explore_rounded, world.sourcesTabLabel),
            item(2, Icons.history_rounded, 'History'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: PortalCenterButton(
                size: 46,
                accentColor: world.accent,
                onTap: onOpenPortal,
              ),
            ),
            item(3, Icons.rss_feed_rounded, 'Feed'),
            item(4, Icons.bar_chart_rounded, 'Stats'),
            item(5, Icons.settings_rounded, 'Settings'),
          ],
        ),
      ),
    );
  }
}
