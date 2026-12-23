import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../data/services/catalogs/catalog_service.dart';
import '../../../../data/services/translation_service.dart';
import '../../../../domain/models/media_type.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';

enum _NovelReaderTheme {
  midnight('Midnight', Color(0xFF0E1220), Color(0xFFDCE3F5)),
  amoled('AMOLED', Color(0xFF000000), Color(0xFFD4D4D8)),
  sepia('Sepia', Color(0xFFF5ECD7), Color(0xFF3E3122)),
  light('Daylight', Color(0xFFFAFAFC), Color(0xFF18181B));

  const _NovelReaderTheme(this.label, this.bg, this.fg);
  final String label;
  final Color bg;
  final Color fg;

  static _NovelReaderTheme fromKey(String raw) => switch (raw) {
        'amoled' => _NovelReaderTheme.amoled,
        'sepia' => _NovelReaderTheme.sepia,
        'light' => _NovelReaderTheme.light,
        _ => _NovelReaderTheme.midnight,
      };
}

/// Built-in distraction-free Novel Reader inspired by QuickNovel with cached
/// CN -> EN auto-translation, Bilingual toggle, themes, typography controls,
/// chapter drawer, and automatic `reading_history` persistence.
class NovelReaderPage extends StatefulWidget {
  const NovelReaderPage({
    super.key,
    required this.viewModel,
    required this.seriesKey,
    required this.sourceId,
    required this.seriesTitle,
    this.translatedSeriesTitle,
    this.coverUrl,
    this.seriesUrl,
    required this.initialTitle,
    this.translatedItemTitle,
    required this.initialUrl,
    this.chapters = const [],
  });

  final TrackerViewModel viewModel;
  final String seriesKey;
  final String sourceId;
  final String seriesTitle;
  final String? translatedSeriesTitle;
  final String? coverUrl;
  final String? seriesUrl;
  final String initialTitle;
  final String? translatedItemTitle;
  final String initialUrl;
  final List<ViewerChapterItem> chapters;

  @override
  State<NovelReaderPage> createState() => _NovelReaderPageState();
}

class _NovelReaderPageState extends State<NovelReaderPage> {
  final ScrollController _scrollCtrl = ScrollController();

  late String _currentUrl;
  late String _currentTitle;
  late bool _autoTranslate;
  bool _bilingual = false;
  late double _fontSize;
  double _lineHeight = 1.65;
  String _fontFamily = 'Serif';
  late _NovelReaderTheme _readerTheme;

  NovelChapterContent? _content;
  List<String>? _translatedParagraphs;
  String? _translatedTitle;
  bool _loading = true;
  bool _translating = false;

