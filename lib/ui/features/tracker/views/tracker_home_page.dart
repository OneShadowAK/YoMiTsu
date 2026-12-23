import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../data/services/app_update_service.dart';
import '../view_models/tracker_view_model.dart';
import 'library_tab.dart';
import 'onboarding_dialog.dart';
import 'releases_tab.dart';
import 'settings_tab.dart';
import 'sources_tab.dart';
import 'whats_new_dialog.dart';

class TrackerHomePage extends StatefulWidget {
  const TrackerHomePage({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<TrackerHomePage> createState() => _TrackerHomePageState();
}

class _TrackerHomePageState extends State<TrackerHomePage> {
  int _selectedIndex = 0;
  bool _startupPromptsChecked = false;
  bool _startupDialogOpen = false;

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_onViewModelChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowStartupDialogs());
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onViewModelChanged);
    super.dispose();
  }

  void _onViewModelChanged() {
    if (!_startupPromptsChecked && !widget.viewModel.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowStartupDialogs());
    }
  }

  void _maybeShowStartupDialogs() {
    if (_startupPromptsChecked || _startupDialogOpen || !mounted) return;
    if (widget.viewModel.isLoading) return;
    _startupPromptsChecked = true;

    if (!widget.viewModel.settings.onboardingCompleted) {
      _openOnboarding(chainWhatsNewAfter: widget.viewModel.shouldShowWhatsNew);
    } else if (widget.viewModel.shouldShowWhatsNew) {
      _openWhatsNew(isPostUpdateHighlight: true);
    }
  }

  void _openOnboarding({bool chainWhatsNewAfter = false}) {
    _startupDialogOpen = true;
    showDialog<void>(
      context: context,
      builder: (_) => OnboardingDialog(
        onComplete: () => widget.viewModel.completeOnboarding(),
      ),
    ).then((_) {
      _startupDialogOpen = false;
      if (chainWhatsNewAfter && mounted && widget.viewModel.shouldShowWhatsNew) {
        _openWhatsNew(isPostUpdateHighlight: true);
      }
    });
  }

  void _openWhatsNew({required bool isPostUpdateHighlight}) {
    _startupDialogOpen = true;
    showDialog<void>(
      context: context,
      builder: (_) => WhatsNewDialog(
        currentVersion: widget.viewModel.appVersion,
        loadHistory: widget.viewModel.loadChangelogHistory,
        isPostUpdateHighlight: isPostUpdateHighlight,
        onDismiss: isPostUpdateHighlight
            ? () => widget.viewModel.markCurrentVersionSeen()
            : null,
      ),
    ).then((_) {
      _startupDialogOpen = false;
      if (isPostUpdateHighlight) {
        widget.viewModel.markCurrentVersionSeen();
      }
    });
  }

  void _showUpdateDialog(AppUpdateInfo info) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Update Available: ${info.tagName}'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Installed: v${info.currentVersion} → Latest: ${info.tagName}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 12),
              SimpleMarkdownBody(markdown: info.releaseNotes),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              widget.viewModel.dismissAvailableUpdate();
              Navigator.pop(context);
            },
            child: const Text('Dismiss'),
          ),
          FilledButton.icon(
            onPressed: () {
              final uri = Uri.parse(info.downloadUrl);
              launchUrl(uri, mode: LaunchMode.externalApplication);
              Navigator.pop(context);
            },
            icon: const Icon(Icons.download),
            label: const Text('Download Update'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final pages = [
          LibraryTab(viewModel: vm),
          SourcesTab(viewModel: vm),
          ReleasesTab(viewModel: vm),
          SettingsTab(viewModel: vm),
        ];

        final appBarTitle = vm.isCheckingAll
            ? (vm.currentCheckingLabel != null
                ? 'Checking ${vm.currentCheckingLabel}…'
                : 'Checking all series…')
            : 'Universal Release Tracker';

        final updateInfo = vm.availableUpdate;
        final bodyColumn = Column(
          children: [
            if (updateInfo != null)
              MaterialBanner(
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                leading: const Icon(Icons.system_update_alt),
                content: Text(
                  'New version ${updateInfo.tagName} is available (installed: v${updateInfo.currentVersion}).',
                ),
                actions: [
                  TextButton(
                    onPressed: () => vm.dismissAvailableUpdate(),
                    child: const Text('Dismiss'),
                  ),
                  FilledButton(
                    onPressed: () => _showUpdateDialog(updateInfo),
                    child: const Text('View / Download'),
                  ),
                ],
              ),
            Expanded(child: pages[_selectedIndex]),
          ],
        );

        return LayoutBuilder(
          builder: (context, constraints) {
            final useRail = constraints.maxWidth >= 780;

            return Scaffold(
              appBar: AppBar(
                title: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset(
                        'assets/app_icon.png',
                        width: 38,
                        height: 38,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        appBarTitle,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                actions: [
                  IconButton(
                    tooltip: 'Help & Guide',
                    onPressed: _openOnboarding,
                    icon: const Icon(Icons.help_outline),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: FilledButton.tonalIcon(
                      onPressed: vm.isCheckingAll
                          ? null
                          : () async {
                              final summary = await vm.checkAllActiveNovels();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Checked ${summary.checkedCount} series: '
                                    '${summary.newReleaseCount} updated, ${summary.errorCount} error(s).',
                                  ),
                                ),
                              );
                            },
                      icon: vm.isCheckingAll
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.sync, size: 18),
                      label: const Text('Check All'),
                    ),
                  ),
                ],
              ),
              body: vm.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : useRail
                      ? Row(
                          children: [
                            NavigationRail(
                              selectedIndex: _selectedIndex,
                              onDestinationSelected: (idx) =>
                                  setState(() => _selectedIndex = idx),
                              labelType: NavigationRailLabelType.all,
                              destinations: [
                                const NavigationRailDestination(
                                  icon: Icon(Icons.collections_bookmark_outlined),
                                  selectedIcon: Icon(Icons.collections_bookmark),
                                  label: Text('Library'),
                                ),
                                const NavigationRailDestination(
                                  icon: Icon(Icons.explore_outlined),
                                  selectedIcon: Icon(Icons.explore),
                                  label: Text('Sources'),
                                ),
                                NavigationRailDestination(
                                  icon: Badge(
                                    isLabelVisible: vm.pendingCount > 0,
                                    label: Text('${vm.pendingCount}'),
                                    child: const Icon(Icons.new_releases_outlined),
                                  ),
                                  selectedIcon: Badge(
                                    isLabelVisible: vm.pendingCount > 0,
                                    label: Text('${vm.pendingCount}'),
                                    child: const Icon(Icons.new_releases),
                                  ),
                                  label: const Text('Updates'),
                                ),
                                const NavigationRailDestination(
                                  icon: Icon(Icons.settings_outlined),
                                  selectedIcon: Icon(Icons.settings),
                                  label: Text('Settings'),
                                ),
                              ],
                            ),
                            const VerticalDivider(width: 1),
                            Expanded(child: bodyColumn),
                          ],
                        )
                      : bodyColumn,
              bottomNavigationBar: useRail
                  ? null
                  : NavigationBar(
                      selectedIndex: _selectedIndex,
                      onDestinationSelected: (idx) =>
                          setState(() => _selectedIndex = idx),
                      destinations: [
                        const NavigationDestination(
                          icon: Icon(Icons.collections_bookmark_outlined),
                          selectedIcon: Icon(Icons.collections_bookmark),
                          label: 'Library',
                        ),
                        const NavigationDestination(
                          icon: Icon(Icons.explore_outlined),
                          selectedIcon: Icon(Icons.explore),
                          label: 'Sources',
                        ),
                        NavigationDestination(
                          icon: Badge(
                            isLabelVisible: vm.pendingCount > 0,
                            label: Text('${vm.pendingCount}'),
                            child: const Icon(Icons.new_releases_outlined),
                          ),
                          selectedIcon: Badge(
                            isLabelVisible: vm.pendingCount > 0,
                            label: Text('${vm.pendingCount}'),
                            child: const Icon(Icons.new_releases),
                          ),
                          label: 'Updates',
                        ),
                        const NavigationDestination(
                          icon: Icon(Icons.settings_outlined),
                          selectedIcon: Icon(Icons.settings),
                          label: 'Settings',
                        ),
                      ],
                    ),
            );
          },
        );
      },
    );
  }
}
