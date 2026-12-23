import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../data/services/catalogs/catalog_service.dart';
import '../../../../domain/models/media_type.dart';
import '../../../core/app_theme.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';

/// Multi-server episode player for Donghua, Anime, Drama, and Video/Audiobook streams.
///
/// Supports direct MP4 / HLS `.m3u8` streams (`video_player`), WordPress AnimeStream
/// decoded `select.mirror` base64 `<iframe>` embeds displayed as selectable server chips,
/// strict popup/redirect blocking inside the embedded player, Prev/Next navigation,
/// episode drawer, Auto-Play Next, and automatic `reading_history` persistence.
class EpisodePlayerPage extends StatefulWidget {
  const EpisodePlayerPage({
    super.key,
    required this.viewModel,
    required this.seriesKey,
    required this.sourceId,
    required this.mediaType,
    required this.seriesTitle,
    this.translatedSeriesTitle,
    this.coverUrl,
    this.seriesUrl,
    required this.initialTitle,
    required this.initialUrl,
    this.episodes = const [],
  });

  final TrackerViewModel viewModel;
  final String seriesKey;
  final String sourceId;
  final MediaType mediaType;
  final String seriesTitle;
  final String? translatedSeriesTitle;
  final String? coverUrl;
  final String? seriesUrl;
  final String initialTitle;
  final String initialUrl;
  final List<ViewerChapterItem> episodes;

  @override
  State<EpisodePlayerPage> createState() => _EpisodePlayerPageState();
}

class _EpisodePlayerPageState extends State<EpisodePlayerPage> {
  late String _currentUrl;
  late String _currentTitle;
  late bool _autoPlayNext;

  List<VideoStreamSource> _streams = const [];
  int _selectedServerIndex = 0;
  bool _loading = true;

  VideoPlayerController? _videoCtrl;
  WebViewController? _webCtrl;

