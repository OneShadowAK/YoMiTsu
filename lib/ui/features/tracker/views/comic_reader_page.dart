import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yomitsu_comic_translator/yomitsu_comic_translator.dart';

import '../../../../data/services/catalogs/catalog_service.dart';
import '../../../../domain/models/media_type.dart';
import '../../../../features/bookmarks/global_bookmarks_store.dart';
import '../../../../features/telemetry/live_telemetry_service.dart';
import '../../../core/chapter_stream_controller.dart';
import '../../../core/referer_network_image.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';

/// 4-segment Kotatsu-style comic read mode matching Screenshot #2.
enum ComicReadMode {
  standard('Standard', Icons.chrome_reader_mode_outlined),
  rtl('Right-to-left', Icons.menu_book_outlined),
  vertical('Vertical', Icons.view_stream_outlined),
  webtoon('Webtoon', Icons.receipt_long_outlined);

  const ComicReadMode(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Kotatsu-style Comic Reader featuring tap-to-toggle translucent HUD, discrete
/// M3 page scrubber bar, and the full **Comic Reading Settings** bottom sheet
/// (`Save page`, `Add bookmark`, `Standard | RTL | Vertical | Webtoon`,
/// `Two pages on landscape`, `Lock rotation`, `Auto-scroll`, `Color correction`).
class ComicReaderPage extends StatefulWidget {
  const ComicReaderPage({
    super.key,
    required this.viewModel,
    required this.seriesKey,
    required this.sourceId,
    required this.seriesTitle,
    this.translatedSeriesTitle,
    this.coverUrl,
    this.seriesUrl,
    required this.initialTitle,
    required this.initialUrl,
    this.initialChapterId,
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
  final String initialUrl;
  final String? initialChapterId;
  final List<ViewerChapterItem> chapters;

  @override
  State<ComicReaderPage> createState() => _ComicReaderPageState();
}

class _ComicReaderPageState extends State<ComicReaderPage> {
  final PageController _pageCtrl = PageController();
  final ScrollController _webtoonScrollCtrl = ScrollController();

  late String _currentUrl;
  late String _currentTitle;
  String? _currentChapterId;

  ComicReadMode _readMode = ComicReadMode.webtoon;
  bool _twoPageLandscape = false;
  bool _lockRotation = false;
  bool _autoScrollActive = false;
  double _autoScrollSpeed = 1.5;
  double _brightness = 1.0;
  double _contrast = 1.0;
  double _warmth = 0.0;
  bool _grayscale = false;
  bool _invertColors = false;
  bool _hudVisible = true;
  bool _bookmarked = false;
  bool _seamlessNextChapter = true;
  bool _appendingNext = false;
  late final ChapterStreamController _streamCtrl;
  final Set<String> _precachedUrls = {};
  final List<({String title, String url, String? chapterId, List<String> urls, Map<String, String> headers})>
      _webtoonSegments = [];

  Timer? _autoScrollTimer;
  ComicChapterPages _pages = const ComicChapterPages(imageUrls: []);
  bool _loading = true;
  int _pageIndex = 0;

  String get _modePrefKey => 'comic_mode_${widget.seriesKey}';

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.initialUrl;
    _currentTitle = widget.initialTitle;
    _currentChapterId = widget.initialChapterId;
    _readMode = widget.viewModel.settings.defaultComicMode == 'paged'
        ? ComicReadMode.standard
        : ComicReadMode.webtoon;
    _seamlessNextChapter = widget.viewModel.settings.seamlessComicNextChapter;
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
    _webtoonScrollCtrl.addListener(_onWebtoonScroll);
    unawaited(_restoreSeriesPrefs());
    _loadPages(_currentUrl, _currentTitle, _currentChapterId);
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _pageCtrl.dispose();
    _webtoonScrollCtrl.dispose();
    if (_lockRotation) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  Future<void> _restoreSeriesPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedMode = prefs.getString(_modePrefKey);
      if (savedMode != null && mounted) {
        final match = ComicReadMode.values.where((m) => m.name == savedMode);
        if (match.isNotEmpty) {
          setState(() => _readMode = match.first);
        }
      }
      final twoP = prefs.getBool('comic_2p_${widget.seriesKey}');
      final bm = prefs.getBool('comic_bm_$_currentUrl');
      if (mounted) {
        setState(() {
          if (twoP != null) _twoPageLandscape = twoP;
          if (bm != null) _bookmarked = bm;
        });
      }
    } catch (_) {}
  }

  Future<void> _saveReadMode(ComicReadMode mode) async {
    setState(() => _readMode = mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_modePrefKey, mode.name);
    } catch (_) {}
  }

  void _toggleAutoScroll(bool enabled) {
    _autoScrollTimer?.cancel();
    setState(() => _autoScrollActive = enabled);
    if (!enabled) return;
    _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 32), (_) {
      if (!_webtoonScrollCtrl.hasClients) return;
      final next = _webtoonScrollCtrl.offset + (_autoScrollSpeed * 2.2);
      if (next >= _webtoonScrollCtrl.position.maxScrollExtent) {
        _autoScrollTimer?.cancel();
        if (mounted) setState(() => _autoScrollActive = false);
      } else {
        _webtoonScrollCtrl.jumpTo(next);
      }
    });
  }

  Future<void> _saveCurrentPage() async {
    if (_pages.imageUrls.isEmpty) return;
    final imgUrl = _pages.imageUrls[_pageIndex.clamp(0, _pages.imageUrls.length - 1)];
    try {
      final resp = await http.get(
        Uri.parse(imgUrl),
        headers: buildRefererImageHeaders(imgUrl, sourceUrl: _currentUrl),
      );
      if (resp.statusCode != 200) throw HttpException('HTTP ${resp.statusCode}');
      final dir = (await getDownloadsDirectory()) ??
          await getApplicationDocumentsDirectory();
      final outPath = p.join(
        dir.path,
        'yomitsu_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await File(outPath).writeAsBytes(resp.bodyBytes, flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved page to $outPath')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save page: $e')),
      );
    }
  }

  Future<void> _toggleBookmark() async {
    final added = await GlobalBookmarksStore.instance.toggleBookmark(
      BookmarkItem(
        id: 'bm_${_currentUrl.hashCode}',
        worldId: 'comic',
        seriesKey: widget.seriesKey,
        sourceId: widget.sourceId,
        mediaType: MediaType.comic,
        seriesTitle: widget.seriesTitle,
        itemTitle: _currentTitle,
        itemUrl: _currentUrl,
        coverUrl: widget.coverUrl,
        seriesUrl: widget.seriesUrl,
        savedAtIso: DateTime.now().toUtc().toIso8601String(),
      ),
    );
    if (!mounted) return;
    setState(() => _bookmarked = added);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(added ? 'Saved to Global Bookmarks.' : 'Bookmark removed.')),
    );
  }

  /// Zero-gap N+5 lookahead image pre-decoder.
  void _precacheAhead(int startIndex, {int count = 5}) {
    if (!mounted || _pages.imageUrls.isEmpty) return;
    final end = (startIndex + count).clamp(0, _pages.imageUrls.length);
    for (var i = startIndex; i < end; i++) {
      final u = _pages.imageUrls[i];
      if (!u.startsWith('http') || !_precachedUrls.add(u)) continue;
      unawaited(
        precacheImage(
          NetworkImage(
            u,
            headers: buildRefererImageHeaders(u, sourceUrl: _currentUrl),
          ),
          context,
        ).catchError((_) {}),
      );
    }
  }

  Future<void> _openComicTranslatorSheet() async {
    final engine = ComicTranslationEngine();
    final url = _pages.imageUrls.isNotEmpty
        ? _pages.imageUrls[_pageIndex.clamp(0, _pages.imageUrls.length - 1)]
        : _currentUrl;
    final res = await engine.translatePage(
      ComicTranslationRequest(imageUrl: url, targetLanguage: 'en'),
    );
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('YoMiTsu ComicTranslator'),
        content: Text(
          res.ok
              ? 'Translated ${res.blocks.length} bubble(s) via ${res.backend.name}.'
              : (res.errorMessage ?? 'Configure Koharu / MangaTranslator server URL in Settings.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _loadPages(String url, String title, String? chapterId) async {
    setState(() {
      _currentUrl = url;
      _currentTitle = title;
      _currentChapterId = chapterId;
      _pageIndex = 0;
      _loading = true;
    });
    final loaded = await widget.viewModel.fetchComicPages(url, chapterId: chapterId);
    if (!mounted) return;
    _streamCtrl.setActiveByUrl(url);
    setState(() {
      _pages = loaded;
      _loading = false;
      _webtoonSegments
        ..clear()
        ..add((
          title: title,
          url: url,
          chapterId: chapterId,
          urls: loaded.imageUrls,
          headers: loaded.headers,
        ));
    });
    _precacheAhead(0);
    unawaited(LiveTelemetryService.instance.recordPagesViewed(1, worldId: 'comic'));
    unawaited(
      widget.viewModel.recordHistory(
        seriesKey: widget.seriesKey,
        sourceId: widget.sourceId,
        mediaType: MediaType.comic,
        seriesTitle: widget.seriesTitle,
        translatedSeriesTitle: widget.translatedSeriesTitle,
        coverUrl: widget.coverUrl,
        seriesUrl: widget.seriesUrl,
        itemTitle: _currentTitle,
        itemUrl: _currentUrl,
        progressPercent: loaded.imageUrls.isNotEmpty ? 5.0 : 0.0,
      ),
    );
  }

  ColorFilter _buildColorCorrectionFilter() {
    final b = (_brightness - 1.0) * 100.0;
    final c = _contrast;
    final w = _warmth * 25.0;
    final inv = _invertColors ? -1.0 : 1.0;
    final off = _invertColors ? 255.0 : 0.0;
    if (_grayscale) {
      return ColorFilter.matrix([
        0.2126 * c * inv, 0.7152 * c * inv, 0.0722 * c * inv, 0, b + off,
        0.2126 * c * inv, 0.7152 * c * inv, 0.0722 * c * inv, 0, b + off,
        0.2126 * c * inv, 0.7152 * c * inv, 0.0722 * c * inv, 0, b + off,
        0, 0, 0, 1, 0,
      ]);
    }
    return ColorFilter.matrix([
      c * inv, 0, 0, 0, b + w + off,
      0, c * inv, 0, 0, b + off,
      0, 0, c * inv, 0, b - w + off,
      0, 0, 0, 1, 0,
    ]);
  }

  void _openComicSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF1D2029),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          void apply(VoidCallback fn) {
            setSheetState(fn);
            setState(fn);
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.save_outlined),
                    title: const Text('Save page'),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _saveCurrentPage();
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      _bookmarked ? Icons.bookmark : Icons.bookmark_border,
                    ),
                    title: Text(_bookmarked ? 'Remove bookmark' : 'Add bookmark'),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _toggleBookmark();
                    },
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Read mode',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  const SizedBox(height: 10),
                  // 4-segment Read Mode Selector matching Screenshot #2
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: Row(
                        children: ComicReadMode.values.map((m) {
                          final active = _readMode == m;
                          return Expanded(
                            child: InkWell(
                              onTap: () {
                                apply(() => _readMode = m);
                                _saveReadMode(m);
                              },
                              child: Container(
                                color: active
                                    ? const Color(0xFF424B66)
                                    : Colors.transparent,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                  horizontal: 4,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      m.icon,
                                      size: 20,
                                      color: active
                                          ? Colors.white
                                          : Colors.white70,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      m.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: active
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                        color: active
                                            ? Colors.white
                                            : Colors.white70,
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
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'The chosen configuration will be remembered for this manga',
                    style: TextStyle(color: Colors.white54, fontSize: 11.5),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.view_column_outlined),
                    title: const Text(
                      'Use two pages layout on landscape orientation (beta)',
                      style: TextStyle(fontSize: 13.5),
                    ),
                    value: _twoPageLandscape,
                    onChanged: (v) async {
                      apply(() => _twoPageLandscape = v);
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool('comic_2p_${widget.seriesKey}', v);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.screen_lock_rotation),
                    title: const Text('Lock screen rotation'),
                    value: _lockRotation,
                    onChanged: (v) {
                      apply(() => _lockRotation = v);
                      if (v) {
                        SystemChrome.setPreferredOrientations([
                          DeviceOrientation.portraitUp,
                        ]);
                      } else {
                        SystemChrome.setPreferredOrientations(
                          DeviceOrientation.values,
                        );
                      }
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.auto_stories_outlined),
                    title: const Text('Seamless next chapter'),
                    subtitle: const Text('Auto-preload & append next chapter while scrolling'),
                    value: _seamlessNextChapter,
                    onChanged: (v) {
                      apply(() => _seamlessNextChapter = v);
                      widget.viewModel.updateAppearanceSettings(
                        seamlessComicNextChapter: v,
                      );
                    },
                  ),
                  // Automatic scroll
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    leading: const Icon(Icons.timer_outlined),
                    title: const Text('Automatic scroll'),
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable smooth auto-scroll'),
                        value: _autoScrollActive,
                        onChanged: (v) {
                          setSheetState(() => _autoScrollActive = v);
                          _toggleAutoScroll(v);
                        },
                      ),
                      Row(
                        children: [
                          const Text('Speed'),
                          Expanded(
                            child: Slider(
                              min: 0.5,
                              max: 5.0,
                              divisions: 9,
                              value: _autoScrollSpeed,
                              onChanged: (v) => apply(() => _autoScrollSpeed = v),
                            ),
                          ),
                          Text('${_autoScrollSpeed.toStringAsFixed(1)}x'),
                        ],
                      ),
                    ],
                  ),
                  // Color correction
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    leading: const Icon(Icons.palette_outlined),
                    title: const Text('Color correction'),
                    children: [
                      Row(
                        children: [
                          const SizedBox(width: 78, child: Text('Brightness')),
                          Expanded(
                            child: Slider(
                              min: 0.5,
                              max: 1.5,
                              value: _brightness,
                              onChanged: (v) => apply(() => _brightness = v),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          const SizedBox(width: 78, child: Text('Contrast')),
                          Expanded(
                            child: Slider(
                              min: 0.5,
                              max: 1.6,
                              value: _contrast,
                              onChanged: (v) => apply(() => _contrast = v),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          const SizedBox(width: 78, child: Text('Warmth')),
                          Expanded(
                            child: Slider(
                              min: 0.0,
                              max: 1.0,
                              value: _warmth,
                              onChanged: (v) => apply(() => _warmth = v),
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilterChip(
                            label: const Text('Grayscale'),
                            selected: _grayscale,
                            onSelected: (v) => apply(() => _grayscale = v),
                          ),
                          FilterChip(
                            label: const Text('Invert'),
                            selected: _invertColors,
                            onSelected: (v) => apply(() => _invertColors = v),
                          ),
                          TextButton(
                            onPressed: () => apply(() {
                              _brightness = 1.0;
                              _contrast = 1.0;
                              _warmth = 0.0;
                              _grayscale = false;
                              _invertColors = false;
                            }),
                            child: const Text('Reset'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.settings_outlined),
                    title: const Text('Settings'),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      final uri = Uri.tryParse(_currentUrl);
                      if (uri != null) {
                        launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    },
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
    final idx = widget.chapters.indexWhere((c) => c.url == _currentUrl);
    final prevItem = idx > 0 ? widget.chapters[idx - 1] : null;
    final nextItem = (idx >= 0 && idx + 1 < widget.chapters.length)
        ? widget.chapters[idx + 1]
        : null;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final useTwoPages = _twoPageLandscape &&
        isLandscape &&
        (_readMode == ComicReadMode.standard || _readMode == ComicReadMode.rtl);
    final maxPage = _pages.imageUrls.isNotEmpty ? _pages.imageUrls.length - 1 : 0;

    return Scaffold(
      backgroundColor: Colors.black,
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
                      title: Text(ch.displayTitle),
                      onTap: () {
                        Navigator.pop(context);
                        _loadPages(ch.url, ch.title, ch.chapterId);
                      },
                    );
                  },
                ),
              ),
            ),
      body: Stack(
        children: [
          GestureDetector(
            onTap: () => setState(() => _hudVisible = !_hudVisible),
            child: ColorFiltered(
              colorFilter: _buildColorCorrectionFilter(),
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _pages.imageUrls.isEmpty
                      ? _emptyState()
                      : _buildReaderCanvas(useTwoPages: useTwoPages),
            ),
          ),
          // Translucent Top HUD Bar
          if (_hudVisible)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                color: Colors.black.withValues(alpha: 0.78),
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
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              _currentTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Translate page (YoMiTsu-ComicTranslator)',
                        icon: const Icon(Icons.translate_rounded, color: Colors.white),
                        onPressed: _openComicTranslatorSheet,
                      ),
                      IconButton(
                        tooltip: 'Reading settings',
                        icon: const Icon(Icons.more_vert, color: Colors.white),
                        onPressed: _openComicSettingsSheet,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          // Bottom M3 Discrete Page Scrubber Bar matching Screenshot #2
          if (_hudVisible)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                color: Colors.black.withValues(alpha: 0.84),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Previous chapter',
                          onPressed: prevItem != null
                              ? () => _loadPages(
                                    prevItem.url,
                                    prevItem.title,
                                    prevItem.chapterId,
                                  )
                              : null,
                          icon: const Icon(Icons.skip_previous, color: Colors.white),
                        ),
                        Expanded(
                          child: Slider(
                            min: 0,
                            max: maxPage > 0 ? maxPage.toDouble() : 1.0,
                            divisions: maxPage > 0 ? maxPage : null,
                            value: _pageIndex.clamp(0, maxPage).toDouble(),
                            label: '${_pageIndex + 1} / ${_pages.imageUrls.length}',
                            onChanged: maxPage > 0
                                ? (v) {
                                    final target = v.round();
                                    setState(() => _pageIndex = target);
                                    if (_readMode != ComicReadMode.webtoon &&
                                        _pageCtrl.hasClients) {
                                      _pageCtrl.jumpToPage(target);
                                    }
                                  }
                                : null,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next chapter',
                          onPressed: nextItem != null
                              ? () => _loadPages(
                                    nextItem.url,
                                    nextItem.title,
                                    nextItem.chapterId,
                                  )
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
                          tooltip: 'Comic reading settings',
                          onPressed: _openComicSettingsSheet,
                          icon: const Icon(Icons.tune, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildReaderCanvas({required bool useTwoPages}) {
    if (_readMode == ComicReadMode.webtoon) {
      final flat = <({bool isDivider, String text, String? url, String? srcUrl, Map<String, String> headers})>[];
      final segs = _webtoonSegments.isNotEmpty
          ? _webtoonSegments
          : [
              (
                title: _currentTitle,
                url: _currentUrl,
                chapterId: _currentChapterId,
                urls: _pages.imageUrls,
                headers: _pages.headers,
              ),
            ];
      for (var sIdx = 0; sIdx < segs.length; sIdx++) {
        final seg = segs[sIdx];
        if (sIdx > 0) {
          flat.add((
            isDivider: true,
            text: 'End of ${segs[sIdx - 1].title} • Continuing to ${seg.title}',
            url: null,
            srcUrl: seg.url,
            headers: const {},
          ));
        }
        for (final u in seg.urls) {
          flat.add((
            isDivider: false,
            text: '',
            url: u,
            srcUrl: seg.url,
            headers: seg.headers,
          ));
        }
      }

      return InteractiveViewer(
        minScale: 1.0,
        maxScale: 3.5,
        child: ListView.builder(
          controller: _webtoonScrollCtrl,
          itemCount: flat.length + (_appendingNext ? 1 : 0),
          itemBuilder: (context, i) {
            if (i >= flat.length) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              );
            }
            final item = flat[i];
            if (i % 2 == 0) _precacheAhead(i);
            if (item.isDivider) {
              return Container(
                margin: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2230),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white12),
                ),
                alignment: Alignment.center,
                child: Text(
                  item.text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
            }
            return RefererAwareNetworkImage(
              url: item.url,
              sourceUrl: item.srcUrl,
              extraHeaders: item.headers,
              fit: BoxFit.fitWidth,
              cacheWidth: null,
              loadingBuilder: (_, child, progress) {
                if (progress == null) return child;
                return const SizedBox(
                  height: 260,
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                );
              },
              fallbackWidget: const SizedBox(
                height: 140,
                child: Center(child: Icon(Icons.broken_image, color: Colors.white38)),
              ),
            );
          },
        ),
      );
    }

    final itemCount = useTwoPages
        ? (_pages.imageUrls.length / 2).ceil()
        : _pages.imageUrls.length;

    return PageView.builder(
      controller: _pageCtrl,
      reverse: _readMode == ComicReadMode.rtl,
      scrollDirection: _readMode == ComicReadMode.vertical
          ? Axis.vertical
          : Axis.horizontal,
      itemCount: itemCount,
      onPageChanged: (i) {
        final actual = useTwoPages ? i * 2 : i;
        setState(() => _pageIndex = actual);
        final pct = ((actual + 1) / _pages.imageUrls.length) * 100;
        unawaited(
          widget.viewModel.recordHistory(
            seriesKey: widget.seriesKey,
            sourceId: widget.sourceId,
            mediaType: MediaType.comic,
            seriesTitle: widget.seriesTitle,
            translatedSeriesTitle: widget.translatedSeriesTitle,
            coverUrl: widget.coverUrl,
            seriesUrl: widget.seriesUrl,
            itemTitle: _currentTitle,
            itemUrl: _currentUrl,
            progressPercent: pct,
          ),
        );
      },
      itemBuilder: (context, i) {
        if (useTwoPages) {
          final leftIdx = i * 2;
          final rightIdx = leftIdx + 1;
          return Row(
            children: [
              Expanded(
                child: RefererAwareNetworkImage(
                  url: _pages.imageUrls[leftIdx],
                  sourceUrl: _currentUrl,
                  extraHeaders: _pages.headers,
                  fit: BoxFit.contain,
                ),
              ),
              if (rightIdx < _pages.imageUrls.length)
                Expanded(
                  child: RefererAwareNetworkImage(
                    url: _pages.imageUrls[rightIdx],
                    sourceUrl: _currentUrl,
                    extraHeaders: _pages.headers,
                    fit: BoxFit.contain,
                  ),
                ),
            ],
          );
        }
        return InteractiveViewer(
          minScale: 1.0,
          maxScale: 4.0,
          child: Center(
            child: RefererAwareNetworkImage(
              url: _pages.imageUrls[i],
              sourceUrl: _currentUrl,
              extraHeaders: _pages.headers,
              fit: BoxFit.contain,
              fallbackWidget: const Icon(
                Icons.broken_image,
                color: Colors.white38,
                size: 42,
              ),
            ),
          ),
        );
      },
    );
  }

  void _onWebtoonScroll() {
    if (!_seamlessNextChapter || _appendingNext || _loading) return;
    if (_readMode != ComicReadMode.webtoon || !_webtoonScrollCtrl.hasClients) return;
    final pos = _webtoonScrollCtrl.position;
    if (pos.maxScrollExtent > 0 && pos.pixels >= pos.maxScrollExtent * 0.85) {
      unawaited(_appendNextWebtoonChapter());
    }
  }

  Future<void> _appendNextWebtoonChapter() async {
    if (_appendingNext || _streamCtrl.chronologicalChapters.isEmpty) return;
    final next = _streamCtrl.nextChapterToAppend;
    if (next == null || _webtoonSegments.any((s) => s.url == next.url)) return;
    _appendingNext = true;
    setState(() {});
    try {
      final loaded = await widget.viewModel.fetchComicPages(
        next.url,
        chapterId: next.chapterId,
      );
      if (!mounted || loaded.imageUrls.isEmpty) return;
      _streamCtrl.markNextAppended();
      _streamCtrl.setActiveByUrl(next.url);
      unawaited(LiveTelemetryService.instance.recordChapterCompleted(worldId: 'comic'));
      setState(() {
        _webtoonSegments.add((
          title: next.title,
          url: next.url,
          chapterId: next.chapterId,
          urls: loaded.imageUrls,
          headers: loaded.headers,
        ));
        _currentUrl = next.url;
        _currentTitle = next.title;
        _currentChapterId = next.chapterId;
      });
      _precacheAhead(0);
    } finally {
      _appendingNext = false;
      if (mounted) setState(() {});
    }
  }

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.broken_image_outlined, size: 52, color: Colors.white54),
            const SizedBox(height: 12),
            const Text(
              'No direct comic page images extracted.\nOpen the chapter externally if the host requires interactive checks.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () {
                final uri = Uri.tryParse(_currentUrl);
                if (uri != null) {
                  launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open Chapter in Browser'),
            ),
          ],
        ),
      ),
    );
  }
}
