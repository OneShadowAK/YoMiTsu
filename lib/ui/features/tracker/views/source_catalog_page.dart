import 'package:material_ui/material_ui.dart';

import '../../../../data/services/catalogs/catalog_service.dart';
import '../../../../data/services/catalogs/source_registry.dart';
import '../../../../domain/models/scrape_result.dart';
import '../../../core/app_theme.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';
import 'in_app_webview_page.dart';

/// Kotatsu / QuickNovel-style in-app source catalog browser featuring
/// Popular / Latest tabs, live search, genre filter chips, poster grid,
/// In-App WebView fallback, `+ Track in Library`, and `Read / Watch Now`.
class SourceCatalogPage extends StatefulWidget {
  const SourceCatalogPage({
    super.key,
    required this.source,
    required this.viewModel,
  });

  final SourceDefinition source;
  final TrackerViewModel viewModel;

  @override
  State<SourceCatalogPage> createState() => _SourceCatalogPageState();
}

class _SourceCatalogPageState extends State<SourceCatalogPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  CatalogSort _sort = CatalogSort.popular;
  String _selectedGenre = 'All';
  List<CatalogEntry> _entries = const [];
  bool _loading = true;
  bool _challengeDetected = false;
  String? _error;

  static const List<String> _genres = [
    'All',
    'Action',
    'Fantasy',
    'Cultivation',
    'Romance',
    'Sci-Fi',
    'Mystery',
  ];

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    setState(() {
      _loading = true;
      _error = null;
      _challengeDetected = false;
    });
    final res = await widget.viewModel.fetchCatalog(
      source: widget.source,
      query: _searchCtrl.text.trim(),
      sort: _sort,
      genre: _selectedGenre == 'All' ? null : _selectedGenre,
    );
    if (!mounted) return;
    setState(() {
      _entries = res.entries;
      _challengeDetected = res.challengeDetected;
      _error = res.errorMessage;
      _loading = false;
    });
  }

  void _openWebViewFallback({String? overrideUrl}) {
    final q = Uri.encodeQueryComponent(_searchCtrl.text.trim());
    final template = widget.source.searchUrlTemplate;
    final url = overrideUrl ??
        ((template != null && q.isNotEmpty)
            ? template.replaceAll('{q}', q)
            : widget.source.browseUrl);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InAppWebViewPage(
          initialUrl: url,
          title: widget.source.name,
          mediaType: widget.source.mediaType,
          viewModel: widget.viewModel,
        ),
      ),
    );
  }

  Future<void> _showQuickAddDialog() async {
    final urlCtrl = TextEditingController();
    final aliasCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Quick Add • ${widget.source.bannerTitle}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: urlCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Series URL or ID',
                hintText: widget.source.exampleHint,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: aliasCtrl,
              decoration: const InputDecoration(
                labelText: 'English Alias (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    final url = urlCtrl.text.trim();
    final alias = aliasCtrl.text.trim();
    urlCtrl.dispose();
    aliasCtrl.dispose();
    if (ok != true || url.isEmpty) return;

    final err = await widget.viewModel.addNovel(
      urlOrId: url,
      aliasEn: alias,
      mediaTypeOverride: widget.source.mediaType,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err ?? 'Added to Library!'),
        backgroundColor: err != null ? AppTheme.errorRose : null,
      ),
    );
  }

  void _openEntryActions(CatalogEntry entry) {
    final tracked = widget.viewModel.isCanonicalIdTracked(entry.canonicalId);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: entry.coverUrl != null && entry.coverUrl!.isNotEmpty
                      ? Image.network(
                          entry.coverUrl!,
                          width: 72,
                          height: 108,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _posterFallback(entry.title, 72, 108),
                        )
                      : _posterFallback(entry.title, 72, 108),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        entry.subtitle ?? entry.siteName,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: tracked
                      ? null
                      : () async {
                          final err = await widget.viewModel.addNovel(
                            urlOrId: entry.urlOrId,
                            mediaTypeOverride: entry.mediaType,
                          );
                          if (!context.mounted) return;
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(err ?? 'Added "${entry.title}" to Library!')),
                          );
                        },
                  icon: Icon(tracked ? Icons.check : Icons.bookmark_add_outlined),
                  label: Text(tracked ? 'Tracked in Library' : '+ Track in Library'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.pop(context);
                    openInBuiltInViewer(
                      context: this.context,
                      viewModel: widget.viewModel,
                      mediaType: entry.mediaType,
                      seriesKey: entry.canonicalId,
                      sourceId: widget.source.id,
                      seriesTitle: entry.title,
                      coverUrl: entry.coverUrl,
                      seriesUrl: entry.urlOrId,
                      itemTitle: entry.title,
                      itemUrl: entry.urlOrId,
                    );
                  },
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Read / Watch Now'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _openWebViewFallback(overrideUrl: entry.urlOrId);
                  },
                  icon: const Icon(Icons.public, size: 16),
                  label: const Text('Open WebView'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final src = widget.source;
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: Text(src.bannerTitle),
            actions: [
              IconButton(
                tooltip: 'Add by URL / ID',
                onPressed: _showQuickAddDialog,
                icon: const Icon(Icons.add_link),
              ),
              IconButton(
                tooltip: 'Open in In-App WebView',
                onPressed: _openWebViewFallback,
                icon: const Icon(Icons.public),
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            decoration: InputDecoration(
                              labelText: 'Search ${src.bannerTitle}',
                              prefixIcon: const Icon(Icons.search),
                            ),
                            onSubmitted: (_) => _loadCatalog(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          onPressed: _loadCatalog,
                          child: const Text('Go'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        SegmentedButton<CatalogSort>(
                          segments: const [
                            ButtonSegment(
                              value: CatalogSort.popular,
                              label: Text('Popular'),
                            ),
                            ButtonSegment(
                              value: CatalogSort.latest,
                              label: Text('Latest'),
                            ),
                          ],
                          selected: {_sort},
                          onSelectionChanged: (sel) {
                            setState(() => _sort = sel.first);
                            _loadCatalog();
                          },
                        ),
                        const Spacer(),
                        if (_challengeDetected)
                          TextButton.icon(
                            onPressed: _openWebViewFallback,
                            icon: const Icon(Icons.shield_outlined, size: 16),
                            label: const Text('WebView'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _genres.map((g) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: FilterChip(
                              label: Text(g),
                              selected: _selectedGenre == g,
                              onSelected: (_) {
                                setState(() => _selectedGenre = g);
                                _loadCatalog();
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _entries.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _challengeDetected
                                        ? Icons.verified_user_outlined
                                        : Icons.travel_explore,
                                    size: 48,
                                    color: _challengeDetected
                                        ? AppTheme.pendingAmber
                                        : Colors.white54,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _error ?? 'No catalog entries returned.',
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 14),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 8,
                                    alignment: WrapAlignment.center,
                                    children: [
                                      FilledButton.icon(
                                        onPressed: _openWebViewFallback,
                                        icon: const Icon(Icons.public),
                                        label: const Text('Open in In-App WebView'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: _showQuickAddDialog,
                                        icon: const Icon(Icons.add_link),
                                        label: const Text('Paste URL / ID'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final cols = constraints.maxWidth >= 1000
                                  ? 5
                                  : constraints.maxWidth >= 700
                                      ? 4
                                      : constraints.maxWidth >= 480
                                          ? 3
                                          : 2;
                              return GridView.builder(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: cols,
                                  childAspectRatio: 0.66,
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                ),
                                itemCount: _entries.length,
                                itemBuilder: (context, i) {
                                  final entry = _entries[i];
                                  final tracked = widget.viewModel
                                      .isCanonicalIdTracked(entry.canonicalId);
                                  return Material(
                                    borderRadius: BorderRadius.circular(14),
                                    clipBehavior: Clip.antiAlias,
                                    color: const Color(0xFF13182B),
                                    child: InkWell(
                                      onTap: () => _openEntryActions(entry),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          if (entry.coverUrl != null &&
                                              entry.coverUrl!.isNotEmpty)
                                            Image.network(
                                              entry.coverUrl!,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) =>
                                                  _posterFallback(entry.title, 120, 180),
                                            )
                                          else
                                            _posterFallback(entry.title, 120, 180),
                                          DecoratedBox(
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                begin: Alignment.topCenter,
                                                end: Alignment.bottomCenter,
                                                stops: const [0.4, 1.0],
                                                colors: [
                                                  Colors.transparent,
                                                  Colors.black.withValues(alpha: 0.92),
                                                ],
                                              ),
                                            ),
                                          ),
                                          if (tracked)
                                            Positioned(
                                              top: 8,
                                              right: 8,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: AppTheme.completedGreen,
                                                  borderRadius: BorderRadius.circular(999),
                                                ),
                                                child: const Text(
                                                  'TRACKED',
                                                  style: TextStyle(
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.w900,
                                                    color: Colors.black,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          Positioned(
                                            left: 8,
                                            right: 8,
                                            bottom: 8,
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  entry.title,
                                                  maxLines: 2,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                if (entry.subtitle != null)
                                                  Text(
                                                    entry.subtitle!,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: Colors.white.withValues(alpha: 0.72),
                                                      fontSize: 10.5,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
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

  Widget _posterFallback(String title, double w, double h) {
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            widget.source.accentColor.withValues(alpha: 0.45),
            const Color(0xFF0F111A),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        title.isNotEmpty ? title.characters.first : '★',
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 32,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
