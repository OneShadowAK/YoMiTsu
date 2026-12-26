import 'package:material_ui/material_ui.dart';

import '../../core/l10n/locale_controller.dart';
import '../../core/security/security_gatekeeper.dart';
import '../../core/theme/yomitsu_themes.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/features/tracker/view_models/tracker_view_model.dart';
import '../../ui/features/tracker/views/history_tab.dart';
import '../creator_cms/creator_cms_dashboard.dart';
import '../media_world/media_world_shell.dart';
import '../portal/animated_portal_carousel.dart';
import '../portal/media_world_kind.dart';
import '../portal/panel_status_notice_card.dart';
import '../portal/rpg_command_drawer.dart';
import '../portal/whats_new_update_dialog.dart';
import '../updates/app_update_controller.dart';
import '../updates/updates_page.dart';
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

class _YoMiTsuHomeShellState extends State<YoMiTsuHomeShell>
    with WidgetsBindingObserver {
  final _searchCtrl = TextEditingController();
  int _tabIndex = 0; // 0=History, 1=Wiki, 2=Updates, 3=Settings

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
      AppUpdateController.instance.checkAndAutoPrompt(context);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      AppUpdateController.instance.checkAndAutoPrompt(context);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
        final l10n = AppLocalizations.of(context);
        final loc = LocaleController.instance;

        final body = switch (_tabIndex) {
          0 => HistoryTab(viewModel: widget.viewModel),
          1 => const WikiBrowserTab(),
          2 => UpdatesPage(viewModel: widget.viewModel),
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
                            : loc.resolve('searchHint', l10n?.searchHint ?? 'Global search...'),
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
              const HeaderUpdateButton(),
              IconButton(
                key: const Key('home_open_discussion_panel_btn'),
                tooltip: 'YoMiTsu Discussion',
                icon: const Icon(Icons.forum_outlined, size: 21),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const YoMiTsuDiscussionPanelPage(),
                  ),
                ),
              ),
              if (_tabIndex == 1)
                const PanelStatusInfoPill(panel: YoMiTsuPanelId.wiki),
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
          endDrawer: RpgCommandDrawer(
            activeWorld: null,
            viewModel: widget.viewModel,
            trackedCount: widget.viewModel.novels.length,
            onSelectWorld: _enterWorld,
            onReturnHome: () => setState(() => _tabIndex = 0),
            onOpenHistory: () => setState(() => _tabIndex = 0),
            onOpenSettings: () => setState(() => _tabIndex = 3),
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
    final l10n = AppLocalizations.of(context);
    final loc = LocaleController.instance;
    Widget item(int idx, IconData icon, String label, String semanticKey) {
      final selected = idx == activeIndex;
      final color = selected ? accent : Colors.white60;
      return Expanded(
        child: InkWell(
          key: Key('home_tab_$semanticKey'),
          onTap: () => onSelectTab(idx),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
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
            item(0, Icons.history_rounded, loc.resolve('navHistory', l10n?.navHistory ?? 'History'), 'history'),
            item(1, Icons.menu_book_rounded, loc.resolve('navWiki', l10n?.navWiki ?? 'Wiki'), 'wiki'),
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 4),
              child: PortalCenterButton(
                size: 50,
                accentColor: accent,
                onTap: onOpenPortal,
              ),
            ),
            item(2, Icons.new_releases_rounded, loc.resolve('navFeed', l10n?.navFeed ?? 'Updates'), 'updates'),
            item(3, Icons.settings_rounded, loc.resolve('navSettings', l10n?.navSettings ?? 'Settings'), 'settings'),
          ],
        ),
      ),
    );
  }
}
