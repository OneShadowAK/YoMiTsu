import 'catalogs/catalog_service.dart';

/// Strict separation result ensuring download mirrors (Drive/Mega/Terabox/Mediafire)
/// never pollute the in-app video player's server dropdown.
class SeparatedEpisodeLinks {
  const SeparatedEpisodeLinks({
    required this.streamServers,
    required this.downloadLinks,
  });

  final List<VideoStreamSource> streamServers;
  final List<VideoStreamSource> downloadLinks;
}

/// Host classification & chronological Latest-first sorting utilities shared across
/// Anime, Donghua, Drama, Comic, and Novel worlds.
abstract final class MediaServerSplitter {
  static const List<String> downloadHostPatterns = [
    'drive.google.com',
    'docs.google.com',
    'mega.nz',
    'mega.co.nz',
    'terabox',
    '1024terabox',
    'mediafire.com',
    '1fichier.com',
    'pixeldrain.com',
    'gofile.io',
    'krakenfiles.com',
    'workupload.com',
    'buzzheavier.com',
    'bunkr',
    'qiwi.gg',
    'send.cm',
    'racaty',
    'hxfile',
    'zippyshare',
    'anonfiles',
  ];

  static const List<String> downloadLabelHints = [
    'download',
    'gdrive',
    'google drive',
    'mega',
    'terabox',
    'mediafire',
    '1fichier',
    'pixeldrain',
    'gofile',
    'batch',
  ];

  static bool isDownloadMirror(VideoStreamSource src) {
    final u = src.url.toLowerCase();
    final l = src.label.toLowerCase();
    for (final h in downloadHostPatterns) {
      if (u.contains(h)) return true;
    }
    if (downloadLabelHints.any(l.contains) &&
        !u.contains('.m3u8') &&
        !u.contains('dailymotion') &&
        !u.contains('ok.ru') &&
        !u.contains('rumble') &&
        !u.contains('streamwish') &&
        !u.contains('filemoon') &&
        !u.contains('vidhide')) {
      return true;
    }
    return false;
  }

  /// Splits mixed extracted server lists into playable [streamServers] and
  /// offline [downloadLinks]. Direct `.mp4` links are kept in both when suitable
  /// for streaming AND offline saving.
  static SeparatedEpisodeLinks split(List<VideoStreamSource> raw) {
    final streams = <VideoStreamSource>[];
    final downloads = <VideoStreamSource>[];
    final seenS = <String>{};
    final seenD = <String>{};

    for (final s in raw) {
      final url = s.url.trim();
      if (url.isEmpty) continue;
      if (isDownloadMirror(s)) {
        if (seenD.add(url)) downloads.add(s);
      } else {
        if (seenS.add(url)) streams.add(s);
        // Direct .mp4 / .m3u8 URLs can also be offered to the Download Manager.
        if (s.isDirectStream && seenD.add(url)) {
          downloads.add(s);
        }
      }
    }
    return SeparatedEpisodeLinks(
      streamServers: streams,
      downloadLinks: downloads,
    );
  }

  /// Enforces newest-first chronological ordering using parsed timestamps first
  /// and original website DOM `orderIndex` second (never randomized).
  static List<T> sortLatestFirst<T>(
    List<T> items, {
    required DateTime? Function(T item) timestampOf,
    int Function(T item)? domOrderOf,
  }) {
    final indexed = [
      for (var i = 0; i < items.length; i++)
        (item: items[i], ts: timestampOf(items[i]), order: domOrderOf?.call(items[i]) ?? i),
    ];
    indexed.sort((a, b) {
      if (a.ts != null && b.ts != null) {
        final cmp = b.ts!.compareTo(a.ts!);
        if (cmp != 0) return cmp;
      } else if (a.ts != null) {
        return -1;
      } else if (b.ts != null) {
        return 1;
      }
      return a.order.compareTo(b.order);
    });
    return indexed.map((e) => e.item).toList();
  }
}
