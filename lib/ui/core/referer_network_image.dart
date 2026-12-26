import 'package:material_ui/material_ui.dart';

import '../../data/services/anti_bot_http_client.dart';
import '../../domain/models/media_type.dart';

const String kYoMiTsuImageUserAgent =
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

/// Builds hotlink-safe headers (`User-Agent` and `Referer: <origin>/`) for any
/// remote cover image or comic page URL.
Map<String, String> buildRefererImageHeaders(
  String url, {
  String? refererOverride,
  String? sourceUrl,
}) {
  final lower = url.toLowerCase();
  final srcLower = (sourceUrl ?? '').toLowerCase();

  String referer = refererOverride?.trim() ?? '';
  if (referer.isEmpty) {
    if (lower.contains('qpic.cn') ||
        lower.contains('qidian.com') ||
        srcLower.contains('qidian.com')) {
      referer = 'https://m.qidian.com/';
    } else if (lower.contains('asura') || srcLower.contains('asura')) {
      referer = 'https://asurascans.com/';
    } else if (lower.contains('mangadex') || srcLower.contains('mangadex')) {
      referer = 'https://mangadex.org/';
    } else if (lower.contains('animexin') || srcLower.contains('animexin')) {
      referer = 'https://animexin.dev/';
    } else if (lower.contains('donghuastream') ||
        srcLower.contains('donghuastream')) {
      referer = 'https://donghuastream.org/';
    } else if (lower.contains('donghuaworld') ||
        srcLower.contains('donghuaworld')) {
      referer = 'https://donghuaworld.com/';
    } else if (lower.contains('animekhor') || srcLower.contains('animekhor')) {
      referer = 'https://animekhor.org/';
    } else if (sourceUrl != null && sourceUrl.startsWith('http')) {
      final srcUri = Uri.tryParse(sourceUrl);
      if (srcUri != null && srcUri.host.isNotEmpty) {
        referer = '${srcUri.scheme}://${srcUri.host}/';
      }
    }
  }

  // Fallback to image URI's own origin so hotlink-protected CDNs receive a Referer.
  if (referer.isEmpty) {
    final imgUri = Uri.tryParse(url);
    if (imgUri != null && imgUri.hasScheme && imgUri.host.isNotEmpty) {
      referer = '${imgUri.scheme}://${imgUri.host}/';
    }
  }

  final cookie = AntiBotHttpClient.shared.cookieHeaderFor(sourceUrl ?? url) ??
      AntiBotHttpClient.shared.cookieHeaderFor(url);

  return {
    'User-Agent': AntiBotHttpClient.shared.userAgentFor(sourceUrl ?? url),
    'Sec-CH-UA':
        '"Google Chrome";v="131", "Chromium";v="131", "Not_A Brand";v="24"',
    if (referer.isNotEmpty) 'Referer': referer,
    if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
  };
}

/// Network image widget that automatically sends `User-Agent` and `Referer: <origin>/`
/// headers to bypass CDN hotlink 403 errors, with a crisp fallback card for covers.
class RefererAwareNetworkImage extends StatelessWidget {
  const RefererAwareNetworkImage({
    super.key,
    required this.url,
    this.title = '',
    this.mediaType = MediaType.novel,
    this.sourceUrl,
    this.refererOverride,
    this.extraHeaders,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.fallbackWidget,
    this.loadingBuilder,
    this.cacheWidth = defaultMemCacheWidth,
  });

  /// Caps decoded thumbnail RAM on Android/iOS so grids & history stay lag-free.
  /// Pass `cacheWidth: null` for full-resolution comic pages.
  static const int defaultMemCacheWidth = 420;

  final String? url;
  final String title;
  final MediaType mediaType;
  final String? sourceUrl;
  final String? refererOverride;
  final Map<String, String>? extraHeaders;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final Widget? fallbackWidget;
  final ImageLoadingBuilder? loadingBuilder;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final fallback = fallbackWidget ??
        StyledCoverFallback(
          title: title,
          mediaType: mediaType,
          width: width,
          height: height,
        );
    final raw = url?.trim() ?? '';
    final normalized = raw.startsWith('//') ? 'https:$raw' : raw;
    final parsed = Uri.tryParse(normalized);
    final valid = parsed != null &&
        (parsed.scheme == 'http' || parsed.scheme == 'https') &&
        parsed.host.isNotEmpty;

    final headers = <String, String>{
      if (valid)
        ...buildRefererImageHeaders(
          normalized,
          refererOverride: refererOverride,
          sourceUrl: sourceUrl,
        ),
      ...?extraHeaders,
    };

    final Widget child = valid
        ? Image.network(
            normalized,
            width: width,
            height: height,
            fit: fit,
            cacheWidth: cacheWidth,
            gaplessPlayback: true,
            headers: headers,
            loadingBuilder: loadingBuilder,
            errorBuilder: (_, _, _) => fallback,
          )
        : fallback;

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: child);
    }
    return child;
  }
}

class StyledCoverFallback extends StatelessWidget {
  const StyledCoverFallback({
    super.key,
    required this.title,
    required this.mediaType,
    this.width,
    this.height,
  });

  final String title;
  final MediaType mediaType;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final (Color c1, Color c2, IconData icon) = switch (mediaType) {
      MediaType.comic => (const Color(0xFF4C1D95), const Color(0xFF0F111A), Icons.auto_stories),
      MediaType.donghua => (const Color(0xFF0E7490), const Color(0xFF0F111A), Icons.animation),
      MediaType.anime => (const Color(0xFF1D4ED8), const Color(0xFF0F111A), Icons.movie_outlined),
      MediaType.drama => (const Color(0xFF9D174D), const Color(0xFF0F111A), Icons.live_tv),
      MediaType.video => (const Color(0xFFB45309), const Color(0xFF0F111A), Icons.headphones),
      _ => (const Color(0xFF312E81), const Color(0xFF0F111A), Icons.menu_book),
    };

    final compact = (width != null && width! <= 64);
    final initial =
        title.trim().isNotEmpty ? title.trim().characters.first.toUpperCase() : 'Y';

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [c1, c2],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      padding: EdgeInsets.all(compact ? 4 : 8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white70, size: compact ? 18 : 28),
            if (!compact) ...[
              const SizedBox(height: 6),
              Text(
                initial,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
