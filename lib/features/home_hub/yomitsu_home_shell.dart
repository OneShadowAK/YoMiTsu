import 'package:material_ui/material_ui.dart';

import '../../core/animations/ambient_background_overlay.dart';
import '../../core/security/security_gatekeeper.dart';
import '../../core/theme/yomitsu_themes.dart';
import '../../ui/features/stats/statistics_wrapped_page.dart';
import '../../ui/features/tracker/view_models/tracker_view_model.dart';
import '../../ui/features/tracker/views/history_tab.dart';
import '../bookmarks/global_bookmarks_page.dart';
import '../creator_cms/creator_cms_dashboard.dart';
import '../downloads/offline_downloads_page.dart';
import '../media_world/media_world_shell.dart';
import '../portal/animated_portal_carousel.dart';
import '../portal/media_world_kind.dart';
import '../portal/whats_new_update_dialog.dart';
import '../yomitsu_tracker/yomitsu_tracker_page.dart';
import 'discussion_hub_tab.dart';
import 'global_settings_v3_page.dart';
import 'ota_sources_service.dart';
import 'wiki_browser_tab.dart';

/// YoMiTsu Home — Default cold-start landing hub with 5 bottom slots
/// (`History`, `Wiki`, `[Animated Circular Portal]`, `Discussion`, `Settings`)
/// and NO `Sources` tab on Home.
class YoMiTsuHomeShell extends StatefulWidget {
  const YoMiTsuHomeShell({
    super.key,
    required this.viewModel,
    required this.activePalette,
    required this.onPaletteChanged,
    required this.amoledEnabled,
    required this.onAmoledChanged,
    this.initialWorld,
    this.showWhatsNewOnMount = false,
  });

  final TrackerViewModel viewModel;
  final YoMiTsuPalette activePalette;
  final ValueChanged<YoMiTsuPalette> onPaletteChanged;
  final bool amoledEnabled;
  final ValueChanged<bool> onAmoledChanged;
  final MediaWorldKind? initialWorld;
  final bool showWhatsNewOnMount;

  @override
  State<YoMiTsuHomeShell> createState() => _YoMiTsuHomeShellState();
}

class _YoMiTsuHomeShellState extends State<YoMiTsuHomeShell> {
  final _searchCtrl = TextEditingController();
  int _tabIndex = 0; // 0=History, 1=Wiki, 2=Discussion, 3=Settings

  @override
  void initState() {
    super.initState();
    SecurityGatekeeper.instance.ensureLoaded();
    CreatorCmsState.instance.refreshUnlockState();
    OtaSourcesService.instance.ensureLoaded();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.showWhatsNewOnMount) {
        WhatsNewUpdateDialog.show(context);
      } else if (widget.initialWorld != null) {
        _enterWorld(widget.initialWorld!);
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _enterWorld(MediaWorldKind world) {
    if (world == MediaWorldKind.yomitsuTracker) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => YoMiTsuTrackerPage(
            onOpenPortal: () {
              Navigator.of(context).pop();
              _openPortal();
            },
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MediaWorldShell(
          world: world,
          viewModel: widget.viewModel,
          onSwitchWorld: (next) {
            Navigator.of(context).pop();
            _enterWorld(next);
          },
          onReturnHome: () => Navigator.of(context).popUntil((r) => r.isFirst),
        ),
      ),
    );
  }

