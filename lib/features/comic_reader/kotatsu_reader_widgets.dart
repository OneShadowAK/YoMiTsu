import 'dart:async';
import 'dart:io';

import 'package:battery_plus/battery_plus.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'reader_temp_cache_manager.dart';

/// In-app real-time comic scan quality enhancer presets.
enum ComicQualityEnhancer {
  off('Off', 'Original source scan'),
  crispHd('Crisp HD', 'High-quality filtering & ink clarity'),
  ultraSharpen('Ultra Sharpen', 'Maximum contrast & line crispness');

  const ComicQualityEnhancer(this.label, this.subtitle);
  final String label;
  final String subtitle;

  FilterQuality get filterQuality =>
      this == ComicQualityEnhancer.off ? FilterQuality.medium : FilterQuality.high;

  double get contrastBoost => switch (this) {
        ComicQualityEnhancer.off => 1.0,
        ComicQualityEnhancer.crispHd => 1.09,
        ComicQualityEnhancer.ultraSharpen => 1.18,
      };

  double get brightnessOffset => switch (this) {
        ComicQualityEnhancer.off => 0.0,
        ComicQualityEnhancer.crispHd => -4.0,
        ComicQualityEnhancer.ultraSharpen => -9.0,
      };
}

/// Persistent uninterrupted Kotatsu-style top HUD (`Ch. X/Total  Pg. Y/Z  %` on
/// the left, live battery icon + `%` and `h:mm a` clock on the right).
/// Remains visible even while toolbars are hidden during reading.
class ReaderInfoBar extends StatefulWidget {
  const ReaderInfoBar({
    super.key,
    required this.chapterNumber,
    required this.chaptersTotal,
    required this.currentPage,
    required this.totalPages,
    required this.overallPercent,
    this.showSystemInfo = true,
    this.batteryLevelOverride,
    this.nowOverride,
  });

  final int chapterNumber;
  final int chaptersTotal;
  final int currentPage;
  final int totalPages;
  final int overallPercent;
  final bool showSystemInfo;
  final int? batteryLevelOverride;
  final DateTime? nowOverride;

  @override
  State<ReaderInfoBar> createState() => _ReaderInfoBarState();
}

class _ReaderInfoBarState extends State<ReaderInfoBar> {
  final Battery _battery = Battery();
  int? _batteryLevel;
  DateTime _now = DateTime.now();
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _batteryLevel = widget.batteryLevelOverride;
    _now = widget.nowOverride ?? DateTime.now();
    if (widget.nowOverride == null) {
      _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (!mounted) return;
        setState(() => _now = DateTime.now());
        unawaited(_pollBattery());
      });
    }
    if (widget.batteryLevelOverride == null && widget.showSystemInfo) {
      unawaited(_pollBattery());
    }
  }

  Future<void> _pollBattery() async {
    try {
      final level = await _battery.batteryLevel;
      if (mounted && level >= 0 && level <= 100) {
        setState(() => _batteryLevel = level);
      }
    } catch (_) {
      // Headless tests / desktops without battery safely hide battery text.
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  IconData _batteryIconFor(int level) {
    if (level >= 92) return Icons.battery_full_rounded;
    if (level >= 72) return Icons.battery_5_bar_rounded;
    if (level >= 52) return Icons.battery_4_bar_rounded;
    if (level >= 32) return Icons.battery_3_bar_rounded;
    if (level >= 15) return Icons.battery_2_bar_rounded;
    return Icons.battery_alert_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final safeChTotal = widget.chaptersTotal > 0 ? widget.chaptersTotal : 1;
    final safeCh = widget.chapterNumber.clamp(1, safeChTotal);
    final safePgTotal = widget.totalPages > 0 ? widget.totalPages : 1;
    final safePg = widget.currentPage.clamp(1, safePgTotal);
    final pct = widget.overallPercent.clamp(0, 100);
    final leftText = 'Ch. $safeCh/$safeChTotal Pg. $safePg/$safePgTotal  $pct%';
    final timeText = DateFormat('h:mm a').format(widget.nowOverride ?? _now).toLowerCase();
    final batt = widget.batteryLevelOverride ?? _batteryLevel;

    const style = TextStyle(
      color: Color(0xD8FFFFFF),
      fontSize: 11.5,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.15,
      shadows: [
        Shadow(color: Colors.black, blurRadius: 3, offset: Offset(0, 0.5)),
        Shadow(color: Colors.black, blurRadius: 2, offset: Offset(0, -0.5)),
        Shadow(color: Colors.black, blurRadius: 2, offset: Offset(0.5, 0)),
        Shadow(color: Colors.black, blurRadius: 2, offset: Offset(-0.5, 0)),
      ],
    );

    return IgnorePointer(
      child: Container(
        key: const Key('reader_persistent_info_bar'),
        padding: EdgeInsets.fromLTRB(
          10,
          MediaQuery.paddingOf(context).top + 2,
          10,
          3,
        ),
        color: Colors.black.withValues(alpha: 0.16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                leftText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            if (widget.showSystemInfo) ...[
              if (batt != null) ...[
                Icon(
                  _batteryIconFor(batt),
                  size: 13.5,
                  color: const Color(0xD8FFFFFF),
                  shadows: const [
                    Shadow(color: Colors.black, blurRadius: 3),
                  ],
                ),
                const SizedBox(width: 2),
                Text('$batt%', style: style),
                const SizedBox(width: 7),
              ],
              Text(timeText, style: style),
            ],
          ],
        ),
      ),
    );
  }
}

