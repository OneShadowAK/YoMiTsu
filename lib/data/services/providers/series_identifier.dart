import '../../../domain/models/media_type.dart';
import '../qidian_parser.dart';

final RegExp _mangaDexUrlRe = RegExp(
  r'mangadex\.org/title/([0-9a-fA-F-]{36})',
  caseSensitive: false,
);
final RegExp _aniListUrlRe = RegExp(
  r'anilist\.co/(anime|manga)/(\d+)',
  caseSensitive: false,
);
final RegExp _explicitFeedRe = RegExp(
  r'(\.(?:rss|atom|xml)(?:[?#].*)?$|/feed/?(?:[?#].*)?$|/rss/?(?:[?#].*)?$|/wp-json/wp/v2/posts)',
  caseSensitive: false,
);

/// Resolved metadata produced when classifying a user-supplied URL or Book ID.
class SeriesIdentifier {
  const SeriesIdentifier({
    required this.canonicalId,
    required this.sourceUrl,
    required this.providerType,
    required this.mediaType,
    required this.siteName,
  });

  final String canonicalId;
  final String sourceUrl;
  final ProviderType providerType;
  final MediaType mediaType;
  final String siteName;
}

/// Deterministic 64-bit FNV-1a hex digest for stable URL keys (no extra dependencies).
String stableUrlKey(String url) {
  var hash = 0xcbf29ce484222325;
  for (final codeUnit in url.toLowerCase().trim().codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

String _friendlySiteName(Uri uri) {
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  if (host.contains('asuracomic.net') || host.contains('asurascans')) return 'AsuraScans';
  if (host.contains('royalroad.com')) return 'Royal Road';
  if (host.contains('novelupdates.com')) return 'NovelUpdates';
  if (host.contains('youtube.com') || host.contains('youtu.be')) return 'YouTube';
  if (host.contains('scribblehub.com')) return 'ScribbleHub';
  if (host.contains('webtoons.com')) return 'Webtoon';
  return host;
}

MediaType _inferMediaTypeFromUrl(Uri uri) {
  final host = uri.host.toLowerCase();
  if (host.contains('royalroad.com') ||
      host.contains('novelupdates.com') ||
      host.contains('scribblehub.com') ||
      host.contains('wuxiaworld.com') ||
      host.contains('novelbin')) {
    return MediaType.novel;
  }
  if (host.contains('webtoons.com') ||
      host.contains('asura') ||
      host.contains('reaperscans') ||
      host.contains('flamecomics') ||
      host.contains('manhwa') ||
      host.contains('manga')) {
    return MediaType.comic;
  }
  return MediaType.custom;
}

/// Classifies any supported URL or Qidian numeric Book ID into a [SeriesIdentifier].
SeriesIdentifier classifySeriesInput(
  String rawInput, {
  MediaType? mediaTypeOverride,
  String? customSelector,
}) {
  final cleaned = rawInput.trim();
  if (cleaned.isEmpty) {
    throw const FormatException(
      'Enter a Qidian Book ID, MangaDex/AniList URL, RSS feed, or website URL.',
    );
  }

  // 1. Qidian Book ID or Qidian URL
  try {
    final qidianId = parseQidianBookId(cleaned);
    return SeriesIdentifier(
      canonicalId: qidianId,
      sourceUrl: 'https://m.qidian.com/book/$qidianId/',
      providerType: ProviderType.qidian,
      mediaType: mediaTypeOverride ?? MediaType.novel,
      siteName: 'Qidian',
    );
  } on FormatException {
    // Not a Qidian input — continue checking other providers.
  }

  final normalized = cleaned.startsWith(RegExp(r'^https?://', caseSensitive: false))
      ? cleaned
      : 'https://$cleaned';
  final uri = Uri.tryParse(normalized);
  if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) {
    throw const FormatException(
      'Invalid URL or ID. Supported: Qidian ID/URL, MangaDex, AniList, RSS/Atom, or any https:// URL.',
    );
  }

  // 2. MangaDex UUID URL
  final mdMatch = _mangaDexUrlRe.firstMatch(uri.toString());
  if (mdMatch != null) {
    final uuid = mdMatch.group(1)!.toLowerCase();
    return SeriesIdentifier(
      canonicalId: 'mangadex:$uuid',
      sourceUrl: 'https://mangadex.org/title/$uuid',
      providerType: ProviderType.mangadex,
      mediaType: mediaTypeOverride ?? MediaType.comic,
      siteName: 'MangaDex',
    );
  }

  // 3. AniList Anime / Manga URL
  final alMatch = _aniListUrlRe.firstMatch(uri.toString());
  if (alMatch != null) {
    final kind = alMatch.group(1)!.toLowerCase();
    final id = alMatch.group(2)!;
    return SeriesIdentifier(
      canonicalId: 'anilist:$kind:$id',
      sourceUrl: 'https://anilist.co/$kind/$id',
      providerType: ProviderType.anilist,
      mediaType: mediaTypeOverride ??
          (kind == 'anime' ? MediaType.anime : MediaType.comic),
      siteName: 'AniList',
    );
  }

  final canonicalUrl = uri.toString();
  final hasSelector = customSelector != null && customSelector.trim().isNotEmpty;
  final isExplicitFeed = _explicitFeedRe.hasMatch(canonicalUrl);
  final provider = (hasSelector && !isExplicitFeed)
      ? ProviderType.custom
      : ProviderType.rss;

  return SeriesIdentifier(
    canonicalId: '${provider.dbValue}:${stableUrlKey(canonicalUrl)}',
    sourceUrl: canonicalUrl,
    providerType: provider,
    mediaType: mediaTypeOverride ?? _inferMediaTypeFromUrl(uri),
    siteName: _friendlySiteName(uri),
  );
}
