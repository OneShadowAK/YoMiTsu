import 'package:material_ui/material_ui.dart';

import '../../core/security/security_gatekeeper.dart';
import '../../domain/models/media_type.dart';
import '../../ui/core/cover_image.dart';
import '../../ui/features/tracker/view_models/tracker_view_model.dart';
import '../../ui/features/tracker/views/comic_reader_page.dart';
import '../../ui/features/tracker/views/episode_player_page.dart';
import '../../ui/features/tracker/views/novel_reader_page.dart';
import 'global_bookmarks_store.dart';

/// Unified Global Bookmarks screen with world tabs, custom folders, search,
/// and 1-tap jump directly into the saved chapter or episode.
class GlobalBookmarksPage extends StatefulWidget {
  const GlobalBookmarksPage({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<GlobalBookmarksPage> createState() => _GlobalBookmarksPageState();
}

class _GlobalBookmarksPageState extends State<GlobalBookmarksPage> {
  static const _tabs = [
    ('all', 'All'),
    ('yomitsu_one_novel', 'One Novel'),
    ('novel', 'Novel'),
    ('comic', 'Comic'),
    ('anime', 'Anime'),
    ('donghua', 'Donghua'),
    ('drama', 'Drama'),
  ];

  final _searchCtrl = TextEditingController();
  String _worldTab = 'all';
  String _folderFilter = 'All Folders';

  @override
  void initState() {
    super.initState();
    GlobalBookmarksStore.instance.ensureLoaded();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openBookmark(BookmarkItem b) {
    if (b.mediaType == MediaType.comic || b.mediaType == MediaType.hentaiReading) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ComicReaderPage(
            viewModel: widget.viewModel,
            seriesKey: b.seriesKey,
            sourceId: b.sourceId,
            seriesTitle: b.seriesTitle,
            coverUrl: b.coverUrl,
            seriesUrl: b.seriesUrl,
            initialTitle: b.itemTitle,
            initialUrl: b.itemUrl,
          ),
        ),
      );
    } else if (b.mediaType == MediaType.novel) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => NovelReaderPage(
            viewModel: widget.viewModel,
            seriesKey: b.seriesKey,
            sourceId: b.sourceId,
            seriesTitle: b.seriesTitle,
            coverUrl: b.coverUrl,
            seriesUrl: b.seriesUrl,
            initialTitle: b.itemTitle,
            initialUrl: b.itemUrl,
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => EpisodePlayerPage(
            viewModel: widget.viewModel,
            seriesKey: b.seriesKey,
            sourceId: b.sourceId,
            mediaType: b.mediaType,
            seriesTitle: b.seriesTitle,
            coverUrl: b.coverUrl,
            seriesUrl: b.seriesUrl,
            initialTitle: b.itemTitle,
            initialUrl: b.itemUrl,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        GlobalBookmarksStore.instance,
        SecurityGatekeeper.instance,
      ]),
      builder: (context, _) {
        final store = GlobalBookmarksStore.instance;
        final hide18 = SecurityGatekeeper.instance.hide18Content;
        final q = _searchCtrl.text.trim().toLowerCase();
        final folders = ['All Folders', ...store.folders];

        final filtered = store.byWorld(_worldTab).where((b) {
          if (hide18 && b.mediaType.isAdult) return false;
          if (_folderFilter != 'All Folders' && b.folder != _folderFilter) {
            return false;
          }
          if (q.isEmpty) return true;
          return b.seriesTitle.toLowerCase().contains(q) ||
              b.itemTitle.toLowerCase().contains(q) ||
              b.folder.toLowerCase().contains(q);
        }).toList();

        return Scaffold(
          appBar: AppBar(
            title: Text(
              'Global Bookmarks (${filtered.length})',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          body: Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Row(
                  children: [
                    for (final t in _tabs)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(t.$2, style: const TextStyle(fontSize: 12)),
                          selected: _worldTab == t.$1,
                          onSelected: (_) => setState(() => _worldTab = t.$1),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Search bookmarks...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: folders.contains(_folderFilter)
                          ? _folderFilter
                          : 'All Folders',
                      items: folders
                          .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _folderFilter = v ?? 'All Folders'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'No bookmarks saved here yet.\nTap the bookmark icon inside any Novel, Comic, or Video reader to save your exact spot.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: filtered.length,
                        itemBuilder: (_, idx) {
                          final b = filtered[idx];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: SizedBox(
                                width: 44,
                                height: 60,
                                child: CoverNetworkImage(
                                  url: b.coverUrl,
                                  title: b.seriesTitle,
                                  mediaType: b.mediaType,
                                  sourceUrl: b.seriesUrl,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              title: Text(
                                b.seriesTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              subtitle: Text(
                                '${b.itemTitle} • ${b.folder}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: IconButton(
                                tooltip: 'Remove bookmark',
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () => store.removeById(b.id),
                              ),
                              onTap: () => _openBookmark(b),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
