import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yomitsu_novel_translator/yomitsu_novel_translator.dart';
import 'package:yomitsu_tts/yomitsu_tts.dart';

import '../../../../data/services/catalogs/catalog_service.dart';
import '../../../../data/services/translation_service.dart';
import '../../../../domain/models/media_type.dart';
import '../../../../features/bookmarks/global_bookmarks_store.dart';
import '../../../../features/downloads/download_queue_service.dart';
import '../../../../features/telemetry/live_telemetry_service.dart';
import '../../../core/chapter_stream_controller.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';
import '../../../core/yomitsu_toast.dart';

/// 5 circular `Aa` theme swatches matching Screenshot #3.
enum NovelThemeSwatch {
  followApp('Follow app', Color(0xFF141720), Color(0xFFE5E7EB)),
  light('Light', Color(0xFFFAFAFC), Color(0xFF18181B)),
  sepia('Sepia', Color(0xFFF3EAD6), Color(0xFF3E3122)),
  dark('Dark', Color(0xFF23252C), Color(0xFFDCDFE8)),
  black('Black', Color(0xFF000000), Color(0xFFD4D4D8));

  const NovelThemeSwatch(this.label, this.bg, this.fg);
  final String label;
  final Color bg;
  final Color fg;

  static NovelThemeSwatch fromKey(String raw) => switch (raw) {
        'light' => NovelThemeSwatch.light,
        'sepia' => NovelThemeSwatch.sepia,
        'dark' || 'midnight' => NovelThemeSwatch.dark,
        'black' || 'amoled' => NovelThemeSwatch.black,
        _ => NovelThemeSwatch.followApp,
      };
}

enum NovelFontChoice {
  booksOwn("Book's own", null),
  serif('Serif', 'serif'),
  sans('Sans-serif', null),
  myFont('My font', 'monospace');

  const NovelFontChoice(this.label, this.family);
  final String label;
  final String? family;
}

enum NovelTextDirection { auto, horizontal, vertical }

