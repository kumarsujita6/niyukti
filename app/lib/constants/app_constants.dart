/// Global configuration constants for Niyukti.
///
/// Fork maintainers only need to update [githubOwner], [githubRepo], and
/// [githubBranch] to point the app at their own repository and releases.
class AppConstants {
  AppConstants._();

  static const String appName = 'Niyukti';
  static const String packageId = 'com.niyukti.app';
  static const String appTagline = 'Independent, ad-free govt job & exam alerts';

  // Fork-friendly GitHub repository coordinates.
  static const String githubOwner = 'kumarsujita6';
  static const String githubRepo = 'niyukti';
  static const String githubBranch = 'main';

  static String get noticesRawUrl =>
      'https://raw.githubusercontent.com/$githubOwner/$githubRepo/$githubBranch/data/notices.json';

  static String get statusRawUrl =>
      'https://raw.githubusercontent.com/$githubOwner/$githubRepo/$githubBranch/data/status.json';

  static String get noticesCdnUrl =>
      'https://cdn.jsdelivr.net/gh/$githubOwner/$githubRepo@$githubBranch/data/notices.json';

  static String get statusCdnUrl =>
      'https://cdn.jsdelivr.net/gh/$githubOwner/$githubRepo@$githubBranch/data/status.json';

  static String get latestReleaseApiUrl =>
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';

  static String get githubRepoUrl =>
      'https://github.com/$githubOwner/$githubRepo';

  static String get releasesPageUrl =>
      'https://github.com/$githubOwner/$githubRepo/releases';

  static const Duration networkTimeout = Duration(seconds: 12);
  static const Duration updateCheckCooldown = Duration(hours: 12);

  static const String notificationChannelId = 'niyukti_notices';

  static const String governmentDisclaimer =
      'Niyukti is an independent, open-source aggregator and is not affiliated '
      'with, endorsed by, or connected to any central or state government body, '
      'recruitment commission, or ministry. All notices link directly to '
      'official .gov.in portals and PDFs — always verify details on the '
      'official website before applying.';
}
