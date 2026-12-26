import 'package:material_ui/material_ui.dart';

import '../../domain/models/media_type.dart';
import '../../domain/models/novel.dart';
import '../../ui/core/referer_network_image.dart';
import '../../ui/core/yomitsu_toast.dart';
import '../../ui/features/tracker/view_models/tracker_view_model.dart';
import '../../ui/features/tracker/views/history_tab.dart';
import '../../ui/features/tracker/views/series_detail_page.dart';

/// Main Panel **Updates** feed aggregating newly published chapters & episodes
/// across every tracked series (`Novel`, `Comic`, `Anime`, `Donghua`, `Drama`, `Qidian`),
/// including an **Add / Inspect Qidian URL** bar and pre-seeded tracking for
/// *The Primordial Law* (`1042108416`) & *Night Without Borders* (`1040765595`).
class UpdatesPage extends StatefulWidget {
  const UpdatesPage({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<UpdatesPage> {
  final _qidianUrlCtrl = TextEditingController();
  MediaType? _filter;
  bool _refreshing = false;
  bool _addingQidian = false;

  static const _filters = <({String label, MediaType? type})>[
    (label: 'All', type: null),
    (label: 'Novels', type: MediaType.novel),
    (label: 'Comics', type: MediaType.comic),
    (label: 'Donghua', type: MediaType.donghua),
    (label: 'Anime', type: MediaType.anime),
    (label: 'Drama', type: MediaType.drama),
  ];

  @override
  void dispose() {
    _qidianUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshAll() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await widget.viewModel.checkAllActiveNovels();
      if (mounted) {
        YoMiTsuToast.show(context, 'Checked tracked series for new releases.');
      }
    } catch (e) {
      if (mounted) YoMiTsuToast.show(context, 'Update check failed: $e');
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _inspectQidian() async {
    final raw = _qidianUrlCtrl.text.trim();
    if (raw.isEmpty) {
      YoMiTsuToast.show(context, 'Paste a Qidian URL or numeric Book ID.');
      return;
    }
    setState(() => _addingQidian = true);
    try {
      final err = await widget.viewModel.addNovel(urlOrId: raw);
      if (!mounted) return;
      if (err == null) {
        _qidianUrlCtrl.clear();
        YoMiTsuToast.show(context, 'Added to tracking & checking live chapters!');
      } else {
        YoMiTsuToast.show(context, err);
      }
    } catch (e) {
      if (mounted) YoMiTsuToast.show(context, 'Qidian inspect failed: $e');
    } finally {
      if (mounted) setState(() => _addingQidian = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final novelsById = <int, Novel>{
          for (final n in widget.viewModel.novels) n.id: n,
        };
        final trackedQidian = widget.viewModel.novels
            .where((n) =>
                n.providerType.name == 'qidian' ||
                n.bookId == '1042108416' ||
                n.bookId == '1040765595')
            .toList();

        final items = widget.viewModel.releases.where((r) {
          if (_filter == null) return true;
          final n = novelsById[r.novelId];
          return n?.mediaType == _filter;
        }).toList();

        return RefreshIndicator(
          onRefresh: _refreshAll,
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 24),
            children: [
              // Add / Inspect Qidian URL Bar
              Container(
                padding: const EdgeInsetsDirectional.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF141824),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFE8C068).withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.auto_stories_rounded,
                            size: 18, color: Color(0xFFE8C068)),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Add / Inspect Qidian URL',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh All Tracked',
                          visualDensity: VisualDensity.compact,
                          onPressed: _refreshing ? null : _refreshAll,
                          icon: _refreshing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.refresh_rounded, size: 19),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('updates_qidian_url_field'),
                            controller: _qidianUrlCtrl,
                            onSubmitted: (_) => _inspectQidian(),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: 'https://m.qidian.com/book/1042108416/',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          key: const Key('updates_qidian_inspect_btn'),
                          onPressed: _addingQidian ? null : _inspectQidian,
                          child: Text(_addingQidian ? '...' : 'Inspect'),
                        ),
                      ],
                    ),
                    if (trackedQidian.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: trackedQidian
                            .map(
                              (n) => ActionChip(
                                avatar: const Icon(Icons.notifications_active_rounded,
                                    size: 14, color: Color(0xFFE8C068)),
                                label: Text(
                                  n.displayName,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => SeriesDetailPage(
                                      novelId: n.id,
                                      viewModel: widget.viewModel,
                                    ),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Category filter pills
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _filters
                      .map(
                        (f) => Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            label: Text(f.label),
                            selected: _filter == f.type,
                            onSelected: (_) => setState(() => _filter = f.type),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 12),

              if (items.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF121622),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.new_releases_outlined,
                          size: 40, color: Colors.white38),
                      const SizedBox(height: 10),
                      const Text(
                        'No matching release updates yet.\nPull down to refresh tracked novels, comics, donghua & dramas.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 12.5),
                      ),
                    ],
                  ),
                )
              else
                ...items.map((r) {
                  final novel = novelsById[r.novelId];
                  final isUnread = r.status.name != 'completed';
                  return Container(
                    margin: const EdgeInsetsDirectional.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141824),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isUnread
                            ? const Color(0xFF00E5FF).withValues(alpha: 0.35)
                            : Colors.white10,
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 12, vertical: 6),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 44,
                          height: 60,
                          child: RefererAwareNetworkImage(
                            url: novel?.coverUrl,
                            sourceUrl: novel?.sourceUrl,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      title: Row(
                        children: [
                          if (isUnread)
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsetsDirectional.only(end: 6),
                              decoration: const BoxDecoration(
                                color: Color(0xFF00E5FF),
                                shape: BoxShape.circle,
                              ),
                            ),
                          Expanded(
                            child: Text(
                              novel?.displayName ?? 'Series',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        '${r.bestChapterTitle}\n${novel?.platformBadge ?? 'Tracked'} • ${r.detectedAt.split('T').first}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: Colors.white70),
                      ),
                      isThreeLine: true,
                      onTap: () {
                        if (novel == null) return;
                        openInBuiltInViewer(
                          context: context,
                          viewModel: widget.viewModel,
                          mediaType: novel.mediaType,
                          seriesKey: novel.bookId,
                          sourceId: novel.providerType.name,
                          seriesTitle: novel.displayName,
                          coverUrl: novel.coverUrl,
                          seriesUrl: novel.sourceUrl,
                          itemTitle: r.bestChapterTitle,
                          itemUrl: r.targetUrl,
                          chapterId: r.chapterId,
                        );
                      },
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}
