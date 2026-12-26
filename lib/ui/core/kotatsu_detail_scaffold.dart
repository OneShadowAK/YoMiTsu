import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/widgets/illustrated_pill.dart';
import '../../domain/models/media_type.dart';
import '../../domain/models/scrape_result.dart';
import '../../features/bookmarks/global_bookmarks_store.dart';
import '../../features/detail/series_comments_and_ratings.dart';
import '../../features/yomitsu_tracker/yomitsu_tracker_models.dart';
import 'app_theme.dart';
import 'chapter_episode_list_view.dart';
import 'chapter_list_isolate.dart';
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
  final DraggableScrollableController _sheetCtrl = DraggableScrollableController();
  final TextEditingController _sheetSearchCtrl = TextEditingController();
  bool _descExpanded = false;
  double? _userRating;
  bool _sheetGridMode = true;
  bool _sheetAscending = false;
  bool _sheetExpanded = false;
  bool _isFavorited = false;
  bool _isInYoMiTsuTracker = false;
  List<int> _sheetOrderedIndices = const [];
  Set<String> _readUrlSet = const {};
  int _sheetPrepareGen = 0;

  static const double _sheetCollapsed = 0.11;
  static const double _sheetMid = 0.55;
  static const double _sheetFull = 0.92;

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
    _sheetCtrl.addListener(_onSheetExtentChanged);
    _recomputeSheetChapters();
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

  @override
  void didUpdateWidget(covariant KotatsuDetailScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chapters != widget.chapters) {
      _recomputeSheetChapters();
    }
  }

  void _onSheetExtentChanged() {
    if (!_sheetCtrl.isAttached || !mounted) return;
    final exp = _sheetCtrl.size > 0.24;
    if (exp != _sheetExpanded) {
      setState(() => _sheetExpanded = exp);
    }
  }

  Future<void> _recomputeSheetChapters() async {
    final gen = ++_sheetPrepareGen;
    final titles = widget.chapters.map((c) => c.title).toList(growable: false);
    final urls = widget.chapters.map((c) => c.url).toList(growable: false);
    final completedUrls = widget.chapters
        .where((c) => c.isCompleted)
        .map((c) => c.url)
        .toList(growable: false);
    final res = await prepareChapterListAsync(
      ChapterIsolateRequest(
        titles: titles,
        urls: urls,
        completedUrls: completedUrls,
        query: _sheetSearchCtrl.text,
        ascending: _sheetAscending,
      ),
    );
    if (!mounted || gen != _sheetPrepareGen) return;
    setState(() {
      _sheetOrderedIndices = res.orderedIndices;
      _readUrlSet = res.readUrlSet;
    });
  }

  void _toggleSheetSize({double? target}) {
    if (!_sheetCtrl.isAttached) return;
    final dest = target ?? (_sheetCtrl.size < 0.30 ? _sheetMid : _sheetCollapsed);
    _sheetCtrl.animateTo(
      dest,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  String _formatEstimatedDuration(int totalUnits) {
    if (totalUnits <= 0) return '0 m';
    final minsPerUnit = switch (widget.mediaType) {
      MediaType.comic || MediaType.hentaiReading => 5,
      MediaType.novel || MediaType.custom => 8,
      MediaType.anime || MediaType.donghua || MediaType.video || MediaType.hentaiStreaming => 22,
      MediaType.drama => 45,
    };
    final totalMinutes = totalUnits * minsPerUnit;
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h <= 0) return '$m m';
    if (m == 0) return '$h h';
    return '$h h $m m';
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
    _sheetCtrl.removeListener(_onSheetExtentChanged);
    _sheetCtrl.dispose();
    _sheetSearchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = widget.chapters.length;
    final completedCount = _readUrlSet.isNotEmpty
        ? _readUrlSet.length.clamp(0, total)
        : widget.chapters.where((c) => c.isCompleted).length;
    final progressFrac = total > 0 ? (completedCount / total).clamp(0.0, 1.0) : 0.0;
    final isVideo = widget.mediaType == MediaType.donghua ||
        widget.mediaType == MediaType.anime ||
        widget.mediaType == MediaType.drama ||
        widget.mediaType == MediaType.video;
    final unitNoun = isVideo ? 'Episodes' : 'Chapters';
    final unitSingular = isVideo ? 'Episode' : 'Chapter';
    final effectiveAuthor = (widget.author != null && widget.author!.trim().isNotEmpty)
        ? widget.author!.trim()
        : 'Unknown';
    final effectiveState = (widget.statusText != null && widget.statusText!.trim().isNotEmpty)
        ? widget.statusText!.trim()
        : 'Ongoing';
    final effectiveRating = _userRating ?? widget.rating;
    final estTimeLabel = _formatEstimatedDuration(total);
    final descText = (widget.description != null && widget.description!.trim().isNotEmpty)
        ? widget.description!.trim()
        : 'No description provided yet.';

    return Scaffold(
      backgroundColor: const Color(0xFF0E1017),
      body: Stack(
        children: [
          CustomScrollView(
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
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 130),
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
                        _MetaRow(
                          label: isVideo ? 'Studio' : 'Author',
                          value: effectiveAuthor,
                          accentValue: true,
                        ),
                        _MetaRow(
                          label: isVideo ? 'Subtitle' : 'Translation',
                          value: widget.translationLabel,
                        ),
                        _MetaRow(
                          label: 'Rating',
                          valueWidget: Row(
                            children: [
                              ...List.generate(5, (i) {
                                final filled = i < effectiveRating.round();
                                return Icon(
                                  filled ? Icons.star_rounded : Icons.star_outline_rounded,
                                  size: 16,
                                  color: filled ? const Color(0xFFFFC107) : Colors.white38,
                                );
                              }),
                              const SizedBox(width: 6),
                              Text(
                                effectiveRating.toStringAsFixed(1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _MetaRow(label: 'State', value: effectiveState),
                        _MetaRow(
                          label: unitNoun,
                          value: total > 0
                              ? '$unitSingular $completedCount of $total ($estTimeLabel)'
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
                          .map((g) => IllustratedPill(label: g, compact: true))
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
          // Kotatsu-Redo Floating DraggableScrollableSheet Drawer (`0.11`, `0.55`, `0.92`)
          _buildKotatsuFloatingDrawer(scheme, total, unitNoun),
        ],
      ),
    );
  }

  Widget _buildKotatsuFloatingDrawer(
    ColorScheme scheme,
    int total,
    String unitNoun,
  ) {
    final orderedIdx = _sheetOrderedIndices.isNotEmpty || _sheetSearchCtrl.text.isNotEmpty
        ? _sheetOrderedIndices
        : List<int>.generate(widget.chapters.length, (i) => i);

    return DraggableScrollableSheet(
      controller: _sheetCtrl,
      initialChildSize: _sheetCollapsed,
      minChildSize: _sheetCollapsed,
      maxChildSize: _sheetFull,
      snap: true,
      snapSizes: const [_sheetCollapsed, _sheetMid, _sheetFull],
      builder: (context, sheetScrollCtrl) {
        return Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(
              top: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.48),
                blurRadius: 22,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: CustomScrollView(
              controller: sheetScrollCtrl,
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Centered Kotatsu drag pill (`36x4`, `borderRadius: 2`) + tap-to-expand header
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _toggleSheetSize,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 36,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: Colors.white30,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'List view',
                                    isSelected: !_sheetGridMode,
                                    onPressed: () {
                                      setState(() => _sheetGridMode = false);
                                      _toggleSheetSize(target: _sheetMid);
                                    },
                                    icon: const Icon(Icons.list_alt_outlined, size: 20),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: '5-col pill grid',
                                    isSelected: _sheetGridMode,
                                    onPressed: () {
                                      setState(() => _sheetGridMode = true);
                                      _toggleSheetSize(target: _sheetMid);
                                    },
                                    icon: const Icon(Icons.grid_view_outlined, size: 20),
                                  ),
                                  if (total > 0)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 2),
                                      child: Container(
                                        key: const Key('floating_chapter_sheet_chip'),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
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
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Comments',
                                    onPressed: () => SeriesCommentsSheet.show(
                                      context,
                                      seriesKey: _seriesKey,
                                      title: widget.title,
                                    ),
                                    icon: const Icon(Icons.bookmark_border_rounded, size: 20),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: FilledButton(
                                        style: FilledButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 9,
                                          ),
                                          shape: const StadiumBorder(),
                                        ),
                                        onPressed: widget.chapters.isNotEmpty
                                            ? widget.onPrimaryCta
                                            : null,
                                        child: Text(
                                          widget.primaryCtaLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton.filledTonal(
                                    key: const Key('expand_floating_chapters_btn'),
                                    visualDensity: VisualDensity.compact,
                                    tooltip: _sheetExpanded
                                        ? 'Collapse $unitNoun sheet'
                                        : 'Expand $unitNoun sheet',
                                    onPressed: _toggleSheetSize,
                                    icon: Icon(
                                      _sheetExpanded
                                          ? Icons.keyboard_arrow_down_rounded
                                          : Icons.keyboard_arrow_up_rounded,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_sheetExpanded) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                          child: Row(
                            children: [
                              Text(
                                '$unitNoun (${orderedIdx.length})',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const Spacer(),
                              ActionChip(
                                key: const Key('detail_sheet_sort_toggle'),
                                visualDensity: VisualDensity.compact,
                                avatar: Icon(
                                  _sheetAscending
                                      ? Icons.arrow_upward_rounded
                                      : Icons.arrow_downward_rounded,
                                  size: 15,
                                ),
                                label: Text(_sheetAscending ? 'Asc' : 'Desc'),
                                onPressed: () {
                                  setState(() => _sheetAscending = !_sheetAscending);
                                  _recomputeSheetChapters();
                                },
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                          child: TextField(
                            key: const Key('detail_sheet_search_field'),
                            controller: _sheetSearchCtrl,
                            onChanged: (_) => _recomputeSheetChapters(),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: 'Search or jump $unitNoun...',
                              prefixIcon: const Icon(Icons.search_rounded, size: 18),
                              suffixIcon: _sheetSearchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.close_rounded, size: 16),
                                      onPressed: () {
                                        _sheetSearchCtrl.clear();
                                        _recomputeSheetChapters();
                                      },
                                    )
                                  : null,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                      ],
                    ],
                  ),
                ),
                if (_sheetExpanded && _sheetGridMode)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                    sliver: SliverGrid.builder(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 5,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        childAspectRatio: 1.05,
                      ),
                      itemCount: orderedIdx.length,
                      itemBuilder: (_, i) {
                        final item = widget.chapters[orderedIdx[i]];
                        final isDone = _readUrlSet.contains(item.url) || item.isCompleted;
                        final numVal = ChapterNumberParser.parse(item.title);
                        final label = numVal == null
                            ? '${i + 1}'
                            : (numVal == numVal.roundToDouble()
                                ? '${numVal.toInt()}'
                                : '$numVal');
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => widget.onChapterTap(item),
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: isDone
                                  ? const Color(0xFF10B981).withValues(alpha: 0.2)
                                  : const Color(0xFF181C27),
                              border: Border.all(
                                color: isDone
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
                    ),
                  )
                else if (_sheetExpanded)
                  SliverFixedExtentList(
                    itemExtent: 64,
                    delegate: SliverChildBuilderDelegate(
                      (_, i) {
                        final item = widget.chapters[orderedIdx[i]];
                        final isDone = _readUrlSet.contains(item.url) || item.isCompleted;
                        return ListTile(
                          leading: Icon(
                            isDone
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            size: 18,
                            color: isDone
                                ? const Color(0xFF10B981)
                                : Colors.white38,
                          ),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                          subtitle: item.dateLabel != null && item.dateLabel!.isNotEmpty
                              ? Text(
                                  item.dateLabel!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, color: Colors.white54),
                                )
                              : null,
                          trailing: widget.onToggleComplete != null
                              ? IconButton(
                                  tooltip: isDone ? 'Mark unread' : 'Mark read',
                                  icon: Icon(
                                    isDone ? Icons.done_all_rounded : Icons.done_rounded,
                                    size: 18,
                                    color: isDone
                                        ? const Color(0xFF10B981)
                                        : Colors.white54,
                                  ),
                                  onPressed: () => widget.onToggleComplete!(item),
                                )
                              : null,
                          onTap: () => widget.onChapterTap(item),
                        );
                      },
                      childCount: orderedIdx.length,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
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
