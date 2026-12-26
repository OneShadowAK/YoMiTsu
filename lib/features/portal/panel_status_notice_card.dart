import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/github_config.dart';
import '../../l10n/app_localizations.dart';
import '../feedback/github_feedback_reporter_page.dart';
import '../feedback/github_issue_reporter_service.dart';

enum YoMiTsuPanelId {
  yomitsuOneNovel(
    id: 'yomitsu_one_novel',
    title: 'YoMiTsu One Novel',
    badge: 'CREATOR ORIGINALS',
    accent: Color(0xFFFFB300),
    icon: Icons.auto_stories_rounded,
    reporterScope: IssuePanelScope.yomitsuOneNovel,
    workingItems: [
      'GitHub-backed catalog synced directly from YoMitsuApp/yomitsu-originals',
      'Built-in Novel Reader with serif/sans fonts, dark themes & seamless scroll',
      'YoMiTsu-TTS voice synthesis (system voices, pitch/rate & auto-advance)',
      'Multi-language translation with custom glossary protection',
    ],
    degradedItems: [
      'Creator CMS publishing requires a Fine-Grained PAT (Contents: Read & Write)',
      'Unpublished draft series remain hidden until committed to catalog.json',
    ],
    notes: [
      'Tap the version badge 7 times in Home → Settings → About to access Creator CMS.',
      'Translation relies on public Google Translate endpoints and may pause briefly offline.',
    ],
  ),
  novel(
    id: 'novel',
    title: 'YoMiTsu Novel',
    badge: '18 LIVE • 4 CF • 29 TOTAL',
    accent: Color(0xFF00E5FF),
    icon: Icons.menu_book_rounded,
    reporterScope: IssuePanelScope.novel,
    workingItems: [
      '18 of 29 novel providers verified live (AllNovel, FreeWebNovel, FanMTL, WTR-Lab & more)',
      'Chunked 15-paragraph CN/JP/KR → EN auto-translation with offline SQLite caching',
      'Qidian background chapter tracker & EPUB export support',
    ],
    degradedItems: [
      '4 sources require interactive verification (Royal Road, ScribbleHub, MeioNovels, SakuraNovel)',
      '7 legacy novel mirrors are currently offline or domain-rotated',
    ],
    notes: [
      'Large 2,000+ chapter TOCs parse off the UI thread using Dart isolates.',
      'If a site blocks automated requests, tap Verify & Unlock Source once to cache session cookies.',
    ],
  ),
  comic(
    id: 'comic',
    title: 'YoMiTsu Comic',
    badge: '61 LIVE • 13 CF • 87 GENERAL',
    accent: Color(0xFF8B5CF6),
    icon: Icons.collections_bookmark_rounded,
    reporterScope: IssuePanelScope.comic,
    workingItems: [
      '61 of 87 General comic sources live + 22 live / 1 slow of 36 18+ sources',
      'Kotatsu-Redo sequential priority preloader with dark placeholders & zero white gaps',
      'Inline non-exiting chapter transition pill & live two-way progress/history sync',
    ],
    degradedItems: [
      '13 General & 9 adult comic sources require Cloudflare / DDoS-Guard verification',
      '13 General & 4 adult mirrors are currently offline or unreachable',
    ],
    notes: [
      'On-image bubble inpainting OCR requires a configured Koharu / MangaTranslator endpoint.',
      '18+ sources are strictly isolated and auto-launch in Incognito when enabled.',
    ],
  ),
  anime(
    id: 'anime',
    title: 'YoMiTsu Anime',
    badge: '3/3 LIVE • 41/51 18+ LIVE',
    accent: Color(0xFFF43F5E),
    icon: Icons.live_tv_rounded,
    reporterScope: IssuePanelScope.anime,
    workingItems: [
      'All 3 General anime catalog providers live (AniList Anime, AnimeCube, AnimeKill)',
      '41 of 51 18+ streaming sources verified live',
      'Brave adblock-rust Shields filter pop-ups, overlays & tracker scripts in playback',
    ],
    degradedItems: [
      '4 adult streaming mirrors require Cloudflare / user verification',
      '6 adult streaming mirrors are currently offline',
    ],
    notes: [
      'AniList entries automatically cross-resolve playable streams via mirror providers.',
      'Server selection lives in the compact player dropdown; external player fallback is available.',
    ],
  ),
  donghua(
    id: 'donghua',
    title: 'YoMiTsu Donghua',
    badge: '13 LIVE • 1 CF • 14 TOTAL',
    accent: Color(0xFFF97316),
    icon: Icons.movie_filter_rounded,
    reporterScope: IssuePanelScope.donghua,
    workingItems: [
      '13 of 14 donghua sources verified live (DonghuaWorld JSON API, DonghuaNation, WowTopix, MyDonghua, AnimeXin, DonghuaStream & more)',
      'Filtered episode extractors exclude social share links and cross-series bleed',
      'Multi-server HLS/embed playback protected by adblock-rust Shields',
    ],
    degradedItems: [
      '1 source remains verification-gated (ChikiAnimation silent/manual Cloudflare check)',
      'Some third-party Dailymotion/embed mirrors enforce regional geo-blocking',
    ],
    notes: [
      'Switch servers in the dropdown if an upstream HLS/embed host buffers or geo-blocks.',
    ],
  ),
  drama(
    id: 'drama',
    title: 'YoMiTsu Drama',
    badge: '13 LIVE • 4 CF • 17 TOTAL',
    accent: Color(0xFF10B981),
    icon: Icons.theaters_rounded,
    reporterScope: IssuePanelScope.drama,
    workingItems: [
      '13 of 17 drama sources live (KissKH API, AsianC, AsianLoad, DramaCool, DramaNice, KissAsia, KissBae, OnlyKDrama, KShow123, MyAsianTV & DramaDex)',
      'Universal Drama URL Inspector — paste any drama series URL in search or tap Inspect',
      'Separated Download pills (4K/1080P/720P/480P • MKV/MP4 • host badges)',
    ],
    degradedItems: [
      '4 sources are verification-gated or mirror-routed (DramaDay, DramaHQ, AsiaLive, GoPlay)',
      'OneTouchTV runs a Flutter Web SPA backed by dynamic API endpoints',
    ],
    notes: [
      'Download links stay strictly separated from stream servers for clean playback.',
    ],
  ),
  tracker(
    id: 'tracker',
    title: 'YoMiTsu Tracker',
    badge: '7 TRACKER PLATFORMS',
    accent: Color(0xFFE8C068),
    icon: Icons.track_changes_rounded,
    reporterScope: IssuePanelScope.tracker,
    workingItems: [
      'All 7 tracker integrations wired (AniList, MAL, Kitsu, Shikimori, ComicK, MangaBaka, Hardcover)',
      'Portal-matching top bar & slide-over hamburger command drawer',
      '1-tap +1 quick progress logging, conflict policy & 2×2 KPI summary cards',
    ],
    degradedItems: [
      'External sync requires your personal OAuth/token login per tracker service',
      'ComicK & MAL public endpoints may rate-limit rapid unauthenticated browsing',
    ],
    notes: [
      'Your local SQLite diary and shelves stay saved offline even when trackers are disconnected.',
    ],
  ),
  wiki(
    id: 'wiki',
    title: 'YoMiTsu Wiki',
    badge: 'CODEX & DOSSIER',
    accent: Color(0xFF8B5CF6),
    icon: Icons.library_books_rounded,
    reporterScope: IssuePanelScope.wiki,
    workingItems: [
      'Categorized multi-wiki grid browser with game-style character dossier cards',
      'Offline bookmarked wiki entries & Community Wiki creator (26 modular pills)',
    ],
    degradedItems: [
      'Fandom / MediaWiki APIs may throttle or truncate thumbnails on heavy queries',
    ],
    notes: [
      'Bookmark any article to keep its dossier text available offline.',
    ],
  ),
  discussion(
    id: 'discussion',
    title: 'Guild Discussion',
    badge: 'DISCORD-STYLE HUB',
    accent: Color(0xFF5865F2),
    icon: Icons.forum_rounded,
    reporterScope: IssuePanelScope.discussion,
    workingItems: [
      'Discord-authentic server rail, collapsible channel drawer & expandable composer tray',
      'Local guild channels, polls, threads, reactions, replies & @Series embeds',
      'Google, Discord OAuth2 & Telegram Bot identity verification persisted securely',
    ],
    degradedItems: [
      'OAuth sign-in requires valid client credentials or local loopback browser redirect',
    ],
    notes: [
      'Use Report Issue in Home → Settings to attach a screenshot and file bugs directly on GitHub.',
    ],
  );

