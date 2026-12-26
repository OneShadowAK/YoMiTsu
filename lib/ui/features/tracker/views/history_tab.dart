import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/security/security_gatekeeper.dart';
import '../../../../core/widgets/illustrated_pill.dart';
import '../../../../data/services/catalogs/source_registry.dart';
import '../../../../domain/models/media_type.dart';
import '../../../../domain/models/novel.dart';
import '../../../../domain/models/reading_history_entry.dart';
import '../../../../domain/models/scrape_result.dart';
import '../../../core/app_theme.dart';
import '../../../core/referer_network_image.dart';
import '../../../../features/portal/media_world_kind.dart';
import '../view_models/tracker_view_model.dart';
import 'comic_reader_page.dart';
import 'episode_player_page.dart';
import 'novel_reader_page.dart';
import 'series_detail_page.dart';
import 'source_catalog_page.dart';

/// Persisted display layout modes for the `History` tab.
enum HistoryViewMode {
  cards('Cards', Icons.view_agenda_outlined),
  grid('Grid', Icons.grid_view_outlined),
  compact('Compact', Icons.view_list_outlined);

  const HistoryViewMode(this.label, this.icon);
  final String label;
  final IconData icon;
}

const String kHistoryViewModePrefKey = 'history_view_mode';

/// Shared helper to route any series chapter/episode directly into the matching built-in viewer.
void openInBuiltInViewer({
  required BuildContext context,
  required TrackerViewModel viewModel,
  required MediaType mediaType,
  required String seriesKey,
  required String sourceId,
  required String seriesTitle,
  String? translatedSeriesTitle,
  String? coverUrl,
  String? seriesUrl,
  required String itemTitle,
  String? translatedItemTitle,
  required String itemUrl,
  String? chapterId,
  List<ViewerChapterItem> chapterList = const [],
}) {
  final Widget page = switch (mediaType) {
    MediaType.comic || MediaType.hentaiReading => ComicReaderPage(
        viewModel: viewModel,
        seriesKey: seriesKey,
        sourceId: sourceId,
        seriesTitle: seriesTitle,
        translatedSeriesTitle: translatedSeriesTitle,
        coverUrl: coverUrl,
        seriesUrl: seriesUrl,
        initialTitle: itemTitle,
        initialUrl: itemUrl,
        initialChapterId: chapterId,
        chapters: chapterList,
      ),
    MediaType.donghua ||
    MediaType.anime ||
    MediaType.drama ||
    MediaType.video ||
    MediaType.hentaiStreaming =>
      EpisodePlayerPage(
        viewModel: viewModel,
        seriesKey: seriesKey,
        sourceId: sourceId,
        mediaType: mediaType,
        seriesTitle: seriesTitle,
        translatedSeriesTitle: translatedSeriesTitle,
        coverUrl: coverUrl,
        seriesUrl: seriesUrl,
        initialTitle: itemTitle,
        initialUrl: itemUrl,
        episodes: chapterList,
      ),
    _ => NovelReaderPage(
        viewModel: viewModel,
        seriesKey: seriesKey,
        sourceId: sourceId,
        seriesTitle: seriesTitle,
        translatedSeriesTitle: translatedSeriesTitle,
        coverUrl: coverUrl,
        seriesUrl: seriesUrl,
        initialTitle: itemTitle,
        translatedItemTitle: translatedItemTitle,
        initialUrl: itemUrl,
        chapters: chapterList,
      ),
  };

  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
}

class ViewerChapterItem {
  const ViewerChapterItem({
    required this.title,
    this.translatedTitle,
    required this.url,
    this.chapterId,
  });

  final String title;
  final String? translatedTitle;
  final String url;
  final String? chapterId;

  String get displayTitle =>
      (translatedTitle != null && translatedTitle!.trim().isNotEmpty)
          ? translatedTitle!.trim()
          : title;
}

/// First tab (`History`): chronologically grouped reading/watching log with
/// category filter chips, a persisted 3-mode view toggle (`Cards` | `Grid` | `Compact`),
/// search, remove, and one-tap Continue inside built-in viewers.
class HistoryTab extends StatefulWidget {
  const HistoryTab({
    super.key,
    required this.viewModel,
    this.initialViewMode,
    this.worldScope,
  });

  final TrackerViewModel viewModel;
  final HistoryViewMode? initialViewMode;
  final MediaWorldKind? worldScope;

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  late HistoryViewMode _viewMode;

  static const List<({String label, MediaType? filter})> _chips = [
    (label: 'All', filter: null),
    (label: 'Novels', filter: MediaType.novel),
    (label: 'Comics', filter: MediaType.comic),
    (label: 'Donghua', filter: MediaType.donghua),
  ];

  @override
  void initState() {
    super.initState();
    _viewMode = widget.initialViewMode ?? HistoryViewMode.cards;
    if (widget.initialViewMode == null) {
      unawaited(_restoreViewMode());
    }
  }

