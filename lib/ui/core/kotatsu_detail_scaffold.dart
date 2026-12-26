import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/media_type.dart';
import '../../domain/models/scrape_result.dart';
import '../../features/bookmarks/global_bookmarks_store.dart';
import '../../features/detail/series_comments_and_ratings.dart';
import '../../features/yomitsu_tracker/yomitsu_tracker_models.dart';
import 'app_theme.dart';
import 'chapter_episode_list_view.dart';
import 'chapter_number_parser.dart';
import 'referer_network_image.dart';
import 'yomitsu_toast.dart';

/// Shared Kotatsu-style detail page layout used across Comic, Novel, Donghua,
/// Anime, and Drama detail views (`SeriesDetailPage` and `CatalogSeriesDetailPage`).
class KotatsuDetailScaffold extends StatefulWidget {
  const KotatsuDetailScaffold({
    super.key,
    required this.title,
    required this.sourceLabel,
    required this.mediaType,
    required this.chapters,
    required this.onChapterTap,
    required this.onPrimaryCta,
    required this.primaryCtaLabel,
    this.subtitle,
    this.coverUrl,
    this.sourceUrl,
    this.author,
    this.translationLabel = 'English',
    this.rating = 4.6,
    this.statusText,
    this.description,
    this.genres = const [],
    this.relatedEntries = const [],
    this.onRelatedTap,
    this.isTracked = false,
    this.onTrackToggle,
    this.onCategoryPick,
    this.onShare,
    this.onDownloadBatch,
    this.onToggleComplete,
    this.extraActions = const [],
    this.topExtraWidget,
    this.moreMenuItems = const [],
    this.prefKeyPrefix = 'kotatsu_detail',
  });

  final String title;
  final String? subtitle;
  final String sourceLabel;
  final MediaType mediaType;
  final String? coverUrl;
  final String? sourceUrl;
  final String? author;
  final String translationLabel;
  final double rating;
  final String? statusText;
  final String? description;
  final List<String> genres;
  final List<CatalogEntry> relatedEntries;
  final ValueChanged<CatalogEntry>? onRelatedTap;
  final List<UniversalChapterItem> chapters;
  final bool isTracked;
  final VoidCallback? onTrackToggle;
  final VoidCallback? onCategoryPick;
  final VoidCallback? onShare;
  final VoidCallback? onDownloadBatch;
  final void Function(UniversalChapterItem item) onChapterTap;
  final void Function(UniversalChapterItem item)? onToggleComplete;
  final VoidCallback onPrimaryCta;
  final String primaryCtaLabel;
  final List<Widget> extraActions;
  final Widget? topExtraWidget;
  final List<PopupMenuEntry<String>> moreMenuItems;
  final String prefKeyPrefix;

  @override
  State<KotatsuDetailScaffold> createState() => _KotatsuDetailScaffoldState();
}

class _KotatsuDetailScaffoldState extends State<KotatsuDetailScaffold> {
  final ScrollController _scrollCtrl = ScrollController();
  bool _descExpanded = false;
  double? _userRating;
  bool _sheetGridMode = true;
  bool _isFavorited = false;
  bool _isInYoMiTsuTracker = false;

  String get _seriesKey => '${widget.sourceLabel}_${widget.title}'
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  String get _worldId => switch (widget.mediaType) {
        MediaType.novel => 'novel',
        MediaType.comic || MediaType.hentaiReading => 'comic',
        MediaType.anime || MediaType.hentaiStreaming => 'anime',
        MediaType.donghua => 'donghua',
        MediaType.drama => 'drama',
        MediaType.video => 'anime',
        MediaType.custom => 'novel',
      };

  @override
  void initState() {
    super.initState();
    GlobalBookmarksStore.instance.ensureLoaded().then((_) {
      if (!mounted) return;
      final saved = GlobalBookmarksStore.instance.items
          .any((b) => b.seriesKey == _seriesKey || b.seriesTitle == widget.title);
      setState(() => _isFavorited = saved);
    });
    YoMiTsuTrackerStore.instance.ensureLoaded().then((_) {
      if (!mounted) return;
      final tracked = YoMiTsuTrackerStore.instance.entries
          .any((e) => e.title.toLowerCase() == widget.title.toLowerCase());
      setState(() => _isInYoMiTsuTracker = tracked);
    });
    SharedPreferences.getInstance().then((p) {
      final r = p.getDouble('v32_rating_$_seriesKey');
      if (r != null && mounted) setState(() => _userRating = r);
    });
  }

