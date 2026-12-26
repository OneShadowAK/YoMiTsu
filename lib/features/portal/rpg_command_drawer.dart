import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/security/security_gatekeeper.dart';
import '../../ui/features/stats/statistics_wrapped_page.dart';
import '../../ui/features/tracker/view_models/tracker_view_model.dart';
import '../bookmarks/global_bookmarks_page.dart';
import '../creator_cms/creator_cms_dashboard.dart';
import '../downloads/download_queue_service.dart';
import '../downloads/offline_downloads_page.dart';
import '../home_hub/check_for_updates_page.dart';
import '../home_hub/discussion_hub_tab.dart';
import '../home_hub/ota_sources_service.dart';
import '../home_hub/wiki_browser_tab.dart';
import '../telemetry/live_telemetry_service.dart';
import 'media_world_kind.dart';

/// Full-height **RPG Tactical Command Drawer** replacing the bare 3-item drawer
/// across ALL panels (`One Novel`, `Novel`, `Comic`, `Anime`, `Donghua`, `Drama`,
/// `Tracker`, and `YoMiTsu Home`).
class RpgCommandDrawer extends StatelessWidget {
  const RpgCommandDrawer({
    super.key,
    required this.activeWorld,
    required this.viewModel,
    required this.onSelectWorld,
    required this.onReturnHome,
    this.trackedCount = 0,
    this.onOpenHistory,
    this.onOpenFeed,
    this.onOpenSources,
    this.onOpenSettings,
  });

  final MediaWorldKind? activeWorld;
  final TrackerViewModel viewModel;
  final ValueChanged<MediaWorldKind> onSelectWorld;
  final VoidCallback onReturnHome;
  final int trackedCount;
  final VoidCallback? onOpenHistory;
  final VoidCallback? onOpenFeed;
  final VoidCallback? onOpenSources;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final accent = activeWorld?.accent ?? const Color(0xFF00E5FF);
    final title = activeWorld?.title ?? 'YoMiTsu (ヨミツ)';
    final heroAsset = activeWorld?.portalAssetPath ??
        MediaWorldKind.yomitsuTracker.portalAssetPath;

