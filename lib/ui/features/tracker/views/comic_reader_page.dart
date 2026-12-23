import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../data/services/catalogs/catalog_service.dart';
import '../../../../domain/models/media_type.dart';
import '../../../core/referer_network_image.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';

/// Built-in Comic Reader inspired by Kotatsu-Redo featuring smooth Vertical
/// Webtoon Scroll and Paged Reader modes, pinch-to-zoom, chapter drawer,
/// MangaDex at-home support, and automatic `reading_history` tracking.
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
  late String _currentUrl;
  late String _currentTitle;
  String? _currentChapterId;
  late bool _webtoonMode;
  ComicChapterPages _pages = const ComicChapterPages(imageUrls: []);
  bool _loading = true;
  int _pageIndex = 0;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.initialUrl;
    _currentTitle = widget.initialTitle;
    _currentChapterId = widget.initialChapterId;
    _webtoonMode = widget.viewModel.settings.defaultComicMode != 'paged';
    _loadPages(_currentUrl, _currentTitle, _currentChapterId);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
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
    setState(() {
      _pages = loaded;
      _loading = false;
    });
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

  @override
  Widget build(BuildContext context) {
    final idx = widget.chapters.indexWhere((c) => c.url == _currentUrl);
    final prevItem = idx > 0 ? widget.chapters[idx - 1] : null;
    final nextItem =
        (idx >= 0 && idx + 1 < widget.chapters.length) ? widget.chapters[idx + 1] : null;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.9),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.translatedSeriesTitle ?? widget.seriesTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, color: Colors.white70),
            ),
            Text(
              _currentTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _webtoonMode ? 'Switch to Paged mode' : 'Switch to Webtoon Scroll',
            onPressed: () {
              final next = !_webtoonMode;
              setState(() => _webtoonMode = next);
              widget.viewModel.updateReaderAndUpdaterSettings(
                defaultComicMode: next ? 'webtoon' : 'paged',
              );
            },
            icon: Icon(_webtoonMode ? Icons.menu_book : Icons.view_day),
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
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _pages.imageUrls.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.broken_image_outlined, size: 52, color: Colors.white54),
                        const SizedBox(height: 12),
                        const Text(
                          'No direct comic page images extracted.\nThis site may require browser/WebView rendering.',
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
                )
              : _webtoonMode
                  ? InteractiveViewer(
                      minScale: 1.0,
                      maxScale: 3.5,
                      child: ListView.builder(
                        itemCount: _pages.imageUrls.length,
                        itemBuilder: (context, i) {
                          return RefererAwareNetworkImage(
                            url: _pages.imageUrls[i],
                            sourceUrl: _currentUrl,
                            extraHeaders: _pages.headers,
                            fit: BoxFit.fitWidth,
                            loadingBuilder: (_, child, progress) {
                              if (progress == null) return child;
                              return const SizedBox(
                                height: 260,
                                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                              );
                            },
                            fallbackWidget: const SizedBox(
                              height: 140,
                              child: Center(
                                child: Icon(Icons.broken_image, color: Colors.white38),
                              ),
                            ),
                          );
                        },
                      ),
                    )
                  : Stack(
                      children: [
                        PageView.builder(
                          controller: _pageCtrl,
                          itemCount: _pages.imageUrls.length,
                          onPageChanged: (i) {
                            setState(() => _pageIndex = i);
                            final pct = ((i + 1) / _pages.imageUrls.length) * 100;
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
                          itemBuilder: (context, i) => InteractiveViewer(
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
                          ),
                        ),
                        Positioned(
                          bottom: 14,
                          right: 14,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${_pageIndex + 1} / ${_pages.imageUrls.length}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                    ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: Colors.black,
          child: Row(
            children: [
              OutlinedButton.icon(
                onPressed: prevItem != null
                    ? () => _loadPages(prevItem.url, prevItem.title, prevItem.chapterId)
                    : null,
                icon: const Icon(Icons.chevron_left),
                label: const Text('Prev'),
              ),
              const Spacer(),
              Text(
                '${_pages.imageUrls.length} pages',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: nextItem != null
                    ? () => _loadPages(nextItem.url, nextItem.title, nextItem.chapterId)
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
