/// GitHub repository coordinates targeting the `YoMiTsuApp` organization
/// for app updates, OTA parser bundles, and the hidden Creator CMS.
abstract final class GitHubConfig {
  static const String owner = 'YoMiTsuApp';
  static const String repo = 'YoMiTsu';
  static const String parsersRepo = 'yomitsu-parsers';
  static const String originalsRepo = 'yomitsu-originals';
  static const String contactEmail = 'yomitsu.app@gmail.com';
  static const String telegramCommunityUrl = 'https://t.me/+QL-ESawMITQ0M2I1';

  static const String repositoryUrl = 'https://github.com/$owner/$repo';
  static const String parsersRepositoryUrl =
      'https://github.com/$owner/$parsersRepo';
  static const String originalsRepositoryUrl =
      'https://github.com/$owner/$originalsRepo';

  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/$owner/$repo/releases/latest';
  static const String releasesListApiUrl =
      'https://api.github.com/repos/$owner/$repo/releases?per_page=10';
  static const String releasesPageUrl = '$repositoryUrl/releases';

  static const String otaSourcesBundleUrl =
      'https://raw.githubusercontent.com/$owner/$parsersRepo/main/sources_bundle.json';
  static const String originalsCatalogUrl =
      'https://raw.githubusercontent.com/$owner/$originalsRepo/main/catalog.json';
  static const String originalsApiBaseUrl =
      'https://api.github.com/repos/$owner/$originalsRepo/contents';
}
