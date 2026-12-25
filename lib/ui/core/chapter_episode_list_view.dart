import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/media_type.dart';
import 'app_theme.dart';
import 'chapter_number_parser.dart';
import 'referer_network_image.dart';

enum ChapterViewMode {
  list('List', Icons.view_list_outlined),
  grid('Grid', Icons.grid_view_outlined),
  icon('Icon', Icons.photo_library_outlined);

  const ChapterViewMode(this.label, this.iconData);
  final String label;
  final IconData iconData;
}

class UniversalChapterItem {
  const UniversalChapterItem({
    required this.title,
    required this.url,
    this.subtitle,
    this.dateLabel,
    this.thumbnailUrl,
    this.chapterId,
    this.isCompleted = false,
    this.progressPercent = 0,
    this.shortNumber,
  });

  final String title;
  final String url;
  final String? subtitle;
  final String? dateLabel;
  final String? thumbnailUrl;
  final String? chapterId;
  final bool isCompleted;
  final double progressPercent;
  final String? shortNumber;

  String get badgeLabel {
    if (shortNumber != null && shortNumber!.isNotEmpty) return shortNumber!;
    final m = RegExp(r'(?:ch(?:apter)?|ep(?:isode)?)\s*\.?\s*(\d+(?:\.\d+)?)', caseSensitive: false)
        .firstMatch(title);
    if (m != null) {
      final isEp = title.toLowerCase().contains('ep');
      return '${isEp ? 'Ep.' : 'Ch.'} ${m.group(1)}';
    }
    return title.length <= 10 ? title : '${title.substring(0, 8)}…';
  }
}

/// Reusable Chapter & Episode Toolbar + View (`Ascending` / `Descending` +
/// `List` | `Grid` | `Icon` modes) shared across Comic, Novel, Donghua, Anime,
/// and Drama detail pages. Persists sort order and layout mode in `SharedPreferences`.
class ChapterEpisodeListView extends StatefulWidget {
  const ChapterEpisodeListView({
    super.key,
    required this.items,
    required this.mediaType,
    required this.onItemTap,
    this.fallbackCoverUrl,
    this.sourceUrl,
    this.onToggleComplete,
    this.showSearch = true,
    this.headerLabel,
    this.prefKeyPrefix = 'chapter_list',
    this.shrinkWrap = true,
    this.physics,
  });

  final List<UniversalChapterItem> items;
  final MediaType mediaType;
  final String? fallbackCoverUrl;
  final String? sourceUrl;
  final void Function(UniversalChapterItem item) onItemTap;
  final void Function(UniversalChapterItem item)? onToggleComplete;
  final bool showSearch;
  final String? headerLabel;
  final String prefKeyPrefix;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  @override
  State<ChapterEpisodeListView> createState() => _ChapterEpisodeListViewState();
}