    return Drawer(
      backgroundColor: const Color(0xFF0C101A),
      child: ListenableBuilder(
        listenable: Listenable.merge([
          SecurityGatekeeper.instance,
          DownloadQueueService.instance,
          LiveTelemetryService.instance,
          CreatorCmsState.instance,
        ]),
        builder: (context, _) {
          final gate = SecurityGatekeeper.instance;
          final offlineCount = DownloadQueueService.instance.completedTasks.length;
          final streak = LiveTelemetryService.instance.currentStreakDays;
          final ota = OtaSourcesService.instance;

          return SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    children: [
                      // 1. Top RPG World Hero Card
                      Container(
                        height: 122,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.65),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.24),
                              blurRadius: 16,
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.asset(
                                heroAsset,
                                fit: BoxFit.cover,
                                alignment: const Alignment(0, -0.5),
                                errorBuilder: (_, _, _) =>
                                    Container(color: const Color(0xFF151C2E)),
                              ),
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0x66080B12),
                                      Color(0xEE080B12),
                                    ],
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          activeWorld?.icon ?? Icons.explore_rounded,
                                          color: accent,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        ),
                                        FilledButton.tonalIcon(
                                          style: FilledButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                          ),
                                          onPressed: () {
                                            Navigator.pop(context);
                                            onReturnHome();
                                          },
                                          icon: const Icon(Icons.home_rounded, size: 14),
                                          label: const Text('Home',
                                              style: TextStyle(fontSize: 11)),
                                        ),
                                      ],
                                    ),
                                    const Spacer(),
                                    Wrap(
                                      spacing: 6,
                                      children: [
                                        _pill('$trackedCount tracked', accent),
                                        _pill('$streak d streak', const Color(0xFFFFB300)),
                                        _pill('${ota.liveCount} live src', const Color(0xFF10B981)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 2. Instant World Switcher Grid (Glowing Glass Tiles)
                      const _DrawerSectionLabel('INSTANT WORLD SWITCHER'),
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 2,
                        mainAxisSpacing: 6,
                        crossAxisSpacing: 6,
                        childAspectRatio: 3.1,
                        children: MediaWorldKind.values.map((w) {
                          final isCurrent = w == activeWorld;
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              Navigator.pop(context);
                              onSelectWorld(w);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                color: isCurrent
                                    ? w.accent.withValues(alpha: 0.24)
                                    : const Color(0xFF141A29),
                                border: Border.all(
                                  color: isCurrent
                                      ? w.accent
                                      : Colors.white.withValues(alpha: 0.08),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(w.icon, size: 16, color: w.accent),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      w.shortLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: isCurrent
                                            ? FontWeight.w900
                                            : FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),

                      // 3. Library & Activity
                      const _DrawerSectionLabel('LIBRARY & ACTIVITY'),
                      _drawerTile(
                        icon: Icons.bookmarks_rounded,
                        color: const Color(0xFFFFB300),
                        title: 'Bookmarks & Favourites',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  GlobalBookmarksPage(viewModel: viewModel),
                            ),
                          );
                        },
                      ),
                      _drawerTile(
                        icon: Icons.download_for_offline_rounded,
                        color: const Color(0xFF38BDF8),
                        title: 'Downloads & Offline Library',
                        badge: offlineCount > 0 ? '$offlineCount' : null,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const OfflineDownloadsPage(),
                            ),
                          );
                        },
                      ),
                      if (onOpenHistory != null)
                        _drawerTile(
                          icon: Icons.history_rounded,
                          color: const Color(0xFFA78BFA),
                          title: 'Reading / Watch History',
                          onTap: () {
                            Navigator.pop(context);
                            onOpenHistory!();
                          },
                        ),
                      if (onOpenFeed != null)
                        _drawerTile(
                          icon: Icons.rss_feed_rounded,
                          color: const Color(0xFF10B981),
                          title: 'Updates Feed',
                          onTap: () {
                            Navigator.pop(context);
                            onOpenFeed!();
                          },
                        ),
                      const SizedBox(height: 10),

                      // 4. World Tools
                      const _DrawerSectionLabel('WORLD TOOLS'),
                      if (onOpenSources != null)
                        _drawerTile(
                          icon: Icons.extension_rounded,
                          color: const Color(0xFFF97316),
                          title: 'Source Extensions & Mirrors',
                          badge: '${ota.liveCount}/${ota.sourceCount}',
                          onTap: () {
                            Navigator.pop(context);
                            onOpenSources!();
                          },
                        ),
                      _drawerTile(
                        icon: Icons.menu_book_rounded,
                        color: const Color(0xFF00E5FF),
                        title: 'Wiki & Lore Dossier',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => Scaffold(
                                appBar: AppBar(title: const Text('Wiki & Lore Dossier')),
                                body: const WikiBrowserTab(),
                              ),
                            ),
                          );
                        },
                      ),
                      _drawerTile(
                        icon: Icons.forum_rounded,
                        color: const Color(0xFFF43F5E),
                        title: 'Community Discussion',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => Scaffold(
                                appBar: AppBar(title: const Text('Community Discussion')),
                                body: const DiscussionHubTab(),
                              ),
                            ),
                          );
                        },
                      ),
                      _drawerTile(
                        icon: Icons.auto_graph_rounded,
                        color: const Color(0xFFE8C068),
                        title: 'Reading Statistics',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  StatisticsWrappedPage(viewModel: viewModel),
                            ),
                          );
                        },
                      ),
                      if (CreatorCmsState.instance.isUnlocked)
                        _drawerTile(
                          icon: Icons.admin_panel_settings_rounded,
                          color: const Color(0xFFFFB300),
                          title: 'Creator CMS Dashboard',
                          onTap: () {
                            Navigator.pop(context);
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => const CreatorCmsDashboard(),
                              ),
                            );
                          },
                        ),
                      const SizedBox(height: 10),

                      // 5. Quick Tactical Toggles
                      const _DrawerSectionLabel('QUICK TACTICAL TOGGLES'),
                      Material(
                        color: const Color(0xFF141A29),
                        borderRadius: BorderRadius.circular(14),
                        child: Column(
                          children: [
                            SwitchListTile(
                              dense: true,
                              secondary: const Icon(Icons.policy_rounded, size: 18),
                              title: const Text('Incognito Mode',
                                  style: TextStyle(fontSize: 12.5)),
                              value: gate.quickIncognitoActive,
                              onChanged: gate.setQuickIncognito,
                            ),
                            SwitchListTile(
                              dense: true,
                              secondary: const Icon(Icons.visibility_off_rounded, size: 18),
                              title: const Text('Hide 18+ Content',
                                  style: TextStyle(fontSize: 12.5)),
                              value: gate.hide18Content,
                              onChanged: gate.setHide18Content,
                            ),
                            _PrefSwitchTile(
                              prefKey: 'v32_auto_translate_global',
                              icon: Icons.translate_rounded,
                              title: 'Auto-Translate Pages/Ch.',
                              defaultValue: false,
                            ),
                            _PrefSwitchTile(
                              prefKey: 'v32_amoled_quick',
                              icon: Icons.contrast_rounded,
                              title: 'AMOLED Black Theme',
                              defaultValue: true,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // 6. Footer Bar
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111624),
                    border: Border(
                      top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                    ),
                  ),
                  child: Row(
                    children: [
                      if (onOpenSettings != null)
                        TextButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            onOpenSettings!();
                          },
                          icon: const Icon(Icons.settings_rounded, size: 16),
                          label: const Text('Panel Settings',
                              style: TextStyle(fontSize: 12)),
                        ),
                      const Spacer(),
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.system_update_rounded, size: 14),
                        label: const Text('v3.5.2',
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w800)),
                        onPressed: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const CheckForUpdatesPage(),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _pill(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: const Color(0xCC0B0F1A),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      );

  Widget _drawerTile({
    required IconData icon,
    required Color color,
    required String title,
    String? badge,
    required VoidCallback onTap,
  }) =>
      ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        contentPadding: const EdgeInsets.symmetric(horizontal: 6),
        leading: Icon(icon, size: 19, color: color),
        title: Text(
          title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        trailing: badge == null
            ? const Icon(Icons.chevron_right_rounded, size: 16, color: Colors.white38)
            : Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
        onTap: onTap,
      );
}

class _DrawerSectionLabel extends StatelessWidget {
  const _DrawerSectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 6),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.0,
            color: Colors.white54,
          ),
        ),
      );
}

class _PrefSwitchTile extends StatefulWidget {
  const _PrefSwitchTile({
    required this.prefKey,
    required this.icon,
    required this.title,
    required this.defaultValue,
  });

  final String prefKey;
  final IconData icon;
  final String title;
  final bool defaultValue;

  @override
  State<_PrefSwitchTile> createState() => _PrefSwitchTileState();
}

class _PrefSwitchTileState extends State<_PrefSwitchTile> {
  bool _val = false;

  @override
  void initState() {
    super.initState();
    _val = widget.defaultValue;
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _val = p.getBool(widget.prefKey) ?? widget.defaultValue);
    });
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
        dense: true,
        secondary: Icon(widget.icon, size: 18),
        title: Text(widget.title, style: const TextStyle(fontSize: 12.5)),
        value: _val,
        onChanged: (v) async {
          setState(() => _val = v);
          final p = await SharedPreferences.getInstance();
          await p.setBool(widget.prefKey, v);
        },
      );
}
