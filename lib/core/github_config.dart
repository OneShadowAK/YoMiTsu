/// GitHub repository coordinates used by `AppUpdateService`, OTA parser loader,
/// and the hidden Creator CMS publishing to `yomitsu-originals`.
abstract final class GitHubConfig {
  static const String owner = 'OneShadowAK';
  static const String repo = 'YoMiTsu';
  static const String parsersRepo = 'komitsu-parsers';
  static const String originalsRepo = 'yomitsu-originals';

  static const String repositoryUrl = 'https://github.com/$owner/$repo';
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