  Future<void> _toggleGlobalFavorite() async {
    final added = await GlobalBookmarksStore.instance.toggleBookmark(
      BookmarkItem(
        id: 'fav_${_seriesKey.hashCode}',
        worldId: _worldId,
        seriesKey: _seriesKey,
        sourceId: widget.sourceLabel.toLowerCase().replaceAll(' ', '_'),
        mediaType: widget.mediaType,
        seriesTitle: widget.title,
        itemTitle: widget.chapters.isNotEmpty ? widget.chapters.first.title : widget.title,
        itemUrl: widget.sourceUrl ?? '',
        coverUrl: widget.coverUrl,
        seriesUrl: widget.sourceUrl,
        savedAtIso: DateTime.now().toUtc().toIso8601String(),
      ),
    );
    if (!mounted) return;
    setState(() => _isFavorited = added);
    widget.onTrackToggle?.call();
    YoMiTsuToast.show(context, added
              ? 'Saved "${widget.title}" to Favourites & Bookmarks!'
              : 'Removed "${widget.title}" from Favourites.');
  }

  Future<void> _toggleYoMiTsuTrack() async {
    final store = YoMiTsuTrackerStore.instance;
    final existing = store.entries
        .where((e) => e.title.toLowerCase() == widget.title.toLowerCase())
        .firstOrNull;
    if (existing != null) {
      await store.deleteEntry(existing.id);
      if (!mounted) return;
      setState(() => _isInYoMiTsuTracker = false);
      YoMiTsuToast.show(context, 'Removed "${widget.title}" from YoMiTsu Tracker.');
    } else {
      final isVideo = widget.mediaType == MediaType.anime ||
          widget.mediaType == MediaType.donghua ||
          widget.mediaType == MediaType.drama;
      await store.upsertEntry(
        YoMiTsuTrackerEntry(
          id: 'yt_${widget.title.toLowerCase().replaceAll(RegExp(r"[^a-z0-9]+"), "_")}',
          title: widget.title,
          worldId: _worldId,
          coverUrl: widget.coverUrl,
          status: YoMiTsuTrackerStatus.watchingReading,
          progress: 0,
          totalUnits: widget.chapters.length,
          unitLabel: isVideo ? 'Ep' : 'Ch',
          score10: (_userRating ?? widget.rating) * 2,
          updatedAtIso: DateTime.now().toUtc().toIso8601String(),
        ),
      );
      if (!mounted) return;
      setState(() => _isInYoMiTsuTracker = true);
      YoMiTsuToast.show(context, 'Added "${widget.title}" to YoMiTsu Tracker with release alerts!');
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = widget.chapters.length;
    final completedCount = widget.chapters.where((c) => c.isCompleted).length;
    final progressFrac = total > 0 ? (completedCount / total).clamp(0.0, 1.0) : 0.0;
    final isVideo = widget.mediaType == MediaType.donghua ||
        widget.mediaType == MediaType.anime ||
        widget.mediaType == MediaType.drama ||
        widget.mediaType == MediaType.video;
    final unitNoun = isVideo ? 'Episodes' : 'Chapters';
    final descText = (widget.description != null && widget.description!.trim().isNotEmpty)
        ? widget.description!.trim()
        : 'No description provided yet.';

    return Scaffold(
      backgroundColor: const Color(0xFF0E1017),
      body: CustomScrollView(
        controller: _scrollCtrl,
        slivers: [
          SliverAppBar(
            expandedHeight: 264,
            pinned: true,
            backgroundColor: const Color(0xFF0E1017),
            actions: [
              if (widget.onShare != null)
                IconButton(
                  tooltip: 'Share',
                  onPressed: widget.onShare,
                  icon: const Icon(Icons.share_outlined),
                ),
              if (widget.onDownloadBatch != null)
                IconButton(
                  tooltip: 'Cache / Download',
                  onPressed: widget.onDownloadBatch,
                  icon: const Icon(Icons.download_outlined),
                ),
              if (widget.moreMenuItems.isNotEmpty)
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  itemBuilder: (_) => widget.moreMenuItems,
                ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (widget.coverUrl != null && widget.coverUrl!.isNotEmpty)
                    ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                      child: RefererAwareNetworkImage(
                        url: widget.coverUrl,
                        title: widget.title,
                        mediaType: widget.mediaType,
                        sourceUrl: widget.sourceUrl,
                        fit: BoxFit.cover,
                      ),
                    )
                  else
                    Container(color: const Color(0xFF161B2E)),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          const Color(0xFF0E1017).withValues(alpha: 0.45),
                          const Color(0xFF0E1017).withValues(alpha: 0.96),
                        ],
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 54, 16, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          RefererAwareNetworkImage(
                            url: widget.coverUrl,
                            title: widget.title,
                            mediaType: widget.mediaType,
                            sourceUrl: widget.sourceUrl,
                            width: 112,
                            height: 162,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.title,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    height: 1.18,
                                  ),
                                ),
                                if (widget.subtitle != null &&
                                    widget.subtitle!.trim().isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    widget.subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                // Split pill CTA button (`♡ Favourite this | ▼`)
                                Container(
                                  decoration: BoxDecoration(
                                    color: widget.isTracked
                                        ? scheme.primary.withValues(alpha: 0.22)
                                        : Colors.black.withValues(alpha: 0.45),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: widget.isTracked
                                          ? scheme.primary.withValues(alpha: 0.7)
                                          : Colors.white30,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      InkWell(
                                        borderRadius: const BorderRadius.horizontal(
                                          left: Radius.circular(999),
                                        ),
                                        onTap: _toggleGlobalFavorite,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 7,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                (widget.isTracked || _isFavorited)
                                                    ? Icons.favorite
                                                    : Icons.favorite_border,
                                                size: 16,
                                                color: (widget.isTracked || _isFavorited)
                                                    ? scheme.primary
                                                    : Colors.white,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                _isFavorited
                                                    ? 'Favourited'
                                                    : (widget.isTracked
                                                        ? 'In Library'
                                                        : 'Favourite this'),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Container(
                                        width: 1,
                                        height: 22,
                                        color: Colors.white24,
                                      ),
                                      InkWell(
                                        borderRadius: const BorderRadius.horizontal(
                                          right: Radius.circular(999),
                                        ),
                                        onTap: widget.onCategoryPick ?? widget.onTrackToggle,
                                        child: const Padding(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 7,
                                          ),
                                          child: Icon(
                                            Icons.arrow_drop_down,
                                            size: 18,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    InkWell(
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: () async {
                                        final picked = await showSeriesRatingDialog(
                                          context,
                                          seriesKey: _seriesKey,
                                          title: widget.title,
                                          currentRating: _userRating ?? widget.rating,
                                        );
                                        if (picked != null && mounted) {
                                          setState(() => _userRating = picked);
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF4A3142),
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.star_rounded,
                                              size: 15,
                                              color: Color(0xFFF4A2B8),
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              (_userRating ?? widget.rating)
                                                  .toStringAsFixed(1),
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    InkWell(
                                      key: const Key('yomitsu_global_track_button'),
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: _toggleYoMiTsuTrack,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _isInYoMiTsuTracker
                                              ? const Color(0xFF10B981).withValues(alpha: 0.25)
                                              : const Color(0xFFE8C068).withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(999),
                                          border: Border.all(
                                            color: _isInYoMiTsuTracker
                                                ? const Color(0xFF10B981)
                                                : const Color(0xFFE8C068),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              _isInYoMiTsuTracker
                                                  ? Icons.check_circle_rounded
                                                  : Icons.track_changes_rounded,
                                              size: 13,
                                              color: _isInYoMiTsuTracker
                                                  ? const Color(0xFF4ADE80)
                                                  : const Color(0xFFFFE29A),
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              _isInYoMiTsuTracker ? 'Tracked' : '+YoMiTsu Track',
                                              style: TextStyle(
                                                color: _isInYoMiTsuTracker
                                                    ? const Color(0xFF4ADE80)
                                                    : const Color(0xFFFFE29A),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton.filledTonal(
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints.tightFor(
                                        width: 30,
                                        height: 30,
                                      ),
                                      padding: EdgeInsets.zero,
                                      tooltip: 'Comments & Reviews',
                                      onPressed: () => SeriesCommentsSheet.show(
                                        context,
                                        seriesKey: _seriesKey,
                                        title: widget.title,
                                      ),
                                      icon: const Icon(
                                        Icons.chat_bubble_outline,
                                        size: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Structured Metadata Card matching Screenshot #1
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        _MetaRow(
                          label: 'Source',
                          valueWidget: Row(
                            children: [
                              Icon(
                                Icons.public,
                                size: 15,
                                color: AppTheme.amberGlow,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  widget.sourceLabel,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (widget.author != null &&
                            widget.author!.trim().isNotEmpty)
                          _MetaRow(
                            label: isVideo ? 'Studio' : 'Author',
                            value: widget.author!,
                            accentValue: true,
                          ),
                        _MetaRow(
                          label: isVideo ? 'Subtitle' : 'Translation',
                          value: widget.translationLabel,
                        ),
                        _MetaRow(
                          label: 'Rating',
                          valueWidget: Row(
                            children: List.generate(5, (i) {
                              final filled = i < widget.rating.round();
                              return Icon(
                                filled ? Icons.star_rounded : Icons.star_outline_rounded,
                                size: 16,
                                color: filled ? Colors.white : Colors.white38,
                              );
                            }),
                          ),
                        ),
                        if (widget.statusText != null &&
                            widget.statusText!.trim().isNotEmpty)
                          _MetaRow(label: 'State', value: widget.statusText!),
                        _MetaRow(
                          label: unitNoun,
                          value: total > 0
                              ? (completedCount > 0
                                  ? '$completedCount of $total'
                                  : '$total available')
                              : 'No $unitNoun loaded yet',
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            SizedBox(
                              width: 96,
                              child: Text(
                                'Progress',
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: progressFrac,
                                  minHeight: 5,
                                  backgroundColor: Colors.white12,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '${(progressFrac * 100).round()}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (widget.extraActions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: widget.extraActions),
                  ],
                  if (widget.topExtraWidget != null) ...[
                    const SizedBox(height: 12),
                    widget.topExtraWidget!,
                  ],
                  // Expandable Description + More/Less
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Text(
                        'Description',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      if (descText.length > 140)
                        TextButton(
                          onPressed: () =>
                              setState(() => _descExpanded = !_descExpanded),
                          child: Text(_descExpanded ? 'Less' : 'More'),
                        ),
                    ],
                  ),
                  Text(
                    descText,
                    maxLines: _descExpanded ? null : 3,
                    overflow: _descExpanded
                        ? TextOverflow.visible
                        : TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                  if (widget.genres.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: widget.genres
                          .take(12)
                          .map(
                            (g) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Text(
                                g,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 18),
                  // Related Series Carousel (Kotatsu-style)
                  Row(
                    children: [
                      Text(
                        'Related ${isVideo ? 'series' : (widget.mediaType == MediaType.novel ? 'novels' : 'manga')}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => SeriesCommentsSheet.show(
                          context,
                          seriesKey: _seriesKey,
                          title: widget.title,
                        ),
                        child: const Text('Comments'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (widget.relatedEntries.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: const Text(
                        'No related series returned by this source yet.',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    )
                  else
                    SizedBox(
                      height: 144,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: widget.relatedEntries.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (_, idx) {
                          final rel = widget.relatedEntries[idx];
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: widget.onRelatedTap == null
                                ? null
                                : () => widget.onRelatedTap!(rel),
                            child: SizedBox(
                              width: 96,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: RefererAwareNetworkImage(
                                      url: rel.coverUrl,
                                      title: rel.title,
                                      mediaType: rel.mediaType,
                                      sourceUrl: rel.urlOrId,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    rel.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, color: Colors.white70),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ],
      ),
      // Floating bottom-up Chapter/Episode banner & expandable sheet only (no duplicate body grid).
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1D26),
            border: Border(
              top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
            ),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'List view',
                isSelected: !_sheetGridMode,
                onPressed: () {
                  setState(() => _sheetGridMode = false);
                  _openKotatsuChapterSheet(unitNoun);
                },
                icon: const Icon(Icons.list_alt_outlined),
              ),
              IconButton(
                tooltip: '5-col pill grid',
                isSelected: _sheetGridMode,
                onPressed: () {
                  setState(() => _sheetGridMode = true);
                  _openKotatsuChapterSheet(unitNoun);
                },
                icon: const Icon(Icons.grid_view_outlined),
              ),
              if (total > 0)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => _openKotatsuChapterSheet(unitNoun),
                    child: Container(
                      key: const Key('floating_chapter_sheet_chip'),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$total',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ),
                ),
              IconButton(
                tooltip: 'Comments',
                onPressed: () => SeriesCommentsSheet.show(
                  context,
                  seriesKey: _seriesKey,
                  title: widget.title,
                ),
                icon: const Icon(Icons.bookmark_border_rounded),
              ),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                  shape: const StadiumBorder(),
                ),
                onPressed: widget.chapters.isNotEmpty ? widget.onPrimaryCta : null,
                child: Text(
                  widget.primaryCtaLabel,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filledTonal(
                key: const Key('expand_floating_chapters_btn'),
                visualDensity: VisualDensity.compact,
                tooltip: 'Expand $unitNoun sheet',
                onPressed: () => _openKotatsuChapterSheet(unitNoun),
                icon: const Icon(Icons.keyboard_arrow_up_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openKotatsuChapterSheet(String unitNoun) {
    final sortedDesc = ChapterNumberParser.sortStrictly(
      widget.chapters,
      titleOf: (c) => c.title,
      ascending: false,
    );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF0E1017),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (_, setSt) => DraggableScrollableSheet(
          initialChildSize: 0.68,
          minChildSize: 0.42,
          maxChildSize: 0.94,
          expand: false,
          builder: (_, sc) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    Text(
                      '$unitNoun (${sortedDesc.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      isSelected: !_sheetGridMode,
                      icon: const Icon(Icons.list_rounded),
                      onPressed: () => setSt(() => _sheetGridMode = false),
                    ),
                    IconButton(
                      isSelected: _sheetGridMode,
                      icon: const Icon(Icons.grid_view_rounded),
                      onPressed: () => setSt(() => _sheetGridMode = true),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _sheetGridMode
                    ? GridView.builder(
                        controller: sc,
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 5,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                          childAspectRatio: 1.05,
                        ),
                        itemCount: sortedDesc.length,
                        itemBuilder: (_, i) {
                          final item = sortedDesc[i];
                          final numVal = ChapterNumberParser.parse(item.title);
                          final label = numVal == null
                              ? '${i + 1}'
                              : (numVal == numVal.roundToDouble()
                                  ? '${numVal.toInt()}'
                                  : '$numVal');
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              Navigator.pop(ctx);
                              widget.onChapterTap(item);
                            },
                            child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                color: item.isCompleted
                                    ? const Color(0xFF10B981).withValues(alpha: 0.2)
                                    : const Color(0xFF181C27),
                                border: Border.all(
                                  color: item.isCompleted
                                      ? const Color(0xFF10B981)
                                      : Colors.white12,
                                ),
                              ),
                              child: Text(
                                label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          );
                        },
                      )
                    : ListView.builder(
                        controller: sc,
                        itemCount: sortedDesc.length,
                        itemExtent: 52,
                        itemBuilder: (_, i) {
                          final item = sortedDesc[i];
                          return ListTile(
                            leading: Icon(
                              item.isCompleted
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 18,
                              color: item.isCompleted
                                  ? const Color(0xFF10B981)
                                  : Colors.white38,
                            ),
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13.5),
                            ),
                            onTap: () {
                              Navigator.pop(ctx);
                              widget.onChapterTap(item);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.label,
    this.value,
    this.valueWidget,
    this.accentValue = false,
  });

  final String label;
  final String? value;
  final Widget? valueWidget;
  final bool accentValue;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
            ),
          ),
          Expanded(
            child: valueWidget ??
                Text(
                  value ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: accentValue
                        ? const Color(0xFF9FB8FF)
                        : Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
          ),
        ],
      ),
    );
  }
}
