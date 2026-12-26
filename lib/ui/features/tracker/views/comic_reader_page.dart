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
import '../../../../features/comic_reader/comic_reader_addons.dart';
import '../../../../features/downloads/download_queue_service.dart';
import '../../../../features/telemetry/live_telemetry_service.dart';
import '../../../core/chapter_number_parser.dart';
import '../../../core/chapter_stream_controller.dart';
import '../../../core/referer_network_image.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';
import '../../../core/yomitsu_toast.dart';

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
  bool _instantTranslateEnabled = false;
  bool _autoTranslateAllPages = false;
  bool _translatingNow = false;
  bool _peekingOriginal = false;
  String _translateTargetLang = 'en';
  String _koharuEndpoint = '';
  String _translatedChapterTitle = '';
  final Map<String, List<ComicTextBlock>> _translatedBlocksByUrl = {};
  bool _drawerAsc = true;
  bool _drawerGridMode = true;
  String _drawerQuery = '';
  final Set<String> _readUrls = {};
  final Map<String, int> _imageRetryNonce = {};
  final Map<String, double> _pageAspectRatios = {};
  final Map<int, GlobalKey> _webtoonItemKeys = {};
  late final ChapterStreamController _streamCtrl;
  final Set<String> _precachedUrls = {};
  final List<String> _pendingPreloadUrls = [];
  int _activeSegmentIndex = 0;
  double _lastKnownAspectRatio = 0.68;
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
    _scrollObserverDebounce?.cancel();
    // Flush final live reading position back to HistoryRepository for Detail screen sync.
    if (!_loading && _activeSegmentUrls.isNotEmpty) {
      final total = _activeSegmentUrls.length;
      final pct = (((_pageIndex + 1) / total) * 100.0).clamp(1.0, 100.0);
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
    }
    _pageCtrl.dispose();
    _webtoonScrollCtrl.dispose();
    if (_lockRotation) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  List<String> get _activeSegmentUrls {
    if (_webtoonSegments.isNotEmpty) {
      final idx = _activeSegmentIndex.clamp(0, _webtoonSegments.length - 1);
      return _webtoonSegments[idx].urls;
    }
    return _pages.imageUrls;
  }

  List<({
    bool isDivider,
    int segmentIndex,
    int pageIndexInSegment,
    int segmentPageCount,
    String text,
    String? prevTitle,
    String? nextTitle,
    String? url,
    String srcUrl,
    String? chapterId,
    String chapterTitle,
    Map<String, String> headers,
  })> _buildFlatWebtoonItems() {
    final flat = <({
      bool isDivider,
      int segmentIndex,
      int pageIndexInSegment,
      int segmentPageCount,
      String text,
      String? prevTitle,
      String? nextTitle,
      String? url,
      String srcUrl,
      String? chapterId,
      String chapterTitle,
      Map<String, String> headers,
    })>[];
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
          segmentIndex: sIdx,
          pageIndexInSegment: 0,
          segmentPageCount: seg.urls.length,
          text: 'End of ${segs[sIdx - 1].title} • Continuing to ${seg.title}',
          prevTitle: segs[sIdx - 1].title,
          nextTitle: seg.title,
          url: null,
          srcUrl: seg.url,
          chapterId: seg.chapterId,
          chapterTitle: seg.title,
          headers: const {},
        ));
      }
      for (var pIdx = 0; pIdx < seg.urls.length; pIdx++) {
        flat.add((
          isDivider: false,
          segmentIndex: sIdx,
          pageIndexInSegment: pIdx,
          segmentPageCount: seg.urls.length,
          text: '',
          prevTitle: null,
          nextTitle: null,
          url: seg.urls[pIdx],
          srcUrl: seg.url,
          chapterId: seg.chapterId,
          chapterTitle: seg.title,
          headers: seg.headers,
        ));
      }
    }
    return flat;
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
      final trLang = prefs.getString('v32_comic_lang');
      final koharu = prefs.getString('v32_comic_koharu_url');
      final autoAll = prefs.getBool('v32_comic_auto_translate_all');
      if (mounted) {
        setState(() {
          if (twoP != null) _twoPageLandscape = twoP;
          if (bm != null) _bookmarked = bm;
          if (trLang != null && trLang.isNotEmpty) _translateTargetLang = trLang;
          if (koharu != null) _koharuEndpoint = koharu;
          if (autoAll != null) _autoTranslateAllPages = autoAll;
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
    _scrollObserverDebounce?.cancel();
    setState(() => _autoScrollActive = enabled);
    if (!enabled) return;
    _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 32), (_) {
      if (!_webtoonScrollCtrl.hasClients) return;
      final next = _webtoonScrollCtrl.offset + (_autoScrollSpeed * 2.2);
      if (next >= _webtoonScrollCtrl.position.maxScrollExtent) {
        _autoScrollTimer?.cancel();
    _scrollObserverDebounce?.cancel();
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
      YoMiTsuToast.show(context, 'Saved page to $outPath');
    } catch (e) {
      if (!mounted) return;
      YoMiTsuToast.show(context, 'Could not save page: $e');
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
    YoMiTsuToast.show(context, added ? 'Saved to Global Bookmarks.' : 'Bookmark removed.');
  }

  /// Strict Kotatsu-Redo `PageLoader` priority preload queue:
  /// always prioritizes `current -> +1 -> +2 -> +3 -> -1` with 3x exponential
  /// retry backoff and NEVER permanently blacklists failed URLs.
  bool _preloadBusy = false;
  Timer? _scrollObserverDebounce;
  final Map<String, int> _preloadAttempts = {};
  int _lastWebtoonHistoryBucket = -1;
  String _lastWebtoonHistoryUrl = '';

  void _precacheAhead(int startFlatIndex, {int count = 3}) {
    if (!mounted) return;
    final flat = _buildFlatWebtoonItems();
    if (flat.isEmpty) return;
    final center = startFlatIndex.clamp(0, flat.length - 1);
    final indices = <int>[];
    for (var offset = 0; offset <= count; offset++) {
      final idx = center + offset;
      if (idx < flat.length) indices.add(idx);
    }
    if (center - 1 >= 0) indices.add(center - 1);

    final wanted = <({String url, String srcUrl, Map<String, String> headers})>[];
    for (final i in indices) {
      final item = flat[i];
      if (!item.isDivider && item.url != null && item.url!.startsWith('http')) {
        wanted.add((url: item.url!, srcUrl: item.srcUrl, headers: item.headers));
      }
    }
    _pendingPreloadUrls
      ..clear()
      ..addAll(wanted.map((w) => w.url));
    if (_preloadBusy) return;
    _preloadBusy = true;
    unawaited(_runSequentialPreload(wanted));
  }

  Future<void> _runSequentialPreload(
    List<({String url, String srcUrl, Map<String, String> headers})> queue,
  ) async {
    try {
      for (final entry in queue) {
        if (!mounted) break;
        if (_precachedUrls.contains(entry.url)) continue;
        final attempts = _preloadAttempts[entry.url] ?? 0;
        if (attempts >= 3) continue;

        bool loadedOk = false;
        for (var retry = attempts; retry < 3 && !loadedOk && mounted; retry++) {
          _preloadAttempts[entry.url] = retry + 1;
          try {
            final provider = NetworkImage(
              entry.url,
              headers: {
                ...buildRefererImageHeaders(entry.url, sourceUrl: entry.srcUrl),
                ...entry.headers,
              },
            );
            final completer = Completer<bool>();
            final stream = provider.resolve(ImageConfiguration.empty);
            late final ImageStreamListener listener;
            listener = ImageStreamListener(
              (info, _) {
                final w = info.image.width.toDouble();
                final h = info.image.height.toDouble();
                if (w > 0 && h > 0) {
                  final ratio = (w / h).clamp(0.32, 1.5);
                  _pageAspectRatios[entry.url] = ratio;
                  _lastKnownAspectRatio = ratio.clamp(0.48, 0.85);
                }
                stream.removeListener(listener);
                if (!completer.isCompleted) completer.complete(true);
              },
              onError: (_, _) {
                stream.removeListener(listener);
                if (!completer.isCompleted) completer.complete(false);
              },
            );
            stream.addListener(listener);
            loadedOk = await completer.future.timeout(
              const Duration(seconds: 12),
              onTimeout: () {
                stream.removeListener(listener);
                return false;
              },
            );
          } catch (_) {
            loadedOk = false;
          }
          if (!loadedOk && retry < 2 && mounted) {
            await Future<void>.delayed(Duration(milliseconds: 350 * (retry + 1)));
          }
        }
        if (loadedOk) {
          _precachedUrls.add(entry.url);
        }
      }
    } finally {
      _preloadBusy = false;
    }
  }

  /// Instant 1-tap Chrome-style auto-translate toggle.
  /// NEVER shows a blocking setup popup or Koharu configuration AlertDialog!
  Future<void> _toggleInstantTranslate() async {
    if (_instantTranslateEnabled) {
      setState(() => _instantTranslateEnabled = false);
      return;
    }
    setState(() {
      _instantTranslateEnabled = true;
      _translatingNow = true;
    });
    await _runPageTranslation();
  }

  Future<void> _runPageTranslation({String? specificImageUrl}) async {
    final targetImg = specificImageUrl ??
        (_pages.imageUrls.isNotEmpty
            ? _pages.imageUrls[_pageIndex.clamp(0, _pages.imageUrls.length - 1)]
            : '');
    final engine = ComicTranslationEngine(
      koharuBaseUrl: _koharuEndpoint.trim().isEmpty ? null : _koharuEndpoint.trim(),
    );
    try {
      // Always translate chapter title via keyless endpoint for zero-setup immediate value.
      final titleFuture = engine.translateTextKeyless(
        _currentTitle,
        targetLang: _translateTargetLang,
      );
      ComicTranslationResult? pageRes;
      if (_koharuEndpoint.trim().isNotEmpty && targetImg.isNotEmpty) {
        pageRes = await engine.translatePage(
          ComicTranslationRequest(
            imageUrl: targetImg,
            targetLanguage: _translateTargetLang,
          ),
        );
      }
      final translatedTitle = await titleFuture;
      if (!mounted) return;
      setState(() {
        _translatedChapterTitle = translatedTitle;
        if (pageRes != null && pageRes.ok && targetImg.isNotEmpty) {
          _translatedBlocksByUrl[targetImg] = pageRes.blocks;
        }
        _translatingNow = false;
      });
    } catch (_) {
      if (mounted) setState(() => _translatingNow = false);
    }
  }

  void _openAdvancedTranslatorOptions() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ComicTranslatorHudSheet(
        targetLanguage: _translateTargetLang,
        includeOsbSfx: true,
        cleaningOnly: false,
        holdToPeekOriginal: true,
        fontPack: 'Komika Hand',
        externalServerUrl: _koharuEndpoint,
        onApply: ({
          required String targetLanguage,
          required bool includeOsbSfx,
          required bool cleaningOnly,
          required bool holdToPeekOriginal,
          required String fontPack,
          required String externalServerUrl,
        }) async {
          setState(() {
            _translateTargetLang = targetLanguage;
            _koharuEndpoint = externalServerUrl;
          });
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('v32_comic_lang', targetLanguage);
          await prefs.setString('v32_comic_koharu_url', externalServerUrl);
          if (_instantTranslateEnabled) {
            unawaited(_runPageTranslation());
          }
        },
      ),
    );
  }

  Widget _buildPercentLoader(ImageChunkEvent progress, {String? imageUrl}) {
    final total = progress.expectedTotalBytes;
    final loaded = progress.cumulativeBytesLoaded;
    final pct = (total != null && total > 0)
        ? ((loaded / total) * 100).clamp(0, 99).round()
        : ((loaded / (loaded + 120000)) * 95).clamp(5, 95).round();
    final value = (total != null && total > 0)
        ? (loaded / total).clamp(0.0, 1.0)
        : (pct / 100.0);
    final aspect = (imageUrl != null ? _pageAspectRatios[imageUrl] : null) ??
        _lastKnownAspectRatio;
    return ColoredBox(
      color: const Color(0xFF07090F),
      child: AspectRatio(
        aspectRatio: aspect.clamp(0.45, 0.90),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 56,
                height: 56,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: value,
                      strokeWidth: 3.5,
                      backgroundColor: Colors.white12,
                      color: const Color(0xFF00E5FF),
                    ),
                    Text(
                      '$pct%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Loading page...',
                style: TextStyle(color: Colors.white54, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageErrorRetry(String imageUrl) {
    return ColoredBox(
      color: const Color(0xFF07090F),
      child: SizedBox(
        height: 220,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.broken_image_outlined, color: Colors.white38, size: 36),
              const SizedBox(height: 8),
              const Text(
                'Image failed to load',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: () {
                  setState(() {
                    _imageRetryNonce[imageUrl] = (_imageRetryNonce[imageUrl] ?? 0) + 1;
                  });
                },
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _wrapWithTranslationOverlay(String imageUrl, Widget imageWidget) {
    if (!_instantTranslateEnabled || _peekingOriginal) return imageWidget;
    final blocks = _translatedBlocksByUrl[imageUrl] ?? const [];
    if (blocks.isEmpty) return imageWidget;
    return GestureDetector(
      onLongPressStart: (_) => setState(() => _peekingOriginal = true),
      onLongPressEnd: (_) => setState(() => _peekingOriginal = false),
      child: Stack(
        children: [
          imageWidget,
          ...blocks.map(
            (b) => Positioned.fill(
              child: LayoutBuilder(
                builder: (_, box) => Stack(
                  children: [
                    Positioned(
                      left: b.box.x * box.maxWidth,
                      top: b.box.y * box.maxHeight,
                      width: (b.box.width * box.maxWidth).clamp(48.0, box.maxWidth),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.black87, width: 1),
                        ),
                        child: Text(
                          b.translatedText,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.black,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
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
      _readUrls.add(url);
      _pageIndex = 0;
      _loading = true;
    });
    final loaded = await widget.viewModel.fetchComicPages(url, chapterId: chapterId);
    if (!mounted) return;
    _streamCtrl.setActiveByUrl(url);
    setState(() {
      _pages = loaded;
      _loading = false;
      _activeSegmentIndex = 0;
      _lastWebtoonHistoryBucket = -1;
      _lastWebtoonHistoryUrl = url;
      _webtoonItemKeys.clear();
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
    if (_webtoonScrollCtrl.hasClients) {
      _webtoonScrollCtrl.jumpTo(0);
    }
    if (_pageCtrl.hasClients) {
      _pageCtrl.jumpToPage(0);
    }
    _precacheAhead(0);
    if (_instantTranslateEnabled && _autoTranslateAllPages) {
      unawaited(_runPageTranslation());
    }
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
                    leading: const Icon(Icons.translate_rounded),
                    title: const Text('Instant Translator & OCR Server'),
                    subtitle: Text(
                      _koharuEndpoint.trim().isEmpty
                          ? 'Target: ${_translateTargetLang.toUpperCase()} • Keyless instant overlay'
                          : 'Koharu/MangaTranslator endpoint active',
                    ),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _openAdvancedTranslatorOptions();
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.open_in_new_rounded),
                    title: const Text('Open chapter in browser'),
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

  Widget _buildChapterDrawer() {
    final sorted = ChapterNumberParser.sortStrictly(
      widget.chapters,
      titleOf: (c) => c.displayTitle,
      ascending: _drawerAsc,
    );
    final q = _drawerQuery.trim().toLowerCase();
    final filtered = q.isEmpty
        ? sorted
        : sorted
            .where((c) => c.displayTitle.toLowerCase().contains(q))
            .toList();
    final downloadedUrls = DownloadQueueService.instance.completedTasks
        .map((t) => t.itemTitle.toLowerCase())
        .toSet();

    String pillLabel(ViewerChapterItem ch) {
      final n = ChapterNumberParser.parse(ch.displayTitle);
      if (n != null) {
        return n == n.roundToDouble() ? 'Ch. ${n.round()}' : 'Ch. $n';
      }
      final t = ch.displayTitle.trim();
      return t.length > 10 ? '${t.substring(0, 9)}…' : t;
    }

    return Drawer(
      backgroundColor: const Color(0xFF0E121D),
      width: 320,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Chapters (${filtered.length})',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => setState(() => _drawerAsc = !_drawerAsc),
                    icon: Icon(
                      _drawerAsc
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded,
                      size: 16,
                    ),
                    label: Text(_drawerAsc ? 'Asc' : 'Desc'),
                  ),
                  IconButton(
                    tooltip: _drawerGridMode ? 'Compact list' : '4-col grid',
                    icon: Icon(
                      _drawerGridMode
                          ? Icons.view_list_rounded
                          : Icons.grid_view_rounded,
                    ),
                    onPressed: () =>
                        setState(() => _drawerGridMode = !_drawerGridMode),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(
                onChanged: (v) => setState(() => _drawerQuery = v),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Filter chapters...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Expanded(
              child: _drawerGridMode
                  ? GridView.builder(
                      padding: const EdgeInsets.all(10),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        childAspectRatio: 1.85,
                        crossAxisSpacing: 6,
                        mainAxisSpacing: 6,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final ch = filtered[i];
                        final isCurrent = ch.url == _currentUrl;
                        final isRead = _readUrls.contains(ch.url);
                        final isDl = downloadedUrls
                            .any((t) => t.contains(ch.displayTitle.toLowerCase()));
                        final bg = isCurrent
                            ? const Color(0xFF00E5FF).withValues(alpha: 0.25)
                            : (isRead
                                ? const Color(0xFF151926)
                                : const Color(0xFF1F2638));
                        final border = isCurrent
                            ? const Color(0xFF00E5FF)
                            : Colors.white12;
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            Navigator.pop(ctx);
                            _loadPages(ch.url, ch.title, ch.chapterId);
                          },
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: Stack(
                              children: [
                                Center(
                                  child: Text(
                                    pillLabel(ch),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: isCurrent
                                          ? FontWeight.w900
                                          : FontWeight.w600,
                                      color: isCurrent
                                          ? const Color(0xFF00E5FF)
                                          : (isRead
                                              ? Colors.white54
                                              : Colors.white),
                                    ),
                                  ),
                                ),
                                if (isDl)
                                  const Positioned(
                                    top: 3,
                                    right: 3,
                                    child: CircleAvatar(
                                      radius: 3,
                                      backgroundColor: Color(0xFF10B981),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    )
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final ch = filtered[i];
                        final isCurrent = ch.url == _currentUrl;
                        final isRead = _readUrls.contains(ch.url);
                        final isDl = downloadedUrls
                            .any((t) => t.contains(ch.displayTitle.toLowerCase()));
                        return ListTile(
                          dense: true,
                          selected: isCurrent,
                          title: Text(
                            ch.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight:
                                  isCurrent ? FontWeight.w900 : FontWeight.w600,
                              color: isCurrent
                                  ? const Color(0xFF00E5FF)
                                  : (isRead ? Colors.white54 : Colors.white),
                            ),
                          ),
                          trailing: isDl
                              ? const Icon(
                                  Icons.offline_pin_rounded,
                                  size: 16,
                                  color: Color(0xFF10B981),
                                )
                              : null,
                          onTap: () {
                            Navigator.pop(ctx);
                            _loadPages(ch.url, ch.title, ch.chapterId);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInstantTranslateHud() {
    const langs = ['en', 'es', 'fr', 'de', 'ja', 'ko', 'zh', 'id', 'hi', 'pt'];
    return Positioned(
      top: 66,
      left: 10,
      right: 10,
      child: SafeArea(
        bottom: false,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xEE101624),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: const Color(0xFF00E5FF).withValues(alpha: 0.65),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF00E5FF).withValues(alpha: 0.2),
                blurRadius: 12,
              ),
            ],
          ),
          child: Row(
            children: [
              const Icon(Icons.translate_rounded,
                  size: 16, color: Color(0xFF00E5FF)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _translatingNow
                      ? 'Translating → ${_translateTargetLang.toUpperCase()}...'
                      : (_translatedChapterTitle.isNotEmpty
                          ? _translatedChapterTitle
                          : 'Instant Translate ON • Hold page to peek'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              DropdownButton<String>(
                value: langs.contains(_translateTargetLang)
                    ? _translateTargetLang
                    : 'en',
                dropdownColor: const Color(0xFF151C2E),
                underline: const SizedBox.shrink(),
                isDense: true,
                style: const TextStyle(
                  color: Color(0xFF00E5FF),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                ),
                items: langs
                    .map((l) => DropdownMenuItem(
                          value: l,
                          child: Text(l.toUpperCase()),
                        ))
                    .toList(),
                onChanged: (v) async {
                  final next = v ?? 'en';
                  setState(() {
                    _translateTargetLang = next;
                    _translatingNow = true;
                  });
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('v32_comic_lang', next);
                  unawaited(_runPageTranslation());
                },
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: _autoTranslateAllPages
                    ? 'Auto-translate all pages: ON'
                    : 'Auto-translate all pages: OFF',
                icon: Icon(
                  _autoTranslateAllPages
                      ? Icons.auto_awesome_rounded
                      : Icons.auto_awesome_outlined,
                  size: 16,
                  color: _autoTranslateAllPages
                      ? const Color(0xFFFFB300)
                      : Colors.white70,
                ),
                onPressed: () async {
                  final next = !_autoTranslateAllPages;
                  setState(() => _autoTranslateAllPages = next);
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('v32_comic_auto_translate_all', next);
                },
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Optional OCR Server',
                icon: const Icon(Icons.tune_rounded,
                    size: 16, color: Colors.white70),
                onPressed: _openAdvancedTranslatorOptions,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Hide translator bar',
                icon: const Icon(Icons.close_rounded,
                    size: 16, color: Colors.white70),
                onPressed: () =>
                    setState(() => _instantTranslateEnabled = false),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orderedAsc = _streamCtrl.chronologicalChapters;
    final idx = orderedAsc.indexWhere((c) => c.url == _currentUrl);
    final prevItem = idx > 0 ? orderedAsc[idx - 1] : null;
    final nextItem = (idx >= 0 && idx + 1 < orderedAsc.length)
        ? orderedAsc[idx + 1]
        : null;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final useTwoPages = _twoPageLandscape &&
        isLandscape &&
        (_readMode == ComicReadMode.standard || _readMode == ComicReadMode.rtl);
    final activeUrls = _activeSegmentUrls;
    final maxPage = activeUrls.isNotEmpty ? activeUrls.length - 1 : 0;

    return Scaffold(
      backgroundColor: const Color(0xFF07090F),
      endDrawer: widget.chapters.isEmpty ? null : _buildChapterDrawer(),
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
                        tooltip: 'Instant Translate Overlay',
                        icon: Icon(
                          Icons.translate_rounded,
                          color: _instantTranslateEnabled
                              ? const Color(0xFF00E5FF)
                              : Colors.white,
                        ),
                        onPressed: _toggleInstantTranslate,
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
          // Non-blocking Chrome-style Instant Auto-Translate HUD Pill
          if (_instantTranslateEnabled) _buildInstantTranslateHud(),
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
                            label: '${_pageIndex.clamp(0, maxPage) + 1} / ${activeUrls.length}',
                            onChanged: maxPage > 0
                                ? (v) {
                                    final target = v.round();
                                    setState(() => _pageIndex = target);
                                    if (_readMode != ComicReadMode.webtoon &&
                                        _pageCtrl.hasClients) {
                                      _pageCtrl.jumpToPage(target);
                                    } else if (_readMode == ComicReadMode.webtoon &&
                                        _webtoonScrollCtrl.hasClients &&
                                        _webtoonScrollCtrl.position.maxScrollExtent > 0) {
                                      final flat = _buildFlatWebtoonItems();
                                      final flatTarget = flat.indexWhere(
                                        (f) =>
                                            !f.isDivider &&
                                            f.segmentIndex == _activeSegmentIndex &&
                                            f.pageIndexInSegment == target,
                                      );
                                      final ratio = (flatTarget >= 0 && flat.length > 1)
                                          ? flatTarget / (flat.length - 1)
                                          : (target / maxPage);
                                      _webtoonScrollCtrl.jumpTo(
                                        (ratio * _webtoonScrollCtrl.position.maxScrollExtent)
                                            .clamp(0.0, _webtoonScrollCtrl.position.maxScrollExtent),
                                      );
                                    }
                                    _precacheAhead(target);
                                  }
                                : null,
                          ),
                        ),
                        if (activeUrls.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Text(
                              '${_pageIndex.clamp(0, maxPage) + 1}/${activeUrls.length}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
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
      final flat = _buildFlatWebtoonItems();

      return InteractiveViewer(
        minScale: 1.0,
        maxScale: 3.5,
        child: ColoredBox(
          color: const Color(0xFF07090F),
          child: ListView.builder(
            controller: _webtoonScrollCtrl,
            scrollCacheExtent: const ScrollCacheExtent.pixels(2600),
            padding: EdgeInsets.zero,
            itemCount: flat.length + (_appendingNext ? 1 : 0),
            itemBuilder: (context, i) {
              if (i >= flat.length) {
                return Container(
                  margin: const EdgeInsets.symmetric(vertical: 20, horizontal: 20),
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141926),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0xFF00E5FF).withValues(alpha: 0.45),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF00E5FF),
                        ),
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Preloading next chapter seamlessly…',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                );
              }
              final item = flat[i];
              final itemKey = _webtoonItemKeys.putIfAbsent(i, GlobalKey.new);
              if (item.isDivider) {
                return Container(
                  key: itemKey,
                  margin: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF161C2E), Color(0xFF111624)],
                    ),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0xFF00E5FF).withValues(alpha: 0.55),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF00E5FF).withValues(alpha: 0.14),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_stories_rounded,
                        size: 16,
                        color: Color(0xFF00E5FF),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          item.text,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }
              final imgUrl = item.url ?? '';
              final nonce = _imageRetryNonce[imgUrl] ?? 0;
              final img = ColoredBox(
                key: itemKey,
                color: const Color(0xFF07090F),
                child: RefererAwareNetworkImage(
                  key: ValueKey('$imgUrl#$nonce'),
                  url: item.url,
                  sourceUrl: item.srcUrl,
                  extraHeaders: item.headers,
                  fit: BoxFit.fitWidth,
                  cacheWidth: null,
                  loadingBuilder: (_, child, progress) {
                    if (progress == null) return child;
                    return _buildPercentLoader(progress, imageUrl: imgUrl);
                  },
                  fallbackWidget: _buildImageErrorRetry(imgUrl),
                ),
              );
              return _wrapWithTranslationOverlay(imgUrl, img);
            },
          ),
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
        _precacheAhead(actual + 1);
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
          return ColoredBox(
            color: const Color(0xFF07090F),
            child: Row(
              children: [
                Expanded(
                  child: RefererAwareNetworkImage(
                    url: _pages.imageUrls[leftIdx],
                    sourceUrl: _currentUrl,
                    extraHeaders: _pages.headers,
                    fit: BoxFit.contain,
                    cacheWidth: null,
                  ),
                ),
                if (rightIdx < _pages.imageUrls.length)
                  Expanded(
                    child: RefererAwareNetworkImage(
                      url: _pages.imageUrls[rightIdx],
                      sourceUrl: _currentUrl,
                      extraHeaders: _pages.headers,
                      fit: BoxFit.contain,
                      cacheWidth: null,
                    ),
                  ),
              ],
            ),
          );
        }
        final imgUrl = _pages.imageUrls[i];
        final nonce = _imageRetryNonce[imgUrl] ?? 0;
        return InteractiveViewer(
          minScale: 1.0,
          maxScale: 4.0,
          child: ColoredBox(
            color: const Color(0xFF07090F),
            child: Center(
              child: _wrapWithTranslationOverlay(
                imgUrl,
                RefererAwareNetworkImage(
                  key: ValueKey('$imgUrl#$nonce'),
                  url: imgUrl,
                  sourceUrl: _currentUrl,
                  extraHeaders: _pages.headers,
                  fit: BoxFit.contain,
                  cacheWidth: null,
                  loadingBuilder: (_, child, progress) {
                    if (progress == null) return child;
                    return _buildPercentLoader(progress, imageUrl: imgUrl);
                  },
                  fallbackWidget: _buildImageErrorRetry(imgUrl),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _onWebtoonScroll() {
    if (_readMode != ComicReadMode.webtoon || !_webtoonScrollCtrl.hasClients || _loading) {
      return;
    }
    _scrollObserverDebounce?.cancel();
    _scrollObserverDebounce = Timer(const Duration(milliseconds: 90), _syncWebtoonPosition);
  }

  void _syncWebtoonPosition() {
    if (!mounted ||
        _readMode != ComicReadMode.webtoon ||
        !_webtoonScrollCtrl.hasClients ||
        _loading) {
      return;
    }
    final pos = _webtoonScrollCtrl.position;
    final flat = _buildFlatWebtoonItems();
    if (flat.isEmpty || pos.maxScrollExtent <= 0) return;

    final frac = (pos.pixels / pos.maxScrollExtent).clamp(0.0, 1.0);
    // Determine exact currently visible flat page ONLY from laid-out RenderBoxes
    // so rapid scrolling or newly appended segments can never jump chapters via proportion.
    int visibleFlatIdx = -1;
    final viewportCenter = MediaQuery.sizeOf(context).height * 0.42;
    for (final entry in _webtoonItemKeys.entries) {
      if (entry.key >= flat.length) continue;
      final ctx = entry.value.currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      final bottom = top + box.size.height;
      if (top <= viewportCenter && bottom > 0) {
        visibleFlatIdx = entry.key;
        if (bottom >= viewportCenter) break;
      }
    }
    if (visibleFlatIdx < 0) {
      // Only trigger seamless append near the bottom; never change active chapter by guess!
      if (_seamlessNextChapter && !_appendingNext && frac >= 0.88) {
        unawaited(_appendNextWebtoonChapter());
      }
      return;
    }

    final current = flat[visibleFlatIdx];
    final nextSegIdx = current.segmentIndex;
    // Guard against multi-chapter cascading jumps: allow at most ±1 segment per observer tick.
    if ((nextSegIdx - _activeSegmentIndex).abs() > 1) {
      return;
    }
    final nextPageInSeg = current.pageIndexInSegment;
    final segTotal = current.segmentPageCount > 0 ? current.segmentPageCount : 1;
    final chapterChanged = current.srcUrl != _currentUrl;
    final pageChanged = nextPageInSeg != _pageIndex || nextSegIdx != _activeSegmentIndex;

    if ((chapterChanged || pageChanged) && mounted) {
      setState(() {
        _activeSegmentIndex = nextSegIdx;
        _pageIndex = nextPageInSeg;
        if (chapterChanged) {
          _currentUrl = current.srcUrl;
          _currentTitle = current.chapterTitle;
          _currentChapterId = current.chapterId;
          _readUrls.add(current.srcUrl);
          _streamCtrl.setActiveByUrl(current.srcUrl);
        }
      });
    }

    // Strict ordered priority preload ahead from the exact visible flat index.
    _precacheAhead(visibleFlatIdx, count: 3);

    final pct = (((nextPageInSeg + 1) / segTotal) * 100.0).clamp(1.0, 100.0);
    final bucket = (pct / 10).floor();
    if (bucket != _lastWebtoonHistoryBucket || _lastWebtoonHistoryUrl != current.srcUrl) {
      _lastWebtoonHistoryBucket = bucket;
      _lastWebtoonHistoryUrl = current.srcUrl;
      unawaited(
        widget.viewModel.recordHistory(
          seriesKey: widget.seriesKey,
          sourceId: widget.sourceId,
          mediaType: MediaType.comic,
          seriesTitle: widget.seriesTitle,
          translatedSeriesTitle: widget.translatedSeriesTitle,
          coverUrl: widget.coverUrl,
          seriesUrl: widget.seriesUrl,
          itemTitle: current.chapterTitle,
          itemUrl: current.srcUrl,
          progressPercent: pct,
        ),
      );
    }

    if (_seamlessNextChapter &&
        !_appendingNext &&
        (frac >= 0.80 || visibleFlatIdx >= flat.length - 3)) {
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
      unawaited(LiveTelemetryService.instance.recordChapterCompleted(worldId: 'comic'));
      // Append inline WITHOUT popping/exiting or hijacking active chapter title until
      // the user actually scrolls past the transition pill!
      setState(() {
        _webtoonSegments.add((
          title: next.title,
          url: next.url,
          chapterId: next.chapterId,
          urls: loaded.imageUrls,
          headers: loaded.headers,
        ));
      });
      _precacheAhead(_buildFlatWebtoonItems().length - loaded.imageUrls.length, count: 3);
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
