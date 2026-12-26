import 'dart:async';
import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/net/headless_webview_bridge.dart';
import '../../data/services/anti_bot_http_client.dart';
import '../../data/services/catalogs/catalog_service.dart';
import '../../domain/models/media_type.dart';
import '../../ui/core/referer_network_image.dart';
import '../../ui/core/verification_webview_dialog.dart';
import '../../ui/core/yomitsu_toast.dart';
import '../../ui/features/tracker/view_models/tracker_view_model.dart';
import '../../ui/features/tracker/views/episode_player_page.dart';
import '../../ui/features/tracker/views/history_tab.dart';
import '../bookmarks/global_bookmarks_store.dart';
import '../downloads/download_queue_service.dart';

/// Parsed direct download mirror / file-host entry with quality & format badges.
class DramaDownloadLink {
  const DramaDownloadLink({
    required this.label,
    required this.url,
    this.quality = '',
    this.format = '',
    this.hostLabel = '',
    this.isDirectFile = false,
  });

  final String label;
  final String url;
  final String quality; // e.g. 4K, 1080P, 720P, 480P
  final String format; // e.g. MKV, MP4, M3U8, ZIP
  final String hostLabel; // e.g. HubCloud, Google Drive, Mega
  final bool isDirectFile;

  String get pillText {
    final parts = <String>[
      if (quality.isNotEmpty) quality,
      if (format.isNotEmpty) format,
      if (hostLabel.isNotEmpty) hostLabel,
    ];
    return parts.isEmpty ? 'Download' : parts.join(' • ');
  }
}

class DramaEpisodeInfo {
  const DramaEpisodeInfo({
    required this.title,
    required this.url,
    this.episodeNumber,
    this.streamServers = const [],
    this.downloadLinks = const [],
  });

  final String title;
  final String url;
  final double? episodeNumber;
  final List<VideoStreamSource> streamServers;
  final List<DramaDownloadLink> downloadLinks;
}

class DramaSeriesInspection {
  const DramaSeriesInspection({
    required this.sourceUrl,
    required this.siteName,
    this.title = '',
    this.altTitles = const [],
    this.coverUrl,
    this.synopsis = '',
    this.status = '',
    this.releaseYear = '',
    this.genres = const [],
    this.rating = '',
    this.episodes = const [],
    this.seriesDownloadLinks = const [],
    this.challengeDetected = false,
    this.error,
  });

  final String sourceUrl;
  final String siteName;
  final String title;
  final List<String> altTitles;
  final String? coverUrl;
  final String synopsis;
  final String status;
  final String releaseYear;
  final List<String> genres;
  final String rating;
  final List<DramaEpisodeInfo> episodes;
  final List<DramaDownloadLink> seriesDownloadLinks;
  final bool challengeDetected;
  final String? error;

  bool get hasError => error != null && error!.isNotEmpty;
}

/// Dedicated native Dart mirror of `yomitsu-parsers/drama_scraper_plugin.py`:
/// - Universal Drama Series URL Inspector (`inspectSeriesUrl`)
/// - Complete metadata + episode list + stream server extraction
/// - Direct `Download` pill link extraction with quality/format/host classification
/// - Clean Tier 1 non-interactive JS pass & Tier 2 `VerificationWebViewDialog` escalation
class DramaScraperPlugin {
  DramaScraperPlugin._();
  static final DramaScraperPlugin instance = DramaScraperPlugin._();

  static const Map<String, String> _downloadHostMap = {
    'hubcloud': 'HubCloud',
    'tmbcloud': 'TMBCloud',
    'gamerxyt': 'HubCloud',
    'drive.google.com': 'Google Drive',
    'docs.google.com': 'Google Drive',
    'mega.nz': 'Mega',
    'mega.co.nz': 'Mega',
    'mediafire.com': 'MediaFire',
    'pixeldrain.com': 'Pixeldrain',
    'gofile.io': 'GoFile',
    'terabox': 'Terabox',
    '1024terabox': 'Terabox',
    '1fichier.com': '1fichier',
    'krakenfiles.com': 'Krakenfiles',
    'workupload.com': 'Workupload',
    'buzzheavier.com': 'Buzzheavier',
    'send.cm': 'Send.cm',
    'zumivids.com/download': 'ZumiVids',
  };