class _ChapterEpisodeListViewState extends State<ChapterEpisodeListView> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _ascending = false;
  ChapterViewMode _viewMode = ChapterViewMode.list;

  String get _sortPrefKey => '${widget.prefKeyPrefix}_asc';
  String get _modePrefKey => '${widget.prefKeyPrefix}_mode';

  @override
  void initState() {
    super.initState();
    unawaited(_restorePrefs());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _restorePrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final asc = prefs.getBool(_sortPrefKey);
      final modeName = prefs.getString(_modePrefKey);
      if (!mounted) return;
      setState(() {
        if (asc != null) _ascending = asc;
        if (modeName != null) {
          final m = ChapterViewMode.values.where((v) => v.name == modeName);
          if (m.isNotEmpty) _viewMode = m.first;
        }
      });
    } catch (_) {}
  }

  Future<void> _setAscending(bool asc) async {
    setState(() => _ascending = asc);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_sortPrefKey, asc);
    } catch (_) {}
  }

  Future<void> _setViewMode(ChapterViewMode mode) async {
    setState(() => _viewMode = mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_modePrefKey, mode.name);
    } catch (_) {}
  }

  bool get _isVideo =>
      widget.mediaType == MediaType.donghua ||
      widget.mediaType == MediaType.anime ||
      widget.mediaType == MediaType.drama ||
      widget.mediaType == MediaType.video;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final q = _searchCtrl.text.trim().toLowerCase();
    var filtered = q.isEmpty
        ? List<UniversalChapterItem>.of(widget.items)
        : widget.items
            .where(
              (c) =>
                  c.title.toLowerCase().contains(q) ||
                  (c.subtitle?.toLowerCase().contains(q) ?? false),
            )
            .toList();
    // Strict numeric sorting (Ch. 10.5 -> 10.5, Episode 04 -> 4.0; never scrambled!)
    filtered = ChapterNumberParser.sortStrictly(
      filtered,
      titleOf: (c) => c.title,
      ascending: _ascending,
    );

    final noun = _isVideo ? 'Episodes' : 'Chapters';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Toolbar: Title + Asc/Desc Toggle + List/Grid/Icon Switcher
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              widget.headerLabel ?? '$noun (${filtered.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(
                    _ascending ? Icons.arrow_upward : Icons.arrow_downward,
                    size: 15,
                  ),
                  label: Text(
                    _ascending ? 'Asc' : 'Desc',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  onPressed: () => _setAscending(!_ascending),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: ChapterViewMode.values.map((m) {
                      final active = m == _viewMode;
                      return Tooltip(
                        message: m.label,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => _setViewMode(m),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: active ? scheme.primary : Colors.transparent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Icon(
                              m.iconData,
                              size: 16,
                              color: active
                                  ? scheme.onPrimary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ],
        ),
        if (widget.showSearch) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              labelText: 'Filter $noun',
              prefixIcon: const Icon(Icons.filter_list),
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
        const SizedBox(height: 10),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text(
                'No ${_isVideo ? 'episodes' : 'chapters'} available yet.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              if (_viewMode == ChapterViewMode.grid) {
                final cols = constraints.maxWidth >= 900
                    ? 8
                    : (constraints.maxWidth >= 600 ? 6 : 4);
                return GridView.builder(
                  shrinkWrap: widget.shrinkWrap,
                  physics: widget.physics ?? const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    childAspectRatio: 1.9,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final item = filtered[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => widget.onItemTap(item),
                      child: Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: item.isCompleted
                              ? AppTheme.completedGreen.withValues(alpha: 0.14)
                              : scheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: item.isCompleted
                                ? AppTheme.completedGreen.withValues(alpha: 0.5)
                                : scheme.outlineVariant.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          item.badgeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: item.isCompleted
                                ? AppTheme.completedGreen
                                : scheme.onSurface,
                          ),
                        ),
                      ),
                    );
                  },
                );
              }

              if (_viewMode == ChapterViewMode.icon) {
                final cols = constraints.maxWidth >= 900
                    ? 4
                    : (constraints.maxWidth >= 600 ? 3 : 2);
                return GridView.builder(
                  shrinkWrap: widget.shrinkWrap,
                  physics: widget.physics ?? const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    childAspectRatio: 1.25,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final item = filtered[i];
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Material(
                        color: scheme.surfaceContainerHigh,
                        child: InkWell(
                          onTap: () => widget.onItemTap(item),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    RefererAwareNetworkImage(
                                      url: item.thumbnailUrl ?? widget.fallbackCoverUrl,
                                      title: item.title,
                                      mediaType: widget.mediaType,
                                      sourceUrl: widget.sourceUrl ?? item.url,
                                      fit: BoxFit.cover,
                                    ),
                                    Positioned(
                                      top: 6,
                                      left: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.75),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          item.badgeLabel,
                                          style: const TextStyle(
                                            color: AppTheme.amberGlow,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                    if (item.dateLabel != null &&
                                        item.dateLabel!.isNotEmpty)
                                      Text(
                                        item.dateLabel!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              }

              // Default List Mode (tuned itemExtent for zero-lag 2,000+ chapter lists)
              return ListView.builder(
                shrinkWrap: widget.shrinkWrap,
                physics: widget.physics ?? const NeverScrollableScrollPhysics(),
                itemExtent: 64,
                itemCount: filtered.length,
                itemBuilder: (_, i) {
                  final item = filtered[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Card(
                    margin: EdgeInsets.zero,
                    color: item.isCompleted
                        ? AppTheme.completedGreen.withValues(alpha: 0.08)
                        : null,
                    child: ListTile(
                      dense: true,
                      leading: Icon(
                        item.isCompleted
                            ? Icons.check_circle
                            : (_isVideo
                                ? Icons.play_circle_outline
                                : Icons.article_outlined),
                        color: item.isCompleted
                            ? AppTheme.completedGreen
                            : scheme.primary,
                      ),
                      title: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: (item.subtitle != null || item.dateLabel != null)
                          ? Text(
                              [
                                if (item.subtitle != null &&
                                    item.subtitle!.isNotEmpty)
                                  item.subtitle!,
                                if (item.dateLabel != null &&
                                    item.dateLabel!.isNotEmpty)
                                  item.dateLabel!,
                              ].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5),
                            )
                          : null,
                      trailing: widget.onToggleComplete != null
                          ? IconButton(
                              tooltip: item.isCompleted
                                  ? 'Mark unread/unwatched'
                                  : 'Mark completed',
                              onPressed: () => widget.onToggleComplete!(item),
                              icon: Icon(
                                item.isCompleted
                                    ? Icons.undo
                                    : Icons.done_outlined,
                                size: 18,
                              ),
                            )
                          : const Icon(Icons.chevron_right, size: 18),
                      onTap: () => widget.onItemTap(item),
                    ),
                    ),
                  );
                },
              );
            },
          ),
      ],
    );
  }
}
