import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../core/bridge/yomitsu_bridge.dart';
import '../../core/config/github_config.dart';
import '../../core/security/security_gatekeeper.dart';
import '../../data/services/catalogs/source_registry.dart';
import '../../domain/models/novel.dart';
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
import '../downloads/offline_downloads_page.dart';
import '../home_hub/ota_sources_service.dart';
import '../novel_reader/novel_translator_sheet.dart';
import '../portal/animated_portal_carousel.dart';
import '../portal/media_world_kind.dart';
import '../video_player/shields_panel.dart';
import 'world_home_feed_service.dart';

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

  @override
  void initState() {
    super.initState();
    OtaSourcesService.instance.ensureLoaded();
    GlobalBookmarksStore.instance.ensureLoaded();
    if (widget.world == MediaWorldKind.yomitsuOneNovel) {
      _loadOriginalsCatalog();
    }
    _refreshHomeFeed();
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
          2 => HistoryTab(viewModel: widget.viewModel),
          3 => ReleasesTab(viewModel: widget.viewModel),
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
                    w.title,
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
                      decoration: InputDecoration(
                        hintText: 'Search ${w.shortLabel}...',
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
              Builder(
                builder: (ctx) => IconButton(
                  icon: const Icon(Icons.menu_rounded),
                  tooltip: '${w.shortLabel} Menu',
                  onPressed: () => Scaffold.of(ctx).openEndDrawer(),
                ),
              ),
            ],
          ),
          endDrawer: Drawer(
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  ListTile(
                    leading: Icon(w.icon, color: w.accent),
                    title: Text(w.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${worldNovels.length} tracked title(s)'),
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.bookmark_rounded),
                    title: const Text('Bookmarks & Favourites'),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              GlobalBookmarksPage(viewModel: widget.viewModel),
                        ),
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.download_done_rounded),
                    title: const Text('Downloads & Offline Library'),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const OfflineDownloadsPage(),
                        ),
                      );
                    },
                  ),
                  if (w == MediaWorldKind.yomitsuOneNovel &&
                      CreatorCmsState.instance.isUnlocked)
                    ListTile(
                      leading: Icon(Icons.admin_panel_settings_rounded, color: w.accent),
                      title: const Text('Creator CMS Dashboard'),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const CreatorCmsDashboard(),
                          ),
                        );
                      },
                    ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.home_rounded),
                    title: const Text('Return to YoMiTsu Home'),
                    onTap: () {
                      Navigator.pop(context);
                      widget.onReturnHome();
                    },
                  ),
                ],
              ),
            ),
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
                            onTap: () => widget.viewModel.addNovel(
                              urlOrId: c.urlOrId,
                              aliasEn: c.title,
                              mediaTypeOverride: c.mediaType,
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

  Widget _buildPanelSettings() {
    final w = widget.world;
    if (w == MediaWorldKind.novel || w == MediaWorldKind.yomitsuOneNovel) {
      return ListView(
        padding: const EdgeInsets.all(14),
        children: [
          ListTile(
            leading: const Icon(Icons.translate_rounded),
            title: const Text('Google Translate & Glossary (100+ languages)'),
            subtitle: Text('Target: $_novelTargetLang • Bilingual: $_novelBilingual'),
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
                }) {
                  setState(() {
                    _novelTargetLang = targetLanguage;
                    _novelBilingual = bilingualMode;
                    _novelGlossary = glossary;
                  });
                },
              ),
            ),
          ),
          const ListTile(
            leading: Icon(Icons.font_download_rounded),
            title: Text('Typography & Custom .ttf Fonts'),
            subtitle: Text('Paper / Sepia / Dark Slate / AMOLED Pure Black'),
          ),
          const ListTile(
            leading: Icon(Icons.record_voice_over_rounded),
            title: Text('Text-to-Speech (TTS)'),
            subtitle: Text('Speed, pitch & voice selector'),
          ),
          const ListTile(
            leading: Icon(Icons.book_rounded),
            title: Text('EPUB Export (incl. Translated)'),
            subtitle: Text('Builds spec-compliant .epub archives offline'),
          ),
        ],
      );
    }

    if (w == MediaWorldKind.comic) {
      return ListView(
        padding: const EdgeInsets.all(14),
        children: [
          ListTile(
            leading: const Icon(Icons.translate_rounded),
            title: const Text('Comic Translator (koharu / MangaTranslator)'),
            subtitle: Text('Target: $_comicTargetLang • Font: $_comicFontPack'),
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
                }) {
                  setState(() {
                    _comicTargetLang = targetLanguage;
                    _comicOsbSfx = includeOsbSfx;
                    _comicCleaningOnly = cleaningOnly;
                    _comicFontPack = fontPack;
                    _comicExternalUrl = externalServerUrl;
                  });
                },
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.grid_3x3_rounded),
            title: const Text('3×3 Tap-Zone Editor'),
            subtitle: const Text('Customize reader tap actions per region'),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => TapZoneEditorDialog(
                initialZones: _tapZones,
                onSave: (z) => setState(() => _tapZones = z),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.visibility_off_rounded),
            title: const Text('Hidden Images Manager (Thumb Erase)'),
            subtitle: Text('${_hiddenHashes.length} hidden panel(s)'),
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
          ListTile(
            leading: const Icon(Icons.memory_rounded),
            title: const Text('Ephemeral Preload Cache (NO Auto-Downloads)'),
            subtitle: Text('Preload next $_comicPreloadChapters chapter(s) (%-only)'),
            trailing: DropdownButton<int>(
              value: _comicPreloadChapters,
              items: const [
                DropdownMenuItem(value: 0, child: Text('Off')),
                DropdownMenuItem(value: 1, child: Text('Next 1')),
                DropdownMenuItem(value: 2, child: Text('Next 2')),
                DropdownMenuItem(value: 3, child: Text('Next 3')),
              ],
              onChanged: (v) => setState(() => _comicPreloadChapters = v ?? 1),
            ),
          ),
          SwitchListTile(
            title: const Text('E-Ink Display Mode'),
            value: _comicEinkMode,
            onChanged: (v) => setState(() => _comicEinkMode = v),
          ),
        ],
      );
    }

    // Video worlds: Anime / Donghua / Drama
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        ListTile(
          leading: const Icon(Icons.shield_rounded),
          title: const Text('Brave / Floorp Shields & Ad Blocker'),
          subtitle: const Text('Off / Standard / Aggressive, scriptlets & filter lists'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const ShieldsSettingsPage()),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.speed_rounded),
          title: const Text('Default Playback Speed'),
          trailing: DropdownButton<double>(
            value: _playbackSpeed,
            items: const [0.75, 1.0, 1.25, 1.5, 2.0]
                .map((s) => DropdownMenuItem(value: s, child: Text('${s}x')))
                .toList(),
            onChanged: (v) => setState(() => _playbackSpeed = v ?? 1.0),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.hd_rounded),
          title: const Text('Preferred Resolution'),
          trailing: DropdownButton<String>(
            value: _videoResolution,
            items: const ['Auto', '1080p', '720p']
                .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                .toList(),
            onChanged: (v) => setState(() => _videoResolution = v ?? 'Auto'),
          ),
        ),
        const ListTile(
          leading: Icon(Icons.open_in_new_rounded),
          title: Text('External Player Fallback'),
          subtitle: Text('MPV, VLC, MX Player'),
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