  void _openPortal() {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        pageBuilder: (_, _, _) => AnimatedPortalCarouselPage(
          activeWorld: null,
          onSelectWorld: _enterWorld,
          onReturnHome: () {},
        ),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.viewModel,
        SecurityGatekeeper.instance,
        CreatorCmsState.instance,
      ]),
      builder: (context, _) {
        final gate = SecurityGatekeeper.instance;
        final cmsUnlocked = CreatorCmsState.instance.isUnlocked;

        final body = switch (_tabIndex) {
          0 => HistoryTab(viewModel: widget.viewModel),
          1 => const WikiBrowserTab(),
          2 => const DiscussionHubTab(),
          _ => GlobalSettingsV3Page(
              activePalette: widget.activePalette,
              onPaletteChanged: widget.onPaletteChanged,
              amoledEnabled: widget.amoledEnabled,
              onAmoledChanged: widget.onAmoledChanged,
            ),
        };

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 12,
            title: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    'assets/yomitsu_mascot.png',
                    width: 34,
                    height: 34,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.auto_stories_rounded),
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'YoMiTsu',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        hintText: gate.hide18Content
                            ? 'Global search (18+ hidden)...'
                            : 'Global search...',
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        contentPadding: EdgeInsets.zero,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              Builder(
                builder: (ctx) => IconButton(
                  key: const Key('home_drawer_button'),
                  icon: const Icon(Icons.menu_rounded),
                  tooltip: 'Menu',
                  onPressed: () => Scaffold.of(ctx).openEndDrawer(),
                ),
              ),
            ],
          ),
          endDrawer: Drawer(
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  const ListTile(
                    title: Text(
                      'YoMiTsu (ヨミツ)',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                    ),
                    subtitle: Text('Read • Watch • Track'),
                  ),
                  const Divider(),
                  ListTile(
                    key: const Key('drawer_yomitsu_tracker_item'),
                    leading: const Icon(Icons.track_changes_rounded, color: Color(0xFFE8C068)),
                    title: const Text('YoMiTsu Tracker'),
                    subtitle: const Text('7-platform sync, score & diary'),
                    onTap: () {
                      Navigator.pop(context);
                      _enterWorld(MediaWorldKind.yomitsuTracker);
                    },
                  ),
                  ListTile(
                    key: const Key('drawer_global_bookmarks_item'),
                    leading: const Icon(Icons.bookmarks_rounded),
                    title: const Text('Global Bookmarks'),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              GlobalBookmarksPage(viewModel: widget.viewModel),
                        ),
                      );
                    },
                  ),
                  ListTile(
                    key: const Key('drawer_offline_downloads_item'),
                    leading: const Icon(Icons.download_for_offline_rounded),
                    title: const Text('Offline Downloads'),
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
                  ListTile(
                    leading: const Icon(Icons.auto_graph_rounded),
                    title: const Text('Unified Wrapped Statistics'),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              StatisticsWrappedPage(viewModel: widget.viewModel),
                        ),
                      );
                    },
                  ),
                  SwitchListTile(
                    secondary: const Icon(Icons.policy_rounded),
                    title: const Text('Quick Incognito Mode'),
                    value: gate.quickIncognitoActive,
                    onChanged: gate.setQuickIncognito,
                  ),
                  ListenableBuilder(
                    listenable: AmbientAnimationController.instance,
                    builder: (_, _) {
                      final anim = AmbientAnimationController.instance;
                      return SwitchListTile(
                        secondary: const Icon(Icons.auto_awesome_rounded),
                        title: const Text('Ambient Background FX'),
                        subtitle: Text(anim.preset.label),
                        value: anim.enabled,
                        onChanged: anim.setEnabled,
                      );
                    },
                  ),
                  if (cmsUnlocked) ...[
                    const Divider(),
                    ListTile(
                      key: const Key('drawer_creator_cms_item'),
                      leading: const Icon(
                        Icons.admin_panel_settings_rounded,
                        color: Color(0xFFFFB300),
                      ),
                      title: const Text('Creator CMS Dashboard'),
                      subtitle: const Text('Publish to yomitsu-originals'),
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
                  ],
                ],
              ),
            ),
          ),
          body: body,
          bottomNavigationBar: _HomeBottomBar(
            activeIndex: _tabIndex,
            onSelectTab: (i) => setState(() => _tabIndex = i),
            onOpenPortal: _openPortal,
          ),
        );
      },
    );
  }
}

class _HomeBottomBar extends StatelessWidget {
  const _HomeBottomBar({
    required this.activeIndex,
    required this.onSelectTab,
    required this.onOpenPortal,
  });

  final int activeIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onOpenPortal;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    Widget item(int idx, IconData icon, String label) {
      final selected = idx == activeIndex;
      final color = selected ? accent : Colors.white60;
      return Expanded(
        child: InkWell(
          key: Key('home_tab_${label.toLowerCase()}'),
          onTap: () => onSelectTab(idx),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 22, color: color),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            item(0, Icons.history_rounded, 'History'),
            item(1, Icons.menu_book_rounded, 'Wiki'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: PortalCenterButton(
                size: 50,
                accentColor: accent,
                onTap: onOpenPortal,
              ),
            ),
            item(2, Icons.forum_rounded, 'Discussion'),
            item(3, Icons.settings_rounded, 'Settings'),
          ],
        ),
      ),
    );
  }
}
