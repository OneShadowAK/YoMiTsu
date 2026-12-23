import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/media_type.dart';
import '../../../../domain/models/novel.dart';
import '../../../core/app_theme.dart';
import '../view_models/tracker_view_model.dart';
import 'series_detail_page.dart';

/// Kotatsu-inspired Library tab featuring a responsive 2:3 poster cover grid,
/// List/Grid toggle, search, category chips, sort dropdown, and Add Series sheet.
class LibraryTab extends StatefulWidget {
  const LibraryTab({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openDetail(Novel novel) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SeriesDetailPage(
          novelId: novel.id,
          viewModel: widget.viewModel,
        ),
      ),
    );
  }

  Future<void> _showAddSeriesSheet() async {
    final urlCtrl = TextEditingController();
    final aliasCtrl = TextEditingController();
    final selectorCtrl = TextEditingController();
    MediaType? mediaOverride;
    String? selectedPreset;
    var urlHint = 'Qidian ID, AsuraScans, MangaDex, AniList, RSS, or any URL';
    var showAdvanced = false;

    const presets = [
      (
        label: 'Qidian',
        hint: 'https://www.qidian.com/book/1042108416/ or 1042108416',
        type: MediaType.novel,
      ),
      (
        label: 'AsuraScans',
        hint: 'https://asuracomic.net/series/<series-slug>',
        type: MediaType.comic,
      ),
      (
        label: 'MangaDex',
        hint: 'https://mangadex.org/title/<uuid>',
        type: MediaType.comic,
      ),
      (
        label: 'AniList',
        hint: 'https://anilist.co/anime/<id> or /manga/<id>',
        type: MediaType.donghua,
      ),
      (
        label: 'RSS / Blog',
        hint: 'https://www.royalroad.com/fiction/<id> or /feed/',
        type: MediaType.novel,
      ),
      (
        label: 'Any Website',
        hint: 'https://example.com/series/my-story',
        type: MediaType.custom,
      ),
    ];

    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              4,
              18,
              MediaQuery.of(context).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Add Series to Library',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: presets.map((preset) {
                        final active = selectedPreset == preset.label;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(preset.label),
                            selected: active,
                            onSelected: (selected) {
                              setSheetState(() {
                                if (selected) {
                                  selectedPreset = preset.label;
                                  urlHint = preset.hint;
                                  mediaOverride = preset.type;
                                } else {
                                  selectedPreset = null;
                                  urlHint =
                                      'Qidian ID, AsuraScans, MangaDex, AniList, RSS, or any URL';
                                  mediaOverride = null;
                                }
                              });
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: urlCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'URL or Qidian Book ID',
                      hintText: urlHint,
                      prefixIcon: const Icon(Icons.link),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: aliasCtrl,
                    decoration: const InputDecoration(
                      labelText: 'English Alias (optional)',
                      prefixIcon: Icon(Icons.translate),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () =>
                          setSheetState(() => showAdvanced = !showAdvanced),
                      icon: Icon(
                        showAdvanced ? Icons.expand_less : Icons.tune,
                        size: 16,
                      ),
                      label: const Text(
                        'Advanced: Category & Custom CSS Selector',
                      ),
                    ),
                  ),
                  if (showAdvanced) ...[
                    TextField(
                      controller: selectorCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Custom CSS Selector (optional)',
                        hintText: '.chapter-list li:first-child a',
                        prefixIcon: Icon(Icons.code),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<MediaType?>(
                      initialValue: mediaOverride,
                      decoration: const InputDecoration(
                        labelText: 'Category Override',
                      ),
                      items: [
                        const DropdownMenuItem<MediaType?>(
                          value: null,
                          child: Text('Auto-detect'),
                        ),
                        ...MediaType.values.map(
                          (m) => DropdownMenuItem<MediaType?>(
                            value: m,
                            child: Text(m.label),
                          ),
                        ),
                      ],
                      onChanged: (v) => setSheetState(() => mediaOverride = v),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => Navigator.pop(context, true),
                    icon: const Icon(Icons.add),
                    label: const Text('Add Series'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    final url = urlCtrl.text.trim();
    final alias = aliasCtrl.text.trim();
    final selector = selectorCtrl.text.trim();
    urlCtrl.dispose();
    aliasCtrl.dispose();
    selectorCtrl.dispose();

    if (submitted != true || url.isEmpty) return;
    final err = await widget.viewModel.addNovel(
      urlOrId: url,
      aliasEn: alias,
      mediaTypeOverride: mediaOverride,
      customSelector: selector,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          err ?? 'Added to Library — fetching metadata & chapters…',
        ),
        backgroundColor: err != null ? AppTheme.errorRose : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final items = vm.novels;

    return RefreshIndicator(
      onRefresh: vm.checkAllActiveNovels,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Search library',
                            prefixIcon: Icon(Icons.search),
                          ),
                          onChanged: vm.setLibrarySearchQuery,
                        ),
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<LibrarySort>(
                        tooltip: 'Sort library',
                        initialValue: vm.librarySort,
                        onSelected: vm.setLibrarySort,
                        icon: const Icon(Icons.sort),
                        itemBuilder: (_) => LibrarySort.values
                            .map(
                              (s) => PopupMenuItem(
                                value: s,
                                child: Text(s.label),
                              ),
                            )
                            .toList(),
                      ),
                      IconButton(
                        tooltip: vm.isGridView ? 'List view' : 'Grid view',
                        onPressed: vm.toggleGridView,
                        icon: Icon(
                          vm.isGridView
                              ? Icons.view_list_outlined
                              : Icons.grid_view_outlined,
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _showAddSeriesSheet,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          label: Text('All (${vm.allNovels.length})'),
                          selected: vm.libraryMediaFilter == null,
                          onSelected: (_) => vm.setLibraryMediaFilter(null),
                        ),
                        const SizedBox(width: 6),
                        ...MediaType.values.map((m) {
                          final count = vm.allNovels
                              .where((n) => n.mediaType == m)
                              .length;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: FilterChip(
                              label: Text('${m.pluralLabel} ($count)'),
                              selected: vm.libraryMediaFilter == m,
                              onSelected: (_) => vm.setLibraryMediaFilter(
                                vm.libraryMediaFilter == m ? null : m,
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ),
          if (items.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.collections_bookmark_outlined, size: 48),
                      const SizedBox(height: 12),
                      Text(
                        vm.allNovels.isEmpty
                            ? 'Your Library is empty. Tap Add or explore the Sources tab.'
                            : 'No series match the current filter.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _showAddSeriesSheet,
                        icon: const Icon(Icons.add),
                        label: const Text('Add Series'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (vm.isGridView)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              sliver: SliverLayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.crossAxisExtent;
                  final cols = width >= 1200
                      ? 6
                      : width >= 960
                          ? 5
                          : width >= 700
                              ? 4
                              : width >= 500
                                  ? 3
                                  : 2;
                  return SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      childAspectRatio: 0.66, // 2:3 Kotatsu poster grid
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, idx) => _PosterCard(
                      novel: items[idx],
                      onTap: () => _openDetail(items[idx]),
                    ),
                  );
                },
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              sliver: SliverList.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, idx) => _ListRowCard(
                  novel: items[idx],
                  isChecking: vm.isNovelChecking(items[idx].id),
                  onTap: () => _openDetail(items[idx]),
                  onCheck: () => vm.checkSingleNovel(items[idx].id),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PosterCard extends StatelessWidget {
  const _PosterCard({required this.novel, required this.onTap});

  final Novel novel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF312E81), Color(0xFF141829)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        novel.displayName.characters.first,
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 42,
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Hero(
              tag: 'cover_${novel.id}',
              child: novel.coverUrl != null && novel.coverUrl!.isNotEmpty
                  ? Image.network(
                      novel.coverUrl!,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => fallback,
                    )
                  : fallback,
            ),
            // Subtle bottom dark gradient overlay
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.45, 1.0],
                  colors: [
                    Colors.black.withValues(alpha: 0.28),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.9),
                  ],
                ),
              ),
            ),
            // Top-left source badge
            Positioned(
              left: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.68),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.white24),
                ),
                child: Text(
                  novel.platformBadge,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            // Top-right glowing pending count badge (or error dot)
            if (novel.pendingCount > 0)
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.amberGlow,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.amberGlow.withValues(alpha: 0.65),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: Text(
                    '${novel.pendingCount}',
                    style: const TextStyle(
                      color: Color(0xFF141829),
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              )
            else if (novel.hasError)
              const Positioned(
                right: 8,
                top: 8,
                child: Icon(Icons.error, color: AppTheme.errorRose, size: 20),
              ),
            // Bottom title & latest chapter subtitle
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    novel.displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    novel.latestChapterTitle ?? 'Tap to check updates',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ListRowCard extends StatelessWidget {
  const _ListRowCard({
    required this.novel,
    required this.isChecking,
    required this.onTap,
    required this.onCheck,
  });

  final Novel novel;
  final bool isChecking;
  final VoidCallback onTap;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        onTap: onTap,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: novel.coverUrl != null && novel.coverUrl!.isNotEmpty
              ? Image.network(
                  novel.coverUrl!,
                  width: 46,
                  height: 68,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 46,
                    height: 68,
                    color: const Color(0xFF1F2744),
                    child: const Icon(Icons.menu_book),
                  ),
                )
              : Container(
                  width: 46,
                  height: 68,
                  color: const Color(0xFF1F2744),
                  child: const Icon(Icons.menu_book),
                ),
        ),
        title: Text(
          novel.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${novel.platformBadge} • ${novel.mediaType.label}',
              style: TextStyle(fontSize: 11, color: scheme.primary),
            ),
            Text(
              novel.latestChapterTitle ?? 'Not checked yet',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (novel.pendingCount > 0)
              Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.amberGlow,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${novel.pendingCount}',
                  style: const TextStyle(
                    color: Color(0xFF141829),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            IconButton(
              tooltip: 'Check now',
              onPressed: isChecking ? null : onCheck,
              icon: isChecking
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
          ],
        ),
      ),
    );
  }
}