  const YoMiTsuPanelId({
    required this.id,
    required this.title,
    required this.badge,
    required this.accent,
    required this.icon,
    required this.reporterScope,
    required this.workingItems,
    required this.degradedItems,
    required this.notes,
  });

  final String id;
  final String title;
  final String badge;
  final Color accent;
  final IconData icon;
  final IssuePanelScope reporterScope;
  final List<String> workingItems;
  final List<String> degradedItems;
  final List<String> notes;
}

/// Reusable dark celestial illustrated status card shown **once per panel per app version**
/// (`panel_status_seen_${appVersion}_${panelId}`). Can be reopened manually via [PanelStatusInfoPill].
class PanelStatusNoticeCard extends StatelessWidget {
  const PanelStatusNoticeCard({
    super.key,
    required this.panel,
    required this.appVersion,
    required this.onDismiss,
    this.onReportIssue,
  });

  final YoMiTsuPanelId panel;
  final String appVersion;
  final VoidCallback onDismiss;
  final VoidCallback? onReportIssue;

  static const String _fallbackVersion = '3.5.2';

  static String prefsKey(String appVersion, YoMiTsuPanelId panel) =>
      'panel_status_seen_${appVersion}_${panel.id}';

  static Future<String> resolveVersion({String? overrideVersion}) async {
    if (overrideVersion != null && overrideVersion.trim().isNotEmpty) {
      return overrideVersion.trim();
    }
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) return info.version;
    } catch (_) {}
    return _fallbackVersion;
  }

  /// Checks `SharedPreferences` and displays this panel's card only once per install/version.
  static Future<bool> maybeShowOnce(
    BuildContext context,
    YoMiTsuPanelId panel, {
    String? appVersion,
  }) async {
    final version = await resolveVersion(overrideVersion: appVersion);
    final prefs = await SharedPreferences.getInstance();
    final key = prefsKey(version, panel);
    if (prefs.getBool(key) == true) return false;
    if (!context.mounted) return false;
    await prefs.setBool(key, true);
    if (!context.mounted) return false;
    await show(context, panel, appVersion: version);
    return true;
  }

  /// Force-opens the panel status notice card (used by the manual `(i)` pill).
  static Future<void> show(
    BuildContext context,
    YoMiTsuPanelId panel, {
    String? appVersion,
  }) async {
    final version = await resolveVersion(overrideVersion: appVersion);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 680),
          child: PanelStatusNoticeCard(
            panel: panel,
            appVersion: version,
            onDismiss: () => Navigator.of(dialogCtx).pop(),
            onReportIssue: () {
              Navigator.of(dialogCtx).pop();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => GitHubFeedbackReporterPage(
                    initialPanel: panel.reporterScope,
                    initialType: IssueReportType.brokenSource,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required Color color,
    required List<String> items,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xCC0D111C),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.34)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...items.map(
            (text) => Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      text,
                      style: const TextStyle(
                        color: Color(0xFFE2E8F0),
                        fontSize: 12.2,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF0C101A),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: panel.accent.withValues(alpha: 0.6), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: panel.accent.withValues(alpha: 0.24),
            blurRadius: 28,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/images/panel_status_celestial_bg.png',
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    panel.accent.withValues(alpha: 0.16),
                    const Color(0xB80B0E17),
                    const Color(0xEB0A0D15),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: panel.accent.withValues(alpha: 0.22),
                        border: Border.all(color: panel.accent.withValues(alpha: 0.65)),
                      ),
                      child: Icon(panel.icon, color: panel.accent, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: panel.accent.withValues(alpha: 0.18),
                              border: Border.all(color: panel.accent.withValues(alpha: 0.5)),
                            ),
                            child: Text(
                              'v$appVersion • ${panel.badge}',
                              style: TextStyle(
                                fontSize: 9.8,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                                color: panel.accent,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${panel.title} Status',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _section(
                          title: 'WORKING & VERIFIED',
                          icon: Icons.check_circle_rounded,
                          color: const Color(0xFF10B981),
                          items: panel.workingItems,
                        ),
                        _section(
                          title: 'DEGRADED / VERIFICATION-GATED',
                          icon: Icons.warning_amber_rounded,
                          color: const Color(0xFFF59E0B),
                          items: panel.degradedItems,
                        ),
                        _section(
                          title: 'LIMITATIONS & TIPS',
                          icon: Icons.info_outline_rounded,
                          color: const Color(0xFF38BDF8),
                          items: panel.notes,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (onReportIssue != null)
                      TextButton.icon(
                        onPressed: onReportIssue,
                        icon: const Icon(Icons.bug_report_outlined, size: 16, color: Color(0xFFF87171)),
                        label: Text(
                          AppLocalizations.of(context)?.actionReportIssue ?? 'Report Issue',
                          style: const TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w700, fontSize: 12),
                        ),
                      ),
                    IconButton(
                      tooltip: 'YoMiTsu Community (Telegram)',
                      icon: const Icon(Icons.telegram_rounded, size: 20, color: Color(0xFF2AABEE)),
                      onPressed: () => launchUrl(
                        Uri.parse(GitHubConfig.telegramCommunityUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      key: Key('panel_status_got_it_${panel.id}'),
                      style: FilledButton.styleFrom(
                        backgroundColor: panel.accent,
                        foregroundColor: const Color(0xFF0A0D14),
                        padding: const EdgeInsetsDirectional.symmetric(horizontal: 18, vertical: 10),
                      ),
                      onPressed: onDismiss,
                      icon: const Icon(Icons.done_rounded, size: 18),
                      label: Text(
                        AppLocalizations.of(context)?.actionGotIt ?? 'Got It',
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Subtle `(i)` pill rendered in panel headers so users can manually reopen the status card.
class PanelStatusInfoPill extends StatelessWidget {
  const PanelStatusInfoPill({super.key, required this.panel});

  final YoMiTsuPanelId panel;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: Key('panel_status_info_${panel.id}'),
      tooltip: '${panel.title} status & limitations',
      iconSize: 19,
      visualDensity: VisualDensity.compact,
      icon: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: panel.accent.withValues(alpha: 0.14),
          border: Border.all(color: panel.accent.withValues(alpha: 0.5)),
        ),
        child: Icon(Icons.info_outline_rounded, size: 14, color: panel.accent),
      ),
      onPressed: () => PanelStatusNoticeCard.show(context, panel),
    );
  }
}
