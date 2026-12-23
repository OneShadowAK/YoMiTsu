import 'package:material_ui/material_ui.dart';

import '../../domain/models/media_type.dart';

/// Computes hotlink-safe HTTP headers (`User-Agent` and `Referer`) for cover art
/// hosts like Qidian (`qpic.cn`), AsuraScans, AnimeXin, DonghuaStream, etc.
Map<String, String> buildCoverHeaders(String url, {String? sourceUrl}) {
  final lower = url.toLowerCase();
  final srcLower = (sourceUrl ?? '').toLowerCase();

  String referer = '';
  if (lower.contains('qpic.cn') ||
      lower.contains('qidian.com') ||
      srcLower.contains('qidian.com')) {
    referer = 'https://m.qidian.com/';
  } else if (lower.contains('asura') || srcLower.contains('asura')) {
    referer = 'https://asuracomic.net/';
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
  } else if (lower.contains('mangadex') || srcLower.contains('mangadex')) {
    referer = 'https://mangadex.org/';
  } else if (sourceUrl != null && sourceUrl.startsWith('http')) {
    final uri = Uri.tryParse(sourceUrl);
    if (uri != null && uri.host.isNotEmpty) {
      referer = '${uri.scheme}://${uri.host}/';
    }
  }

  return {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
    if (referer.isNotEmpty) 'Referer': referer,
  };
}

/// Network cover image with hotlink-safe headers and a crisp styled fallback card
/// displaying a media-type icon and title monogram on 403/404 or offline errors.
class CoverNetworkImage extends StatelessWidget {
  const CoverNetworkImage({
    super.key,
    required this.url,
    required this.title,
    required this.mediaType,
    this.sourceUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
  });

  final String? url;
  final String title;
  final MediaType mediaType;
  final String? sourceUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final fallback = _StyledFallbackCover(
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

    final Widget child = valid
        ? Image.network(
            normalized,
            width: width,
            height: height,
            fit: fit,
            gaplessPlayback: true,
            headers: buildCoverHeaders(normalized, sourceUrl: sourceUrl),
            errorBuilder: (_, _, _) => fallback,
          )
        : fallback;

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: child);
    }
    return child;
  }
}

class _StyledFallbackCover extends StatelessWidget {
  const _StyledFallbackCover({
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
    final initial = title.trim().isNotEmpty ? title.trim().characters.first.toUpperCase() : 'Y';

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
      padding: EdgeInsets.all(compact ? 4 : 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: compact ? 20 : 28),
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
    );
  }
}
