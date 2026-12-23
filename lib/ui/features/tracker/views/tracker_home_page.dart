import 'package:material_ui/material_ui.dart';

import '../../../../data/services/app_update_service.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';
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
  // Primary 5-tab order: History -> Library -> Sources -> Updates -> Settings
  int _selectedIndex = 1; // Default to Library if History is empty on first open, History is tab 0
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
      barrierDismissible: false,
      builder: (context) => ListenableBuilder(
        listenable: widget.viewModel,
        builder: (context, _) {
          final dl = widget.viewModel.updateDownload;
          final isDownloading = dl.state == UpdateDownloadState.downloading;
          final isReady = dl.state == UpdateDownloadState.readyToInstall;
          final isInstalling = dl.state == UpdateDownloadState.installing;

          return AlertDialog(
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
                  if (isDownloading || isReady || isInstalling || dl.state == UpdateDownloadState.error) ...[
                    const SizedBox(height: 16),
                    LinearProgressIndicator(
                      value: isDownloading && dl.totalBytes > 0
                          ? dl.fraction
                          : (isReady || isInstalling ? 1.0 : null),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      switch (dl.state) {
                        UpdateDownloadState.downloading =>
                          'Downloading… ${dl.percentLabel} (${dl.sizeLabel})',
                        UpdateDownloadState.readyToInstall =>
                          'Download complete (100% • ${dl.sizeLabel}). Ready to upgrade & restart.',
                        UpdateDownloadState.installing =>
                          'Installing update & restarting app…',
                        UpdateDownloadState.error =>
                          dl.errorMessage ?? 'Update download failed.',
                        UpdateDownloadState.idle => '',
                      },
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              if (!isDownloading && !isInstalling)
                TextButton(
                  onPressed: () {
                    if (!isReady) {
                      widget.viewModel.dismissAvailableUpdate();
                    }
                    Navigator.pop(context);
                  },
                  child: Text(isReady ? 'Later' : 'Dismiss'),
                ),
              if (isReady)
                FilledButton.icon(
                  onPressed: () async {
                    final res = await widget.viewModel.installDownloadedUpdate();
                    if (!context.mounted) return;
                    if (!res.ok) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(res.error ?? 'Upgrade failed.')),
                      );
                    }
                  },
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Upgrade & Restart Now'),
                )
              else
                FilledButton.icon(
                  onPressed: isDownloading || isInstalling
                      ? null
                      : () => widget.viewModel.startUpdateDownload(),
                  icon: const Icon(Icons.download),
                  label: Text(
                    isDownloading
                        ? 'Downloading ${dl.percentLabel}'
                        : 'Download & Upgrade',
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildUpdateBanner(BuildContext context, AppUpdateInfo info) {
    final vm = widget.viewModel;
    final dl = vm.updateDownload;
    final isDownloading = dl.state == UpdateDownloadState.downloading;
    final isReady = dl.state == UpdateDownloadState.readyToInstall;

    return MaterialBanner(
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      leading: const Icon(Icons.system_update_alt),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            isReady
                ? 'Update ${info.tagName} ready (100% • ${dl.sizeLabel})'
                : isDownloading
                    ? 'Downloading ${info.tagName}: ${dl.percentLabel} (${dl.sizeLabel})'
                    : 'New version ${info.tagName} available (installed: v${info.currentVersion}).',
          ),
          if (isDownloading) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(value: dl.totalBytes > 0 ? dl.fraction : null),
          ],
        ],
      ),
      actions: [
        if (!isDownloading)
          TextButton(
            onPressed: () => vm.dismissAvailableUpdate(),
            child: const Text('Dismiss'),
          ),
        TextButton(
          onPressed: () => _showUpdateDialog(info),
          child: const Text('Details'),
        ),
        if (isReady)
          FilledButton(
            onPressed: () => vm.installDownloadedUpdate(),
            child: const Text('Upgrade & Restart Now'),
          )
        else
          FilledButton(
            onPressed: isDownloading ? null : () => vm.startUpdateDownload(),
            child: Text(isDownloading ? dl.percentLabel : 'Download & Upgrade'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final pages = [
          HistoryTab(viewModel: vm),
          LibraryTab(viewModel: vm),
          SourcesTab(viewModel: vm),
          ReleasesTab(viewModel: vm),
          SettingsTab(viewModel: vm),
        ];

        final appBarTitle = vm.isCheckingAll
            ? (vm.currentCheckingLabel != null
                ? 'Checking ${vm.currentCheckingLabel}…'
                : 'Checking all series…')
            : 'YoMiTsu';

        final updateInfo = vm.availableUpdate;
        final bodyColumn = Column(
          children: [
            if (updateInfo != null) _buildUpdateBanner(context, updateInfo),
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
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F111A),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFF00E5FF).withValues(alpha: 0.25),
                        ),
                      ),
                      padding: const EdgeInsets.all(2),
                      child: Image.asset(
                        'assets/yomitsu_mascot.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              appBarTitle,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (!vm.isCheckingAll) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF00E5FF).withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: const Color(0xFF00E5FF).withValues(alpha: 0.45),
                                ),
                              ),
                              child: const Text(
                                'ヨミツ',
                                style: TextStyle(
                                  color: Color(0xFF00E5FF),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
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
                                  icon: Icon(Icons.history_outlined),
                                  selectedIcon: Icon(Icons.history),
                                  label: Text('History'),
                                ),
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
                          icon: Icon(Icons.history_outlined),
                          selectedIcon: Icon(Icons.history),
                          label: 'History',
                        ),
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
