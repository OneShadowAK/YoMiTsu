/// GitHub repository coordinates used by [AppUpdateService].
abstract final class GitHubConfig {
  static const String owner = 'OneShadowAK';
  static const String repo = 'universal-release-tracker';
  static const String repositoryUrl = 'https://github.com/$owner/$repo';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/$owner/$repo/releases/latest';
  static const String releasesListApiUrl =
      'https://api.github.com/repos/$owner/$repo/releases?per_page=10';
  static const String releasesPageUrl = '$repositoryUrl/releases';
}
