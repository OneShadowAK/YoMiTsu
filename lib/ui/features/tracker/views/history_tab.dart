import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/media_type.dart';
import '../../../../domain/models/reading_history_entry.dart';
import '../../../core/app_theme.dart';
import '../view_models/tracker_view_model.dart';
import 'comic_reader_page.dart';
import 'media_player_page.dart';
import 'novel_reader_page.dart';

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
    MediaType.comic => ComicReaderPage(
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
    MediaType.video =>
      MediaPlayerPage(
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
/// category filter chips, search, delete, and one-tap Continue inside built-in viewers.
class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  final TextEditingController _searchCtrl = TextEditingController();

  static const List<({String label, MediaType? filter})> _chips = [
    (label: 'All', filter: null),
    (label: 'Novels', filter: MediaType.novel),
    (label: 'Comics', filter: MediaType.comic),
    (label: 'Donghua', filter: MediaType.donghua),
    (label: 'Video', filter: MediaType.video),
  ];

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

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final items = vm.history;
    final groups = <String, List<ReadingHistoryEntry>>{};
    for (final entry in items) {
      final bucket = _bucketLabel(entry.lastOpenedAt);
      groups.putIfAbsent(bucket, () => <ReadingHistoryEntry>[]).add(entry);
    }
    const orderedBuckets = ['Today', 'Yesterday', 'Earlier This Week', 'Older'];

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
                child: FilterChip(
                  label: Text(c.label),
                  selected: vm.historyMediaFilter == c.filter,
                  onSelected: (_) => vm.setHistoryMediaFilter(c.filter),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 16),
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
              ...groups[bucket]!.map((entry) => _buildHistoryCard(context, entry)),
              const SizedBox(height: 8),
            ],
      ],
    );
  }

  Widget _buildHistoryCard(BuildContext context, ReadingHistoryEntry entry) {
    final scheme = Theme.of(context).colorScheme;
    final isVideo = entry.mediaType == MediaType.donghua ||
        entry.mediaType == MediaType.anime ||
        entry.mediaType == MediaType.drama ||
        entry.mediaType == MediaType.video;

    void resume() {
      openInBuiltInViewer(
        context: context,
        viewModel: widget.viewModel,
        mediaType: entry.mediaType,
        seriesKey: entry.seriesKey,
        sourceId: entry.sourceId,
        seriesTitle: entry.seriesTitle,
        translatedSeriesTitle: entry.translatedSeriesTitle,
        coverUrl: entry.coverUrl,
        seriesUrl: entry.seriesUrl,
        itemTitle: entry.itemTitle,
        translatedItemTitle: entry.translatedItemTitle,
        itemUrl: entry.itemUrl,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: resume,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: entry.coverUrl != null && entry.coverUrl!.isNotEmpty
                      ? Image.network(
                          entry.coverUrl!,
                          width: 52,
                          height: 76,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _fallbackThumb(entry.mediaType),
                        )
                      : _fallbackThumb(entry.mediaType),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.displaySeriesTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        entry.displayItemTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Row(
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
                          const SizedBox(width: 8),
                          Text(
                            _relativeTime(entry.lastOpenedAt),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          if (entry.progressPercent > 0) ...[
                            const SizedBox(width: 8),
                            Text(
                              '${entry.progressPercent.round()}%',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.completedGreen,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: resume,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isVideo ? Icons.play_arrow : Icons.menu_book,
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          Text(isVideo ? 'Watch' : 'Read'),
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

  Widget _fallbackThumb(MediaType type) {
    final icon = switch (type) {
      MediaType.comic => Icons.auto_stories,
      MediaType.donghua || MediaType.anime || MediaType.drama => Icons.movie,
      MediaType.video => Icons.headphones,
      _ => Icons.menu_book,
    };
    return Container(
      width: 52,
      height: 76,
      color: const Color(0xFF1D243C),
      alignment: Alignment.center,
      child: Icon(icon, color: Colors.white60),
    );
  }
}