  bool get _supportsNativeVideo =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  bool get _supportsWebView => Platform.isAndroid || Platform.isIOS;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.initialUrl;
    _currentTitle = widget.initialTitle;
    _autoPlayNext = widget.viewModel.settings.autoPlayNextEpisode;
    _loadEpisode(_currentUrl, _currentTitle);
  }

  @override
  void dispose() {
    _videoCtrl?.removeListener(_onVideoTick);
    _videoCtrl?.dispose();
    super.dispose();
  }

  void _onVideoTick() {
    final c = _videoCtrl;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.duration.inSeconds > 0 &&
        c.value.position >= c.value.duration - const Duration(seconds: 1) &&
        !c.value.isPlaying &&
        _autoPlayNext) {
      final idx = widget.episodes.indexWhere((e) => e.url == _currentUrl);
      if (idx >= 0 && idx + 1 < widget.episodes.length) {
        final next = widget.episodes[idx + 1];
        _loadEpisode(next.url, next.title);
      }
    }
  }

  Future<void> _loadEpisode(String url, String title) async {
    await _videoCtrl?.dispose();
    _videoCtrl = null;
    _webCtrl = null;

    setState(() {
      _currentUrl = url;
      _currentTitle = title;
      _selectedServerIndex = 0;
      _loading = true;
    });

    final streams = await widget.viewModel.fetchVideoStreams(url);
    if (!mounted) return;
    setState(() {
      _streams = streams;
      _loading = false;
    });

    unawaited(
      widget.viewModel.recordHistory(
        seriesKey: widget.seriesKey,
        sourceId: widget.sourceId,
        mediaType: widget.mediaType,
        seriesTitle: widget.seriesTitle,
        translatedSeriesTitle: widget.translatedSeriesTitle,
        coverUrl: widget.coverUrl,
        seriesUrl: widget.seriesUrl,
        itemTitle: _currentTitle,
        itemUrl: _currentUrl,
        progressPercent: 10.0,
      ),
    );

    if (streams.isNotEmpty) {
      await _activateServer(0);
    }
  }

  Future<void> _activateServer(int index) async {
    if (index < 0 || index >= _streams.length) return;
    await _videoCtrl?.dispose();
    _videoCtrl = null;
    _webCtrl = null;

    final stream = _streams[index];
    setState(() => _selectedServerIndex = index);

    if (stream.isDirectStream && _supportsNativeVideo) {
      try {
        final ctrl = VideoPlayerController.networkUrl(
          Uri.parse(stream.url),
          httpHeaders: stream.headers,
        );
        await ctrl.initialize();
        ctrl.addListener(_onVideoTick);
        await ctrl.play();
        if (!mounted) {
          await ctrl.dispose();
          return;
        }
        setState(() => _videoCtrl = ctrl);
        return;
      } catch (_) {
        // Fallback to isolated embed WebView below.
      }
    }

    if (_supportsWebView) {
      final allowedHost = Uri.tryParse(stream.url)?.host.toLowerCase() ?? '';
      final web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (req) {
              // Popup/ad-redirect blocker: keep navigation scoped to embed host.
              final targetHost = Uri.tryParse(req.url)?.host.toLowerCase() ?? '';
              if (allowedHost.isNotEmpty &&
                  targetHost.isNotEmpty &&
                  targetHost != allowedHost &&
                  !targetHost.endsWith('.$allowedHost')) {
                return NavigationDecision.prevent;
              }
              return NavigationDecision.navigate;
            },
          ),
        );
      // Wrap isolated iframe in dark container when URL is an embed player.
      final htmlDoc = '''<!DOCTYPE html>
<html><head><meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;padding:0;width:100%;height:100%;background:#000;overflow:hidden}
iframe{border:0;width:100%;height:100%}</style></head>
<body><iframe src="${stream.url}" allowfullscreen allow="autoplay; fullscreen; encrypted-media"></iframe></body></html>''';
      await web.loadHtmlString(htmlDoc, baseUrl: stream.url);
      if (mounted) {
        setState(() => _webCtrl = web);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeStream = _streams.isNotEmpty
        ? _streams[_selectedServerIndex.clamp(0, _streams.length - 1)]
        : null;
    final idx = widget.episodes.indexWhere((e) => e.url == _currentUrl);
    final prevEp = idx > 0 ? widget.episodes[idx - 1] : null;
    final nextEp = (idx >= 0 && idx + 1 < widget.episodes.length)
        ? widget.episodes[idx + 1]
        : null;

    return Scaffold(
      backgroundColor: const Color(0xFF070910),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0D18),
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
          if (widget.episodes.isNotEmpty)
            Builder(
              builder: (ctx) => IconButton(
                tooltip: 'Episode drawer',
                onPressed: () => Scaffold.of(ctx).openEndDrawer(),
                icon: const Icon(Icons.playlist_play),
              ),
            ),
          IconButton(
            tooltip: 'Open stream externally',
            onPressed: () {
              final target = activeStream?.url ?? _currentUrl;
              final uri = Uri.tryParse(target);
              if (uri != null) {
                launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
            icon: const Icon(Icons.open_in_new),
          ),
        ],
      ),
      endDrawer: widget.episodes.isEmpty
          ? null
          : Drawer(
              child: SafeArea(
                child: ListView.builder(
                  itemCount: widget.episodes.length,
                  itemBuilder: (context, i) {
                    final ep = widget.episodes[i];
                    return ListTile(
                      selected: ep.url == _currentUrl,
                      leading: const Icon(Icons.play_circle_outline),
                      title: Text(ep.displayTitle),
                      onTap: () {
                        Navigator.pop(context);
                        _loadEpisode(ep.url, ep.title);
                      },
                    );
                  },
                ),
              ),
            ),
      body: Column(
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              color: Colors.black,
              alignment: Alignment.center,
              child: _loading
                  ? const CircularProgressIndicator()
                  : _videoCtrl != null && _videoCtrl!.value.isInitialized
                      ? Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            VideoPlayer(_videoCtrl!),
                            VideoProgressIndicator(
                              _videoCtrl!,
                              allowScrubbing: true,
                              colors: const VideoProgressColors(
                                playedColor: AppTheme.amberGlow,
                              ),
                            ),
                            Positioned(
                              bottom: 12,
                              left: 12,
                              child: IconButton.filled(
                                onPressed: () {
                                  if (_videoCtrl!.value.isPlaying) {
                                    _videoCtrl!.pause();
                                  } else {
                                    _videoCtrl!.play();
                                  }
                                  setState(() {});
                                },
                                icon: Icon(
                                  _videoCtrl!.value.isPlaying
                                      ? Icons.pause
                                      : Icons.play_arrow,
                                ),
                              ),
                            ),
                          ],
                        )
                      : _webCtrl != null
                          ? WebViewWidget(controller: _webCtrl!)
                          : _desktopPlayerFallback(activeStream),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_streams.isNotEmpty) ...[
                  Text(
                    'Playback Servers (${_streams.length})',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: Colors.white70,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(_streams.length, (i) {
                      final s = _streams[i];
                      return ChoiceChip(
                        avatar: Icon(
                          s.isDirectStream ? Icons.hd_outlined : Icons.dns_outlined,
                          size: 16,
                        ),
                        label: Text(s.label),
                        selected: i == _selectedServerIndex,
                        onSelected: (_) => _activateServer(i),
                      );
                    }),
                  ),
                  const SizedBox(height: 12),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-Play Next Episode'),
                  value: _autoPlayNext,
                  onChanged: (v) {
                    setState(() => _autoPlayNext = v);
                    widget.viewModel.updateReaderAndUpdaterSettings(
                      autoPlayNextEpisode: v,
                    );
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: prevEp != null
                            ? () => _loadEpisode(prevEp.url, prevEp.title)
                            : null,
                        icon: const Icon(Icons.skip_previous),
                        label: const Text('Previous'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: nextEp != null
                            ? () => _loadEpisode(nextEp.url, nextEp.title)
                            : null,
                        icon: const Icon(Icons.skip_next),
                        label: const Text('Next Episode'),
                      ),
                    ),
                  ],
                ),
                if (widget.episodes.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text(
                    'Episodes (${widget.episodes.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ...widget.episodes.map((ep) {
                    final active = ep.url == _currentUrl;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Card(
                        color: active
                            ? Theme.of(context).colorScheme.primaryContainer
                            : null,
                        child: ListTile(
                          leading: Icon(
                            active ? Icons.play_arrow : Icons.play_circle_outline,
                          ),
                          title: Text(ep.displayTitle),
                          onTap: () => _loadEpisode(ep.url, ep.title),
                        ),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _desktopPlayerFallback(VideoStreamSource? stream) {
    final target = stream?.url ?? _currentUrl;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.smart_display_outlined,
            size: 48,
            color: AppTheme.amberGlow,
          ),
          const SizedBox(height: 10),
          Text(
            stream?.isDirectStream == true
                ? 'Direct HD stream decoded! Play externally on desktop.'
                : 'Popup-blocked embed player runs natively on Android & iOS. Play externally or copy server URL on desktop.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            children: [
              FilledButton.icon(
                onPressed: () {
                  final uri = Uri.tryParse(target);
                  if (uri != null) {
                    launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                icon: const Icon(Icons.play_arrow),
                label: const Text('Play Selected Server'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: target));
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Server URL copied.')),
                  );
                },
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('Copy URL'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
