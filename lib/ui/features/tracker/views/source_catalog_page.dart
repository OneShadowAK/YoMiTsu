import 'package:material_ui/material_ui.dart';

import '../../../../data/services/catalogs/catalog_service.dart';
import '../../../../data/services/catalogs/source_registry.dart';
import '../../../../features/feedback/github_feedback_reporter_page.dart';
import '../../../../features/feedback/github_issue_reporter_service.dart';
import '../../../../data/services/parsers/verified_parsers.dart';
import '../../../../domain/models/media_type.dart';
import '../../../../domain/models/scrape_result.dart';
import '../../../core/app_theme.dart';
import '../../../core/chapter_episode_list_view.dart';
import '../../../core/kotatsu_detail_scaffold.dart';
import '../../../core/referer_network_image.dart';
import '../../../core/verification_webview_dialog.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';
import '../../../core/yomitsu_toast.dart';

/// Kotatsu / QuickNovel-style paginated in-app source catalog browser featuring
/// Popular / Latest tabs, live server-side search, genre filters, infinite scroll
/// (`page=1, 2, 3...` + Load More), `RefererAwareNetworkImage` covers, and a
/// native `CatalogSeriesDetailPage` with complete chapter/episode lists.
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
  final ScrollController _scrollCtrl = ScrollController();

  CatalogSort _sort = CatalogSort.popular;
  String _selectedGenre = 'All';
  List<CatalogEntry> _entries = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _page = 1;
  bool _challengeDetected = false;
  String? _error;

  List<String> _genres = const ['All'];

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    _loadCatalog(reset: true);
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loading || _loadingMore || !_hasMore) return;
    if (_scrollCtrl.position.pixels >=
        _scrollCtrl.position.maxScrollExtent - 320) {
      _loadCatalog(reset: false);
    }
  }

  Future<void> _loadCatalog({required bool reset}) async {
    if (reset) {
      setState(() {
        _page = 1;
        _loading = true;
        _loadingMore = false;
        _hasMore = false;
        _error = null;
        _challengeDetected = false;
      });
    } else {
      if (_loadingMore || !_hasMore) return;
      setState(() {
        _loadingMore = true;
        _error = null;
      });
    }

    final targetPage = reset ? 1 : _page + 1;
    final res = await widget.viewModel.fetchCatalog(
      source: widget.source,
      query: _searchCtrl.text.trim(),
      sort: _sort,
      genre: _selectedGenre == 'All' ? null : _selectedGenre,
      page: targetPage,
    );
    if (!mounted) return;

    final merged = reset
        ? res.entries
        : () {
            final seen = _entries.map((e) => e.canonicalId).toSet();
            return [
              ..._entries,
              ...res.entries.where((e) => seen.add(e.canonicalId)),
            ];
          }();

    setState(() {
      _entries = merged;
      if (reset && res.availableGenres.isNotEmpty) {
        _genres = ['All', ...res.availableGenres];
      }
      _page = targetPage;
      _hasMore = res.hasMore && res.entries.isNotEmpty;
      _challengeDetected = res.challengeDetected;
      _error = res.errorMessage;
      _loading = false;
      _loadingMore = false;
    });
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
    YoMiTsuToast.show(context, err ?? 'Added to Library!');
  }

  void _openEntryDetail(CatalogEntry entry) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CatalogSeriesDetailPage(
          source: widget.source,
          entry: entry,
          viewModel: widget.viewModel,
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
                tooltip: 'Refresh catalog',
                onPressed: () => _loadCatalog(reset: true),
                icon: const Icon(Icons.refresh),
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
                            onSubmitted: (_) => _loadCatalog(reset: true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          onPressed: () => _loadCatalog(reset: true),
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
                            ButtonSegment(
                              value: CatalogSort.oldest,
                              label: Text('Oldest'),
                            ),
                          ],
                          selected: {_sort},
                          onSelectionChanged: (sel) {
                            setState(() => _sort = sel.first);
                            _loadCatalog(reset: true);
                          },
                        ),
                        const Spacer(),
                        if (_entries.isNotEmpty)
                          Text(
                            '${_entries.length} titles • P$_page',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _genres.map((g) {
                          final selected = _selectedGenre == g;
                          final paletteSeed = g.hashCode.abs();
                          final tagColors = const [
                            Color(0xFF00E5FF),
                            Color(0xFFE8C068),
                            Color(0xFF8B5CF6),
                            Color(0xFF10B981),
                            Color(0xFFF43F5E),
                            Color(0xFF38BDF8),
                          ];
                          final accent = tagColors[paletteSeed % tagColors.length];
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () {
                                setState(() => _selectedGenre = g);
                                _loadCatalog(reset: true);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  gradient: LinearGradient(
                                    colors: selected
                                        ? [
                                            accent.withValues(alpha: 0.45),
                                            const Color(0xFF1A2238),
                                          ]
                                        : [
                                            accent.withValues(alpha: 0.16),
                                            const Color(0xFF121622),
                                          ],
                                  ),
                                  border: Border.all(
                                    color: selected
                                        ? accent
                                        : accent.withValues(alpha: 0.35),
                                    width: selected ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      selected ? Icons.auto_awesome : Icons.label_outline,
                                      size: 13,
                                      color: accent,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      g,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: selected
                                            ? FontWeight.w900
                                            : FontWeight.w700,
                                        color: selected
                                            ? Colors.white
                                            : Colors.white.withValues(alpha: 0.85),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
                                      FilledButton.tonalIcon(
                                        onPressed: () => _loadCatalog(reset: true),
                                        icon: const Icon(Icons.refresh),
                                        label: const Text('Retry'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: _showQuickAddDialog,
                                        icon: const Icon(Icons.add_link),
                                        label: const Text('Add by URL'),
                                      ),
                                      if (_challengeDetected)
                                        TextButton.icon(
                                          onPressed: () async {
                                            final ok = await VerificationWebViewDialog.show(
                                              context,
                                              url: widget.source.browseUrl.replaceAll('{p}', '1').replaceAll('{off}', '0'),
                                              sourceName: widget.source.name,
                                            );
                                            if (ok && mounted) {
                                              await _loadCatalog(reset: true);
                                            }
                                          },
                                          icon: const Icon(Icons.lock_open_rounded, size: 16),
                                          label: const Text('Verify & Unlock Source'),
                                        ),
                                      TextButton.icon(
                                        onPressed: () {
                                          final panel = switch (widget.source.mediaType) {
                                            MediaType.novel => IssuePanelScope.novel,
                                            MediaType.comic => IssuePanelScope.comic,
                                            MediaType.donghua => IssuePanelScope.donghua,
                                            MediaType.anime => IssuePanelScope.anime,
                                            MediaType.drama => IssuePanelScope.drama,
                                            _ => IssuePanelScope.general,
                                          };
                                          Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) => GitHubFeedbackReporterPage(
                                                initialType: IssueReportType.brokenSource,
                                                initialPanel: panel,
                                                initialSourceName: widget.source.name,
                                                initialErrorTrace: _error,
                                              ),
                                            ),
                                          );
                                        },
                                        icon: const Icon(Icons.bug_report_outlined, size: 16),
                                        label: const Text('Report Issue'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final cols = constraints.maxWidth >= 960
                                  ? 6
                                  : (constraints.maxWidth >= 680 ? 4 : 2);
                              return CustomScrollView(
                                controller: _scrollCtrl,
                                slivers: [
                                  SliverPadding(
                                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                                    sliver: SliverGrid(
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: cols,
                                        childAspectRatio: 0.65,
                                        crossAxisSpacing: 12,
                                        mainAxisSpacing: 12,
                                      ),
                                      delegate: SliverChildBuilderDelegate(
                                        (context, i) {
                                          final entry = _entries[i];
                                          final tracked = widget.viewModel
                                              .isCanonicalIdTracked(entry.canonicalId);
                                          return _CatalogPosterTile(
                                            entry: entry,
                                            sourceUrl: src.browseUrl,
                                            tracked: tracked,
                                            onTap: () => _openEntryDetail(entry),
                                          );
                                        },
                                        childCount: _entries.length,
                                      ),
                                    ),
                                  ),
                                  if (_hasMore || _loadingMore)
                                    SliverToBoxAdapter(
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                                        child: Center(
                                          child: _loadingMore
                                              ? const CircularProgressIndicator()
                                              : FilledButton.tonalIcon(
                                                  onPressed: () => _loadCatalog(reset: false),
                                                  icon: const Icon(Icons.expand_more),
                                                  label: Text('Load More (Page ${_page + 1})'),
                                                ),
                                        ),
                                      ),
                                    ),
                                ],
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

class _CatalogPosterTile extends StatelessWidget {
  const _CatalogPosterTile({
    required this.entry,
    required this.sourceUrl,
    required this.tracked,
    required this.onTap,
  });

  final CatalogEntry entry;
  final String sourceUrl;
  final bool tracked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Material(
        color: const Color(0xFF141829),
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RefererAwareNetworkImage(
                url: entry.coverUrl,
                title: entry.title,
                mediaType: entry.mediaType,
                sourceUrl: entry.urlOrId.startsWith('http')
                    ? entry.urlOrId
                    : sourceUrl,
                fit: BoxFit.cover,
              ),
              if (tracked)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.completedGreen.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'TRACKED',
                      style: TextStyle(
                        color: Colors.black,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.92),
                      ],
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(9, 26, 9, 9),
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
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                          height: 1.18,
                        ),
                      ),
                      if (entry.subtitle != null && entry.subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          entry.subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Native unified series detail page opened directly from the `Sources` catalog,
/// featuring cover poster, metadata, genres, synopsis, `+ Track in Library`, and
/// searchable/sortable complete Chapters/Episodes list launching native readers/players.
class CatalogSeriesDetailPage extends StatefulWidget {
  const CatalogSeriesDetailPage({
    super.key,
    required this.source,
    required this.entry,
    required this.viewModel,
  });

  final SourceDefinition source;
  final CatalogEntry entry;
  final TrackerViewModel viewModel;

  @override
  State<CatalogSeriesDetailPage> createState() =>
      _CatalogSeriesDetailPageState();
}

class _CatalogSeriesDetailPageState extends State<CatalogSeriesDetailPage> {
  SeriesDetailPayload? _detail;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final detail = await widget.viewModel.fetchSeriesDetailAndChapters(
      source: widget.source,
      entry: widget.entry,
    );
    if (!mounted) return;
    setState(() {
      _detail = detail;
      _loading = false;
    });
  }

  bool get _isVideo =>
      widget.entry.mediaType == MediaType.donghua ||
      widget.entry.mediaType == MediaType.anime ||
      widget.entry.mediaType == MediaType.drama ||
      widget.entry.mediaType == MediaType.video;

  void _openChapter(SeriesTocChapter ch, List<SeriesTocChapter> all) {
    final d = _detail;
    openInBuiltInViewer(
      context: context,
      viewModel: widget.viewModel,
      mediaType: widget.entry.mediaType,
      seriesKey: widget.entry.canonicalId,
      sourceId: widget.source.id,
      seriesTitle: d?.title ?? widget.entry.title,
      coverUrl: d?.coverUrl ?? widget.entry.coverUrl,
      seriesUrl: widget.entry.urlOrId,
      itemTitle: ch.title,
      itemUrl: ch.url,
      chapterId: ch.chapterId,
      chapterList: all
          .map(
            (c) => ViewerChapterItem(
              title: c.title,
              url: c.url,
              chapterId: c.chapterId,
            ),
          )
          .toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    final title = d?.title ?? widget.entry.title;
    final cover = d?.coverUrl ?? widget.entry.coverUrl;
    final rawChapters = d?.chapters ?? const <SeriesTocChapter>[];
    final items = rawChapters
        .map((c) => UniversalChapterItem(title: c.title, url: c.url, chapterId: c.chapterId, dateLabel: c.publishedAt))
        .toList();

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final tracked = widget.viewModel.isCanonicalIdTracked(widget.entry.canonicalId);
        if (_loading) {
          return Scaffold(
            appBar: AppBar(title: Text(widget.source.bannerTitle)),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        final lastHist = widget.viewModel.history
            .where((h) =>
                h.seriesKey == widget.entry.canonicalId ||
                h.displaySeriesTitle.toLowerCase() == title.toLowerCase())
            .firstOrNull;
        final matchedHistCh = lastHist != null
            ? rawChapters.where((c) => c.url == lastHist.itemUrl).firstOrNull
            : null;
        final firstToPlay = matchedHistCh ??
            (rawChapters.isNotEmpty ? rawChapters.last : null);
        final ctaLabel = (() {
          if (firstToPlay == null) {
            return 'No ${_isVideo ? 'episodes' : 'chapters'}';
          }
          final rawNum = RegExp(r'(\d+(?:\.\d+)?)')
              .firstMatch(lastHist?.displayItemTitle ?? firstToPlay.title)
              ?.group(1);
          final badge = rawNum != null
              ? '${_isVideo ? 'Ep.' : 'Ch.'} $rawNum'
              : items.last.badgeLabel;
          return _isVideo ? 'Watch • $badge' : 'Continue • $badge';
        })();
        return KotatsuDetailScaffold(
          title: title,
          sourceLabel: widget.source.name,
          mediaType: widget.entry.mediaType,
          coverUrl: cover,
          sourceUrl: widget.entry.urlOrId,
          author: d?.author,
          translationLabel: _isVideo ? 'English Sub' : 'English',
          statusText: d?.status,
          description: d?.description,
          genres: d?.genres ?? const [],
          relatedEntries: d?.related ?? const [],
          onRelatedTap: (rel) {
            Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => CatalogSeriesDetailPage(
                  source: widget.source,
                  entry: rel,
                  viewModel: widget.viewModel,
                ),
              ),
            );
          },
          chapters: items,
          isTracked: tracked,
          prefKeyPrefix: 'catalog_detail_${widget.source.id}',
          onTrackToggle: tracked
              ? null
              : () async {
                  final err = await widget.viewModel.addNovel(
                    urlOrId: widget.entry.urlOrId,
                    mediaTypeOverride: widget.entry.mediaType,
                  );
                  if (!context.mounted) return;
                  YoMiTsuToast.show(context, err ?? 'Added "$title" to Library!');
                },
          onChapterTap: (chItem) {
            final found = rawChapters.firstWhere(
              (c) => c.url == chItem.url,
              orElse: () => SeriesTocChapter(title: chItem.title, url: chItem.url, chapterId: chItem.chapterId),
            );
            _openChapter(found, rawChapters);
          },
          primaryCtaLabel: ctaLabel,
          onPrimaryCta: () {
            if (firstToPlay != null) _openChapter(firstToPlay, rawChapters);
          },
        );
      },
    );
  }
}
