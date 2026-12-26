import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/net/headless_webview_bridge.dart';
import '../../../../data/services/ad_block_service.dart';
import '../../../../data/services/catalogs/catalog_service.dart';
import '../../../../data/services/media_server_splitter.dart';
import '../../../../domain/models/media_type.dart';
import '../../../core/app_theme.dart';
import '../../../core/chapter_episode_list_view.dart';
import '../../../core/kotatsu_chapter_drawer.dart';
import '../../../../features/downloads/download_queue_service.dart';
import '../../../../features/drama/drama_scraper_plugin.dart';
import '../../../../features/telemetry/live_telemetry_service.dart';
import '../../../../features/yomitsu_tracker/yomitsu_tracker_models.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';
import '../../../core/yomitsu_toast.dart';

/// Multi-server episode player for Donghua, Anime, Drama, and Video/Audiobook streams.
///
/// Features:
/// - **3-Layer Video Ad Blocker** (`AdBlockService`): `ContentBlocker` rules, popup/redirect
///   hijack lock (`onCreateWindow` deny), and `AT_DOCUMENT_START` shield JS, with a live
///   blocked-count shield toggle in the toolbar.
/// - **Compact Full-Width Server Dropdown Selector** right below the player so
///   `Auto-Play Next`, `Previous`/`Next`, and `Episodes` stay visible above the fold.
/// - **Universal `ChapterEpisodeListView`** (`Asc`/`Desc` + `List`/`Grid`/`Icon`).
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
  List<VideoStreamSource> _downloadLinks = const [];
  int _selectedServerIndex = 0;
  bool _loading = true;
  bool _scrobbledCurrent = false;
  DateTime? _watchStartedAt;
  DateTime _lastPosPersistAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _controllerSwapGen = 0;
  int _webReloadSeed = 0;

  VideoPlayerController? _videoCtrl;

  bool get _supportsNativeVideo =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  bool get _supportsInAppWebView =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.initialUrl;
    _currentTitle = widget.initialTitle;
    _autoPlayNext = widget.viewModel.settings.autoPlayNextEpisode;
    unawaited(AdBlockService.instance.ensureLoaded());
    AdBlockService.instance.resetSessionCounter();
    _loadEpisode(_currentUrl, _currentTitle);
  }

  @override
  void dispose() {
    if (_watchStartedAt != null) {
      final secs = DateTime.now().difference(_watchStartedAt!).inSeconds;
      if (secs > 0) {
        unawaited(LiveTelemetryService.instance.recordWatchSeconds(
          secs,
          worldId: widget.mediaType.name,
        ));
      }
    }
    _videoCtrl?.removeListener(_onVideoTick);
    _videoCtrl?.dispose();
    super.dispose();
  }

  void _onVideoTick() {
    final c = _videoCtrl;
    if (c == null || !c.value.isInitialized) return;
    final dur = c.value.duration.inSeconds;
    final pos = c.value.position.inSeconds;
    final now = DateTime.now();
    // Debounce playback position persistence to every 5 seconds to prevent UI-thread ANRs.
    if (dur > 0 && now.difference(_lastPosPersistAt) >= const Duration(seconds: 5)) {
      _lastPosPersistAt = now;
      final pct = ((pos / dur) * 100.0).clamp(1.0, 100.0);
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
          progressPercent: pct,
        ),
      );
    }
    if (dur > 0 && pos >= (dur * 0.80) && !_scrobbledCurrent) {
      _scrobbledCurrent = true;
      unawaited(LiveTelemetryService.instance.recordEpisodeCompleted(
        worldId: widget.mediaType.name,
      ));
      final idx = widget.episodes.indexWhere((e) => e.url == _currentUrl);
      if (idx >= 0) {
        unawaited(_tryAutoScrobbleEpisode(idx + 1));
      }
    }
    if (dur > 0 &&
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

  Future<void> _tryAutoScrobbleEpisode(int epNumber) async {
    try {
      await YoMiTsuTrackerStore.instance.ensureLoaded();
      final match = YoMiTsuTrackerStore.instance.entries.where(
        (e) => e.title.toLowerCase() == widget.seriesTitle.toLowerCase(),
      );
      if (match.isNotEmpty) {
        final e = match.first;
        if (epNumber > e.progress) {
          await YoMiTsuTrackerStore.instance.upsertEntry(
            e.copyWith(progress: epNumber),
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _loadEpisode(String url, String title) async {
    _controllerSwapGen++;
    final old = _videoCtrl;
    _videoCtrl = null;
    old?.removeListener(_onVideoTick);
    await old?.dispose();
    _scrobbledCurrent = false;
    _watchStartedAt = DateTime.now();

    setState(() {
      _currentUrl = url;
      _currentTitle = title;
      _selectedServerIndex = 0;
      _loading = true;
    });

    final rawStreams = await widget.viewModel.fetchVideoStreams(url);
    final split = MediaServerSplitter.split(rawStreams);
    if (!mounted) return;
    setState(() {
      _streams = split.streamServers;
      _downloadLinks = split.downloadLinks;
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

    if (_streams.isNotEmpty) {
      await _activateServer(0);
    }
  }

  void _openDownloadLinksSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Separated Download Links (${_downloadLinks.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              if (_downloadLinks.isEmpty)
                const Text('No direct download mirrors exposed for this episode.')
              else
                ..._downloadLinks.map(
                  (d) {
                    final parsed = DramaScraperPlugin.classifyDownload(d.label, d.url);
                    return ListTile(
                      leading: const Icon(Icons.download_for_offline_rounded, color: Color(0xFF34D399)),
                      title: Text(d.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(d.url, maxLines: 1, overflow: TextOverflow.ellipsis),
                          if (parsed != null) ...[
                            const SizedBox(height: 4),
                            DramaDownloadPill(link: parsed),
                          ],
                        ],
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        if (d.isDirectStream && d.url.toLowerCase().contains('.mp4')) {
                          unawaited(DownloadQueueService.instance.enqueueDirectFile(
                            worldId: widget.mediaType.name,
                            mediaType: widget.mediaType,
                            seriesKey: widget.seriesKey,
                            seriesTitle: widget.seriesTitle,
                            itemTitle: _currentTitle,
                            url: d.url,
                            coverUrl: widget.coverUrl,
                          ));
                          YoMiTsuToast.show(context, 'Queued offline MP4 download!');
                        } else {
                          final uri = Uri.tryParse(d.url);
                          if (uri != null) {
                            launchUrl(uri, mode: LaunchMode.externalApplication);
                          }
                        }
                      },
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _activateServer(int index) async {
    if (index < 0 || index >= _streams.length) return;
    final gen = ++_controllerSwapGen;
    final old = _videoCtrl;
    _videoCtrl = null;
    old?.removeListener(_onVideoTick);
    await old?.dispose();

    if (!mounted || gen != _controllerSwapGen) return;
    final stream = _streams[index];
    setState(() {
      _selectedServerIndex = index;
      _webReloadSeed++;
    });

    if (stream.isDirectStream && _supportsNativeVideo) {
      try {
        final ctrl = VideoPlayerController.networkUrl(
          Uri.parse(stream.url),
          httpHeaders: stream.headers,
        );
        await ctrl.initialize();
        if (!mounted || gen != _controllerSwapGen) {
          await ctrl.dispose();
          return;
        }
        ctrl.addListener(_onVideoTick);
        await ctrl.play();
        if (!mounted || gen != _controllerSwapGen) {
          ctrl.removeListener(_onVideoTick);
          await ctrl.dispose();
          return;
        }
        setState(() => _videoCtrl = ctrl);
      } catch (_) {
        // Falls through cleanly to isolated InAppWebView player below.
      }
    }
  }

  String _isolatedEmbedHtml(String embedUrl) => '''<!DOCTYPE html>
<html><head><meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;padding:0;width:100%;height:100%;background:#000;overflow:hidden}
iframe{border:0;width:100%;height:100%}</style></head>
<body><iframe src="$embedUrl" allowfullscreen allow="autoplay; fullscreen; encrypted-media" referrerpolicy="origin"></iframe></body></html>''';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeStream = _streams.isNotEmpty
        ? _streams[_selectedServerIndex.clamp(0, _streams.length - 1)]
        : null;
    final idx = widget.episodes.indexWhere((e) => e.url == _currentUrl);
    final prevEp = idx > 0 ? widget.episodes[idx - 1] : null;
    final nextEp = (idx >= 0 && idx + 1 < widget.episodes.length)
        ? widget.episodes[idx + 1]
        : null;

    final epItems = widget.episodes
        .map(
          (e) => UniversalChapterItem(
            title: e.displayTitle,
            url: e.url,
            chapterId: e.chapterId,
            isCompleted: e.url == _currentUrl,
          ),
        )
        .toList();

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
          // Live 3-Layer Video Ad Blocker Shield Toggle + Counter Badge
          ValueListenableBuilder<bool>(
            valueListenable: AdBlockService.instance.enabledNotifier,
            builder: (context, enabled, _) => ValueListenableBuilder<int>(
              valueListenable: AdBlockService.instance.blockedCountNotifier,
              builder: (context, blocked, _) => IconButton(
                tooltip: enabled
                    ? 'Ad Blocker ON ($blocked blocked) — tap to toggle'
                    : 'Ad Blocker OFF — tap to enable',
                onPressed: () {
                  AdBlockService.instance.setEnabled(!enabled);
                  setState(() => _webReloadSeed++);
                },
                icon: Badge(
                  isLabelVisible: enabled && blocked > 0,
                  label: Text('$blocked'),
                  backgroundColor: AppTheme.completedGreen,
                  textColor: Colors.black,
                  child: Icon(
                    enabled ? Icons.shield : Icons.shield_outlined,
                    color: enabled ? AppTheme.completedGreen : Colors.white54,
                  ),
                ),
              ),
            ),
          ),
          if (_downloadLinks.isNotEmpty)
            IconButton(
              tooltip: 'Download links (${_downloadLinks.length})',
              onPressed: _openDownloadLinksSheet,
              icon: Badge(
                label: Text('${_downloadLinks.length}'),
                child: const Icon(Icons.download_for_offline_outlined),
              ),
            ),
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
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: SingleChildScrollView(
                    child: ChapterEpisodeListView(
                      items: epItems,
                      mediaType: widget.mediaType,
                      fallbackCoverUrl: widget.coverUrl,
                      sourceUrl: widget.seriesUrl,
                      prefKeyPrefix: 'player_drawer_eps',
                      onItemTap: (item) {
                        Navigator.pop(context);
                        _loadEpisode(item.url, item.title);
                      },
                    ),
                  ),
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
                      ? _buildNativeVideoPlayer()
                      : (_supportsInAppWebView && activeStream != null)
                          ? _buildAdBlockedInAppWebView(activeStream)
                          : _desktopPlayerFallback(activeStream),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                // Compact full-width Server Dropdown Selector (keeps controls above the fold!)
                if (_streams.isNotEmpty) ...[
                  DropdownButtonFormField<int>(
                    key: ValueKey('srv_dd_${_streams.length}_$_selectedServerIndex'),
                    initialValue: _selectedServerIndex.clamp(0, _streams.length - 1),
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Server (${_streams.length})',
                      prefixIcon: Icon(
                        (activeStream?.isDirectStream ?? false)
                            ? Icons.hd
                            : Icons.subtitles_outlined,
                        color: AppTheme.amberGlow,
                      ),
                      suffixIcon: Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Chip(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          label: Text(
                            '${_streams.length}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      filled: true,
                      fillColor: scheme.surfaceContainerHigh,
                    ),
                    items: List.generate(_streams.length, (i) {
                      final s = _streams[i];
                      return DropdownMenuItem<int>(
                        value: i,
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: (s.isDirectStream
                                        ? AppTheme.completedGreen
                                        : scheme.primary)
                                    .withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                s.isDirectStream ? 'HD' : 'SUB',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                  color: s.isDirectStream
                                      ? AppTheme.completedGreen
                                      : scheme.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    onChanged: (idx) {
                      if (idx != null) _activateServer(idx);
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Auto-Play Next Episode'),
                  value: _autoPlayNext,
                  onChanged: (v) {
                    setState(() => _autoPlayNext = v);
                    widget.viewModel.updateReaderAndUpdaterSettings(
                      autoPlayNextEpisode: v,
                    );
                  },
                ),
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
                  const SizedBox(height: 12),
                  KotatsuChapterBottomBar(
                    labelPrefix: 'Ep.',
                    currentIndex: idx >= 0 ? idx : 0,
                    entries: widget.episodes
                        .map(
                          (e) => KotatsuChapterEntry(
                            title: e.displayTitle,
                            url: e.url,
                            chapterId: e.chapterId,
                            isRead: e.url == _currentUrl,
                          ),
                        )
                        .toList(),
                    onSelect: (e) => _loadEpisode(e.url, e.title),
                    onDownload: _downloadLinks.isNotEmpty
                        ? (_) => _openDownloadLinksSheet()
                        : null,
                  ),
                ],
                if (_downloadLinks.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _downloadLinks.take(6).map((d) {
                        final parsed = DramaScraperPlugin.classifyDownload(d.label, d.url) ??
                            DramaDownloadLink(
                              label: d.label,
                              url: d.url,
                              hostLabel: d.label,
                              isDirectFile: d.isDirectStream,
                            );
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: DramaDownloadPill(
                            link: parsed,
                            onTap: _openDownloadLinksSheet,
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
                if (epItems.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  ChapterEpisodeListView(
                    items: epItems,
                    mediaType: widget.mediaType,
                    fallbackCoverUrl: widget.coverUrl,
                    sourceUrl: widget.seriesUrl,
                    prefKeyPrefix: 'player_inline_eps',
                    showSearch: epItems.length > 10,
                    onItemTap: (item) => _loadEpisode(item.url, item.title),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNativeVideoPlayer() {
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        VideoPlayer(_videoCtrl!),
        VideoProgressIndicator(
          _videoCtrl!,
          allowScrubbing: true,
          colors: const VideoProgressColors(playedColor: AppTheme.amberGlow),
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
              _videoCtrl!.value.isPlaying ? Icons.pause : Icons.play_arrow,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAdBlockedInAppWebView(VideoStreamSource stream) {
    final allowedHost = Uri.tryParse(stream.url)?.host ?? '';
    final adBlock = AdBlockService.instance;
    final adEnabled = adBlock.enabledNotifier.value;

    return InAppWebView(
      key: ValueKey('player_${_webReloadSeed}_${stream.url}'),
      initialData: InAppWebViewInitialData(
        data: _isolatedEmbedHtml(stream.url),
        baseUrl: WebUri(stream.url),
      ),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        supportMultipleWindows: true, // caught and denied by onCreateWindow
        javaScriptCanOpenWindowsAutomatically: false,
        contentBlockers: adBlock.buildContentBlockers(),
      ),
      initialUserScripts: adBlock.buildInitialUserScripts(),
      onWebViewCreated: (ctrl) {
        ctrl.addJavaScriptHandler(
          handlerName: 'yomitsuAdBlocked',
          callback: (List<dynamic> args) {
            final first = args.isNotEmpty ? args.first : null;
            final count = first is num ? first.toInt() : 1;
            adBlock.recordBlocked(count > 0 ? count : 1);
            return true;
          },
        );
      },
      onLoadResource: (_, resource) {
        final u = resource.url?.toString() ?? '';
        if (adEnabled && AdBlockService.isAdUrl(u)) {
          adBlock.recordBlocked();
        }
      },
      onCreateWindow: (_, _) async {
        // Layer 2: deny every popup / target="_blank" window.
        adBlock.recordBlocked();
        return false;
      },
      shouldOverrideUrlLoading: (_, navAction) async {
        final target = navAction.request.url?.toString() ?? '';
        if (HeadlessWebViewBridge.isBlockedCommentOrPushUrl(target)) {
          adBlock.recordBlocked();
          return NavigationActionPolicy.CANCEL;
        }
        final allow = AdBlockService.shouldAllowNavigation(
          targetUrl: target,
          allowedHost: allowedHost,
          adBlockEnabled: adEnabled,
        );
        if (!allow) {
          adBlock.recordBlocked();
          return NavigationActionPolicy.CANCEL;
        }
        return NavigationActionPolicy.ALLOW;
      },
      onLoadStop: (ctrl, _) async {
        await ctrl.evaluateJavascript(
          source: HeadlessWebViewBridge.stripExternalCommentsAndPushJs,
        );
      },
      onReceivedError: (_, req, _) {
        final u = req.url.toString();
        if (adEnabled && AdBlockService.isAdUrl(u)) {
          adBlock.recordBlocked();
        }
      },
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
                ? 'Direct HD stream decoded! Play externally on Linux desktop.'
                : '3-Layer Ad-Blocked embedded player runs natively on Android, iOS, macOS & Windows. Play selected server externally on Linux.',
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
                  YoMiTsuToast.show(context, 'Server URL copied.');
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
