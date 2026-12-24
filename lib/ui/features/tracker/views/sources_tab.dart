import 'package:material_ui/material_ui.dart';

import '../../../../data/services/catalogs/source_registry.dart';
import '../../../../domain/models/scrape_result.dart';
import '../../../core/app_theme.dart';
import '../../../core/referer_network_image.dart';
import '../view_models/tracker_view_model.dart';
import 'source_catalog_page.dart';

/// Category-Hub **Sources** tab displaying pinned favorites and rich AI-styled
/// Category Hub cards (`Novels`, `Comics`, `Donghua & Anime`, `Drama`,
/// `Video & Creators`, plus `Hentai Reading` & `Hentai Streaming` when not hidden).
/// Tapping any category drills into `CategorySourcesPage`.
class SourcesTab extends StatelessWidget {
  const SourcesTab({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  void _openCatalog(BuildContext context, SourceDefinition source) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SourceCatalogPage(source: source, viewModel: viewModel),
      ),
    );
  }

  void _openCategory(BuildContext context, String category) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CategorySourcesPage(
          category: category,
          viewModel: viewModel,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = viewModel;
    final hideAdult = vm.settings.hideAdultSources;
    final disabled = vm.disabledSourceIds;
    final enabled = visibleSources(
      hideAdultSources: hideAdult,
      disabledSourceIds: disabled,
    );
    final pinnedIds = vm.pinnedSourceIds;
    final pinnedSources = enabled.where((s) => pinnedIds.contains(s.id)).toList();

    final categories = SourceCategories.orderedSections
        .where((c) => !hideAdult || !SourceCategories.isAdultCategory(c))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (pinnedSources.isNotEmpty) ...[
          Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                  color: AppTheme.amberGlow,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'PINNED FAVORITES (${pinnedSources.length})',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  letterSpacing: 1.0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 82,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: pinnedSources.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (ctx, i) {
                final s = pinnedSources[i];
                return SizedBox(
                  width: 220,
                  child: _SourceBannerCard(
                    source: s,
                    isPinned: true,
                    onTap: () => _openCatalog(ctx, s),
                    onTogglePin: () => vm.togglePinnedSource(s.id),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 22),
        ],
        Row(
          children: [
            Container(
              width: 4,
              height: 16,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'SOURCE HUBS (${enabled.length} active)',
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 12,
                letterSpacing: 1.0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final category in categories) ...[
          Builder(
            builder: (ctx) {
              final count = enabled.where((s) => s.category == category).length;
              final meta = _categoryMeta(category);
              final isAdult = SourceCategories.isAdultCategory(category);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Material(
                  color: const Color(0xFF0F111A),
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _openCategory(ctx, category),
                    child: Container(
                      height: 112,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: meta.accent.withValues(alpha: 0.38),
                          width: 1.2,
                        ),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(
                            SourceCategories.hubAssetFor(category),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                Container(color: const Color(0xFF0F111A)),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  const Color(0xFF0F111A).withValues(alpha: 0.94),
                                  const Color(0xFF0F111A).withValues(alpha: 0.55),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: meta.accent.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: meta.accent.withValues(alpha: 0.5),
                                    ),
                                  ),
                                  child: Icon(
                                    meta.icon,
                                    color: meta.accent,
                                    size: 26,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              category.toUpperCase(),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 18,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: 0.8,
                                              ),
                                            ),
                                          ),
                                          if (isAdult) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppTheme.errorRose
                                                    .withValues(alpha: 0.25),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: const Text(
                                                '18+',
                                                style: TextStyle(
                                                  color: Color(0xFFFDA4AF),
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w900,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        meta.subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white.withValues(alpha: 0.78),
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        '$count sources • Tap to browse',
                                        style: TextStyle(
                                          color: meta.accent,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right,
                                  color: Colors.white70,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

({IconData icon, Color accent, String subtitle}) _categoryMeta(String category) =>
    switch (category) {
      SourceCategories.novels => (
          icon: Icons.menu_book_rounded,
          accent: const Color(0xFF00E5FF),
          subtitle: 'Qidian Auto-EN, Wuxia, Royal Road, WTR-Lab & more',
        ),
      SourceCategories.comics => (
          icon: Icons.auto_stories_rounded,
          accent: const Color(0xFF8B5CF6),
          subtitle: '87+ Manga, Manhwa, Manhua & mirror failover hubs',
        ),
      SourceCategories.donghuaAnime => (
          icon: Icons.animation_rounded,
          accent: const Color(0xFFF43F5E),
          subtitle: 'AnimeXin, DonghuaStream, AniList & ad-blocked streams',
        ),
      SourceCategories.drama => (
          icon: Icons.live_tv_rounded,
          accent: const Color(0xFFEC4899),
          subtitle: 'KissKH, DramaCool, MyAsianTV, OneTouchTV & mirrors',
        ),
      SourceCategories.videoMembership => (
          icon: Icons.headphones_rounded,
          accent: const Color(0xFFF59E0B),
          subtitle: 'YouTube audiobooks, Dailymotion, Patreon & Ko-fi',
        ),
      SourceCategories.hentaiReading => (
          icon: Icons.library_books_rounded,
          accent: const Color(0xFFFB7185),
          subtitle: 'Doujinshi & gallery readers (hide anytime in Settings)',
        ),
      SourceCategories.hentaiStreaming => (
          icon: Icons.ondemand_video_rounded,
          accent: const Color(0xFFC084FC),
          subtitle: 'Adult streaming hubs with 3-layer ad blocker',
        ),
      _ => (
          icon: Icons.explore,
          accent: const Color(0xFF6366F1),
          subtitle: 'Browse sources',
        ),
    };

/// Dedicated drill-down screen displaying all sources in a category with an
/// instant source filter bar AND a **"Search Across All `<Category>` Sources"** bar.
class CategorySourcesPage extends StatefulWidget {
  const CategorySourcesPage({
    super.key,
    required this.category,
    required this.viewModel,
  });

  final String category;
  final TrackerViewModel viewModel;

  @override
  State<CategorySourcesPage> createState() => _CategorySourcesPageState();
}

class _CategorySourcesPageState extends State<CategorySourcesPage> {
  final TextEditingController _filterCtrl = TextEditingController();
  final TextEditingController _globalSearchCtrl = TextEditingController();
  bool _searchingAll = false;
  List<({SourceDefinition source, List<CatalogEntry> entries})>? _crossResults;

  @override
  void dispose() {
    _filterCtrl.dispose();
    _globalSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _runCrossSearch() async {
    final q = _globalSearchCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _searchingAll = true;
      _crossResults = null;
    });
    final res = await widget.viewModel.searchAcrossCategorySources(
      category: widget.category,
      query: q,
    );
    if (!mounted) return;
    setState(() {
      _searchingAll = false;
      _crossResults = res;
    });
  }

  void _openCatalog(SourceDefinition source) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SourceCatalogPage(
          source: source,
          viewModel: widget.viewModel,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final filter = _filterCtrl.text.trim().toLowerCase();
    final sources = vm.enabledSources
        .where((s) => s.category == widget.category)
        .where((s) =>
            filter.isEmpty ||
            s.name.toLowerCase().contains(filter) ||
            s.subtitle.toLowerCase().contains(filter) ||
            s.bannerTitle.toLowerCase().contains(filter))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.category} (${sources.length})'),
      ),
      body: ListenableBuilder(
        listenable: vm,
        builder: (context, _) {
          final pinnedIds = vm.pinnedSourceIds;
          return LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 1060
                  ? 3
                  : constraints.maxWidth >= 660
                      ? 2
                      : 1;
              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      child: Column(
                        children: [
                          TextField(
                            controller: _filterCtrl,
                            decoration: InputDecoration(
                              labelText: 'Filter ${widget.category} sources',
                              prefixIcon: const Icon(Icons.filter_list),
                              isDense: true,
                              suffixIcon: filter.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 18),
                                      onPressed: () {
                                        _filterCtrl.clear();
                                        setState(() {});
                                      },
                                    )
                                  : null,
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _globalSearchCtrl,
                                  textInputAction: TextInputAction.search,
                                  onSubmitted: (_) => _runCrossSearch(),
                                  decoration: InputDecoration(
                                    labelText:
                                        'Search across all ${widget.category} sources',
                                    prefixIcon: const Icon(Icons.public),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: _searchingAll ? null : _runCrossSearch,
                                child: _searchingAll
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Go'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_crossResults != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Cross-Search Results (${_crossResults!.length} source(s))',
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                                const Spacer(),
                                TextButton(
                                  onPressed: () => setState(() => _crossResults = null),
                                  child: const Text('Clear'),
                                ),
                              ],
                            ),
                            if (_crossResults!.isEmpty)
                              const Text('No matches returned by top sources.')
                            else
                              for (final group in _crossResults!) ...[
                                Padding(
                                  padding: const EdgeInsets.only(top: 8, bottom: 6),
                                  child: Text(
                                    group.source.name,
                                    style: TextStyle(
                                      color: group.source.accentColor,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  height: 148,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: group.entries.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(width: 8),
                                    itemBuilder: (ctx, idx) {
                                      final entry = group.entries[idx];
                                      return SizedBox(
                                        width: 100,
                                        child: InkWell(
                                          onTap: () => _openCatalog(group.source),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Expanded(
                                                child: RefererAwareNetworkImage(
                                                  url: entry.coverUrl,
                                                  title: entry.title,
                                                  mediaType: entry.mediaType,
                                                  sourceUrl: entry.urlOrId,
                                                  borderRadius: BorderRadius.circular(10),
                                                  cacheWidth: 200,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                entry.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                          ],
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        childAspectRatio: 3.1,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (ctx, idx) {
                          final src = sources[idx];
                          return _SourceBannerCard(
                            source: src,
                            isPinned: pinnedIds.contains(src.id),
                            onTap: () => _openCatalog(src),
                            onTogglePin: () => vm.togglePinnedSource(src.id),
                          );
                        },
                        childCount: sources.length,
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _SourceBannerCard extends StatelessWidget {
  const _SourceBannerCard({
    required this.source,
    required this.isPinned,
    required this.onTap,
    required this.onTogglePin,
  });

  final SourceDefinition source;
  final bool isPinned;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0F111A),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: source.accentColor.withValues(alpha: 0.34),
              width: 1.1,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                source.bannerAsset,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    Container(color: const Color(0xFF0F111A)),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: const [0.0, 0.45, 0.78],
                    colors: [
                      const Color(0xFF0F111A).withValues(alpha: 0.96),
                      const Color(0xFF0F111A).withValues(alpha: 0.7),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 48, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform(
                      transform: Matrix4.skewX(-0.14),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          source.bannerTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.0,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      width: 72,
                      height: 3.5,
                      decoration: BoxDecoration(
                        color: source.accentColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      source.mirrors.isNotEmpty
                          ? '${source.subtitle} • ${source.mirrors.length + 1} mirrors'
                          : source.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.76),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.5),
                    minimumSize: const Size(30, 30),
                    padding: const EdgeInsets.all(5),
                  ),
                  tooltip: isPinned ? 'Unpin source' : 'Pin source',
                  onPressed: onTogglePin,
                  icon: Icon(
                    isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                    size: 14,
                    color: isPinned ? AppTheme.amberGlow : Colors.white70,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