  static final RegExp _qualityRe = RegExp(
    r'\b(2160p|4k|1080p|720p|540p|480p|360p)\b',
    caseSensitive: false,
  );
  static final RegExp _formatRe = RegExp(
    r'\b(mkv|mp4|m3u8|zip|rar)\b',
    caseSensitive: false,
  );
  static final RegExp _yearRe = RegExp(r'\b(19[89]\d|20[0-3]\d)\b');
  static final RegExp _epNumRe = RegExp(
    r'(?:episode|ep)[-_/\s]*(\d+(?:\.\d+)?)',
    caseSensitive: false,
  );

  static bool isLikelyDramaUrl(String raw) {
    final t = raw.trim();
    if (!t.startsWith('http://') && !t.startsWith('https://')) return false;
    final u = Uri.tryParse(t);
    return u != null && u.host.contains('.');
  }

  /// Classifies a single `VideoStreamSource` or anchor into a [DramaDownloadLink]
  /// with parsed quality (`1080P`, `720P`, `480P`), format (`MKV`, `MP4`), and host badge.
  static DramaDownloadLink? classifyDownload(String label, String url) {
    final lowU = url.toLowerCase();
    final lowL = label.toLowerCase();
    final combo = '$lowL $lowU';
    if (!url.startsWith('http://') && !url.startsWith('https://')) return null;
    for (final bad in const [
      'how-to-download',
      'how to download',
      '/genres/',
      '/genre/',
      '/tag/',
      '/category/',
      'facebook.com',
      'twitter.com',
      'x.com/',
      't.me/',
      'telegram',
      'whatsapp',
      'javascript:',
    ]) {
      if (combo.contains(bad)) return null;
    }

    String hostLabel = '';
    for (final entry in _downloadHostMap.entries) {
      if (lowU.contains(entry.key)) {
        hostLabel = entry.value;
        break;
      }
    }
    final isDirect = RegExp(r'\.(?:mp4|mkv|m3u8|zip)(?:\?|$)', caseSensitive: false)
        .hasMatch(lowU);
    if (hostLabel.isEmpty &&
        !isDirect &&
        !lowL.contains('download') &&
        !lowU.contains('/download/')) {
      return null;
    }

    final quality = _qualityRe.firstMatch(combo)?.group(1)?.toUpperCase() ?? '';
    final fmt = _formatRe.firstMatch(combo)?.group(1)?.toUpperCase() ??
        (lowU.contains('.mp4') ? 'MP4' : (lowU.contains('.mkv') ? 'MKV' : ''));
    if (hostLabel.isEmpty) {
      hostLabel = (Uri.tryParse(url)?.host ?? '').replaceFirst(RegExp(r'^www\.'), '');
    }
    final cleanLbl = label.replaceAll(RegExp(r'\s+'), ' ').trim();
    return DramaDownloadLink(
      label: cleanLbl.isNotEmpty ? cleanLbl : '$hostLabel $quality'.trim(),
      url: url,
      quality: quality,
      format: fmt,
      hostLabel: hostLabel,
      isDirectFile: isDirect,
    );
  }

  /// Extracts deduplicated download links from any parsed Drama HTML document.
  static List<DramaDownloadLink> extractDownloadLinks(dom.Document doc, String pageUrl) {
    final baseUri = Uri.tryParse(pageUrl);
    final seen = <String>{};
    final out = <DramaDownloadLink>[];
    for (final a in doc.querySelectorAll('a[href]')) {
      final raw = (a.attributes['href'] ?? '').trim();
      if (raw.isEmpty || raw.startsWith('#')) continue;
      final resolved = (baseUri != null ? baseUri.resolve(raw).toString() : raw);
      if (!seen.add(resolved)) continue;
      final dl = classifyDownload(a.text, resolved);
      if (dl != null) out.add(dl);
    }
    return out;
  }

