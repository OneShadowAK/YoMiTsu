import 'package:material_ui/material_ui.dart';

import '../../data/services/catalogs/source_registry.dart';
import '../../domain/models/media_type.dart';

/// The 7 isolated Worlds reachable from the Animated Circular Portal
/// (6 content media worlds + `YoMiTsu Tracker`).
enum MediaWorldKind {
  yomitsuOneNovel(
    id: 'yomitsu_one_novel',
    title: 'YoMiTsu One Novel',
    shortLabel: 'One Novel',
    description:
        'Curated creator originals, official translations, and serialized showcases backed by yomitsu-originals.',
    icon: Icons.auto_stories_rounded,
    accent: Color(0xFFFFB300),
    ambientStart: Color(0xFF1F1606),
    ambientEnd: Color(0xFF0A0D14),
    sourcesTabLabel: 'Series',
  ),
  novel(
    id: 'novel',
    title: 'YoMiTsu Novel',
    shortLabel: 'Novel',
    description:
        'Web novels, cultivation epics, and light novels with 100+ language Google Translate, custom glossaries, TTS & EPUB export.',
    icon: Icons.menu_book_rounded,
    accent: Color(0xFF00E5FF),
    ambientStart: Color(0xFF071E26),
    ambientEnd: Color(0xFF0A0D14),
    sourcesTabLabel: 'Sources',
  ),
  comic(
    id: 'comic',
    title: 'YoMiTsu Comic',
    shortLabel: 'Comic',
    description:
        'Manga, manhwa, and manhua with Kotatsu-grade reading modes, thumb erase, ephemeral % cache, and live bubble translation.',
    icon: Icons.collections_bookmark_rounded,
    accent: Color(0xFF8B5CF6),
    ambientStart: Color(0xFF1B1033),
    ambientEnd: Color(0xFF0A0D14),
    sourcesTabLabel: 'Sources',
  ),
  anime(
    id: 'anime',
    title: 'YoMiTsu Anime',
    shortLabel: 'Anime',
    description:
        'Japanese animation catalogs, episode tracking, direct storage downloads, and Brave/Floorp-grade video Shields.',
    icon: Icons.live_tv_rounded,
    accent: Color(0xFFF43F5E),
    ambientStart: Color(0xFF280D16),
    ambientEnd: Color(0xFF0A0D14),
    sourcesTabLabel: 'Sources',
  ),
  donghua(
    id: 'donghua',
    title: 'YoMiTsu Donghua',
    shortLabel: 'Donghua',
    description:
        'Chinese 3D & 2D animation with multi-mirror failover, episode extraction, subtitles, and ad-shielded playback.',
    icon: Icons.movie_filter_rounded,
    accent: Color(0xFFF97316),
    ambientStart: Color(0xFF271408),
    ambientEnd: Color(0xFF0A0D14),
    sourcesTabLabel: 'Sources',
  ),
  drama(
    id: 'drama',
    title: 'YoMiTsu Drama',
    shortLabel: 'Drama',
    description:
        'Asian live-action dramas with KissKH/mirror APIs, direct .mp4/.m3u8 download pills, and ad-blocked streaming.',
    icon: Icons.theaters_rounded,
    accent: Color(0xFF10B981),
    ambientStart: Color(0xFF07211A),
    ambientEnd: Color(0xFF0A0D14),
    sourcesTabLabel: 'Sources',
  ),
  yomitsuTracker(
    id: 'yomitsu_tracker',
    title: 'YoMiTsu Tracker',
    shortLabel: 'YoMiTsu',
    description:
        'Global 7-platform sync hub (AniList, MAL, Kitsu, Shikimori, ComicK, MangaBaka, Hardcover) with RPG analytics, shelves & diary.',
    icon: Icons.track_changes_rounded,
    accent: Color(0xFFE8C068),
    ambientStart: Color(0xFF072219),
    ambientEnd: Color(0xFF0A0D14),
    sourcesTabLabel: 'Sync',
  );

  const MediaWorldKind({
    required this.id,
    required this.title,
    required this.shortLabel,
    required this.description,
    required this.icon,
    required this.accent,
    required this.ambientStart,
    required this.ambientEnd,
    required this.sourcesTabLabel,
  });

  final String id;
  final String title;
  final String shortLabel;
  final String description;
  final IconData icon;
  final Color accent;
  final Color ambientStart;
  final Color ambientEnd;
  final String sourcesTabLabel;

  bool get isVideoWorld =>
      this == MediaWorldKind.anime ||
      this == MediaWorldKind.donghua ||
      this == MediaWorldKind.drama;

  /// Full-bleed illustrated RPG character artwork bundled in `assets/images/portals/`.
  String get portalAssetPath => switch (this) {
        MediaWorldKind.yomitsuOneNovel =>
          'assets/images/portals/portal_one_novel.png',
        MediaWorldKind.novel => 'assets/images/portals/portal_novel.png',
        MediaWorldKind.comic => 'assets/images/portals/portal_comic.png',
        MediaWorldKind.anime => 'assets/images/portals/portal_anime.png',
        MediaWorldKind.donghua => 'assets/images/portals/portal_donghua.png',
        MediaWorldKind.drama => 'assets/images/portals/portal_drama.png',
        MediaWorldKind.yomitsuTracker =>
          'assets/images/portals/portal_yomitsu_tracker.png',
      };

  /// Strict isolation predicate ensuring zero cross-contamination between panels.
  bool acceptsMediaType(MediaType type, {bool includeAdult = true}) {
    if (!includeAdult && type.isAdult) return false;
    return switch (this) {
      MediaWorldKind.yomitsuOneNovel => type == MediaType.novel,
      MediaWorldKind.novel => type == MediaType.novel,
      MediaWorldKind.comic =>
        type == MediaType.comic || (includeAdult && type == MediaType.hentaiReading),
      MediaWorldKind.anime =>
        type == MediaType.anime || (includeAdult && type == MediaType.hentaiStreaming),
      MediaWorldKind.donghua => type == MediaType.donghua,
      MediaWorldKind.drama => type == MediaType.drama,
      MediaWorldKind.yomitsuTracker => !type.isAdult || includeAdult,
    };
  }

  /// Strict source filter ensuring each panel sees *only* its own sources.
  bool acceptsSource(SourceDefinition src, {bool hideAdult = false}) {
    if (hideAdult && (src.isAdult || src.mediaType.isAdult)) return false;
    return switch (this) {
      MediaWorldKind.yomitsuOneNovel => false, // Uses yomitsu-originals catalog
      MediaWorldKind.novel => src.category == SourceCategories.novels,
      MediaWorldKind.comic =>
        src.category == SourceCategories.comics ||
            (!hideAdult && src.category == SourceCategories.hentaiReading),
      MediaWorldKind.anime =>
        (src.category == SourceCategories.donghuaAnime &&
                src.mediaType == MediaType.anime) ||
            (!hideAdult && src.category == SourceCategories.hentaiStreaming),
      MediaWorldKind.donghua =>
        src.category == SourceCategories.donghuaAnime &&
            src.mediaType == MediaType.donghua,
      MediaWorldKind.drama => src.category == SourceCategories.drama,
      MediaWorldKind.yomitsuTracker => false, // Uses 7-platform YoMiTsuTrackerStore
    };
  }
}
