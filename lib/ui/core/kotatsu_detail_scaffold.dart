import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../domain/models/media_type.dart';
import 'app_theme.dart';
import 'chapter_episode_list_view.dart';
import 'referer_network_image.dart';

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
  final GlobalKey _chaptersKey = GlobalKey();
  bool _descExpanded = false;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToChapters() {
    final ctx = _chaptersKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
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
                                        onTap: widget.onTrackToggle,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 7,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                widget.isTracked
                                                    ? Icons.favorite
                                                    : Icons.favorite_border,
                                                size: 16,
                                                color: widget.isTracked
                                                    ? scheme.primary
                                                    : Colors.white,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                widget.isTracked
                                                    ? 'In Library'
                                                    : 'Favourite this',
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
                                    Container(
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
                                            widget.rating.toStringAsFixed(1),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton.filledTonal(
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints.tightFor(
                                        width: 30,
                                        height: 30,
                                      ),
                                      padding: EdgeInsets.zero,
                                      tooltip: 'Jump to $unitNoun',
                                      onPressed: _scrollToChapters,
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
                              : 'Pending check',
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
                  const SizedBox(height: 22),
                  // Embedded Chapter/Episode Toolbar + List
                  Container(
                    key: _chaptersKey,
                    child: ChapterEpisodeListView(
                      items: widget.chapters,
                      mediaType: widget.mediaType,
                      fallbackCoverUrl: widget.coverUrl,
                      sourceUrl: widget.sourceUrl,
                      onItemTap: widget.onChapterTap,
                      onToggleComplete: widget.onToggleComplete,
                      prefKeyPrefix: widget.prefKeyPrefix,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      // Docked Bottom Bar matching Screenshot #1 (`List | Grid | Bookmark | Continue · <next>`)
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1D26),
            border: Border(
              top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
            ),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Jump to $unitNoun',
                onPressed: _scrollToChapters,
                icon: const Icon(Icons.list_alt_outlined),
              ),
              IconButton(
                tooltip: 'Chapter grid',
                onPressed: _scrollToChapters,
                icon: const Icon(Icons.grid_view_outlined),
              ),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                  shape: const StadiumBorder(),
                ),
                onPressed: widget.chapters.isNotEmpty ? widget.onPrimaryCta : null,
                child: Text(
                  widget.primaryCtaLabel,
                  style: const TextStyle(fontWeight: FontWeight.w800),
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
