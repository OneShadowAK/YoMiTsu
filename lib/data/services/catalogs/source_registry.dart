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

/// Definition of a live-verified built-in source rendered as a halftone banner card.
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
    this.latestUrl,
    this.subgroup,
    this.searchUrlTemplate,
    this.engine = 'generic',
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
  final String? latestUrl;
  final String? searchUrlTemplate;
  final String engine;
  final bool supportsLiveCatalog;
  final bool isDonghua;

  String get bannerAsset => 'assets/source_banners/$id.png';
}

/// Strictly contains sources verified live end-to-end (Catalog + Detail/TOC + Content)
/// in `scripts/verify_sources.py`, plus confirmed Video & Membership feed portals.
const List<SourceDefinition> kBuiltInSources = [
  // 1. Novel Sources (14 live-verified)
  SourceDefinition(
    id: 'qidian',
    name: 'Qidian (起点中文网 • Auto-EN)',
    bannerTitle: 'QIDIAN',
    subtitle: 'Chinese web novels • SSR + Auto-EN',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF00E5FF),
    exampleHint: 'https://www.qidian.com/book/1042108416/ or 1042108416',
    browseUrl: 'https://m.qidian.com/',
    searchUrlTemplate: 'https://m.qidian.com/search?kw={q}',
    engine: 'qidian_ssr',
  ),
  SourceDefinition(
    id: 'allnovel',
    name: 'AllNovel',
    bannerTitle: 'ALLNOVEL',
    subtitle: 'QuickNovel • AJAX full chapter TOC',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF38BDF8),
    exampleHint: 'https://allnovel.org/<slug>.html',
    browseUrl: 'https://allnovel.org/hot-novel?page={p}',
    latestUrl: 'https://allnovel.org/latest-release-novel?page={p}',
    searchUrlTemplate: 'https://allnovel.org/search?keyword={q}&page={p}',
    engine: 'novelfull_family',
  ),
  SourceDefinition(
    id: 'novelfull',
    name: 'NovelFull',
    bannerTitle: 'NOVELFULL',
    subtitle: 'QuickNovel • 6,000+ ch AJAX archive',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF3B82F6),
    exampleHint: 'https://novelfull.com/<slug>.html',
    browseUrl: 'https://novelfull.com/hot-novel?page={p}',
    latestUrl: 'https://novelfull.com/latest-release-novel?page={p}',
    searchUrlTemplate: 'https://novelfull.com/search?keyword={q}&page={p}',
    engine: 'novelfull_family',
  ),
  SourceDefinition(
    id: 'readnovelfull',
    name: 'ReadNovelFull',
    bannerTitle: 'READNOVELFULL',
    subtitle: 'QuickNovel • Full AJAX chapter archive',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF6366F1),
    exampleHint: 'https://readnovelfull.com/<slug>.html',
    browseUrl: 'https://readnovelfull.com/novel-list/hot-novel?page={p}',
    latestUrl: 'https://readnovelfull.com/novel-list/latest-release-novel?page={p}',
    searchUrlTemplate: 'https://readnovelfull.com/novel-list/search?keyword={q}&page={p}',
    engine: 'novelfull_family',
  ),
  SourceDefinition(
    id: 'novlove',
    name: 'NovelNice',
    bannerTitle: 'NOVELNICE',
    subtitle: 'Translated cultivation & fantasy novels',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFFF472B6),
    exampleHint: 'https://novelnice.com/read/<slug>',
    browseUrl: 'https://novelnice.com/novels?sort=views&page={p}',
    latestUrl: 'https://novelnice.com/novels?page={p}',
    searchUrlTemplate: 'https://novelnice.com/novels?search={q}',
    engine: 'novelnice',
  ),
  SourceDefinition(
    id: 'freewebnovel',
    name: 'FreeWebNovel',
    bannerTitle: 'FREEWEBNOVEL',
    subtitle: 'QuickNovel • POST chapterlist API',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF10B981),
    exampleHint: 'https://freewebnovel.com/novel/<slug>',
    browseUrl: 'https://freewebnovel.com/sort/most-popular/{p}',
    latestUrl: 'https://freewebnovel.com/sort/latest-release/{p}',
    searchUrlTemplate: 'https://freewebnovel.com/search?searchkey={q}',
    engine: 'freewebnovel',
  ),
  SourceDefinition(
    id: 'fanmtl',
    name: 'FanMTL',
    bannerTitle: 'FANMTL',
    subtitle: 'Fast MTL web novels & eastern fantasy',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF14B8A6),
    exampleHint: 'https://www.fanmtl.com/novel/<slug>.html',
    browseUrl: 'https://www.fanmtl.com/list/all/all-onclick-{p0}.html',
    latestUrl: 'https://www.fanmtl.com/list/all/all-lastdotime-{p0}.html',
    searchUrlTemplate: 'https://www.fanmtl.com/e/search/index.php?keyboard={q}',
    engine: 'mtlnovel_family',
  ),
  SourceDefinition(
    id: 'wuxiabox',
    name: 'WuxiaBox',
    bannerTitle: 'WUXIABOX',
    subtitle: 'Xianxia, Xuanhuan & MTL library',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFFF59E0B),
    exampleHint: 'https://www.wuxiabox.com/novel/<slug>.html',
    browseUrl: 'https://www.wuxiabox.com/list/all/all-onclick-{p0}.html',
    latestUrl: 'https://www.wuxiabox.com/list/all/all-lastdotime-{p0}.html',
    searchUrlTemplate: 'https://www.wuxiabox.com/e/search/index.php?keyboard={q}',
    engine: 'mtlnovel_family',
  ),
  SourceDefinition(
    id: 'mtlnovelme',
    name: 'MTLNovel',
    bannerTitle: 'MTLNOVEL',
    subtitle: 'AJAX chapter archive • Full prose',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF06B6D4),
    exampleHint: 'https://mtlnovel.me/info/<slug>/',
    browseUrl: 'https://mtlnovel.me/list/?page={p}',
    latestUrl: 'https://mtlnovel.me/list/?page={p}',
    searchUrlTemplate: 'https://mtlnovel.me/search/?keyword={q}',
    engine: 'mtlnovel_me',
  ),
  SourceDefinition(
    id: 'hiraeth',
    name: 'Hiraeth Translation',
    bannerTitle: 'HIRAETH',
    subtitle: 'Madara novel translations • AJAX TOC',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFFEC4899),
    exampleHint: 'https://hiraethtranslation.com/novel/<slug>/',
    browseUrl: 'https://hiraethtranslation.com/novel/page/{p}/?m_orderby=views',
    latestUrl: 'https://hiraethtranslation.com/novel/page/{p}/?m_orderby=latest',
    searchUrlTemplate: 'https://hiraethtranslation.com/?s={q}&post_type=wp-manga',
    engine: 'madara_novel',
  ),
  SourceDefinition(
    id: 'sonicmtl',
    name: 'SonicMTL',
    bannerTitle: 'SONICMTL',
    subtitle: 'Madara MTL novels • 1,800+ chapters',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF8B5CF6),
    exampleHint: 'https://www.sonicmtl.com/novel/<slug>/',
    browseUrl: 'https://www.sonicmtl.com/novel/page/{p}/?m_orderby=views',
    latestUrl: 'https://www.sonicmtl.com/novel/page/{p}/?m_orderby=latest',
    searchUrlTemplate: 'https://www.sonicmtl.com/?s={q}&post_type=wp-manga',
    engine: 'madara_novel',
  ),
  SourceDefinition(
    id: 'lightnovelstranslations',
    name: 'Light Novels Translations',
    bannerTitle: 'LN TRANSLATIONS',
    subtitle: 'Curated JP/KR/CN light novel releases',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFF22C55E),
    exampleHint: 'https://lightnovelstranslations.com/novel/<slug>/',
    browseUrl: 'https://lightnovelstranslations.com/read/page/{p}?sortby=most-liked&status=all',
    latestUrl: 'https://lightnovelstranslations.com/read/page/{p}?sortby=latest&status=all',
    searchUrlTemplate: 'https://lightnovelstranslations.com/read/?s={q}',
    engine: 'lntranslations',
  ),
  SourceDefinition(
    id: 'nobadnovel',
    name: 'NoBadNovel',
    bannerTitle: 'NOBADNOVEL',
    subtitle: 'Fast-loading translated web fiction',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFFFB923C),
    exampleHint: 'https://www.nobadnovel.com/series/<slug>',
    browseUrl: 'https://www.nobadnovel.com/series/page/{p}',
    latestUrl: 'https://www.nobadnovel.com/series/page/{p}',
    searchUrlTemplate: 'https://www.nobadnovel.com/series?keyword={q}',
    engine: 'nobadnovel',
  ),
  SourceDefinition(
    id: 'wuxiaclick',
    name: 'WuxiaClick',
    bannerTitle: 'WUXIACLICK',
    subtitle: 'Next.js novel catalog & clean reader',
    category: SourceCategories.novels,
    mediaType: MediaType.novel,
    accentColor: Color(0xFFE11D48),
    exampleHint: 'https://wuxia.click/novel/<slug>',
    browseUrl: 'https://wuxia.click/',
    latestUrl: 'https://wuxia.click/',
    searchUrlTemplate: 'https://wuxia.click/search/{q}',
    engine: 'wuxiaclick',
  ),

  // 2. Comic Sources (11 live-verified from Kotatsu-Redo)
  SourceDefinition(
    id: 'asurascans',
    name: 'AsuraScans',
    bannerTitle: 'ASURASCANS',
    subtitle: 'Kotatsu JSON API • Action manhwa',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFFA855F7),
    exampleHint: 'https://asurascans.com/comics/<slug>',
    browseUrl: 'https://asurascans.com/comics',
    searchUrlTemplate: 'https://api.asurascans.com/api/series?search={q}&offset=0&limit=24',
    engine: 'asurascans_api',
  ),
  SourceDefinition(
    id: 'weebcentral',
    name: 'Weeb Central',
    bannerTitle: 'WEEB CENTRAL',
    subtitle: 'HTMX full chapter list & HD pages',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFF38BDF8),
    exampleHint: 'https://weebcentral.com/series/<id>/<slug>',
    browseUrl: 'https://weebcentral.com/search/data?sort=Popularity&order=Descending&display=Full&limit=24&offset={off}',
    latestUrl: 'https://weebcentral.com/search/data?sort=Latest%20Updates&order=Descending&display=Full&limit=24&offset={off}',
    searchUrlTemplate: 'https://weebcentral.com/search/data?text={q}&display=Full&limit=24&offset={off}',
    engine: 'weebcentral',
  ),
  SourceDefinition(
    id: 'flamecomics',
    name: 'FlameComics',
    bannerTitle: 'FLAMECOMICS',
    subtitle: 'JSON API + Next.js HD chapter pages',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFFF97316),
    exampleHint: 'https://flamecomics.xyz/series/<id>',
    browseUrl: 'https://flamecomics.xyz/browse',
    searchUrlTemplate: 'https://flamecomics.xyz/api/series',
    engine: 'flamecomics_api',
  ),
  SourceDefinition(
    id: 'mangakatana',
    name: 'MangaKatana',
    bannerTitle: 'MANGAKATANA',
    subtitle: 'Fast manga catalog & multi-page reader',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFFE11D48),
    exampleHint: 'https://mangakatana.com/manga/<slug>',
    browseUrl: 'https://mangakatana.com/manga/page/{p}?order=popular',
    latestUrl: 'https://mangakatana.com/latest/page/{p}',
    searchUrlTemplate: 'https://mangakatana.com/page/{p}?search={q}&search_by=book_name',
    engine: 'mangakatana',
  ),
  SourceDefinition(
    id: 'mangahere',
    name: 'MangaHere',
    bannerTitle: 'MANGAHERE',
    subtitle: 'Classic manga directory & reader',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFFEF4444),
    exampleHint: 'https://www.mangahere.cc/manga/<slug>/',
    browseUrl: 'https://www.mangahere.cc/directory/{p}.htm',
    latestUrl: 'https://www.mangahere.cc/latest/{p}.htm',
    searchUrlTemplate: 'https://www.mangahere.cc/search?title={q}&page={p}',
    engine: 'mangahere',
  ),
  SourceDefinition(
    id: 'mangaread',
    name: 'MangaRead',
    bannerTitle: 'MANGAREAD',
    subtitle: 'Madara comic engine • AJAX chapters',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFF0EA5E9),
    exampleHint: 'https://www.mangaread.org/manga/<slug>/',
    browseUrl: 'https://www.mangaread.org/manga/page/{p}/?m_orderby=views',
    latestUrl: 'https://www.mangaread.org/manga/page/{p}/?m_orderby=latest',
    searchUrlTemplate: 'https://www.mangaread.org/page/{p}/?s={q}&post_type=wp-manga',
    engine: 'madara_comic',
  ),
  SourceDefinition(
    id: 'manhwatop',
    name: 'Manhwatop',
    bannerTitle: 'MANHWATOP',
    subtitle: 'Madara manhwa • 3,800+ ch archive',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFFD946EF),
    exampleHint: 'https://manhwatop.com/manga/<slug>/',
    browseUrl: 'https://manhwatop.com/manga/page/{p}/?m_orderby=views',
    latestUrl: 'https://manhwatop.com/manga/page/{p}/?m_orderby=latest',
    searchUrlTemplate: 'https://manhwatop.com/page/{p}/?s={q}&post_type=wp-manga',
    engine: 'madara_comic',
  ),
  SourceDefinition(
    id: 'toonily',
    name: 'Toonily',
    bannerTitle: 'TOONILY',
    subtitle: 'Korean webtoons • Madara AJAX reader',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFFF43F5E),
    exampleHint: 'https://toonily.com/serie/<slug>/',
    browseUrl: 'https://toonily.com/page/{p}/?m_orderby=views',
    latestUrl: 'https://toonily.com/page/{p}/?m_orderby=latest',
    searchUrlTemplate: 'https://toonily.com/search/{q}/page/{p}/',
    engine: 'madara_comic',
  ),
  SourceDefinition(
    id: 'arenascan',
    name: 'ArenaScan',
    bannerTitle: 'ARENASCAN',
    subtitle: 'MangaStream theme • Manhwa & Manga',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFFFACC15),
    exampleHint: 'https://arenascan.com/manga/<slug>/',
    browseUrl: 'https://arenascan.com/manga/?page={p}&order=popular',
    latestUrl: 'https://arenascan.com/manga/?page={p}&order=update',
    searchUrlTemplate: 'https://arenascan.com/page/{p}/?s={q}',
    engine: 'mangastream_comic',
  ),
  SourceDefinition(
    id: 'thunderscans',
    name: 'ThunderScans',
    bannerTitle: 'THUNDERSCANS',
    subtitle: 'MangaStream theme • Fast updates',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFF3B82F6),
    exampleHint: 'https://en-thunderscans.com/comics/<slug>/',
    browseUrl: 'https://en-thunderscans.com/comics/?page={p}&order=popular',
    latestUrl: 'https://en-thunderscans.com/comics/?page={p}&order=update',
    searchUrlTemplate: 'https://en-thunderscans.com/page/{p}/?s={q}',
    engine: 'mangastream_comic',
  ),
  SourceDefinition(
    id: 'kiryuu',
    name: 'Kiryuu',
    bannerTitle: 'KIRYUU',
    subtitle: 'Kotatsu Natsu parser • v8 mirror',
    category: SourceCategories.comics,
    mediaType: MediaType.comic,
    accentColor: Color(0xFF10B981),
    exampleHint: 'https://v8.kiryuu.to/manga/<slug>/',
    browseUrl: 'https://v8.kiryuu.to/manga/?page={p}&order=popular',
    latestUrl: 'https://v8.kiryuu.to/manga/?page={p}&order=update',
    searchUrlTemplate: 'https://v8.kiryuu.to/page/{p}/?s={q}',
    engine: 'mangastream_comic',
  ),

  // 3. Donghua & Anime Sources (4 live-verified)
  SourceDefinition(
    id: 'animexin',
    name: 'AnimeXin',
    bannerTitle: 'ANIMEXIN',
    subtitle: 'Donghua episodes • Base64 mirror decoder',
    category: SourceCategories.donghuaAnime,
    mediaType: MediaType.donghua,
    accentColor: Color(0xFFEF4444),
    exampleHint: 'https://animexin.dev/<slug>/',
    browseUrl: 'https://animexin.dev/anime/page/{p}/?order=popular',
    latestUrl: 'https://animexin.dev/anime/page/{p}/?order=update',
    searchUrlTemplate: 'https://animexin.dev/page/{p}/?s={q}',
    engine: 'animestream',
    isDonghua: true,
  ),
  SourceDefinition(
    id: 'donghuastream',
    name: 'DonghuaStream',
    bannerTitle: 'DONGHUASTREAM',
    subtitle: 'HD donghua • Multi-server player',
    category: SourceCategories.donghuaAnime,
    mediaType: MediaType.donghua,
    accentColor: Color(0xFF22D3EE),
    exampleHint: 'https://donghuastream.org/anime/<slug>/',
    browseUrl: 'https://donghuastream.org/anime/pagg/{p}/?order=popular',
    latestUrl: 'https://donghuastream.org/anime/pagg/{p}/?order=update',
    searchUrlTemplate: 'https://donghuastream.org/page/{p}/?s={q}',
    engine: 'animestream',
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
    engine: 'anilist_gql',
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
    engine: 'anilist_gql',
  ),

  // 4. Drama Sources (1 live-verified)
  SourceDefinition(
    id: 'kisskh',
    name: 'KissKH',
    bannerTitle: 'KISSKH',
    subtitle: 'Asian dramas JSON API (kisskh.is)',
    category: SourceCategories.drama,
    mediaType: MediaType.drama,
    accentColor: Color(0xFF7DD3FC),
    exampleHint: 'https://kisskh.is/Drama/<title>?id=<id>',
    browseUrl: 'https://kisskh.is/Explore',
    searchUrlTemplate: 'https://kisskh.is/Search?q={q}',
    engine: 'kisskh_api',
  ),

  // 5. Video & Membership Sources (6 confirmed portals)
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
    engine: 'youtube_rss',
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
    engine: 'dailymotion_api',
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
    engine: 'generic',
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
    engine: 'generic',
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
    engine: 'generic',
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
    engine: 'generic',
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
    final host = Uri.tryParse(s.browseUrl)
        ?.host
        .replaceFirst('www.', '')
        .replaceFirst('m.', '');
    if (host != null && host.isNotEmpty && lower.contains(host)) {
      return s;
    }
  }
  if (lower.contains('qidian.com')) return findSourceById('qidian')!;
  if (lower.contains('asura')) return findSourceById('asurascans')!;
  if (lower.contains('flamecomics')) return findSourceById('flamecomics')!;
  if (lower.contains('weebcentral')) return findSourceById('weebcentral')!;
  if (lower.contains('kiryuu')) return findSourceById('kiryuu')!;
  if (lower.contains('kisskh')) return findSourceById('kisskh')!;
  if (lower.contains('novelbin') || lower.contains('novelfull')) {
    return findSourceById('novelfull')!;
  }
  if (lower.contains('anilist.co')) {
    return findSourceById(
      mediaType == MediaType.donghua ? 'anilist_donghua' : 'anilist_anime',
    )!;
  }
  if (lower.contains('youtu')) return findSourceById('youtube')!;
  if (lower.contains('dailymotion.com')) return findSourceById('dailymotion')!;
  if (lower.contains('patreon.com')) return findSourceById('patreon')!;
  return switch (mediaType) {
    MediaType.comic => findSourceById('asurascans')!,
    MediaType.donghua => findSourceById('anilist_donghua')!,
    MediaType.anime => findSourceById('anilist_anime')!,
    MediaType.drama => findSourceById('kisskh')!,
    MediaType.video => findSourceById('youtube')!,
    _ => findSourceById('qidian')!,
  };
}