/// Kotatsu-style Novel Reader featuring tap-to-toggle translucent HUD, chapter
/// slider, CN→EN auto-translation, and the full **Novel Reading Settings** bottom
/// sheet matching Screenshot #3 (`5 Aa swatches`, `Text`, `Layout`, `Reading mode`).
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
  final PageController _pageCtrl = PageController();

  late String _currentUrl;
  late String _currentTitle;
  late bool _autoTranslate;
  bool _bilingual = false;
  bool _hudVisible = true;

  // Reading Settings (matching Screenshot #3)
  NovelThemeSwatch _themeSwatch = NovelThemeSwatch.dark;
  NovelFontChoice _fontChoice = NovelFontChoice.serif;
  double _sizePercent = 100.0; // 75% – 200%
  double _lineSpacing = 1.5; // 1.0 – 2.5
  bool _firstLineIndent = false;
  bool _justifyText = false;
  double _marginsDp = 16.0; // 0 – 48 dp
  double _paragraphSpacingDp = 10.0; // 0 – 32 dp
  NovelTextDirection _textDirection = NovelTextDirection.auto;
  bool _pagedMode = false;
  bool _showInfoBar = true;
  bool _seamlessNextChapter = true;

  NovelChapterContent? _content;
  List<String>? _translatedParagraphs;
  String? _translatedTitle;
  bool _loading = true;
  bool _translating = false;
  double _scrollPct = 0.0;
  final ValueNotifier<double?> _scrubPreviewPct = ValueNotifier<double?>(null);
  int _lastProgressBucket = -1;
  bool _seamlessTriggered = false;
  late final ChapterStreamController _streamCtrl;
  late final YoMiTsuTtsController _ttsCtrl;
  final NovelTranslatorEngine _novelTranslator = NovelTranslatorEngine();
  final TranslationService _fallbackTranslator = TranslationService();
  bool _showTtsBar = false;
  String _ttsEngine = 'system'; // system | sherpa
  bool _ttsHighlightWords = true;
  Color _ttsHighlightColor = const Color(0xFF00E5FF);
  TtsVoiceInfo? _selectedTtsVoice;

  @override
  void initState() {
    super.initState();
    final settings = widget.viewModel.settings;
    _currentUrl = widget.initialUrl;
    _currentTitle = widget.initialTitle;
    _autoTranslate = settings.autoTranslateChinese;
    _themeSwatch = NovelThemeSwatch.fromKey(settings.defaultNovelTheme);
    _sizePercent = ((settings.defaultNovelFontSize / 16.0) * 100.0).clamp(75.0, 200.0);
    _streamCtrl = ChapterStreamController(
      rawChapters: widget.chapters
          .map((c) => StreamChapterRef(
                title: c.title,
                url: c.url,
                chapterId: c.chapterId,
                translatedTitle: c.translatedTitle,
              ))
          .toList(),
      initialUrl: _currentUrl,
    );
    _ttsCtrl = YoMiTsuTtsController(
      onSecondsListened: (s) =>
          unawaited(LiveTelemetryService.instance.recordTtsSeconds(s)),
    )..addListener(() {
        if (mounted) setState(() {});
      });
    unawaited(_ttsCtrl.loadVoices());
    unawaited(_restorePrefs());
    _scrollCtrl.addListener(_onScrollProgress);
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    _loadChapter(_currentUrl, _currentTitle);
  }

  @override
  void dispose() {
    _ttsCtrl.dispose();
    _scrollCtrl.removeListener(_onScrollProgress);
    _scrollCtrl.dispose();
    _pageCtrl.dispose();
    _scrubPreviewPct.dispose();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  Future<void> _restorePrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        final sz = prefs.getDouble('novel_size_pct');
        if (sz != null) _sizePercent = sz.clamp(75.0, 200.0);
        final ls = prefs.getDouble('novel_line_spacing');
        if (ls != null) _lineSpacing = ls.clamp(1.0, 2.5);
        _firstLineIndent = prefs.getBool('novel_indent') ?? _firstLineIndent;
        _justifyText = prefs.getBool('novel_justify') ?? _justifyText;
        _marginsDp = (prefs.getDouble('novel_margins') ?? _marginsDp).clamp(0.0, 48.0);
        _paragraphSpacingDp =
            (prefs.getDouble('novel_para_sp') ?? _paragraphSpacingDp).clamp(0.0, 32.0);
        _pagedMode = prefs.getBool('novel_paged_mode') ?? _pagedMode;
        _showInfoBar = prefs.getBool('novel_info_bar') ?? _showInfoBar;
        _seamlessNextChapter =
            prefs.getBool('novel_seamless_next') ?? _seamlessNextChapter;
      });
    } catch (_) {}
  }

  Future<void> _persistPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('novel_size_pct', _sizePercent);
      await prefs.setDouble('novel_line_spacing', _lineSpacing);
      await prefs.setBool('novel_indent', _firstLineIndent);
      await prefs.setBool('novel_justify', _justifyText);
      await prefs.setDouble('novel_margins', _marginsDp);
      await prefs.setDouble('novel_para_sp', _paragraphSpacingDp);
      await prefs.setBool('novel_paged_mode', _pagedMode);
      await prefs.setBool('novel_info_bar', _showInfoBar);
      await prefs.setBool('novel_seamless_next', _seamlessNextChapter);
    } catch (_) {}
  }

  void _onScrollProgress() {
    if (!_scrollCtrl.hasClients || _scrollCtrl.position.maxScrollExtent <= 0) return;
    final pct = ((_scrollCtrl.offset / _scrollCtrl.position.maxScrollExtent) * 100)
        .clamp(0.0, 100.0);
    if (mounted) setState(() => _scrollPct = pct);
    final bucket = (pct / 15).floor();
    if (bucket != _lastProgressBucket) {
      _lastProgressBucket = bucket;
      unawaited(_logHistory(progressPercent: pct));
    }
    if (_seamlessNextChapter && pct >= 80.0 && !_seamlessTriggered && !_loading) {
      final next = _nextChapter();
      if (next != null) {
        _seamlessTriggered = true;
        unawaited(LiveTelemetryService.instance.recordChapterCompleted(worldId: 'novel'));
        unawaited(_loadChapter(next.url, next.title));
      }
    }
  }

  ViewerChapterItem? _nextChapter() {
    _streamCtrl.setActiveByUrl(_currentUrl);
    final idx = _streamCtrl.activeIndex;
    if (idx + 1 < _streamCtrl.chronologicalChapters.length) {
      final ref = _streamCtrl.chronologicalChapters[idx + 1];
      return ViewerChapterItem(
        title: ref.title,
        url: ref.url,
        chapterId: ref.chapterId,
        translatedTitle: ref.translatedTitle,
      );
    }
    return null;
  }

  ViewerChapterItem? _prevChapter() {
    _streamCtrl.setActiveByUrl(_currentUrl);
    final idx = _streamCtrl.activeIndex;
    if (idx - 1 >= 0) {
      final ref = _streamCtrl.chronologicalChapters[idx - 1];
      return ViewerChapterItem(
        title: ref.title,
        url: ref.url,
        chapterId: ref.chapterId,
        translatedTitle: ref.translatedTitle,
      );
    }
    return null;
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
      _scrollPct = 0.0;
    });
    _lastProgressBucket = -1;
    _seamlessTriggered = false;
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
      String tTitle = data.title;
      if (containsCjk(data.title)) {
        final primary = await _novelTranslator.translateText(data.title);
        if (primary.trim().isNotEmpty && primary.trim() != data.title.trim()) {
          tTitle = primary;
        } else {
          tTitle = (await _fallbackTranslator.translateToEnglish(data.title)) ?? data.title;
        }
      }
      final all = data.paragraphs;
      final out = <String>[];
      const chunkSize = 15;
      for (var i = 0; i < all.length; i += chunkSize) {
        final chunk = all.sublist(i, (i + chunkSize).clamp(0, all.length));
        try {
          final pairs = await _novelTranslator.translateParagraphs(chunk);
          final candidate = pairs.map((e) => e.translated).toList();
          if (candidate.length == chunk.length &&
              candidate.any((s) => s.trim().isNotEmpty && s.trim() != chunk[candidate.indexOf(s)].trim())) {
            out.addAll(candidate);
            continue;
          }
        } catch (_) {}
        final fb = await _fallbackTranslator.translateBatch(chunk);
        for (var j = 0; j < chunk.length; j++) {
          out.add((j < fb.length && fb[j] != null && fb[j]!.trim().isNotEmpty)
              ? fb[j]!
              : chunk[j]);
        }
      }
      if (!mounted) return;
      setState(() {
        _translatedTitle = tTitle;
        _translatedParagraphs = out;
      });
      unawaited(_logHistory(progressPercent: _scrollPct));
    } finally {
      if (mounted) setState(() => _translating = false);
    }
  }

  Future<void> _openTtsSettingsSheet() async {
    await _ttsCtrl.loadVoices();
    if (!mounted) return;
    final colors = const [
      Color(0xFF00E5FF),
      Color(0xFFFFB300),
      Color(0xFF10B981),
      Color(0xFFA855F7),
    ];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF151924),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSt) {
          final voices = _ttsCtrl.voices;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.headphones_rounded, color: Color(0xFF10B981)),
                      SizedBox(width: 8),
                      Text(
                        'TTS Voice & Engine Settings',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('TTS Engine', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'system', label: Text('System TTS')),
                      ButtonSegment(value: 'sherpa', label: Text('Sherpa-ONNX')),
                    ],
                    selected: {_ttsEngine},
                    onSelectionChanged: (s) {
                      setSt(() => _ttsEngine = s.first);
                      setState(() => _ttsEngine = s.first);
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text('Voice Selection', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                  const SizedBox(height: 6),
                  if (_ttsEngine == 'sherpa')
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: Colors.white.withValues(alpha: 0.05),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: const Text(
                        'Sherpa-ONNX Offline voices ready: en_US-amy-medium, en_US-lessac-high, zh_CN-huayan-medium (falls back seamlessly to System TTS if model not downloaded).',
                        style: TextStyle(fontSize: 11.5, color: Colors.white70),
                      ),
                    )
                  else if (voices.isEmpty)
                    const Text(
                      'Using default device system voice.',
                      style: TextStyle(fontSize: 12, color: Colors.white60),
                    )
                  else
                    DropdownButtonFormField<TtsVoiceInfo>(
                      initialValue: voices.contains(_selectedTtsVoice)
                          ? _selectedTtsVoice
                          : voices.first,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: voices
                          .take(40)
                          .map((v) => DropdownMenuItem(
                                value: v,
                                child: Text(v.displayLabel, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) async {
                        if (v == null) return;
                        setSt(() => _selectedTtsVoice = v);
                        setState(() => _selectedTtsVoice = v);
                        await _ttsCtrl.selectVoice(v);
                      },
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const SizedBox(width: 56, child: Text('Speed')),
                      Expanded(
                        child: Slider(
                          min: 0.6,
                          max: 2.0,
                          divisions: 14,
                          value: _ttsCtrl.rate.clamp(0.6, 2.0),
                          onChanged: (v) {
                            _ttsCtrl.setRate(v);
                            setSt(() {});
                          },
                        ),
                      ),
                      Text('${_ttsCtrl.rate.toStringAsFixed(2)}x'),
                    ],
                  ),
                  Row(
                    children: [
                      const SizedBox(width: 56, child: Text('Pitch')),
                      Expanded(
                        child: Slider(
                          min: 0.5,
                          max: 1.5,
                          divisions: 10,
                          value: _ttsCtrl.pitch.clamp(0.5, 1.5),
                          onChanged: (v) {
                            _ttsCtrl.setPitch(v);
                            setSt(() {});
                          },
                        ),
                      ),
                      Text(_ttsCtrl.pitch.toStringAsFixed(1)),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Live Word-by-Word Highlighting'),
                    value: _ttsHighlightWords,
                    onChanged: (v) {
                      setSt(() => _ttsHighlightWords = v);
                      setState(() => _ttsHighlightWords = v);
                    },
                  ),
                  if (_ttsHighlightWords)
                    Wrap(
                      spacing: 8,
                      children: colors
                          .map(
                            (c) => ChoiceChip(
                              avatar: CircleAvatar(backgroundColor: c, radius: 7),
                              label: const Text('Color'),
                              selected: _ttsHighlightColor == c,
                              onSelected: (_) {
                                setSt(() => _ttsHighlightColor = c);
                                setState(() => _ttsHighlightColor = c);
                              },
                            ),
                          )
                          .toList(),
                    ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _content == null
                              ? null
                              : () {
                                  Navigator.pop(sheetCtx);
                                  setState(() => _showTtsBar = true);
                                  final speakList =
                                      (_autoTranslate && _translatedParagraphs != null)
                                          ? _translatedParagraphs!
                                          : _content!.paragraphs;
                                  unawaited(
                                    _ttsCtrl.playParagraphs(
                                      speakList,
                                      metadata: TtsMediaMetadata(
                                        seriesTitle: widget.seriesTitle,
                                        chapterTitle: _translatedTitle ?? _currentTitle,
                                        coverUrl: widget.coverUrl,
                                      ),
                                      onChapterFinished: () {
                                        final nxt = _nextChapter();
                                        if (nxt != null) {
                                          unawaited(_loadChapter(nxt.url, nxt.title));
                                        }
                                      },
                                    ),
                                  );
                                },
                          icon: Icon(
                            _ttsCtrl.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                          label: Text(_ttsCtrl.isPlaying ? 'Resume / Restart' : 'Listen Now'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          unawaited(_ttsCtrl.stop());
                          setState(() => _showTtsBar = false);
                          Navigator.pop(sheetCtx);
                        },
                        icon: const Icon(Icons.stop_rounded),
                        label: const Text('Stop'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Color _effectiveBg(BuildContext context) {
    if (_themeSwatch == NovelThemeSwatch.followApp) {
      return Theme.of(context).scaffoldBackgroundColor;
    }
    return _themeSwatch.bg;
  }

  Color _effectiveFg(BuildContext context) {
    if (_themeSwatch == NovelThemeSwatch.followApp) {
      return Theme.of(context).colorScheme.onSurface;
    }
    return _themeSwatch.fg;
  }

  void _openNovelSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF191C24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          void apply(VoidCallback fn) {
            setSheetState(fn);
            setState(fn);
            unawaited(_persistPrefs());
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top row: 5 circular `Aa` Theme Swatches matching Screenshot #3
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: NovelThemeSwatch.values.map((sw) {
                      final active = _themeSwatch == sw;
                      return GestureDetector(
                        onTap: () {
                          apply(() => _themeSwatch = sw);
                          widget.viewModel.updateReaderAndUpdaterSettings(
                            defaultNovelTheme: sw.name,
                          );
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: sw == NovelThemeSwatch.followApp
                                    ? null
                                    : sw.bg,
                                gradient: sw == NovelThemeSwatch.followApp
                                    ? const LinearGradient(
                                        colors: [Colors.white, Color(0xFF181B24)],
                                        stops: [0.5, 0.5],
                                      )
                                    : null,
                                border: Border.all(
                                  color: active
                                      ? const Color(0xFF9FB8FF)
                                      : Colors.white24,
                                  width: active ? 2.8 : 1.2,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                'Aa',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  color: sw == NovelThemeSwatch.light ||
                                          sw == NovelThemeSwatch.sepia
                                      ? const Color(0xFF1E1E1E)
                                      : (sw == NovelThemeSwatch.followApp
                                          ? const Color(0xFF0F111A)
                                          : Colors.white),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              sw.label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: active
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: active
                                    ? const Color(0xFF9FB8FF)
                                    : Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),

                  // TEXT card
                  const _SectionLabel('Text'),
                  _SettingsCard(
                    child: Column(
                      children: [
                        _SegmentedPillBar<NovelFontChoice>(
                          values: NovelFontChoice.values,
                          selected: _fontChoice,
                          labelOf: (f) => f.label,
                          onSelect: (f) => apply(() => _fontChoice = f),
                        ),
                        const SizedBox(height: 14),
                        _SliderRow(
                          label: 'Size',
                          value: _sizePercent,
                          min: 75,
                          max: 200,
                          divisions: 25,
                          pillText: '${_sizePercent.round()}%',
                          onChanged: (v) {
                            apply(() => _sizePercent = v);
                            widget.viewModel.updateReaderAndUpdaterSettings(
                              defaultNovelFontSize: 16.0 * (v / 100.0),
                            );
                          },
                        ),
                        _SliderRow(
                          label: 'Line spacing',
                          value: _lineSpacing,
                          min: 1.0,
                          max: 2.5,
                          divisions: 15,
                          pillText: _lineSpacing.toStringAsFixed(1),
                          onChanged: (v) => apply(() => _lineSpacing = v),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilterChip(
                              label: const Text('First-line indent'),
                              selected: _firstLineIndent,
                              onSelected: (v) => apply(() => _firstLineIndent = v),
                            ),
                            FilterChip(
                              label: const Text('Justify text'),
                              selected: _justifyText,
                              onSelected: (v) => apply(() => _justifyText = v),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // LAYOUT card
                  const _SectionLabel('Layout'),
                  _SettingsCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SliderRow(
                          label: 'Margins',
                          value: _marginsDp,
                          min: 0,
                          max: 48,
                          divisions: 24,
                          pillText: '${_marginsDp.round()} dp',
                          onChanged: (v) => apply(() => _marginsDp = v),
                        ),
                        _SliderRow(
                          label: 'Paragraphs',
                          value: _paragraphSpacingDp,
                          min: 0,
                          max: 32,
                          divisions: 16,
                          pillText: '${_paragraphSpacingDp.round()} dp',
                          onChanged: (v) => apply(() => _paragraphSpacingDp = v),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Text direction',
                          style: TextStyle(fontSize: 12.5, color: Colors.white70),
                        ),
                        const SizedBox(height: 6),
                        _SegmentedPillBar<NovelTextDirection>(
                          values: NovelTextDirection.values,
                          selected: _textDirection,
                          labelOf: (d) => switch (d) {
                            NovelTextDirection.auto => 'Auto',
                            NovelTextDirection.horizontal => 'Horizontal',
                            NovelTextDirection.vertical => 'Vertical',
                          },
                          onSelect: (d) => apply(() => _textDirection = d),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // READING MODE card
                  const _SectionLabel('Reading mode'),
                  _SettingsCard(
                    child: Column(
                      children: [
                        _SegmentedPillBar<bool>(
                          values: const [false, true],
                          selected: _pagedMode,
                          labelOf: (paged) => paged ? 'Pages' : 'Scroll',
                          onSelect: (paged) => apply(() => _pagedMode = paged),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Show information bar in reader'),
                          value: _showInfoBar,
                          onChanged: (v) => apply(() => _showInfoBar = v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Seamless next chapter'),
                          value: _seamlessNextChapter,
                          onChanged: (v) => apply(() => _seamlessNextChapter = v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Auto-Translate CN → EN'),
                          value: _autoTranslate,
                          onChanged: (v) {
                            apply(() => _autoTranslate = v);
                            if (v &&
                                _content != null &&
                                _translatedParagraphs == null) {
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
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = _effectiveBg(context);
    final fg = _effectiveFg(context);
    final fontSizePx = 16.0 * (_sizePercent / 100.0);
    final prevItem = _prevChapter();
    final nextItem = _nextChapter();
    final now = TimeOfDay.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: bg,
      endDrawer: widget.chapters.isEmpty
          ? null
          : Drawer(
              child: SafeArea(
                child: ListView.builder(
                  itemCount: widget.chapters.length,
                  itemBuilder: (context, i) {
                    final ch = widget.chapters[i];
                    return ListTile(
                      selected: ch.url == _currentUrl,
                      title: Text(
                        ch.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        _loadChapter(ch.url, ch.title);
                      },
                    );
                  },
                ),
              ),
            ),
      body: NotificationListener<ScrollStartNotification>(
        onNotification: (n) {
          if (_hudVisible && n.dragDetails != null) {
            setState(() => _hudVisible = false);
            unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
          }
          return false;
        },
        child: Stack(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTapUp: (details) {
                final h = MediaQuery.sizeOf(context).height;
                final y = details.localPosition.dy;
                if (y >= h * 0.2 && y <= h * 0.8) {
                  setState(() => _hudVisible = !_hudVisible);
                  unawaited(
                    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
                  );
                }
              },
              child: SafeArea(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _buildNovelBody(fg, fontSizePx),
              ),
            ),
          // Persistent compact info bar when enabled
          if (_showInfoBar && !_hudVisible)
            Positioned(
              left: 16,
              right: 16,
              bottom: 6,
              child: IgnorePointer(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        _translatedTitle ?? _currentTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: fg.withValues(alpha: 0.5), fontSize: 10.5),
                      ),
                    ),
                    Text(
                      '$timeStr • ${_scrollPct.round()}%',
                      style: TextStyle(color: fg.withValues(alpha: 0.5), fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ),
          // Tap-to-toggle Top Bar (200ms fade/slide)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_hudVisible,
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                offset: _hudVisible ? Offset.zero : const Offset(0, -1),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: _hudVisible ? 1.0 : 0.0,
                  child: Container(
                color: Colors.black.withValues(alpha: 0.8),
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.translatedSeriesTitle ?? widget.seriesTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                            ),
                            Text(
                              _translatedTitle ?? _currentTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_translating)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      else
                        IconButton(
                          tooltip: 'Translate chapter',
                          onPressed: () {
                            if (_content != null) {
                              _translateLoadedChapter(_content!);
                            }
                          },
                          icon: const Icon(Icons.translate, color: Colors.white),
                        ),
                      IconButton(
                        tooltip: 'TTS Voice & Engine Settings (YoMiTsu-TTS)',
                        onPressed: _openTtsSettingsSheet,
                        icon: Icon(
                          _ttsCtrl.isPlaying
                              ? Icons.record_voice_over_rounded
                              : Icons.headphones_rounded,
                          color: _ttsCtrl.isPlaying ? const Color(0xFF10B981) : Colors.white,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Bookmark chapter',
                        onPressed: () async {
                          final added = await GlobalBookmarksStore.instance.toggleBookmark(
                            BookmarkItem(
                              id: 'bm_${_currentUrl.hashCode}',
                              worldId: 'novel',
                              seriesKey: widget.seriesKey,
                              sourceId: widget.sourceId,
                              mediaType: MediaType.novel,
                              seriesTitle: widget.seriesTitle,
                              itemTitle: _translatedTitle ?? _currentTitle,
                              itemUrl: _currentUrl,
                              coverUrl: widget.coverUrl,
                              seriesUrl: widget.seriesUrl,
                              savedAtIso: DateTime.now().toUtc().toIso8601String(),
                            ),
                          );
                          if (context.mounted) {
                            YoMiTsuToast.show(
                              context,
                              added ? 'Saved to Global Bookmarks.' : 'Bookmark removed.',
                            );
                          }
                        },
                        icon: const Icon(Icons.bookmark_add_outlined, color: Colors.white),
                      ),
                      IconButton(
                        tooltip: 'Download offline (.epub)',
                        onPressed: _content == null
                            ? null
                            : () {
                                unawaited(DownloadQueueService.instance.enqueueNovelChapter(
                                  worldId: 'novel',
                                  seriesKey: widget.seriesKey,
                                  seriesTitle: widget.seriesTitle,
                                  chapterTitle: _translatedTitle ?? _currentTitle,
                                  chapterUrl: _currentUrl,
                                  paragraphs: _content!.paragraphs,
                                  coverUrl: widget.coverUrl,
                                ));
                                YoMiTsuToast.show(context, 'Saved chapter to Offline Downloads (.epub)!');
                              },
                        icon: const Icon(Icons.download_for_offline_outlined, color: Colors.white),
                      ),
                      TextButton(
                        onPressed: _openNovelSettingsSheet,
                        child: const Text(
                          'Aa',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
          if (_showTtsBar)
            Positioned(
              bottom: _hudVisible ? 64 : 12,
              left: 12,
              right: 12,
              child: Material(
                color: const Color(0xEE111827),
                borderRadius: BorderRadius.circular(18),
                elevation: 8,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.skip_previous_rounded, color: Colors.white),
                        onPressed: _ttsCtrl.skipPrevious,
                      ),
                      IconButton.filled(
                        onPressed: () {
                          if (_ttsCtrl.isPlaying) {
                            unawaited(_ttsCtrl.pause());
                          } else {
                            unawaited(_ttsCtrl.resume());
                          }
                        },
                        icon: Icon(_ttsCtrl.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                      ),
                      IconButton(
                        icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
                        onPressed: _ttsCtrl.skipNext,
                      ),
                      Expanded(
                        child: Slider(
                          min: 0.6,
                          max: 2.0,
                          value: _ttsCtrl.rate.clamp(0.6, 2.0),
                          onChanged: _ttsCtrl.setRate,
                        ),
                      ),
                      Text(
                        '${_ttsCtrl.rate.toStringAsFixed(1)}x',
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 18),
                        onPressed: () {
                          unawaited(_ttsCtrl.stop());
                          setState(() => _showTtsBar = false);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          // Tap-to-toggle Bottom Bar (200ms fade/slide + smooth non-blocking scrubber)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_hudVisible,
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                offset: _hudVisible ? Offset.zero : const Offset(0, 1),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: _hudVisible ? 1.0 : 0.0,
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.84),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: ValueListenableBuilder<double?>(
                          valueListenable: _scrubPreviewPct,
                          builder: (_, previewVal, _) {
                            final shownPct = (previewVal ?? _scrollPct).clamp(0.0, 100.0);
                            return Row(
                              children: [
                                IconButton(
                                  tooltip: 'Previous chapter',
                                  onPressed: prevItem != null
                                      ? () => _loadChapter(prevItem.url, prevItem.title)
                                      : null,
                                  icon: const Icon(Icons.skip_previous, color: Colors.white),
                                ),
                                Expanded(
                                  child: Slider(
                                    min: 0,
                                    max: 100,
                                    value: shownPct,
                                    label: '${shownPct.round()}%',
                                    onChanged: (v) => _scrubPreviewPct.value = v,
                                    onChangeEnd: (v) {
                                      _scrubPreviewPct.value = null;
                                      if (_scrollCtrl.hasClients &&
                                          _scrollCtrl.position.maxScrollExtent > 0) {
                                        unawaited(
                                          _scrollCtrl.animateTo(
                                            (v / 100.0) *
                                                _scrollCtrl.position.maxScrollExtent,
                                            duration: const Duration(milliseconds: 220),
                                            curve: Curves.easeOutCubic,
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ),
                                Text(
                                  '${shownPct.round()}%',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Next chapter',
                                  onPressed: nextItem != null
                                      ? () => _loadChapter(nextItem.url, nextItem.title)
                                      : null,
                                  icon: const Icon(Icons.skip_next, color: Colors.white),
                                ),
                                Builder(
                                  builder: (ctx) => IconButton(
                                    tooltip: 'Chapter list',
                                    onPressed: widget.chapters.isNotEmpty
                                        ? () => Scaffold.of(ctx).openEndDrawer()
                                        : null,
                                    icon: const Icon(Icons.list, color: Colors.white),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Open in browser',
                                  onPressed: () {
                                    final uri = Uri.tryParse(_currentUrl);
                                    if (uri != null) {
                                      launchUrl(uri, mode: LaunchMode.externalApplication);
                                    }
                                  },
                                  icon: const Icon(Icons.open_in_new, color: Colors.white),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildNovelBody(Color fg, double fontSizePx) {
    final paras = _content?.paragraphs ?? const [];
    final indent = _firstLineIndent ? '\u3000\u3000' : '';
    final textAlign = _justifyText ? TextAlign.justify : TextAlign.start;

    Widget renderPara(int i) {
      final orig = paras[i];
      final tr = (_translatedParagraphs != null && i < _translatedParagraphs!.length)
          ? _translatedParagraphs![i]
          : null;
      final display = (_autoTranslate && tr != null) ? tr : orig;
      final isSpeaking = _ttsCtrl.isPlaying && _ttsCtrl.activeParagraphIndex == i;
      return Container(
        decoration: isSpeaking
            ? BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              )
            : null,
        padding: EdgeInsets.only(bottom: _paragraphSpacingDp),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$indent$display',
              textAlign: textAlign,
              style: TextStyle(
                color: fg,
                fontSize: fontSizePx,
                height: _lineSpacing,
                fontFamily: _fontChoice.family,
              ),
            ),
            if (_bilingual && tr != null && tr != orig) ...[
              const SizedBox(height: 4),
              Text(
                orig,
                style: TextStyle(
                  color: fg.withValues(alpha: 0.55),
                  fontSize: fontSizePx * 0.86,
                  height: _lineSpacing * 0.92,
                ),
              ),
            ],
          ],
        ),
      );
    }

    if (_pagedMode && paras.isNotEmpty) {
      final chunkSize = 6;
      final pageCount = (paras.length / chunkSize).ceil();
      return PageView.builder(
        controller: _pageCtrl,
        itemCount: pageCount,
        onPageChanged: (p) {
          final pct = ((p + 1) / pageCount) * 100;
          setState(() => _scrollPct = pct);
          unawaited(_logHistory(progressPercent: pct));
        },
        itemBuilder: (_, p) {
          final start = p * chunkSize;
          final end = (start + chunkSize).clamp(0, paras.length);
          return Padding(
            padding: EdgeInsets.fromLTRB(_marginsDp, 58, _marginsDp, 58),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (p == 0) ...[
                    Text(
                      _translatedTitle ?? _currentTitle,
                      style: TextStyle(
                        color: fg,
                        fontSize: fontSizePx + 4,
                        fontWeight: FontWeight.w800,
                        fontFamily: _fontChoice.family,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  for (var i = start; i < end; i++) renderPara(i),
                ],
              ),
            ),
          );
        },
      );
    }

    return ListView.builder(
      controller: _scrollCtrl,
      padding: EdgeInsets.fromLTRB(_marginsDp, 64, _marginsDp, 72),
      itemCount: paras.length + 1,
      itemBuilder: (_, idx) {
        if (idx == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Text(
              _translatedTitle ?? _currentTitle,
              style: TextStyle(
                color: fg,
                fontSize: fontSizePx + 4,
                fontWeight: FontWeight.w800,
                fontFamily: _fontChoice.family,
              ),
            ),
          );
        }
        return renderPara(idx - 1);
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF9FB8FF),
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: const Color(0xFF232630),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: child,
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.pillText,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String pillText;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 84,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: Slider(
            min: min,
            max: max,
            divisions: divisions,
            value: value.clamp(min, max),
            onChanged: onChanged,
          ),
        ),
        Container(
          width: 62,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF3A4154),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            pillText,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _SegmentedPillBar<T> extends StatelessWidget {
  const _SegmentedPillBar({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelect,
  });

  final List<T> values;
  final T selected;
  final String Function(T v) labelOf;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white24),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Row(
          children: values.map((v) {
            final active = v == selected;
            return Expanded(
              child: InkWell(
                onTap: () => onSelect(v),
                child: Container(
                  color: active ? const Color(0xFF3B4563) : Colors.transparent,
                  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                  alignment: Alignment.center,
                  child: Text(
                    labelOf(v),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                      color: active ? Colors.white : Colors.white70,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
