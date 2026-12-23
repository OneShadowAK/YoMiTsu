import 'package:material_ui/material_ui.dart';

import '../../../domain/models/media_type.dart';

abstract final class SourceCategories {
  static const String all = 'All';
  static const String novels = 'Novels';
  static const String comics = 'Comics';
  static const String donghuaAnime = 'Donghua & Anime';
  static const String drama = 'Drama';
  static const String videoMembership = 'Video & Membership';

  static const List<String> tabs = [
    all,
    novels,
    comics,
    donghuaAnime,
    drama,
    videoMembership,
  ];

  static const List<String> orderedSections = [
    novels,
    comics,
    donghuaAnime,
    drama,
    videoMembership,
  ];
}

/// Definition of a built-in source rendered as an illustrated halftone banner card.
class SourceDefinition {
  const SourceDefinition({
    required this.id,
    required this.name,
    required this.bannerTitle,
    required this.subtitle,
    required this.category,
    required this.mediaType,
    required this.accentColor,
    required this.exampleHint,
    required this.browseUrl,
    this.subgroup,
    this.searchUrlTemplate,
    this.supportsLiveCatalog = true,
    this.isDonghua = false,
  });

  final String id;
  final String name;
  final String bannerTitle;
  final String subtitle;
  final String category;
  final String? subgroup;
  final MediaType mediaType;
  final Color accentColor;
  final String exampleHint;
  final String browseUrl;
  final String? searchUrlTemplate;
  final bool supportsLiveCatalog;
  final bool isDonghua;

  String get bannerAsset => 'assets/source_banners/$id.png';
}

