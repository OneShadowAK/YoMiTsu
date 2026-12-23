import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../domain/models/media_type.dart';
import '../../../../domain/models/scrape_result.dart';
import '../../../core/app_theme.dart';
import '../view_models/tracker_view_model.dart';

class SourceDefinition {
  const SourceDefinition({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.category,
    required this.mediaType,
    required this.exampleHint,
    required this.browseUrl,
    this.searchUrlTemplate,
    this.supportsLiveCatalog = false,
    this.isDonghua = false,
  });

  final String id;
  final String name;
  final String subtitle;
  final String category; // Novels | Comics / Manhwa | Donghua & Anime | Custom Web
  final MediaType mediaType;
  final String exampleHint;
  final String browseUrl;
  final String? searchUrlTemplate;
  final bool supportsLiveCatalog;
  final bool isDonghua;
}

const List<SourceDefinition> kBuiltInSources = [
  SourceDefinition(
    id: 'qidian',
    name: 'Qidian (起点中文网 • Auto-EN)',
    subtitle: 'Chinese web novels with cached auto-EN translation',
    category: 'Novels',
    mediaType: MediaType.novel,
    exampleHint: 'https://www.qidian.com/book/1042108416/ or 1042108416',
    browseUrl: 'https://m.qidian.com/',
    searchUrlTemplate: 'https://m.qidian.com/search?kw={q}',
  ),
  SourceDefinition(
    id: 'royalroad',
    name: 'Royal Road',
    subtitle: 'Auto-discovered RSS/Atom fiction feeds',
    category: 'Novels',
    mediaType: MediaType.novel,
    exampleHint: 'https://www.royalroad.com/fiction/21220/mother-of-learning',
    browseUrl: 'https://www.royalroad.com/fictions/trending',
    searchUrlTemplate: 'https://www.royalroad.com/fictions/search?title={q}',
  ),
  SourceDefinition(
    id: 'novelupdates',
    name: 'NovelUpdates (RSS)',
    subtitle: 'Track series updates via RSS/Atom feed URL',
    category: 'Novels',
    mediaType: MediaType.novel,
    exampleHint: 'https://www.novelupdates.com/series/...',
    browseUrl: 'https://www.novelupdates.com/',
    searchUrlTemplate: 'https://www.novelupdates.com/?s={q}&post_type=seriesplans',
  ),
  SourceDefinition(
    id: 'asurascans',
    name: 'AsuraScans',
    subtitle: 'Next.js App Router & smart chapter link extraction',
    category: 'Comics / Manhwa',
    mediaType: MediaType.comic,
    exampleHint: 'https://asuracomic.net/series/<series-slug>',
    browseUrl: 'https://asuracomic.net/series',
    searchUrlTemplate: 'https://asuracomic.net/series?page=1&name={q}',
  ),
  SourceDefinition(
    id: 'mangadex',
    name: 'MangaDex',
    subtitle: 'Live API catalog search + 30-chapter feed',
    category: 'Comics / Manhwa',
    mediaType: MediaType.comic,
    exampleHint: 'https://mangadex.org/title/<uuid>',
    browseUrl: 'https://mangadex.org/',
    supportsLiveCatalog: true,
  ),
  SourceDefinition(
    id: 'anilist_donghua',
    name: 'AniList Donghua (CN)',
    subtitle: 'Live Chinese animation catalog & episode alerts',
    category: 'Donghua & Anime',
    mediaType: MediaType.donghua,
    exampleHint: 'https://anilist.co/anime/<id>',
    browseUrl: 'https://anilist.co/search/anime?country%20of%20origin=CN',
    supportsLiveCatalog: true,
    isDonghua: true,
  ),
  SourceDefinition(
    id: 'anilist_anime',
    name: 'AniList Anime',
    subtitle: 'Live GraphQL catalog & airing schedule',
    category: 'Donghua & Anime',
    mediaType: MediaType.anime,
    exampleHint: 'https://anilist.co/anime/<id>',
    browseUrl: 'https://anilist.co/search/anime',
    supportsLiveCatalog: true,
  ),
  SourceDefinition(
    id: 'universal_web',
    name: 'Universal RSS / WordPress / CSS Selector',
    subtitle: 'Track any website via RSS, Next.js, heuristic links, or CSS',
    category: 'Custom Web',
    mediaType: MediaType.custom,
    exampleHint: 'https://example.com/series/my-story',
    browseUrl: 'https://github.com/OneShadowAK/universal-release-tracker',
  ),
];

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
  final TextEditingController _urlCtrl = TextEditingController();
  final TextEditingController _aliasCtrl = TextEditingController();
  final TextEditingController _selectorCtrl = TextEditingController();

  List<CatalogEntry> _results = const [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.source.supportsLiveCatalog) {
      _runSearch();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _urlCtrl.dispose();
    _aliasCtrl.dispose();
    _selectorCtrl.dispose();
    super.dispose();
  }

  Future<void> _runSearch() async {
    if (!widget.source.supportsLiveCatalog) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final q = _searchCtrl.text.trim();
      final List<CatalogEntry> items;
      if (widget.source.id == 'mangadex') {
        items = await widget.viewModel.searchMangaDex(query: q);
      } else {
        items = await widget.viewModel.searchAniList(
          query: q,
          donghuaOnly: widget.source.isDonghua,
          mediaType: 'ANIME',
        );
      }
      if (!mounted) return;
      setState(() => _results = items);
    } catch (exc) {
      if (!mounted) return;
      setState(() => _error = 'Catalog request failed: $exc');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _trackDirectUrl() async {
    final raw = _urlCtrl.text.trim();
    if (raw.isEmpty) return;
    final err = await widget.viewModel.addNovel(
      urlOrId: raw,
      aliasEn: _aliasCtrl.text.trim(),
      mediaTypeOverride: widget.source.mediaType,
      customSelector: _selectorCtrl.text.trim(),
    );
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AppTheme.errorRose),
      );
      return;
    }
    _urlCtrl.clear();
    _aliasCtrl.clear();
    _selectorCtrl.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Added to Library — fetching metadata & chapters…')),
    );
  }

  Future<void> _openWebSearch() async {
    final q = Uri.encodeQueryComponent(_searchCtrl.text.trim());
    final template = widget.source.searchUrlTemplate;
    final url = (template != null && q.isNotEmpty)
        ? template.replaceAll('{q}', q)
        : widget.source.browseUrl;
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final src = widget.source;
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: Text(src.name),
            actions: [
              IconButton(
                tooltip: 'Browse site in browser',
                onPressed: _openWebSearch,
                icon: const Icon(Icons.open_in_new),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Quick Add URL Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Quick Add from ${src.name}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _urlCtrl,
                        decoration: InputDecoration(
                          labelText: 'Series URL or ID',
                          hintText: src.exampleHint,
                          prefixIcon: const Icon(Icons.link),
                        ),
                        onSubmitted: (_) => _trackDirectUrl(),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _aliasCtrl,
                        decoration: const InputDecoration(
                          labelText: 'English Alias (optional)',
                          prefixIcon: Icon(Icons.translate),
                        ),
                      ),
                      if (src.id == 'universal_web') ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: _selectorCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Custom CSS Selector (optional)',
                            hintText: '.chapter-list li:first-child a',
                            prefixIcon: Icon(Icons.code),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: _trackDirectUrl,
                        icon: const Icon(Icons.add),
                        label: const Text('Track Series'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Search / Discovery bar
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        labelText: src.supportsLiveCatalog
                            ? 'Search catalog (blank = Trending)'
                            : 'Search ${src.name} in browser',
                        prefixIcon: const Icon(Icons.search),
                      ),
                      onSubmitted: (_) =>
                          src.supportsLiveCatalog ? _runSearch() : _openWebSearch(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonal(
                    onPressed:
                        src.supportsLiveCatalog ? _runSearch : _openWebSearch,
                    child: Text(src.supportsLiveCatalog ? 'Search' : 'Open'),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (src.supportsLiveCatalog) ...[
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppTheme.errorRose),
                      ),
                    ),
                  )
                else if (_results.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('No results found.')),
                  )
                else
                  ..._results.map((entry) {
                    final tracked =
                        widget.viewModel.isCanonicalIdTracked(entry.canonicalId);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: entry.coverUrl != null
                                ? Image.network(
                                    entry.coverUrl!,
                                    width: 44,
                                    height: 62,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      width: 44,
                                      height: 62,
                                      color: const Color(0xFF1F2744),
                                      child: const Icon(Icons.image_not_supported, size: 18),
                                    ),
                                  )
                                : Container(
                                    width: 44,
                                    height: 62,
                                    color: const Color(0xFF1F2744),
                                    child: const Icon(Icons.menu_book, size: 18),
                                  ),
                          ),
                          title: Text(
                            entry.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: entry.subtitle != null
                              ? Text(entry.subtitle!)
                              : Text(entry.mediaType.label),
                          trailing: tracked
                              ? const Chip(
                                  avatar: Icon(Icons.check, size: 16),
                                  label: Text('Tracked'),
                                )
                              : FilledButton.tonal(
                                  onPressed: () async {
                                    final err = await widget.viewModel.addNovel(
                                      urlOrId: entry.urlOrId,
                                      mediaTypeOverride: entry.mediaType,
                                    );
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          err ?? 'Added "${entry.title}"!',
                                        ),
                                      ),
                                    );
                                  },
                                  child: const Text('+ Track'),
                                ),
                        ),
                      ),
                    );
                  }),
              ] else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'This source uses direct page lookup rather than an open search API. '
                      'Tap "Open" to search ${src.name} in your browser, copy a series URL (or Qidian Book ID), and paste it above to track.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