/// Compact dark rounded-rectangle pill matching Kotatsu's `Loading...` / `6%` / `43%` indicator.
class KotatsuLoadingPill extends StatelessWidget {
  const KotatsuLoadingPill({
    super.key,
    required this.progress,
  });

  /// `null` renders **`Loading...`**; `0.0..1.0` renders **`6%`**, **`43%`**, etc.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final label = progress == null
        ? 'Loading...'
        : '${(progress!.clamp(0.0, 1.0) * 100).round()}%';
    return Center(
      child: Container(
        key: const Key('kotatsu_loading_pill'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xDE131316),
          borderRadius: BorderRadius.circular(6),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 8,
            ),
          ],
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}

/// Dedicated Kotatsu-style dark **`Network error`** card with pink exclamation
/// circle icon, **`Try again`** primary pill button, and expandable **`Details`**.
class KotatsuNetworkErrorCard extends StatefulWidget {
  const KotatsuNetworkErrorCard({
    super.key,
    required this.onRetry,
    this.title = 'Network error',
    this.details,
  });

  final VoidCallback onRetry;
  final String title;
  final String? details;

  @override
  State<KotatsuNetworkErrorCard> createState() => _KotatsuNetworkErrorCardState();
}

class _KotatsuNetworkErrorCardState extends State<KotatsuNetworkErrorCard> {
  bool _showDetails = false;