  Future<void> _restoreViewMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(kHistoryViewModePrefKey);
      if (!mounted || saved == null) return;
      final match = HistoryViewMode.values.where((m) => m.name == saved);
      if (match.isNotEmpty) {
        setState(() => _viewMode = match.first);
      }
    } catch (_) {}
  }

  Future<void> _setViewMode(HistoryViewMode mode) async {
    setState(() => _viewMode = mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kHistoryViewModePrefKey, mode.name);
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _bucketLabel(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return 'Older';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final entryDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(entryDay).inDays;
    if (diff <= 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff < 7) return 'Earlier This Week';
    return 'Older';
  }

  String _relativeTime(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  bool _isVideoType(MediaType t) =>
      t == MediaType.donghua ||
      t == MediaType.anime ||
      t == MediaType.drama ||
      t == MediaType.video ||
      t == MediaType.hentaiStreaming;

  void _resume(ReadingHistoryEntry entry) {
    // Detail-first navigation across Main Panel & Per-Panel History views.
    final normTitle = entry.displaySeriesTitle.trim().toLowerCase();
    final cleanSeriesUrl = (entry.seriesUrl ?? '').trim();
    Novel? tracked;
    for (final n in widget.viewModel.novels) {
      if (n.bookId == entry.seriesKey ||
          (cleanSeriesUrl.isNotEmpty && n.pageUrl == cleanSeriesUrl) ||
          (normTitle.isNotEmpty && n.displayName.trim().toLowerCase() == normTitle)) {
        tracked = n;
        break;
      }
    }
    if (tracked != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SeriesDetailPage(
            novelId: tracked!.id,
            viewModel: widget.viewModel,
          ),
        ),
      );
      return;
    }

    final targetUrl = cleanSeriesUrl.isNotEmpty ? cleanSeriesUrl : entry.itemUrl;
    final src = kBuiltInSources.firstWhere(
      (s) => s.id == entry.sourceId,
      orElse: () => inferSourceForUrl(targetUrl, mediaType: entry.mediaType),
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CatalogSeriesDetailPage(
          source: src,
          entry: CatalogEntry(
            urlOrId: targetUrl,
            canonicalId: entry.seriesKey.isNotEmpty ? entry.seriesKey : targetUrl,
            title: entry.displaySeriesTitle,
            subtitle: entry.displayItemTitle,
            coverUrl: entry.coverUrl,
            mediaType: entry.mediaType,
            providerType: ProviderType.custom,
            siteName: src.bannerTitle,
          ),
          viewModel: widget.viewModel,
        ),
      ),
    );
  }

  Widget _buildProgressBar(double progressPercent) {
    final pct = progressPercent.clamp(0.0, 100.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: LinearProgressIndicator(
        value: pct / 100.0,
        minHeight: 3.5,
        backgroundColor: Colors.white12,
        color: pct >= 99 ? AppTheme.completedGreen : const Color(0xFF00E5FF),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final scope = widget.worldScope;
    final items = vm.history
        .where(
          (entry) => SecurityGatekeeper.instance.isItemVisible(
            isAdult: entry.mediaType.isAdult,
          ),
        )
        .where(
          (entry) =>
              scope == null ||
              scope.acceptsMediaType(
                entry.mediaType,
                includeAdult: !SecurityGatekeeper.instance.hide18Content,
              ),
        )
        .toList();
    final groups = <String, List<ReadingHistoryEntry>>{};
    for (final entry in items) {
      final bucket = _bucketLabel(entry.lastOpenedAt);
      groups.putIfAbsent(bucket, () => <ReadingHistoryEntry>[]).add(entry);
    }
    const orderedBuckets = ['Today', 'Yesterday', 'Earlier This Week', 'Older'];

    return LayoutBuilder(
      builder: (context, constraints) {
        final gridCols = constraints.maxWidth >= 960
            ? 6
            : (constraints.maxWidth >= 680 ? 5 : 3);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _searchCtrl,
              decoration: const InputDecoration(
                labelText: 'Search reading & watch history',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: vm.setHistorySearchQuery,
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _chips.map((c) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: IllustratedPill(
                      label: c.label,
                      selected: vm.historyMediaFilter == c.filter,
                      onTap: () => vm.setHistoryMediaFilter(c.filter),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 10),
            // 3-mode segmented pill view switcher directly below category chips.
            Align(
              alignment: Alignment.centerLeft,
              child: _HistoryViewToggleBar(
                selected: _viewMode,
                onChanged: _setViewMode,
              ),
            ),
            const SizedBox(height: 14),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 20),
                child: Column(
                  children: [
                    Icon(
                      Icons.history_toggle_off,
                      size: 52,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No reading or watch history yet',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Open any chapter or episode from your Library or Sources catalog to resume right where you left off.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              )
            else
              for (final bucket in orderedBuckets)
                if (groups[bucket] != null && groups[bucket]!.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 8),
                    child: Text(
                      bucket.toUpperCase(),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: AppTheme.amberGlow,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                          ),
                    ),
                  ),
                  if (_viewMode == HistoryViewMode.grid)
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: gridCols,
                        childAspectRatio: 0.68,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                      ),
                      itemCount: groups[bucket]!.length,
                      itemBuilder: (ctx, i) =>
                          _buildGridTile(ctx, groups[bucket]![i]),
                    )
                  else if (_viewMode == HistoryViewMode.compact)
                    ...groups[bucket]!
                        .map((entry) => _buildCompactRow(context, entry))
                  else
                    ...groups[bucket]!
                        .map((entry) => _buildHistoryCard(context, entry)),
                  const SizedBox(height: 8),
                ],
          ],
        );
      },
    );
  }

  Widget _buildHistoryCard(BuildContext context, ReadingHistoryEntry entry) {
    final scheme = Theme.of(context).colorScheme;
    final isVideo = _isVideoType(entry.mediaType);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _resume(entry),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                RefererAwareNetworkImage(
                  url: entry.coverUrl,
                  title: entry.displaySeriesTitle,
                  mediaType: entry.mediaType,
                  sourceUrl: entry.seriesUrl,
                  width: 56,
                  height: 76,
                  borderRadius: BorderRadius.circular(10),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.displaySeriesTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        entry.displayItemTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              entry.mediaType.label,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                          Text(
                            _relativeTime(entry.lastOpenedAt),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          if (entry.progressPercent > 0)
                            Text(
                              '${entry.progressPercent.round()}%',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.completedGreen,
                              ),
                            ),
                        ],
                      ),
                      if (entry.progressPercent > 0) ...[
                        const SizedBox(height: 6),
                        _buildProgressBar(entry.progressPercent),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () => _resume(entry),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isVideo ? Icons.play_arrow : Icons.info_outline_rounded,
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          const Text('Details'),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove from history',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => widget.viewModel.deleteHistoryEntry(entry.id),
                      icon: Icon(
                        Icons.close,
                        size: 17,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGridTile(BuildContext context, ReadingHistoryEntry entry) {
    final pct = entry.progressPercent.clamp(0.0, 100.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Material(
        color: const Color(0xFF141829),
        child: InkWell(
          onTap: () => _resume(entry),
          onLongPress: () => widget.viewModel.deleteHistoryEntry(entry.id),
          child: Stack(
            fit: StackFit.expand,
            children: [
              RefererAwareNetworkImage(
                url: entry.coverUrl,
                title: entry.displaySeriesTitle,
                mediaType: entry.mediaType,
                sourceUrl: entry.seriesUrl,
                fit: BoxFit.cover,
              ),
              // Top-right category & progress badge
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    pct > 0
                        ? '${entry.mediaType.label} • ${pct.round()}%'
                        : entry.mediaType.label,
                    style: const TextStyle(
                      color: AppTheme.completedGreen,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              // Bottom dark gradient overlay with 2-line title + episode/chapter text
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.88),
                      ],
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(8, 22, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        entry.displaySeriesTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        entry.displayItemTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Thin bottom progress bar
              if (pct > 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: LinearProgressIndicator(
                    value: pct / 100.0,
                    minHeight: 3,
                    backgroundColor: Colors.white12,
                    color: AppTheme.completedGreen,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactRow(BuildContext context, ReadingHistoryEntry entry) {
    final scheme = Theme.of(context).colorScheme;
    final isVideo = _isVideoType(entry.mediaType);

    return SizedBox(
      height: 54,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _resume(entry),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              RefererAwareNetworkImage(
                url: entry.coverUrl,
                title: entry.displaySeriesTitle,
                mediaType: entry.mediaType,
                sourceUrl: entry.seriesUrl,
                width: 38,
                height: 38,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.displaySeriesTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      entry.displayItemTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                    if (entry.progressPercent > 0) ...[
                      const SizedBox(height: 3),
                      _buildProgressBar(entry.progressPercent),
                    ],
                  ],
                ),
              ),
              if (entry.progressPercent > 0) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.completedGreen.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${entry.progressPercent.round()}%',
                    style: const TextStyle(
                      color: AppTheme.completedGreen,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ],
              IconButton(
                tooltip: isVideo ? 'Resume watching' : 'Resume reading',
                visualDensity: VisualDensity.compact,
                onPressed: () => _resume(entry),
                icon: Icon(
                  isVideo ? Icons.play_circle_outline : Icons.menu_book_outlined,
                  size: 19,
                  color: scheme.primary,
                ),
              ),
              IconButton(
                tooltip: 'Remove from history',
                visualDensity: VisualDensity.compact,
                onPressed: () => widget.viewModel.deleteHistoryEntry(entry.id),
                icon: Icon(
                  Icons.close,
                  size: 17,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryViewToggleBar extends StatelessWidget {
  const _HistoryViewToggleBar({
    required this.selected,
    required this.onChanged,
  });

  final HistoryViewMode selected;
  final ValueChanged<HistoryViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: HistoryViewMode.values.map((mode) {
          final active = mode == selected;
          return InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => onChanged(mode),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: active ? scheme.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    mode.icon,
                    size: 15,
                    color: active ? scheme.onPrimary : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    mode.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      color: active ? scheme.onPrimary : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
