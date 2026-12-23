import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../data/services/catalogs/source_registry.dart';
import '../../../../data/services/system_bridge.dart';
import '../../../../domain/models/chapter_release.dart';
import '../../../../domain/models/media_type.dart';
import '../../../../domain/models/novel.dart';
import '../../../core/app_theme.dart';
import '../../../core/chapter_episode_list_view.dart';
import '../../../core/kotatsu_detail_scaffold.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';

enum _LangView { english, bilingual, original }

/// Kotatsu-style series detail page for tracked Library items featuring the
/// shared blurred hero header, structured metadata card, cached CN→EN bilingual
/// synopsis toggle, Translate Now, and `ChapterEpisodeListView` (`Asc`/`Desc` + `List`/`Grid`/`Icon`).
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
  Novel? _novel;
  List<ChapterRelease> _chapters = const [];
  bool _loading = true;
  bool _translating = false;
  _LangView _langView = _LangView.bilingual;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final novel = await widget.viewModel.getFreshNovel(widget.novelId);
    final chapters = await widget.viewModel.loadReleasesForSeries(
      widget.novelId,
      newestFirst: true,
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
    return DateFormat('MMM d, yyyy').format(dt);
  }

  void _openRelease(Novel novel, ChapterRelease release, String enTitle) {
    final src = inferSourceForUrl(novel.pageUrl, mediaType: novel.mediaType);
    final viewerItems = _chapters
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
      itemTitle: release.chapterTitle,
      translatedItemTitle: release.translatedTitle,
      itemUrl: release.targetUrl,
      chapterId: release.chapterId,
      chapterList: viewerItems,
    );
  }

  @override
  Widget build(BuildContext context) {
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
    final hasSeparateDesc = novel.translatedDescription != null &&
        novel.translatedDescription!.trim() != origDesc.trim();

    final synopsisText = switch (_langView) {
      _LangView.english => enDesc.isNotEmpty ? enDesc : 'No synopsis available yet.',
      _LangView.original => origDesc.isNotEmpty ? origDesc : 'No synopsis available yet.',
      _LangView.bilingual => hasSeparateDesc
          ? '$enDesc\n\n— Original —\n$origDesc'
          : (enDesc.isNotEmpty ? enDesc : 'No synopsis available yet.'),
    };

    final items = _chapters
        .map(
          (c) => UniversalChapterItem(
            title: (c.translatedTitle != null && c.translatedTitle!.trim().isNotEmpty)
                ? c.translatedTitle!.trim()
                : c.chapterTitle,
            subtitle: c.translatedTitle != null && c.translatedTitle != c.chapterTitle
                ? c.chapterTitle
                : null,
            url: c.targetUrl,
            chapterId: c.chapterId,
            dateLabel: _formatDate(c.detectedAt),
            isCompleted: c.status == ReleaseStatus.completed,
          ),
        )
        .toList();

    final nextUnread = _chapters.lastWhere(
      (c) => c.status == ReleaseStatus.pending,
      orElse: () => _chapters.firstOrNull ?? ChapterRelease(
        id: 0,
        novelId: novel.id,
        bookId: novel.bookId,
        chapterId: '',
        normalizedTitle: '',
        chapterTitle: novel.latestChapterTitle ?? enTitle,
        chapterUrl: novel.latestChapterUrl,
        detectedAt: '',
        status: ReleaseStatus.pending,
        aliasEn: novel.aliasEn,
        sourceUrl: novel.pageUrl,
        mediaType: novel.mediaType,
      ),
    );

    final isVideo = novel.mediaType == MediaType.donghua ||
        novel.mediaType == MediaType.anime ||
        novel.mediaType == MediaType.drama ||
        novel.mediaType == MediaType.video;

    return KotatsuDetailScaffold(
      title: enTitle,
      subtitle: hasDiffOrig ? origTitle : null,
      sourceLabel: novel.platformBadge,
      mediaType: novel.mediaType,
      coverUrl: novel.coverUrl,
      sourceUrl: novel.pageUrl,
      author: novel.author,
      translationLabel: hasSeparateDesc ? 'Auto-EN / Bilingual' : 'English',
      statusText: novel.statusText,
      description: synopsisText,
      genres: novel.genres,
      chapters: items,
      isTracked: true,
      prefKeyPrefix: 'series_detail_${novel.id}',
      onShare: () => SystemBridge.shareOrCopyLink(url: novel.pageUrl, title: enTitle),
      onTrackToggle: () => _showEditDialog(novel),
      onCategoryPick: () => _showEditDialog(novel),
      topExtraWidget: hasSeparateDesc
          ? SegmentedButton<_LangView>(
              segments: const [
                ButtonSegment(value: _LangView.english, label: Text('EN')),
                ButtonSegment(value: _LangView.bilingual, label: Text('Bilingual')),
                ButtonSegment(value: _LangView.original, label: Text('Original')),
              ],
              selected: {_langView},
              onSelectionChanged: (s) => setState(() => _langView = s.first),
            )
          : null,
      extraActions: [
        FilledButton.tonalIcon(
          onPressed: isChecking
              ? null
              : () async {
                  await widget.viewModel.checkSingleNovel(novel.id);
                  await _load();
                },
          icon: isChecking
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.sync, size: 17),
          label: const Text('Check Now'),
        ),
        OutlinedButton.icon(
          onPressed: _translating ? null : _runTranslate,
          icon: const Icon(Icons.translate, size: 17),
          label: Text(_translating ? 'Translating…' : 'Translate'),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            await widget.viewModel.toggleMute(novel);
            await _load();
          },
          icon: Icon(
            novel.notificationsMuted
                ? Icons.notifications_off_outlined
                : Icons.notifications_active_outlined,
            size: 17,
          ),
          label: Text(novel.notificationsMuted ? 'Muted' : 'Alerts On'),
        ),
        OutlinedButton.icon(
          onPressed: () => _openUrl(novel.pageUrl),
          icon: const Icon(Icons.open_in_new, size: 16),
          label: const Text('Source'),
        ),
        OutlinedButton.icon(
          onPressed: () => _confirmDelete(novel),
          icon: const Icon(Icons.delete_outline, size: 17, color: AppTheme.errorRose),
          label: const Text('Delete'),
        ),
      ],
      onChapterTap: (chItem) {
        final match = _chapters.firstWhere(
          (c) => c.targetUrl == chItem.url,
          orElse: () => _chapters.first,
        );
        _openRelease(novel, match, enTitle);
      },
      onToggleComplete: (chItem) async {
        final match = _chapters.where((c) => c.targetUrl == chItem.url).firstOrNull;
        if (match != null) {
          await widget.viewModel.toggleReleaseStatus(match);
          await _load();
        }
      },
      primaryCtaLabel: _chapters.isNotEmpty
          ? (isVideo ? 'Watch · ${nextUnread.chapterTitle.length > 10 ? "Next" : nextUnread.chapterTitle}' : 'Continue')
          : 'Check Now',
      onPrimaryCta: () {
        if (_chapters.isNotEmpty) {
          _openRelease(novel, nextUnread, enTitle);
        } else {
          widget.viewModel.checkSingleNovel(novel.id).then((_) => _load());
        }
      },
    );
  }
}
