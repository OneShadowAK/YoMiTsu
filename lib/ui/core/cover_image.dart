import 'package:material_ui/material_ui.dart';

import '../../domain/models/media_type.dart';
import 'referer_network_image.dart';

/// Computes hotlink-safe HTTP headers (`User-Agent` and `Referer`) for cover art
/// hosts like Qidian (`qpic.cn`), AsuraScans, AnimeXin, DonghuaStream, etc.
Map<String, String> buildCoverHeaders(String url, {String? sourceUrl}) {
  return buildRefererImageHeaders(url, sourceUrl: sourceUrl);
}

/// Backward-compatible alias delegating to [RefererAwareNetworkImage].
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
    return RefererAwareNetworkImage(
      url: url,
      title: title,
      mediaType: mediaType,
      sourceUrl: sourceUrl,
      width: width,
      height: height,
      fit: fit,
      borderRadius: borderRadius,
    );
  }
}