const List<SourceDefinition> kBuiltInSources = [
  // 1. Novel Sources (strictly novels)
  SourceDefinition(
    id: 'qidian',
    name: 'Qidian (起点中文网 • Auto-EN)',
    bannerTitle: 'QIDIAN',
    subtitle: 'Chinese web novels • Auto-EN translation',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF00E5FF),
    exampleHint: 'https://www.qidian.com/book/1042108416/ or 1042108416',
    browseUrl: 'https://m.qidian.com/',
    searchUrlTemplate: 'https://m.qidian.com/search?kw={q}',
  ),
  SourceDefinition(
    id: 'wtrlab',
    name: 'WTR-Lab',
    bannerTitle: 'WTR-LAB',
    subtitle: 'Translated & MTL web novels',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF38BDF8),
    exampleHint: 'https://wtr-lab.com/en/serie-123/title',
    browseUrl: 'https://wtr-lab.com/en/novel-list',
    searchUrlTemplate: 'https://wtr-lab.com/en/novel-list?search={q}',
  ),
  SourceDefinition(
    id: 'royalroad',
    name: 'Royal Road',
    bannerTitle: 'ROYAL ROAD',
    subtitle: 'English web fiction • Popular & Latest',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF10B981),
    exampleHint: 'https://www.royalroad.com/fiction/21220/mother-of-learning',
    browseUrl: 'https://www.royalroad.com/fictions/best-rated',
    searchUrlTemplate: 'https://www.royalroad.com/fictions/search?title={q}',
  ),
  SourceDefinition(
    id: 'novelbuddy',
    name: 'NovelBuddy',
    bannerTitle: 'NOVELBUDDY',
    subtitle: 'Light novels & translated web fiction',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF34D399),
    exampleHint: 'https://novelbuddy.com/novel/<slug>',
    browseUrl: 'https://novelbuddy.com/popular',
    searchUrlTemplate: 'https://novelbuddy.com/search?q={q}',
  ),
  SourceDefinition(
    id: 'novelhall',
    name: 'NovelHall',
    bannerTitle: 'NOVELHALL',
    subtitle: 'Eastern fantasy & cultivation novels',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF14B8A6),
    exampleHint: 'https://www.novelhall.com/<slug>/',
    browseUrl: 'https://www.novelhall.com/',
    searchUrlTemplate: 'https://www.novelhall.com/index.php?s=so&module=book&keyword={q}',
  ),
  SourceDefinition(
    id: 'freewebnovel',
    name: 'FreeWebNovel',
    bannerTitle: 'FREEWEBNOVEL',
    subtitle: 'Daily updated translated web novels',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF3B82F6),
    exampleHint: 'https://freewebnovel.com/novel/<slug>',
    browseUrl: 'https://freewebnovel.com/most-popular-novels/',
    searchUrlTemplate: 'https://freewebnovel.com/search?searchkey={q}',
  ),
  SourceDefinition(
    id: 'scribblehub',
    name: 'ScribbleHub',
    bannerTitle: 'SCRIBBLEHUB',
    subtitle: 'Original fiction & progression fantasy',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF6366F1),
    exampleHint: 'https://www.scribblehub.com/series/<id>/<slug>/',
    browseUrl: 'https://www.scribblehub.com/series-ranking/',
    searchUrlTemplate: 'https://www.scribblehub.com/?s={q}&post_type=fictionposts',
  ),

  // 2. Comic Sources (strictly Manga, Manhwa & Manhua)
  SourceDefinition(
    id: 'asurascans',
    name: 'AsuraScans',
    bannerTitle: 'ASURASCANS',
    subtitle: 'Manhwa & action comics • Next.js',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFFA855F7),
    exampleHint: 'https://asuracomic.net/series/<series-slug>',
    browseUrl: 'https://asuracomic.net/series',
    searchUrlTemplate: 'https://asuracomic.net/series?page=1&name={q}',
  ),
  SourceDefinition(
    id: 'mangadex',
    name: 'MangaDex',
    bannerTitle: 'MANGADEX',
    subtitle: 'Live REST API catalog & chapter pages',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFFF97316),
    exampleHint: 'https://mangadex.org/title/<uuid>',
    browseUrl: 'https://mangadex.org/',
  ),
  SourceDefinition(
    id: 'mangafire',
    name: 'MangaFire',
    bannerTitle: 'MANGAFIRE',
    subtitle: 'Manga, Manhwa & Manhua catalog',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFFEF4444),
    exampleHint: 'https://mangafire.to/manga/<slug>',
    browseUrl: 'https://mangafire.to/filter?sort=trending',
    searchUrlTemplate: 'https://mangafire.to/filter?keyword={q}',
  ),
  SourceDefinition(
    id: 'weebcentral',
    name: 'Weeb Central',
    bannerTitle: 'WEEB CENTRAL',
    subtitle: 'High-quality manga & weekly releases',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFF38BDF8),
    exampleHint: 'https://weebcentral.com/series/<id>/<slug>',
    browseUrl: 'https://weebcentral.com/hot-updates',
    searchUrlTemplate: 'https://weebcentral.com/search?text={q}',
  ),
  SourceDefinition(
    id: 'mangakatana',
    name: 'MangaKatana',
    bannerTitle: 'MANGAKATANA',
    subtitle: 'Fast manga catalog & reader',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFFE11D48),
    exampleHint: 'https://mangakatana.com/manga/<slug>',
    browseUrl: 'https://mangakatana.com/',
    searchUrlTemplate: 'https://mangakatana.com/?search={q}&search_by=book_name',
  ),
  SourceDefinition(
    id: 'manhwatop',
    name: 'Manhwatop',
    bannerTitle: 'MANHWATOP',
    subtitle: 'Korean manhwa & webtoon series',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFFD946EF),
    exampleHint: 'https://manhwatop.com/manga/<slug>/',
    browseUrl: 'https://manhwatop.com/manga/?m_orderby=views',
    searchUrlTemplate: 'https://manhwatop.com/?s={q}&post_type=wp-manga',
  ),

  // 3. Donghua & Anime Sources
  SourceDefinition(
    id: 'animexin',
    name: 'AnimeXin',
    bannerTitle: 'ANIMEXIN',
    subtitle: 'Chinese donghua episodes & schedules',
    category: SourceCategories.donghuaAnime,
    mediaType: MediaType.donghua,
    accentColor: Color(0xFFEF4444),
    exampleHint: 'https://animexin.dev/<slug>/',
    browseUrl: 'https://animexin.dev/anime/',
    searchUrlTemplate: 'https://animexin.dev/?s={q}',
    isDonghua: true,
  ),
  SourceDefinition(
    id: 'donghuastream',
    name: 'DonghuaStream',
    bannerTitle: 'DONGHUASTREAM',
    subtitle: 'HD donghua streaming & updates',
    category: SourceCategories.donghuaAnime,
    mediaType: MediaType.donghua,
    accentColor: Color(0xFF22D3EE),
    exampleHint: 'https://donghuastream.org/<slug>/',
    browseUrl: 'https://donghuastream.org/anime/',
    searchUrlTemplate: 'https://donghuastream.org/?s={q}',
    isDonghua: true,
  ),
  SourceDefinition(
    id: 'donghuaworld',
    name: 'DonghuaWorld',
    bannerTitle: 'DONGHUAWORLD',
    subtitle: 'Ongoing cultivation donghua series',
    category: SourceCategories.donghuaAnime,
    mediaType: MediaType.donghua,
    accentColor: Color(0xFF14B8A6),
    exampleHint: 'https://donghuaworld.com/<slug>/',
    browseUrl: 'https://donghuaworld.com/',
    searchUrlTemplate: 'https://donghuaworld.com/?s={q}',
    isDonghua: true,
  ),
  SourceDefinition(
    id: 'animekhor',
    name: 'AnimeKhor',
    bannerTitle: 'ANIMEKHOR',
    subtitle: 'Subbed donghua episodes & latest drops',
    category: SourceCategories.donghuaAnime,
    mediaType: MediaType.donghua,
    accentColor: Color(0xFFFB923C),
    exampleHint: 'https://animekhor.org/<slug>/',
    browseUrl: 'https://animekhor.org/anime/',
    searchUrlTemplate: 'https://animekhor.org/?s={q}',
    isDonghua: true,
  ),
  SourceDefinition(
    id: 'anilist_donghua',
    name: 'AniList Donghua',
    bannerTitle: 'ANILIST DONGHUA',
    subtitle: 'Live CN catalog & airing episode alerts',
    category: SourceCategories.donghuaAnime,
    mediaType: MediaType.donghua,
    accentColor: Color(0xFF06B6D4),
    exampleHint: 'https://anilist.co/anime/<id>',
    browseUrl: 'https://anilist.co/search/anime?country%20of%20origin=CN',
    isDonghua: true,
  ),
  SourceDefinition(
    id: 'anilist_anime',
    name: 'AniList Anime',
    bannerTitle: 'ANILIST ANIME',
    subtitle: 'Live GraphQL catalog & simulcasts',
    category: SourceCategories.donghuaAnime,
    mediaType: MediaType.anime,
    accentColor: Color(0xFF60A5FA),
    exampleHint: 'https://anilist.co/anime/<id>',
    browseUrl: 'https://anilist.co/search/anime',
  ),

  // 4. Drama Sources
  SourceDefinition(
    id: 'kisskh',
    name: 'KissKH',
    bannerTitle: 'KISSKH',
    subtitle: 'Asian dramas, K-Drama & C-Drama',
    category: SourceCategories.drama,
    mediaType: MediaType.drama,
    accentColor: Color(0xFF7DD3FC),
    exampleHint: 'https://kisskh.co/Drama/<title>?id=<id>',
    browseUrl: 'https://kisskh.co/Explore',
    searchUrlTemplate: 'https://kisskh.co/Search?q={q}',
  ),
  SourceDefinition(
    id: 'myasiantv',
    name: 'MyAsianTV',
    bannerTitle: 'MYASIANTV',
    subtitle: 'Korean, Chinese & Japanese dramas',
    category: SourceCategories.drama,
    mediaType: MediaType.drama,
    accentColor: Color(0xFFF472B6),
    exampleHint: 'https://myasiantv.ac/show/<slug>',
    browseUrl: 'https://myasiantv.ac/show/',
    searchUrlTemplate: 'https://myasiantv.ac/search.html?key={q}',
  ),
  SourceDefinition(
    id: 'iqiyi',
    name: 'iQIYI',
    bannerTitle: 'IQIYI',
    subtitle: 'Official C-Drama & donghua portal',
    category: SourceCategories.drama,
    mediaType: MediaType.drama,
    accentColor: Color(0xFF22C55E),
    exampleHint: 'https://www.iq.com/album/<slug>',
    browseUrl: 'https://www.iq.com/drama',
    searchUrlTemplate: 'https://www.iq.com/search?query={q}',
  ),
  SourceDefinition(
    id: 'wetv',
    name: 'WeTV',
    bannerTitle: 'WETV',
    subtitle: 'Official Tencent drama & donghua',
    category: SourceCategories.drama,
    mediaType: MediaType.drama,
    accentColor: Color(0xFF38BDF8),
    exampleHint: 'https://wetv.vip/en/play/<id>',
    browseUrl: 'https://wetv.vip/en',
    searchUrlTemplate: 'https://wetv.vip/en/search?q={q}',
  ),

  // 5. Video & Membership Sources
  SourceDefinition(
    id: 'youtube',
    name: 'YouTube (Audiobooks & Channels)',
    bannerTitle: 'YOUTUBE',
    subtitle: 'Channel RSS feeds & audiobook chapters',
    category: SourceCategories.videoMembership,
    subgroup: 'Video (Audiobooks & Channels)',
    mediaType: MediaType.video,
    accentColor: Color(0xFFF59E0B),
    exampleHint: 'https://www.youtube.com/channel/UC... or playlist RSS',
    browseUrl: 'https://www.youtube.com/results?search_query=audiobook',
    searchUrlTemplate: 'https://www.youtube.com/results?search_query={q}',
  ),
  SourceDefinition(
    id: 'dailymotion',
    name: 'Dailymotion',
    bannerTitle: 'DAILYMOTION',
    subtitle: 'Live public API video & donghua search',
    category: SourceCategories.videoMembership,
    subgroup: 'Video (Audiobooks & Channels)',
    mediaType: MediaType.video,
    accentColor: Color(0xFFFBBF24),
    exampleHint: 'https://www.dailymotion.com/video/<id>',
    browseUrl: 'https://www.dailymotion.com/search',
    searchUrlTemplate: 'https://www.dailymotion.com/search/{q}',
  ),
  SourceDefinition(
    id: 'bilibili',
    name: 'Bilibili',
    bannerTitle: 'BILIBILI',
    subtitle: 'Official donghua & creator channels',
    category: SourceCategories.videoMembership,
    subgroup: 'Video (Audiobooks & Channels)',
    mediaType: MediaType.video,
    accentColor: Color(0xFF22D3EE),
    exampleHint: 'https://www.bilibili.tv/en/play/<id>',
    browseUrl: 'https://www.bilibili.tv/en/anime',
    searchUrlTemplate: 'https://www.bilibili.tv/en/search-result?q={q}',
  ),
  SourceDefinition(
    id: 'patreon',
    name: 'Patreon',
    bannerTitle: 'PATREON',
    subtitle: 'Creator early-access chapters & posts',
    category: SourceCategories.videoMembership,
    subgroup: 'Membership (Early-Access Chapters & Posts)',
    mediaType: MediaType.video,
    accentColor: Color(0xFFF59E0B),
    exampleHint: 'https://www.patreon.com/<creator>',
    browseUrl: 'https://www.patreon.com/explore',
    searchUrlTemplate: 'https://www.patreon.com/search?q={q}',
  ),
  SourceDefinition(
    id: 'buymeacoffee',
    name: 'Buy Me a Coffee',
    bannerTitle: 'BUY ME A COFFEE',
    subtitle: 'Author extras & early member posts',
    category: SourceCategories.videoMembership,
    subgroup: 'Membership (Early-Access Chapters & Posts)',
    mediaType: MediaType.video,
    accentColor: Color(0xFFFACC15),
    exampleHint: 'https://buymeacoffee.com/<creator>',
    browseUrl: 'https://buymeacoffee.com/explore',
    searchUrlTemplate: 'https://buymeacoffee.com/{q}',
  ),
  SourceDefinition(
    id: 'kofi',
    name: 'Ko-fi',
    bannerTitle: 'KO-FI',
    subtitle: 'Translator tiers & early chapter drops',
    category: SourceCategories.videoMembership,
    subgroup: 'Membership (Early-Access Chapters & Posts)',
    mediaType: MediaType.video,
    accentColor: Color(0xFFFB7185),
    exampleHint: 'https://ko-fi.com/<creator>',
    browseUrl: 'https://ko-fi.com/explore',
    searchUrlTemplate: 'https://ko-fi.com/{q}',
  ),
];