  /// Parses raw Drama series HTML into a [DramaSeriesInspection].
  static DramaSeriesInspection parseSeriesHtml(String htmlBody, String pageUrl) {
    final doc = html_parser.parse(HeadlessWebViewBridge.sanitizeExternalHtml(htmlBody));
    final baseUri = Uri.tryParse(pageUrl);
    final siteName = (baseUri?.host ?? '').replaceFirst(RegExp(r'^www\.'), '');

    String resolve(String? raw) {
      if (raw == null || raw.trim().isEmpty) return '';
      if (baseUri == null) return raw.trim();
      try {
        return baseUri.resolve(raw.trim()).toString();
      } catch (_) {
        return raw.trim();
      }
    }

    final title = (doc.querySelector('h1.entry-title, h1')?.text ??
            doc.querySelector('meta[property="og:title"]')?.attributes['content'] ??
            siteName)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final rawCover = doc
            .querySelector('.info .img img, .thumb img, .poster img, img.wp-post-image')
            ?.attributes['data-src'] ??
        doc
            .querySelector('.info .img img, .thumb img, .poster img, img.wp-post-image')
            ?.attributes['src'] ??
        doc.querySelector('meta[property="og:image"]')?.attributes['content'];
    final coverUrl = rawCover != null && rawCover.trim().isNotEmpty ? resolve(rawCover) : null;

    final synopsis = (doc
                .querySelector('.info .des, .entry-content p, .synopsis, .summary__content')
                ?.text ??
            doc.querySelector('meta[name="description"], meta[property="og:description"]')?.attributes['content'] ??
            '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final genres = <String>[];
    for (final g in doc.querySelectorAll('.genres a, .genxed a, a[href*="/genre/"]')) {
      final gt = g.text.trim();
      if (gt.isNotEmpty && !genres.contains(gt) && !_qualityRe.hasMatch(gt)) {
        genres.add(gt);
      }
    }

    final bodyText = doc.body?.text ?? '';
    final status = RegExp(r'\bcompleted\b', caseSensitive: false).hasMatch(bodyText)
        ? 'Completed'
        : (RegExp(r'\bongoing\b', caseSensitive: false).hasMatch(bodyText) ? 'Ongoing' : '');
    final year = _yearRe.firstMatch('$title $synopsis')?.group(1) ?? '';

    final altTitles = <String>[];
    for (final el in doc.querySelectorAll('.other_name a, .alt-name, .other-titles')) {
      final t = el.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (t.isNotEmpty && t != title && !altTitles.contains(t)) {
        altTitles.add(t);
      }
    }

    final rating = doc.querySelector('.rating, .score, [itemprop="ratingValue"]')?.text.trim() ?? '';

    // Strict tiered episode extraction
    const tieredSelectors = [
      '.list-episode-item li a[href]',
      '.all-episode li a[href]',
      '.episodelist li a[href]',
      '.episode-list a[href]',
      '.episodes a[href]',
      'a[href*="-episode-"]',
      'a[href*="-ep-"]',
    ];
    List<dom.Element> epNodes = const [];
    for (final sel in tieredSelectors) {
      final hits = doc.querySelectorAll(sel);
      if (hits.isNotEmpty) {
        epNodes = hits;
        break;
      }
    }

    final episodes = <DramaEpisodeInfo>[];
    final seenEp = <String>{};
    for (final a in epNodes) {
      final href = resolve(a.attributes['href']);
      if (!href.startsWith('http') || !seenEp.add(href)) continue;
      final low = href.toLowerCase();
      if (low.contains('how-to-download') ||
          low.contains('/genres/') ||
          low.contains('facebook') ||
          low.contains('twitter') ||
          low.contains('telegram')) {
        continue;
      }
      final label = a.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      final numMatch = _epNumRe.firstMatch('$label $href');
      episodes.add(
        DramaEpisodeInfo(
          title: label.isNotEmpty ? label : (Uri.tryParse(href)?.pathSegments.lastOrNull ?? 'Episode'),
          url: href,
          episodeNumber: numMatch != null ? double.tryParse(numMatch.group(1)!) : null,
        ),
      );
    }

    episodes.sort((a, b) {
      if (a.episodeNumber != null && b.episodeNumber != null) {
        return a.episodeNumber!.compareTo(b.episodeNumber!);
      }
      if (a.episodeNumber != null) return -1;
      if (b.episodeNumber != null) return 1;
      return a.title.compareTo(b.title);
    });

    final seriesDownloads = extractDownloadLinks(doc, pageUrl);
    return DramaSeriesInspection(
      sourceUrl: pageUrl,
      siteName: siteName,
      title: title,
      altTitles: altTitles,
      coverUrl: coverUrl,
      synopsis: synopsis,
      status: status,
      releaseYear: year,
      genres: genres,
      rating: rating,
      episodes: episodes,
      seriesDownloadLinks: seriesDownloads,
    );
  }

  /// Fetches and inspects any Drama series URL, handling KissKH JSON API directly
  /// and escalating Cloudflare/Turnstile gates cleanly via `challengeDetected: true`.
  Future<DramaSeriesInspection> inspectSeriesUrl(
    String url, {
    bool allowSilentSolve = true,
  }) async {
    final cleanUrl = url.trim();
    final uri = Uri.tryParse(cleanUrl);
    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      return DramaSeriesInspection(
        sourceUrl: cleanUrl,
        siteName: '',
        error: 'Please enter a valid http:// or https:// Drama series URL.',
      );
    }
    final host = uri.host.replaceFirst(RegExp(r'^www\.'), '');

    try {
      // KissKH JSON API shortcut
      if (host.contains('kisskh.')) {
        final id = RegExp(r'[?&]id=(\d+)').firstMatch(cleanUrl)?.group(1);
        if (id != null) {
          for (final h in const ['kisskh.co', 'kisskh.is', 'kisskh.org']) {
            try {
              final r = await AntiBotHttpClient.shared.get(
                Uri.parse('https://$h/api/DramaList/Drama/$id?isq=false'),
                autoSolveJsChallenges: false,
              );
              if (r.statusCode == 200 && r.body.trim().startsWith('{')) {
                final j = jsonDecode(r.body) as Map<String, dynamic>;
                final rawEps = (j['episodes'] as List?) ?? const [];
                final eps = <DramaEpisodeInfo>[];
                for (final e in rawEps.whereType<Map<String, dynamic>>()) {
                  final epId = e['id']?.toString() ?? '';
                  final numStr = e['number']?.toString() ?? '';
                  if (epId.isEmpty) continue;
                  eps.add(
                    DramaEpisodeInfo(
                      title: 'Episode $numStr',
                      url: 'https://$h/Drama/Episode-$numStr?id=$id&ep=$epId',
                      episodeNumber: double.tryParse(numStr),
                    ),
                  );
                }
                return DramaSeriesInspection(
                  sourceUrl: cleanUrl,
                  siteName: 'KissKH',
                  title: (j['title'] ?? 'KissKH Drama').toString(),
                  coverUrl: j['thumbnail']?.toString(),
                  synopsis: (j['description'] ?? '').toString(),
                  status: (j['status'] ?? '').toString(),
                  episodes: eps,
                );
              }
            } catch (_) {}
          }
        }
      }

      var resp = await AntiBotHttpClient.shared.get(
        uri,
        autoSolveJsChallenges: allowSilentSolve,
      );
      var body = resp.body;

      if (isCloudflareChallengeResponse(
        statusCode: resp.statusCode,
        body: body,
        headers: resp.headers,
      )) {
        if (allowSilentSolve && !requiresInteractiveHumanVerification(body)) {
          final solved = await HeadlessWebViewBridge.instance.solveAndFetchHtml(cleanUrl);
          if (solved != null && solved.length >= 400) {
            body = solved;
            return parseSeriesHtml(body, cleanUrl);
          }
        }
        return DramaSeriesInspection(
          sourceUrl: cleanUrl,
          siteName: host,
          challengeDetected: true,
          error: 'This site requires interactive verification (HTTP ${resp.statusCode}).',
        );
      }

      if (resp.statusCode != 200) {
        return DramaSeriesInspection(
          sourceUrl: cleanUrl,
          siteName: host,
          error: 'Site returned HTTP ${resp.statusCode}.',
        );
      }
      return parseSeriesHtml(body, cleanUrl);
    } catch (e) {
      return DramaSeriesInspection(
        sourceUrl: cleanUrl,
        siteName: host,
        error: 'Could not inspect URL: $e',
      );
    }
  }

