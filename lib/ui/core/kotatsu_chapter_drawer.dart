import 'package:material_ui/material_ui.dart';

import '../../core/widgets/illustrated_pill.dart';

enum ChapterSheetFilter { all, unread, downloaded, bookmarked }

class KotatsuChapterEntry {
  const KotatsuChapterEntry({
    required this.title,
    required this.url,
    this.chapterId,
    this.isRead = false,
    this.isDownloaded = false,
    this.isBookmarked = false,
  });

  final String title;
  final String url;
  final String? chapterId;
  final bool isRead;
  final bool isDownloaded;
  final bool isBookmarked;
}

/// Sleek Kotatsu-style bottom dropdown bar: `[ < Prev | Ch. X / Total ▼ | Next > ]`
/// opening a searchable, filterable (`All`, `Unread`, `Downloaded`, `Bookmarked`),
/// `Asc`/`Desc` sortable slide-up chapter/episode sheet.
class KotatsuChapterBottomBar extends StatelessWidget {
  const KotatsuChapterBottomBar({
    super.key,
    required this.entries,
    required this.currentIndex,
    required this.labelPrefix,
    required this.onSelect,
    this.onDownload,
    this.onToggleBookmark,
    this.accentColor = const Color(0xFF00E5FF),
  });

  final List<KotatsuChapterEntry> entries;
  final int currentIndex;
  final String labelPrefix; // 'Ch.' or 'Ep.'
  final ValueChanged<KotatsuChapterEntry> onSelect;
  final ValueChanged<KotatsuChapterEntry>? onDownload;
  final ValueChanged<KotatsuChapterEntry>? onToggleBookmark;
  final Color accentColor;

  void _openSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _KotatsuChapterDrawerSheet(
        entries: entries,
        currentIndex: currentIndex,
        labelPrefix: labelPrefix,
        accentColor: accentColor,
        onSelect: (e) {
          Navigator.pop(context);
          onSelect(e);
        },
        onDownload: onDownload,
        onToggleBookmark: onToggleBookmark,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = entries.length;
    final safeIdx = total > 0 ? currentIndex.clamp(0, total - 1) : 0;
    final canPrev = total > 0 && safeIdx > 0;
    final canNext = total > 0 && safeIdx + 1 < total;

    return Container(
      key: const Key('kotatsu_chapter_bottom_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xEE101420),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Previous $labelPrefix',
            visualDensity: VisualDensity.compact,
            onPressed: canPrev ? () => onSelect(entries[safeIdx - 1]) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: total > 0 ? () => _openSheet(context) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        total > 0
                            ? '$labelPrefix ${safeIdx + 1} / $total'
                            : 'No $labelPrefix yet',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.arrow_drop_down_rounded, color: accentColor),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next $labelPrefix',
            visualDensity: VisualDensity.compact,
            onPressed: canNext ? () => onSelect(entries[safeIdx + 1]) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class _KotatsuChapterDrawerSheet extends StatefulWidget {
  const _KotatsuChapterDrawerSheet({
    required this.entries,
    required this.currentIndex,
    required this.labelPrefix,
    required this.accentColor,
    required this.onSelect,
    this.onDownload,
    this.onToggleBookmark,
  });

  final List<KotatsuChapterEntry> entries;
  final int currentIndex;
  final String labelPrefix;
  final Color accentColor;
  final ValueChanged<KotatsuChapterEntry> onSelect;
  final ValueChanged<KotatsuChapterEntry>? onDownload;
  final ValueChanged<KotatsuChapterEntry>? onToggleBookmark;

  @override
  State<_KotatsuChapterDrawerSheet> createState() =>
      _KotatsuChapterDrawerSheetState();
}

class _KotatsuChapterDrawerSheetState
    extends State<_KotatsuChapterDrawerSheet> {
  final _searchCtrl = TextEditingController();
  ChapterSheetFilter _filter = ChapterSheetFilter.all;
  bool _descending = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = widget.entries.where((e) {
      if (q.isNotEmpty && !e.title.toLowerCase().contains(q)) return false;
      return switch (_filter) {
        ChapterSheetFilter.all => true,
        ChapterSheetFilter.unread => !e.isRead,
        ChapterSheetFilter.downloaded => e.isDownloaded,
        ChapterSheetFilter.bookmarked => e.isBookmarked,
      };
    }).toList();
    final ordered = _descending ? filtered.reversed.toList() : filtered;

    final scheme = Theme.of(context).colorScheme;
    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.11,
      maxChildSize: 0.92,
      snap: true,
      snapSizes: const [0.11, 0.55, 0.92],
      expand: false,
      builder: (_, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(
            top: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white30,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${widget.labelPrefix} List (${ordered.length}/${widget.entries.length})',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                ActionChip(
                  avatar: Icon(
                    _descending
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    size: 16,
                  ),
                  label: Text(_descending ? 'Desc' : 'Asc'),
                  onPressed: () => setState(() => _descending = !_descending),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search ${widget.labelPrefix}...',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final f in ChapterSheetFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: IllustratedPill(
                      label: f.name[0].toUpperCase() + f.name.substring(1),
                      selected: _filter == f,
                      compact: true,
                      onTap: () => setState(() => _filter = f),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 16),
              Expanded(
                child: ListView.builder(
                  controller: scrollCtrl,
                  itemCount: ordered.length,
                  itemExtent: 64,
                  itemBuilder: (_, idx) {
                final item = ordered[idx];
                final isCurrent =
                    widget.entries.indexWhere((e) => e.url == item.url) ==
                        widget.currentIndex;
                return ListTile(
                  selected: isCurrent,
                  selectedTileColor:
                      widget.accentColor.withValues(alpha: 0.14),
                  leading: Icon(
                    item.isRead
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: isCurrent
                        ? widget.accentColor
                        : (item.isRead ? Colors.white54 : Colors.white38),
                  ),
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight:
                          isCurrent ? FontWeight.w800 : FontWeight.w500,
                      color: item.isRead && !isCurrent
                          ? Colors.white60
                          : Colors.white,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.onToggleBookmark != null)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            item.isBookmarked
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_border_rounded,
                            size: 18,
                            color: item.isBookmarked
                                ? const Color(0xFFFFB300)
                                : Colors.white54,
                          ),
                          onPressed: () => widget.onToggleBookmark!(item),
                        ),
                      if (widget.onDownload != null)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            item.isDownloaded
                                ? Icons.offline_pin_rounded
                                : Icons.download_rounded,
                            size: 18,
                            color: item.isDownloaded
                                ? const Color(0xFF10B981)
                                : Colors.white70,
                          ),
                          onPressed: () => widget.onDownload!(item),
                        ),
                    ],
                  ),
                  onTap: () => widget.onSelect(item),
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