SourceDefinition? findSourceById(String id) {
  for (final s in kBuiltInSources) {
    if (s.id == id) return s;
  }
  return null;
}

SourceDefinition inferSourceForUrl(String url, {MediaType? mediaType}) {
  final lower = url.toLowerCase();
  for (final s in kBuiltInSources) {
    final host = Uri.tryParse(s.browseUrl)?.host.replaceFirst('www.', '').replaceFirst('m.', '');
    if (host != null && host.isNotEmpty && lower.contains(host)) {
      return s;
    }
  }
  if (lower.contains('qidian.com')) return findSourceById('qidian')!;
  if (lower.contains('mangadex.org')) return findSourceById('mangadex')!;
  if (lower.contains('asura')) return findSourceById('asurascans')!;
  if (lower.contains('anilist.co')) {
    return findSourceById(mediaType == MediaType.donghua ? 'anilist_donghua' : 'anilist_anime')!;
  }
  if (lower.contains('royalroad.com')) return findSourceById('royalroad')!;
  if (lower.contains('youtu')) return findSourceById('youtube')!;
  if (lower.contains('dailymotion.com')) return findSourceById('dailymotion')!;
  if (lower.contains('patreon.com')) return findSourceById('patreon')!;
  return switch (mediaType) {
    MediaType.comic => findSourceById('mangadex')!,
    MediaType.donghua => findSourceById('anilist_donghua')!,
    MediaType.anime => findSourceById('anilist_anime')!,
    MediaType.drama => findSourceById('kisskh')!,
    MediaType.video => findSourceById('youtube')!,
    _ => findSourceById('qidian')!,
  };
}