  @override
  void initState() {
    super.initState();
    final settings = widget.viewModel.settings;
    _currentUrl = widget.initialUrl;
    _currentTitle = widget.initialTitle;
    _autoTranslate = settings.autoTranslateChinese;
    _fontSize = settings.defaultNovelFontSize.clamp(14.0, 28.0);
    _readerTheme = _NovelReaderTheme.fromKey(settings.defaultNovelTheme);
    _scrollCtrl.addListener(_onScrollProgress);
    _loadChapter(_currentUrl, _currentTitle);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScrollProgress);
    _scrollCtrl.dispose();
    super.dispose();
  }

  int _lastProgressBucket = -1;
  void _onScrollProgress() {
    if (!_scrollCtrl.hasClients || _scrollCtrl.position.maxScrollExtent <= 0) return;
    final pct = ((_scrollCtrl.offset / _scrollCtrl.position.maxScrollExtent) * 100)
        .clamp(0.0, 100.0);
    final bucket = (pct / 15).floor();
    if (bucket != _lastProgressBucket) {
      _lastProgressBucket = bucket;
      unawaited(_logHistory(progressPercent: pct));
    }
  }

  Future<void> _logHistory({double progressPercent = 5.0}) {
    return widget.viewModel.recordHistory(
      seriesKey: widget.seriesKey,
      sourceId: widget.sourceId,
      mediaType: MediaType.novel,
      seriesTitle: widget.seriesTitle,
      translatedSeriesTitle: widget.translatedSeriesTitle,
      coverUrl: widget.coverUrl,
      seriesUrl: widget.seriesUrl,
      itemTitle: _currentTitle,
      translatedItemTitle: _translatedTitle ?? widget.translatedItemTitle,
      itemUrl: _currentUrl,
      progressPercent: progressPercent,
    );
  }

  Future<void> _loadChapter(String url, String title) async {
    setState(() {
      _currentUrl = url;
      _currentTitle = title;
      _loading = true;
      _translatedParagraphs = null;
      _translatedTitle = null;
    });
    _lastProgressBucket = -1;
    final data = await widget.viewModel.fetchNovelChapter(url);
    if (!mounted) return;
    setState(() {
      _content = data;
      _currentTitle = data.title.isNotEmpty ? data.title : title;
      _loading = false;
    });
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    unawaited(_logHistory(progressPercent: 1.0));

    if (_autoTranslate &&
        (containsCjk(data.title) || data.paragraphs.any(containsCjk))) {
      unawaited(_translateLoadedChapter(data));
    }
  }

  Future<void> _translateLoadedChapter(NovelChapterContent data) async {
    if (_translating) return;
    setState(() => _translating = true);
    try {
      final tTitle = containsCjk(data.title)
          ? await widget.viewModel.translateTextToEnglish(data.title)
          : data.title;
      final out = <String>[];
      // Batch translate up to 40 paragraphs cleanly
      for (final p in data.paragraphs.take(40)) {
        if (containsCjk(p)) {
          final tr = await widget.viewModel.translateTextToEnglish(p);
          out.add(tr ?? p);
        } else {
          out.add(p);
        }
      }
      if (!mounted) return;
      setState(() {
        _translatedTitle = tTitle;
        _translatedParagraphs = out;
      });
      unawaited(_logHistory(progressPercent: 1.0));
    } finally {
      if (mounted) setState(() => _translating = false);
    }
  }

  void _openSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          void apply(VoidCallback fn) {
            setSheetState(fn);
            setState(fn);
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reader Appearance & Translation',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: _NovelReaderTheme.values.map((t) {
                    return ChoiceChip(
                      label: Text(t.label),
                      selected: _readerTheme == t,
                      onSelected: (_) {
                        apply(() => _readerTheme = t);
                        widget.viewModel.updateReaderAndUpdaterSettings(
                          defaultNovelTheme: t.name,
                        );
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text('Font size'),
                    Expanded(
                      child: Slider(
                        min: 14,
                        max: 28,
                        divisions: 14,
                        value: _fontSize,
                        label: '${_fontSize.round()}px',
                        onChanged: (v) {
                          apply(() => _fontSize = v);
                          widget.viewModel.updateReaderAndUpdaterSettings(
                            defaultNovelFontSize: v,
                          );
                        },
                      ),
                    ),
                    Text('${_fontSize.round()}px'),
                  ],
                ),
                Row(
                  children: [
                    const Text('Font'),
                    const SizedBox(width: 12),
                    for (final fam in const ['Serif', 'Sans', 'Mono'])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(fam),
                          selected: _fontFamily == fam,
                          onSelected: (_) => apply(() => _fontFamily = fam),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Line height'),
                    Expanded(
                      child: Slider(
                        min: 1.3,
                        max: 2.2,
                        divisions: 9,
                        value: _lineHeight,
                        onChanged: (v) => apply(() => _lineHeight = v),
                      ),
                    ),
                    Text(_lineHeight.toStringAsFixed(1)),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-Translate CN → EN'),
                  value: _autoTranslate,
                  onChanged: (v) {
                    apply(() => _autoTranslate = v);
                    if (v && _content != null && _translatedParagraphs == null) {
                      _translateLoadedChapter(_content!);
                    }
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bilingual Mode (Original + EN)'),
                  value: _bilingual,
                  onChanged: (v) => apply(() => _bilingual = v),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final idx = widget.chapters.indexWhere((c) => c.url == _currentUrl);
    final prevItem = (idx > 0) ? widget.chapters[idx - 1] : null;
    final nextItem =
        (idx >= 0 && idx + 1 < widget.chapters.length) ? widget.chapters[idx + 1] : null;
    final prevUrl = prevItem?.url ?? _content?.prevUrl;
    final nextUrl = nextItem?.url ?? _content?.nextUrl;

    final fontName = switch (_fontFamily) {
      'Mono' => 'monospace',
      'Sans' => null,
      _ => 'serif',
    };

    return Scaffold(
      backgroundColor: _readerTheme.bg,
      appBar: AppBar(
        backgroundColor: _readerTheme.bg,
        foregroundColor: _readerTheme.fg,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.translatedSeriesTitle ?? widget.seriesTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
            Text(
              _translatedTitle ?? _currentTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          if (_translating)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              tooltip: 'Translate chapter',
              onPressed: () {
                if (_content != null) _translateLoadedChapter(_content!);
              },
              icon: const Icon(Icons.translate),
            ),
          IconButton(
            tooltip: 'Reader settings',
            onPressed: _openSettingsSheet,
            icon: const Icon(Icons.tune),
          ),
          IconButton(
            tooltip: 'Open in browser',
            onPressed: () {
              final uri = Uri.tryParse(_currentUrl);
              if (uri != null) launchUrl(uri, mode: LaunchMode.externalApplication);
            },
            icon: const Icon(Icons.open_in_new),
          ),
        ],
      ),
      endDrawer: widget.chapters.isEmpty
          ? null
          : Drawer(
              child: SafeArea(
                child: ListView.builder(
                  itemCount: widget.chapters.length,
                  itemBuilder: (context, i) {
                    final ch = widget.chapters[i];
                    final active = ch.url == _currentUrl;
                    return ListTile(
                      selected: active,
                      title: Text(ch.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis),
                      onTap: () {
                        Navigator.pop(context);
                        _loadChapter(ch.url, ch.title);
                      },
                    );
                  },
                ),
              ),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              controller: _scrollCtrl,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 48),
              children: [
                Text(
                  _translatedTitle ?? _currentTitle,
                  style: TextStyle(
                    color: _readerTheme.fg,
                    fontSize: _fontSize + 4,
                    fontWeight: FontWeight.w800,
                    fontFamily: fontName,
                  ),
                ),
                const SizedBox(height: 18),
                ...List.generate(_content?.paragraphs.length ?? 0, (i) {
                  final orig = _content!.paragraphs[i];
                  final tr = (_translatedParagraphs != null && i < _translatedParagraphs!.length)
                      ? _translatedParagraphs![i]
                      : null;
                  final display = (_autoTranslate && tr != null) ? tr : orig;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          display,
                          style: TextStyle(
                            color: _readerTheme.fg,
                            fontSize: _fontSize,
                            height: _lineHeight,
                            fontFamily: fontName,
                          ),
                        ),
                        if (_bilingual && tr != null && tr.trim() != orig.trim()) ...[
                          const SizedBox(height: 4),
                          Text(
                            orig,
                            style: TextStyle(
                              color: _readerTheme.fg.withValues(alpha: 0.58),
                              fontSize: _fontSize - 2.5,
                              height: _lineHeight - 0.1,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: _readerTheme.bg,
          child: Row(
            children: [
              OutlinedButton.icon(
                onPressed: prevUrl != null
                    ? () => _loadChapter(prevUrl, prevItem?.title ?? 'Previous Chapter')
                    : null,
                icon: const Icon(Icons.chevron_left),
                label: const Text('Prev'),
              ),
              const Spacer(),
              if (widget.chapters.isNotEmpty)
                Builder(
                  builder: (ctx) => TextButton.icon(
                    onPressed: () => Scaffold.of(ctx).openEndDrawer(),
                    icon: const Icon(Icons.list, size: 18),
                    label: Text('${widget.chapters.length} Ch'),
                  ),
                ),
              const Spacer(),
              FilledButton.icon(
                onPressed: nextUrl != null
                    ? () => _loadChapter(nextUrl, nextItem?.title ?? 'Next Chapter')
                    : null,
                icon: const Icon(Icons.chevron_right),
                label: const Text('Next'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