  /// Resolves episode streams AND download links for any episode URL.
  Future<({List<VideoStreamSource> streams, List<DramaDownloadLink> downloads})>
      resolveEpisodeLinks(String episodeUrl) async {
    final svc = CatalogService();
    try {
      final streams = await svc.fetchVideoStreams(episodeUrl);
      final downloads = <DramaDownloadLink>[];
      final seen = <String>{};
      for (final s in streams) {
        final dl = classifyDownload(s.label, s.url);
        if (dl != null && seen.add(dl.url)) downloads.add(dl);
      }
      return (streams: streams, downloads: downloads);
    } finally {
      svc.close();
    }
  }

  /// Opens the **Inspect Drama URL** modal dialog, handles Tier 2 `Verify & Unlock Source`
  /// auto-redirect when challenged, and navigates directly to [DramaInspectedSeriesPage].
  static Future<void> openInspectDialog(
    BuildContext context, {
    required TrackerViewModel viewModel,
    String initialUrl = '',
  }) async {
    final ctrl = TextEditingController(text: initialUrl.trim());
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141826),
        title: const Row(
          children: [
            Icon(Icons.travel_explore_rounded, color: Color(0xFF00E5FF)),
            SizedBox(width: 8),
            Expanded(child: Text('Inspect Drama URL')),
          ],
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Drama Series URL',
            hintText: 'https://asianc.id/drama-detail/...',
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            icon: const Icon(Icons.search_rounded, size: 18),
            label: const Text('Inspect'),
          ),
        ],
      ),
    );
    if (submitted == null || submitted.isEmpty || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DramaInspectedSeriesPage(
          url: submitted,
          viewModel: viewModel,
        ),
      ),
    );
  }
}

