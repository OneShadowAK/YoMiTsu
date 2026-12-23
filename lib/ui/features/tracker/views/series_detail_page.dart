import 'dart:ui';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../data/services/catalogs/source_registry.dart';
import '../../../../data/services/system_bridge.dart';
import '../../../../domain/models/chapter_release.dart';
import '../../../../domain/models/media_type.dart';
import '../../../../domain/models/novel.dart';
import '../../../core/app_theme.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';

enum _LangView { english, bilingual, original }

/// Kotatsu-style series detail page with blurred cover hero, genre chips,
/// cached English / Bilingual / Original synopsis switcher, Translate Now,
/// and searchable/sortable full chapter list.
class SeriesDetailPage extends StatefulWidget {
  const SeriesDetailPage({
    super.key,
    required this.novelId,
    required this.viewModel,
  });

  final int novelId;
  final TrackerViewModel viewModel;

  @override
  State<SeriesDetailPage> createState() => _SeriesDetailPageState();
}

class _SeriesDetailPageState extends State<SeriesDetailPage> {
  final TextEditingController _chapterSearchCtrl = TextEditingController();
  Novel? _novel;
  List<ChapterRelease> _chapters = const [];
  bool _loading = true;
  bool _translating = false;
  bool _newestFirst = true;
  bool _synopsisExpanded = false;
  _LangView _langView = _LangView.bilingual;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _chapterSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final novel = await widget.viewModel.getFreshNovel(widget.novelId);
    final chapters = await widget.viewModel.loadReleasesForSeries(
      widget.novelId,
      newestFirst: _newestFirst,
      search: _chapterSearchCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _novel = novel;
      _chapters = chapters;
      _loading = false;
    });
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _runTranslate() async {
    setState(() => _translating = true);
    final count =
        await widget.viewModel.translateSeriesNow(widget.novelId, force: true);
    await _load();
    if (!mounted) return;
    setState(() => _translating = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          count > 0
              ? 'Translated and cached $count field(s) to English.'
              : 'No untranslated CJK text found (or offline).',
        ),
      ),
    );
  }

  Future<void> _showEditDialog(Novel novel) async {
    final aliasCtrl = TextEditingController(text: novel.aliasEn);
    final selectorCtrl = TextEditingController(text: novel.customSelector ?? '');
    var selectedType = novel.mediaType;

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Edit Series'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: aliasCtrl,
                  decoration: const InputDecoration(labelText: 'English Alias'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<MediaType>(
                  initialValue: selectedType,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: MediaType.values
                      .map((m) => DropdownMenuItem(value: m, child: Text(m.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedType = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: selectorCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Custom CSS Selector (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final alias = aliasCtrl.text.trim();
    final selector = selectorCtrl.text.trim();
    aliasCtrl.dispose();
    selectorCtrl.dispose();
    if (saved == true) {
      await widget.viewModel.updateSeries(
        novel.id,
        aliasEn: alias,
        mediaType: selectedType,
        customSelector: selector,
      );
      await _load();
    }
  }

  Future<void> _confirmDelete(Novel novel) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Series?'),
        content: Text('Remove "${novel.displayName}" and its chapter history?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRose),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.viewModel.deleteNovel(novel.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  String _formatDate(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return DateFormat('MMM d, yyyy HH:mm').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final novel = _novel;
    if (novel == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Series not found.')),
      );
    }

    final isChecking = widget.viewModel.isNovelChecking(novel.id);
    final enTitle = novel.aliasEn.isNotEmpty
        ? novel.aliasEn
        : (novel.translatedTitle ?? novel.titleCn ?? novel.bookId);
    final origTitle = novel.titleCn;
    final hasDiffOrig = origTitle != null && origTitle.trim() != enTitle.trim();

    final enDesc = novel.translatedDescription ?? novel.description ?? '';
    final origDesc = novel.description ?? '';
    final hasSeparateDesc =
        novel.translatedDescription != null &&
            novel.translatedDescription!.trim() != origDesc.trim();

    final synopsisText = switch (_langView) {
      _LangView.english => enDesc.isNotEmpty ? enDesc : 'No synopsis available yet.',
      _LangView.original => origDesc.isNotEmpty ? origDesc : 'No synopsis available yet.',
      _LangView.bilingual => hasSeparateDesc
          ? '$enDesc\n\n— Original —\n$origDesc'
          : (enDesc.isNotEmpty ? enDesc : 'No synopsis available yet.'),
    };

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 270,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (novel.coverUrl != null && novel.coverUrl!.isNotEmpty)
                    ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                      child: Image.network(
                        novel.coverUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            Container(color: const Color(0xFF13182B)),
                      ),
                    )
                  else
                    Container(color: const Color(0xFF13182B)),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          const Color(0xFF0A0D18).withValues(alpha: 0.45),
                          const Color(0xFF0A0D18).withValues(alpha: 0.96),
                        ],
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 52, 18, 16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Hero(
                            tag: 'cover_${novel.id}',
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: novel.coverUrl != null &&
                                      novel.coverUrl!.isNotEmpty
                                  ? Image.network(
                                      novel.coverUrl!,
                                      width: 112,
                                      height: 168,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          _fallbackPoster(enTitle),
                                    )
                                  : _fallbackPoster(enTitle),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    _HeroChip(label: novel.platformBadge, color: scheme.primary),
                                    _HeroChip(label: novel.mediaType.label, color: AppTheme.amberGlow),
                                    if (novel.statusText != null)
                                      _HeroChip(label: novel.statusText!, color: AppTheme.completedGreen),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  enTitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (hasDiffOrig) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    origTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                                if (novel.author != null &&
                                    novel.author!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    novel.author!,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: Colors.white60,
                                    ),
                                  ),
                                ],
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
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Quick Action Bar
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_chapters.isNotEmpty || novel.latestChapterUrl != null)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.amberGlow,
                            foregroundColor: const Color(0xFF141829),
                          ),
                          onPressed: () {
                            final src = inferSourceForUrl(
                              novel.pageUrl,
                              mediaType: novel.mediaType,
                            );
                            final items = _chapters
                                .map(
                                  (c) => ViewerChapterItem(
                                    title: c.chapterTitle,
                                    translatedTitle: c.translatedTitle,
                                    url: c.targetUrl,
                                    chapterId: c.chapterId,
                                  ),
                                )
                                .toList();
                            final first = _chapters.isNotEmpty ? _chapters.first : null;
                            openInBuiltInViewer(
                              context: context,
                              viewModel: widget.viewModel,
                              mediaType: novel.mediaType,
                              seriesKey: novel.bookId,
                              sourceId: src.id,
                              seriesTitle: enTitle,
                              translatedSeriesTitle: novel.translatedTitle,
                              coverUrl: novel.coverUrl,
                              seriesUrl: novel.pageUrl,
                              itemTitle: first?.chapterTitle ??
                                  novel.latestChapterTitle ??
                                  enTitle,
                              translatedItemTitle: first?.translatedTitle,
                              itemUrl: first?.targetUrl ??
                                  novel.latestChapterUrl ??
                                  novel.pageUrl,
                              chapterId: first?.chapterId,
                              chapterList: items,
                            );
                          },
                          icon: const Icon(Icons.play_arrow, size: 18),
                          label: Text(
                            novel.mediaType == MediaType.novel ||
                                    novel.mediaType == MediaType.comic
                                ? 'Read Now'
                                : 'Watch Now',
                          ),
                        ),
                      FilledButton.icon(
                        onPressed: isChecking
                            ? null
                            : () async {
                                final out = await widget.viewModel
                                    .checkSingleNovel(novel.id);
                                await _load();
                                if (!context.mounted || out == null) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      out.ok
                                          ? 'Checked OK (${out.newReleaseCount} new row(s) stored).'
                                          : 'Check failed: ${out.errorMessage}',
                                    ),
                                  ),
                                );
                              },
                        icon: isChecking
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.refresh, size: 17),
                        label: const Text('Check Now'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _translating ? null : _runTranslate,
                        icon: _translating
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.translate, size: 17),
                        label: const Text('Translate Now'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _openUrl(novel.pageUrl),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: const Text('Open Source'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await widget.viewModel.toggleMute(novel);
                          await _load();
                        },
                        icon: Icon(
                          novel.notificationsMuted
                              ? Icons.notifications_off_outlined
                              : Icons.notifications_outlined,
                          size: 16,
                        ),
                        label: Text(novel.notificationsMuted ? 'Unmute' : 'Mute Alerts'),
                      ),
                      IconButton(
                        tooltip: 'Edit series',
                        onPressed: () => _showEditDialog(novel),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: 'Delete series',
                        onPressed: () => _confirmDelete(novel),
                        icon: const Icon(Icons.delete_outline, color: AppTheme.errorRose),
                      ),
                    ],
                  ),

                  if (novel.hasError) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.errorRose.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.errorRose.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        '${novel.lastErrorType ?? 'error'}: ${novel.lastError}',
                        style: const TextStyle(color: AppTheme.errorRose),
                      ),
                    ),
                  ],

                  if (novel.genres.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: novel.genres
                          .map((g) => Chip(label: Text(g), visualDensity: VisualDensity.compact))
                          .toList(),
                    ),
                  ],

                  const SizedBox(height: 14),
                  // Synopsis Card with Language Switcher
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text('Synopsis', style: theme.textTheme.titleMedium),
                              const Spacer(),
                              TextButton(
                                onPressed: () => setState(
                                  () => _synopsisExpanded = !_synopsisExpanded,
                                ),
                                child: Text(_synopsisExpanded ? 'Collapse' : 'Expand'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          SegmentedButton<_LangView>(
                            segments: const [
                              ButtonSegment(
                                value: _LangView.english,
                                label: Text('English (Auto)'),
                              ),
                              ButtonSegment(
                                value: _LangView.bilingual,
                                label: Text('Bilingual'),
                              ),
                              ButtonSegment(
                                value: _LangView.original,
                                label: Text('Original 中文'),
                              ),
                            ],
                            selected: {_langView},
                            onSelectionChanged: (sel) =>
                                setState(() => _langView = sel.first),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            synopsisText,
                            maxLines: _synopsisExpanded ? null : 5,
                            overflow: _synopsisExpanded
                                ? TextOverflow.visible
                                : TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Text(
                        'Chapters & Episodes (${_chapters.length})',
                        style: theme.textTheme.titleMedium,
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () {
                          setState(() => _newestFirst = !_newestFirst);
                          _load();
                        },
                        icon: Icon(
                          _newestFirst ? Icons.arrow_downward : Icons.arrow_upward,
                          size: 16,
                        ),
                        label: Text(_newestFirst ? 'Newest' : 'Oldest'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _chapterSearchCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Search chapters',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (_) => _load(),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
          if (_chapters.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: Text('No chapters cached yet. Tap Check Now to fetch history.'),
                ),
              ),
            )
          else
            SliverList.separated(
              itemCount: _chapters.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, idx) {
                final ch = _chapters[idx];
                final isDone = ch.status == ReleaseStatus.completed;
                final color = isDone ? AppTheme.completedGreen : AppTheme.pendingAmber;
                final hasTranslation = ch.translatedTitle != null &&
                    ch.translatedTitle!.trim().isNotEmpty &&
                    ch.translatedTitle!.trim() != ch.chapterTitle.trim();

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Card(
                    child: ListTile(
                      onTap: () {
                        final src = inferSourceForUrl(
                          novel.pageUrl,
                          mediaType: novel.mediaType,
                        );
                        final items = _chapters
                            .map(
                              (c) => ViewerChapterItem(
                                title: c.chapterTitle,
                                translatedTitle: c.translatedTitle,
                                url: c.targetUrl,
                                chapterId: c.chapterId,
                              ),
                            )
                            .toList();
                        openInBuiltInViewer(
                          context: context,
                          viewModel: widget.viewModel,
                          mediaType: novel.mediaType,
                          seriesKey: novel.bookId,
                          sourceId: src.id,
                          seriesTitle: enTitle,
                          translatedSeriesTitle: novel.translatedTitle,
                          coverUrl: novel.coverUrl,
                          seriesUrl: novel.pageUrl,
                          itemTitle: ch.chapterTitle,
                          translatedItemTitle: ch.translatedTitle,
                          itemUrl: ch.targetUrl,
                          chapterId: ch.chapterId,
                          chapterList: items,
                        );
                      },
                      title: Text(
                        ch.bestChapterTitle,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (hasTranslation)
                            Text(
                              ch.chapterTitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          Text(
                            _formatDate(ch.sourceUpdatedAt ?? ch.detectedAt),
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Share / Copy link',
                            onPressed: () async {
                              final shared = await SystemBridge.shareOrCopyLink(
                                url: ch.targetUrl,
                                title: '${novel.displayName} — ${ch.bestChapterTitle}',
                              );
                              if (!context.mounted || shared) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Link copied.')),
                              );
                            },
                            icon: const Icon(Icons.share_outlined, size: 18),
                          ),
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              backgroundColor: color.withValues(alpha: 0.14),
                              foregroundColor: color,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              minimumSize: const Size(0, 34),
                            ),
                            onPressed: () async {
                              await widget.viewModel.toggleReleaseStatus(ch);
                              await _load();
                            },
                            child: Text(isDone ? 'Done' : 'Pending'),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  Widget _fallbackPoster(String title) {
    return Container(
      width: 112,
      height: 168,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF312E81), Color(0xFF1E293B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Text(
        title.isNotEmpty ? title.characters.first : '★',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 38,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
