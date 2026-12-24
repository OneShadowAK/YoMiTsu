/// Supported media categories shown as filter chips and badges.
enum MediaType {
  novel('novel', 'Novel', 'Novels', false),
  donghua('donghua', 'Donghua', 'Donghua', false),
  anime('anime', 'Anime', 'Anime', false),
  comic('comic', 'Comic', 'Comics', false),
  drama('drama', 'Drama', 'Drama', false),
  video('video', 'Video', 'Video', false),
  hentaiReading('hentai_reading', 'Hentai', 'Hentai Reading', true),
  hentaiStreaming('hentai_streaming', 'H-Anime', 'Hentai Streaming', true),
  custom('custom', 'Custom', 'Custom', false);

  const MediaType(this.dbValue, this.label, this.pluralLabel, this.isAdult);

  final String dbValue;
  final String label;
  final String pluralLabel;
  final bool isAdult;

  static MediaType fromDb(String? raw) {
    return switch (raw?.toLowerCase()) {
      'donghua' => MediaType.donghua,
      'anime' => MediaType.anime,
      'comic' || 'manga' || 'manhwa' || 'manhua' => MediaType.comic,
      'drama' => MediaType.drama,
      'video' || 'audiobook' || 'membership' => MediaType.video,
      'hentai_reading' || 'hentai' || 'doujin' => MediaType.hentaiReading,
      'hentai_streaming' || 'hanime' || 'h-anime' => MediaType.hentaiStreaming,
      'custom' => MediaType.custom,
      _ => MediaType.novel,
    };
  }
}

/// Provider backends powering the 4-tier extraction engine.
enum ProviderType {
  qidian('qidian', 'Qidian'),
  mangadex('mangadex', 'MangaDex'),
  anilist('anilist', 'AniList'),
  rss('rss', 'RSS / Feed'),
  custom('custom', 'Custom HTML');

  const ProviderType(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static ProviderType fromDb(String? raw) {
    return switch (raw?.toLowerCase()) {
      'mangadex' => ProviderType.mangadex,
      'anilist' => ProviderType.anilist,
      'rss' => ProviderType.rss,
      'custom' => ProviderType.custom,
      _ => ProviderType.qidian,
    };
  }
}