/// Styled `Download` pill displaying quality (`1080P`, `720P`), format (`MKV`, `MP4`),
/// and host badge for Drama episode rows and action bars.
class DramaDownloadPill extends StatelessWidget {
  const DramaDownloadPill({
    super.key,
    required this.link,
    this.onTap,
  });

  final DramaDownloadLink link;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap ??
          () {
            final uri = Uri.tryParse(link.url);
            if (uri != null) {
              launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          },
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFF10B981).withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: const Color(0xFF10B981).withValues(alpha: 0.55),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.download_rounded, size: 14, color: Color(0xFF34D399)),
            const SizedBox(width: 5),
            Text(
              link.pillText,
              style: const TextStyle(
                color: Color(0xFFECFDF5),
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full in-app Series Detail page for any Drama URL inspected via [DramaScraperPlugin].
class DramaInspectedSeriesPage extends StatefulWidget {
  const DramaInspectedSeriesPage({
    super.key,
    required this.url,
    required this.viewModel,
  });

  final String url;
  final TrackerViewModel viewModel;

  @override
  State<DramaInspectedSeriesPage> createState() => _DramaInspectedSeriesPageState();
}

class _DramaInspectedSeriesPageState extends State<DramaInspectedSeriesPage> {
  DramaSeriesInspection? _data;
  bool _loading = true;
  bool _bookmarked = false;

  @override
  void initState() {
    super.initState();
    _inspect();
  }

  Future<void> _inspect() async {
    setState(() => _loading = true);
    final res = await DramaScraperPlugin.instance.inspectSeriesUrl(widget.url);
    if (!mounted) return;
    setState(() {
      _data = res;
      _loading = false;
    });
  }

  Future<void> _verifyAndResume() async {
    final host = Uri.tryParse(widget.url)?.host ?? 'Drama Source';
    final ok = await VerificationWebViewDialog.show(
      context,
      url: widget.url,
      sourceName: host,
    );
    if (ok && mounted) {
      YoMiTsuToast.show(
        context,
        'Source verified! Loading content...',
        subtitle: host,
        kind: YoMiTsuToastKind.success,
      );
      await _inspect();
    }
  }

  void _triggerDownload(DramaDownloadLink dl, String epTitle) {
    if (dl.isDirectFile && dl.url.toLowerCase().contains('.mp4')) {
      unawaited(
        DownloadQueueService.instance.enqueueDirectFile(
          worldId: 'drama',
          mediaType: MediaType.drama,
          seriesKey: widget.url,
          seriesTitle: _data?.title ?? 'Drama',
          itemTitle: epTitle,
          url: dl.url,
          coverUrl: _data?.coverUrl,
        ),
      );
      YoMiTsuToast.show(
        context,
        'Queued download: ${dl.pillText}',
        subtitle: epTitle,
        kind: YoMiTsuToastKind.success,
      );
    } else {
      final uri = Uri.tryParse(dl.url);
      if (uri != null) launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      backgroundColor: const Color(0xFF0A0D16),
      appBar: AppBar(
        title: Text(d?.title.isNotEmpty == true ? d!.title : 'Drama URL Inspector'),
        actions: [
          if (d != null && !d.hasError)
            IconButton(
              tooltip: 'Bookmark Series',
              icon: Icon(_bookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded),
              onPressed: () async {
                final added = await GlobalBookmarksStore.instance.toggleBookmark(
                  BookmarkItem(
                    id: 'drama_${widget.url.hashCode}',
                    worldId: 'drama',
                    seriesKey: widget.url,
                    sourceId: d.siteName,
                    mediaType: MediaType.drama,
                    seriesTitle: d.title,
                    itemTitle: d.episodes.isNotEmpty ? d.episodes.first.title : d.title,
                    itemUrl: widget.url,
                    coverUrl: d.coverUrl,
                    seriesUrl: widget.url,
                    savedAtIso: DateTime.now().toUtc().toIso8601String(),
                  ),
                );
                if (!context.mounted) return;
                setState(() => _bookmarked = added);
                YoMiTsuToast.show(
                  context,
                  added ? 'Saved to Bookmarks' : 'Removed from Bookmarks',
                  kind: YoMiTsuToastKind.favorite,
                );
              },
            ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _inspect,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : d == null || d.challengeDetected
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.verified_user_outlined, size: 52, color: Color(0xFFF59E0B)),
                        const SizedBox(height: 12),
                        Text(
                          d?.error ?? 'Verification required to inspect this series.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _verifyAndResume,
                          icon: const Icon(Icons.lock_open_rounded),
                          label: const Text('Verify & Unlock Source'),
                        ),
                      ],
                    ),
                  ),
                )
              : d.hasError && d.episodes.isEmpty
                  ? Center(
                      child: Text(d.error!, style: const TextStyle(color: Colors.white70)),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: SizedBox(
                                width: 96,
                                height: 138,
                                child: RefererAwareNetworkImage(
                                  url: d.coverUrl,
                                  title: d.title,
                                  mediaType: MediaType.drama,
                                  sourceUrl: widget.url,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    d.title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    [
                                      d.siteName,
                                      if (d.releaseYear.isNotEmpty) d.releaseYear,
                                      if (d.status.isNotEmpty) d.status,
                                      if (d.rating.isNotEmpty) '★ ${d.rating}',
                                    ].join(' • '),
                                    style: const TextStyle(color: Color(0xFF00E5FF), fontSize: 12),
                                  ),
                                  if (d.genres.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: d.genres
                                          .take(6)
                                          .map(
                                            (g) => Chip(
                                              label: Text(g, style: const TextStyle(fontSize: 10.5)),
                                              visualDensity: VisualDensity.compact,
                                            ),
                                          )
                                          .toList(),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (d.synopsis.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            d.synopsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.45),
                          ),
                        ],
                        if (d.seriesDownloadLinks.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          const Text(
                            'DIRECT DOWNLOADS',
                            style: TextStyle(
                              color: Color(0xFF34D399),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: d.seriesDownloadLinks
                                .take(12)
                                .map((dl) => DramaDownloadPill(
                                      link: dl,
                                      onTap: () => _triggerDownload(dl, d.title),
                                    ))
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Text(
                          'EPISODES (${d.episodes.length})',
                          style: const TextStyle(
                            color: Color(0xFFE8C068),
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...d.episodes.map(
                          (ep) => Card(
                            color: const Color(0xFF141826),
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text(ep.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: ep.downloadLinks.isNotEmpty
                                  ? Wrap(
                                      spacing: 6,
                                      children: ep.downloadLinks
                                          .map((dl) => DramaDownloadPill(
                                                link: dl,
                                                onTap: () => _triggerDownload(dl, ep.title),
                                              ))
                                          .toList(),
                                    )
                                  : null,
                              trailing: const Icon(Icons.play_arrow_rounded, color: Color(0xFF00E5FF)),
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => EpisodePlayerPage(
                                      viewModel: widget.viewModel,
                                      seriesKey: widget.url,
                                      sourceId: d.siteName,
                                      mediaType: MediaType.drama,
                                      seriesTitle: d.title,
                                      coverUrl: d.coverUrl,
                                      seriesUrl: widget.url,
                                      initialTitle: ep.title,
                                      initialUrl: ep.url,
                                      episodes: d.episodes
                                          .map(
                                            (e) => ViewerChapterItem(
                                              title: e.title,
                                              url: e.url,
                                            ),
                                          )
                                          .toList(),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
    );
  }
}
