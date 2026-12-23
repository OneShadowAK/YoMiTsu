/// Supported media categories shown as filter chips and badges.
enum MediaType {
  novel('novel', 'Novel', 'Novels'),
  donghua('donghua', 'Donghua', 'Donghua'),
  anime('anime', 'Anime', 'Anime'),
  comic('comic', 'Comic', 'Comics'),
  drama('drama', 'Drama', 'Drama'),
  video('video', 'Video', 'Video'),
  custom('custom', 'Custom', 'Custom');

  const MediaType(this.dbValue, this.label, this.pluralLabel);

  final String dbValue;
  final String label;
  final String pluralLabel;

  static MediaType fromDb(String? raw) {
    return switch (raw?.toLowerCase()) {
      'donghua' => MediaType.donghua,
      'anime' => MediaType.anime,
      'comic' || 'manga' || 'manhwa' || 'manhua' => MediaType.comic,
      'drama' => MediaType.drama,
      'video' || 'audiobook' || 'membership' => MediaType.video,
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