  @override
  Widget build(BuildContext context) {
    final hasDetails = widget.details != null && widget.details!.trim().isNotEmpty;
    return Center(
      child: Container(
        key: const Key('kotatsu_network_error_card'),
        constraints: const BoxConstraints(minWidth: 168, maxWidth: 280),
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0A0D),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 18,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: Color(0xFFF3B5B5),
              size: 46,
            ),
            const SizedBox(height: 12),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: widget.onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF434857),
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 11),
              ),
              child: const Text(
                'Try again',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
            if (hasDetails) ...[
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => setState(() => _showDetails = !_showDetails),
                child: Text(
                  _showDetails ? 'Hide details' : 'Details',
                  style: const TextStyle(
                    color: Color(0xFF9EB4F2),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_showDetails)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF15171F),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: SelectableText(
                    widget.details!,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Streams a single comic panel through [ReaderTempCacheManager], rendering:
/// - [KotatsuLoadingPill] (`Loading...` → `6%` → `43%` → `100%`)
/// - [KotatsuNetworkErrorCard] on error with instant `Try again` + `Details`
/// - Crisp [Image.file] once downloaded, keeping remembered aspect ratio to
///   eliminate layout jump/snap-back when scrolling backward.
class CachedComicPageTile extends StatefulWidget {
  const CachedComicPageTile({
    super.key,
    required this.cacheManager,
    required this.imageUrl,
    required this.headers,
    required this.fit,
    required this.enhancer,
    this.fallbackAspectRatio = 0.68,
    this.knownAspectRatio,
    this.onAspectRatioResolved,
    this.minLoadingHeight = 420,
    this.shrinkToFitWidth = true,
  });

  final ReaderTempCacheManager cacheManager;
  final String imageUrl;
  final Map<String, String> headers;
  final BoxFit fit;
  final ComicQualityEnhancer enhancer;
  final double fallbackAspectRatio;
  final double? knownAspectRatio;
  final ValueChanged<double>? onAspectRatioResolved;
  final double minLoadingHeight;
  final bool shrinkToFitWidth;

  @override
  State<CachedComicPageTile> createState() => _CachedComicPageTileState();
}

class _CachedComicPageTileState extends State<CachedComicPageTile> {
  File? _file;
  double? _progress; // null => "Loading..."
  String? _errorTitle;
  String? _errorDetails;
  bool _loading = true;
  int _lastNotifiedPct = -1;

  @override
  void initState() {
    super.initState();
    _startLoad(force: false);
  }

  @override
  void didUpdateWidget(covariant CachedComicPageTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _startLoad(force: false);
    }
  }

  Future<void> _startLoad({required bool force}) async {
    final hit = !force ? widget.cacheManager.cachedFileFor(widget.imageUrl) : null;
    if (hit != null) {
      if (mounted) {
        setState(() {
          _file = hit;
          _loading = false;
          _errorTitle = null;
          _errorDetails = null;
          _progress = 1.0;
        });
      }
      _resolveRatio(hit);
      return;
    }

    if (mounted) {
      setState(() {
        _loading = true;
        _errorTitle = null;
        _errorDetails = null;
        _progress = null;
        _lastNotifiedPct = -1;
      });
    }

    final res = await widget.cacheManager.fetchPage(
      url: widget.imageUrl,
      headers: widget.headers,
      forceRefresh: force,
      onProgress: (frac) {
        if (!mounted) return;
        final pct = frac == null ? -1 : (frac * 100).round();
        // Throttle rebuilds to 2% steps so scrolling remains buttery 60fps.
        if (pct == _lastNotifiedPct || (pct > 0 && pct < 100 && (pct - _lastNotifiedPct).abs() < 2)) {
          return;
        }
        _lastNotifiedPct = pct;
        setState(() => _progress = frac);
      },
    );

    if (!mounted) return;
    if (res.ok && res.file != null) {
      setState(() {
        _file = res.file;
        _loading = false;
        _errorTitle = null;
        _errorDetails = null;
        _progress = 1.0;
      });
      _resolveRatio(res.file!);
    } else {
      setState(() {
        _loading = false;
        _errorTitle = res.errorMessage ?? 'Network error';
        _errorDetails = res.errorDetails;
      });
    }
  }

  void _resolveRatio(File f) {
    // Downsample via ResizeImage so probing aspect ratio never decodes a full 4K strip on the UI thread.
    final provider = ResizeImage(FileImage(f), width: 256);
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        final w = info.image.width.toDouble();
        final h = info.image.height.toDouble();
        if (w > 0 && h > 0) {
          widget.onAspectRatioResolved?.call((w / h).clamp(0.28, 2.2));
        }
        stream.removeListener(listener);
      },
      onError: (_, _) => stream.removeListener(listener),
    );
    stream.addListener(listener);
  }

  @override
  Widget build(BuildContext context) {
    final aspect = (widget.knownAspectRatio ?? widget.fallbackAspectRatio).clamp(0.32, 1.4);
    final memCacheWidth =
        (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context))
            .round()
            .clamp(720, 1440);

    if (_file != null) {
      return Image.file(
        _file!,
        cacheWidth: memCacheWidth,
        fit: widget.fit,
        width: widget.shrinkToFitWidth ? double.infinity : null,
        filterQuality: widget.enhancer.filterQuality,
        gaplessPlayback: true,
        errorBuilder: (_, e, _) => SizedBox(
          height: 360,
          child: ColoredBox(
            color: const Color(0xFF28282C),
            child: KotatsuNetworkErrorCard(
              title: 'Decode error',
              details: '$e\nURL: ${widget.imageUrl}',
              onRetry: () => _startLoad(force: true),
            ),
          ),
        ),
      );
    }

    Widget placeholder(Widget inner) {
      if (widget.shrinkToFitWidth) {
        return ColoredBox(
          color: const Color(0xFF28282C),
          child: AspectRatio(
            aspectRatio: aspect,
            child: inner,
          ),
        );
      }
      return ColoredBox(
        color: const Color(0xFF28282C),
        child: SizedBox.expand(child: inner),
      );
    }

    if (_loading) {
      return placeholder(KotatsuLoadingPill(progress: _progress));
    }

    return placeholder(
      KotatsuNetworkErrorCard(
        title: _errorTitle ?? 'Network error',
        details: _errorDetails,
        onRetry: () => _startLoad(force: true),
      ),
    );
  }
}
