import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../data/services/app_update_service.dart';
import '../../../core/formatted_markdown_view.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';
import 'library_tab.dart';
import 'onboarding_dialog.dart';
import 'releases_tab.dart';
import 'settings_tab.dart';
import 'sources_tab.dart';
import 'whats_new_dialog.dart';
import '../../../core/yomitsu_toast.dart';

class TrackerHomePage extends StatefulWidget {
  const TrackerHomePage({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<TrackerHomePage> createState() => _TrackerHomePageState();
}

class _TrackerHomePageState extends State<TrackerHomePage>
    with WidgetsBindingObserver {
  // Primary 5-tab order: History (default!) -> Library -> Sources -> Updates -> Settings
  int _selectedIndex = 0;
  bool _startupPromptsChecked = false;
  bool _startupDialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.viewModel.addListener(_onViewModelChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowStartupDialogs());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.viewModel.checkForAppUpdate(force: true));
      unawaited(widget.viewModel.refreshIfDue());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
            clipBehavior: Clip.antiAlias,
            titlePadding: EdgeInsets.zero,
            title: Container(
              height: 84,
              decoration: const BoxDecoration(
                color: Color(0xFF0E1324),
                image: DecorationImage(
                  image: AssetImage('assets/ui_backgrounds/update_banner_bg.png'),
                  fit: BoxFit.cover,
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
              alignment: Alignment.centerLeft,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00E5FF).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: const Color(0xFF00E5FF).withValues(alpha: 0.6),
                      ),
                    ),
                    child: const Text(
                      'NEW RELEASE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.0,
                        color: Color(0xFF00E5FF),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'YoMiTsu ${info.tagName}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 19,
                    ),
                  ),
                ],
              ),
            ),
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
                  FormattedMarkdownView(markdown: info.releaseNotes),
                  if (isDownloading || isReady || isInstalling || dl.state == UpdateDownloadState.error || dl.state == UpdateDownloadState.cancelled) ...[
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
                          'Downloading update… ${dl.percentLabel} (${dl.sizeLabel})',
                        UpdateDownloadState.cancelled =>
                          'Download cancelled.',
                        UpdateDownloadState.readyToInstall =>
                          'Download complete (100% • ${dl.sizeLabel}). Ready to install & restart.',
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
              if (isDownloading)
                TextButton.icon(
                  onPressed: widget.viewModel.cancelUpdateDownload,
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Cancel'),
                )
              else if (!isInstalling)
                TextButton(
                  onPressed: () {
                    if (!isReady) {
                      widget.viewModel.dismissAvailableUpdate();
                    }
                    Navigator.pop(context);
                  },
                  child: Text(isReady ? 'Later' : 'Dismiss'),
                ),
              if (Platform.isIOS) ...[
                TextButton(
                  onPressed: () {
                    widget.viewModel.dismissAvailableUpdate();
                    Navigator.pop(context);
                  },
                  child: const Text('Later'),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    final uri = Uri.tryParse(info.releasePageUrl);
                    if (uri != null) {
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                    }
                  },
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Get .IPA / SideStore'),
                ),
              ] else if (isReady)
                FilledButton.icon(
                  onPressed: () async {
                    final res = await widget.viewModel.installDownloadedUpdate();
                    if (!context.mounted) return;
                    if (!res.ok) {
                      YoMiTsuToast.show(context, res.error ?? 'Upgrade failed.');
                    }
                  },
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Install & Restart Now'),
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
                        : 'Update Now',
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
    final cleanSummary = stripMarkdown(info.releaseNotes);
    final shortSummary = cleanSummary.length > 90
        ? '${cleanSummary.substring(0, 87)}…'
        : cleanSummary;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF161923),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF2D3348)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF00E5FF).withValues(alpha: 0.16),
                  border: Border.all(
                    color: const Color(0xFF00E5FF).withValues(alpha: 0.45),
                  ),
                ),
                child: const Icon(
                  Icons.system_update_alt,
                  color: Color(0xFF00E5FF),
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isReady
                          ? 'Update ${info.tagName} ready (100% • ${dl.sizeLabel})'
                          : isDownloading
                              ? 'Downloading update... ${dl.percentLabel} (${dl.sizeLabel})'
                              : 'Update ${info.tagName} available (v${info.currentVersion})',
                      style: const TextStyle(
                        color: Color(0xFFF8FAFC),
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    if (!isDownloading && !isReady && shortSummary.isNotEmpty)
                      Text(
                        shortSummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (isDownloading) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: dl.totalBytes > 0 ? dl.fraction : null,
                backgroundColor: Colors.white12,
                color: const Color(0xFF00E5FF),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (isDownloading)
                TextButton(
                  onPressed: vm.cancelUpdateDownload,
                  child: const Text('Cancel'),
                )
              else
                TextButton(
                  onPressed: () => vm.dismissAvailableUpdate(),
                  child: const Text('Dismiss'),
                ),
              TextButton(
                onPressed: () => _showUpdateDialog(info),
                child: const Text('Details'),
              ),
              const SizedBox(width: 4),
              if (isReady)
                FilledButton(
                  onPressed: () => vm.installDownloadedUpdate(),
                  child: const Text('Install & Restart Now'),
                )
              else
                FilledButton(
                  onPressed: isDownloading ? null : () => vm.startUpdateDownload(),
                  child: Text(isDownloading ? dl.percentLabel : 'Update Now'),
                ),
            ],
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
            final isNarrowMobile = constraints.maxWidth < 420;
            final logoSize = isNarrowMobile ? 34.0 : 38.0;

            return Scaffold(
              appBar: AppBar(
                titleSpacing: isNarrowMobile ? 10 : 16,
                title: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: logoSize,
                      height: logoSize,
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
                    SizedBox(width: isNarrowMobile ? 7 : 10),
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                appBarTitle,
                                softWrap: false,
                                maxLines: 1,
                                overflow: TextOverflow.visible,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: isNarrowMobile ? 19 : 21,
                                ),
                              ),
                            ),
                          ),
                          if (!vm.isCheckingAll) ...[
                            SizedBox(width: isNarrowMobile ? 5 : 8),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: isNarrowMobile ? 7 : 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF00E5FF).withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: const Color(0xFF00E5FF).withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                'ヨミツ',
                                style: TextStyle(
                                  color: const Color(0xFF00E5FF),
                                  fontSize: isNarrowMobile ? 10 : 10.5,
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
                  if (updateInfo != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => _showUpdateDialog(updateInfo),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: isNarrowMobile ? 8 : 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF00B4D8), Color(0xFF7C3AED)],
                            ),
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF00E5FF).withValues(alpha: 0.45),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.system_update_alt,
                                size: 14,
                                color: Colors.white,
                              ),
                              if (!isNarrowMobile) ...[
                                const SizedBox(width: 4),
                                Text(
                                  'Update',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Help & Guide',
                    onPressed: _openOnboarding,
                    constraints: isNarrowMobile
                        ? const BoxConstraints.tightFor(width: 32, height: 32)
                        : null,
                    padding: isNarrowMobile ? EdgeInsets.zero : null,
                    icon: Icon(
                      Icons.help_outline,
                      size: isNarrowMobile ? 20 : 22,
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(right: isNarrowMobile ? 8 : 12),
                    child: FilledButton.tonalIcon(
                      style: isNarrowMobile
                          ? FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              minimumSize: const Size(0, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            )
                          : null,
                      onPressed: vm.isCheckingAll
                          ? null
                          : () async {
                              final summary = await vm.checkAllActiveNovels();
                              if (!context.mounted) return;
                              YoMiTsuToast.show(context, 'Checked ${summary.checkedCount} series: '
                                    '${summary.newReleaseCount} updated, ${summary.errorCount} error(s).');
                            },
                      icon: vm.isCheckingAll
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(Icons.sync, size: isNarrowMobile ? 15 : 18),
                      label: Text(
                        'Check All',
                        style: TextStyle(fontSize: isNarrowMobile ? 12 : 14),
                      ),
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
