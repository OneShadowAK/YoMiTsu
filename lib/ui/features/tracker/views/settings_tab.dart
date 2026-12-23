import 'dart:io';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/github_config.dart';
import '../../../../data/services/ad_block_service.dart';
import '../../../../data/services/app_update_service.dart';
import '../../../../data/services/system_bridge.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../core/app_theme.dart';
import '../../splash/yomitsu_launch_screen.dart';
import '../view_models/tracker_view_model.dart';
import 'onboarding_dialog.dart';
import 'whats_new_dialog.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  static const List<({int minutes, String label})> _intervals = [
    (minutes: 10, label: '10m'),
    (minutes: 15, label: '15m'),
    (minutes: 30, label: '30m'),
    (minutes: 60, label: '1h'),
    (minutes: 180, label: '3h'),
  ];

  String _hourLabel(int hour) => '${hour.toString().padLeft(2, '0')}:00';

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _exportBackup(BuildContext context) async {
    try {
      final result = await viewModel.exportBackupToFile();
      await Clipboard.setData(ClipboardData(text: result.json));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Exported full backup (Library + History + Pinned Sources) to:\n${result.filePath}\n(JSON also copied to clipboard)',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (exc) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Export failed: $exc'),
          backgroundColor: AppTheme.errorRose,
        ),
      );
    }
  }

  Future<void> _importBackup(BuildContext context) async {
    final jsonCtrl = TextEditingController();
    final pathCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import Backup (.json)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste backup JSON or enter the path to a .json backup file. Series, history, and pinned sources merge safely without duplicates.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pathCtrl,
                decoration: const InputDecoration(
                  labelText: 'File path (optional)',
                  hintText: '/home/user/Downloads/backup.json',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: jsonCtrl,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Or paste JSON contents',
                  hintText: '{"series": [...], "reading_history": [...]}',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Import & Merge'),
          ),
        ],
      ),
    );

    final filePath = pathCtrl.text.trim();
    var rawJson = jsonCtrl.text.trim();
    pathCtrl.dispose();
    jsonCtrl.dispose();
    if (confirmed != true) return;

    try {
      if (filePath.isNotEmpty) {
        rawJson = await File(filePath).readAsString();
      }
      if (rawJson.isEmpty) {
        throw const FormatException('Provide a file path or paste backup JSON.');
      }
      final summary = await viewModel.importBackupFromJson(rawJson);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported ${summary.importedCount} series (${summary.skippedCount} skipped).',
          ),
        ),
      );
    } catch (exc) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Import failed: $exc'),
          backgroundColor: AppTheme.errorRose,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = viewModel;
    final settings = vm.settings;
    final theme = Theme.of(context);
    final dl = vm.updateDownload;
    final isDesktop = Platform.isLinux || Platform.isWindows || Platform.isMacOS;
    final lastCheck = settings.lastGlobalCheckAt != null
        ? DateTime.tryParse(settings.lastGlobalCheckAt!)?.toLocal()
        : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. App Updates & Changelog
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('App Updates & Changelog', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  'Installed version: v${vm.appVersion}',
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-Check Updates on Launch'),
                  subtitle: Text(
                    'Checks ${GitHubConfig.owner}/${GitHubConfig.repo} every 6 hours.',
                  ),
                  value: settings.autoCheckUpdatesOnLaunch,
                  onChanged: (v) => vm.updateReaderAndUpdaterSettings(
                    autoCheckUpdatesOnLaunch: v,
                  ),
                ),
                if (dl.state == UpdateDownloadState.downloading) ...[
                  LinearProgressIndicator(value: dl.totalBytes > 0 ? dl.fraction : null),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Downloading update... ${dl.percentLabel} (${dl.sizeLabel})',
                        ),
                      ),
                      TextButton(
                        onPressed: vm.cancelUpdateDownload,
                        child: const Text('Cancel'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: vm.isCheckingUpdate
                          ? null
                          : () async {
                              final res = await vm.checkForAppUpdate(force: true);
                              if (!context.mounted) return;
                              final String msg;
                              if (res.error != null) {
                                msg = res.error!;
                              } else if (res.info != null &&
                                  res.info!.updateAvailable) {
                                await vm.startUpdateDownload();
                                return;
                              } else {
                                msg = 'You are up to date (v${vm.appVersion}).';
                              }
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(msg)),
                              );
                            },
                      icon: vm.isCheckingUpdate
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.system_update_alt),
                      label: Text(
                        vm.isCheckingUpdate ? 'Checking…' : 'Check for Updates',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        showDialog<void>(
                          context: context,
                          builder: (_) => WhatsNewDialog(
                            currentVersion: vm.appVersion,
                            loadHistory: vm.loadChangelogHistory,
                            isPostUpdateHighlight: false,
                          ),
                        );
                      },
                      icon: const Icon(Icons.article_outlined, size: 16),
                      label: const Text('View Changelog'),
                    ),
                    if (dl.state == UpdateDownloadState.readyToInstall)
                      FilledButton.icon(
                        onPressed: () => vm.installDownloadedUpdate(),
                        icon: const Icon(Icons.restart_alt),
                        label: const Text('Install & Restart Now'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Reader & Player Settings
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Reader & Player Settings', style: theme.textTheme.titleMedium),
                const SizedBox(height: 10),
                Text('Default Novel Theme', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: const [
                    ('midnight', 'Midnight'),
                    ('amoled', 'AMOLED'),
                    ('sepia', 'Sepia'),
                    ('light', 'Light'),
                  ].map((pair) {
                    return ChoiceChip(
                      label: Text(pair.$2),
                      selected: settings.defaultNovelTheme == pair.$1,
                      onSelected: (_) => vm.updateReaderAndUpdaterSettings(
                        defaultNovelTheme: pair.$1,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text('Default Font Size'),
                    Expanded(
                      child: Slider(
                        min: 14,
                        max: 28,
                        divisions: 14,
                        value: settings.defaultNovelFontSize.clamp(14.0, 28.0),
                        label: '${settings.defaultNovelFontSize.round()}px',
                        onChanged: (v) => vm.updateReaderAndUpdaterSettings(
                          defaultNovelFontSize: v,
                        ),
                      ),
                    ),
                    Text('${settings.defaultNovelFontSize.round()}px'),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-Translate Chinese Novels (Qidian)'),
                  subtitle: const Text(
                    'Automatically translates CJK titles, synopses & chapters to English and caches them in SQLite.',
                  ),
                  value: settings.autoTranslateChinese,
                  onChanged: (v) => vm.updateReaderAndUpdaterSettings(
                    autoTranslateChinese: v,
                  ),
                ),
                const SizedBox(height: 6),
                Text('Default Comic Reading Mode', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'webtoon',
                      icon: Icon(Icons.view_day_outlined),
                      label: Text('Webtoon Vertical'),
                    ),
                    ButtonSegment(
                      value: 'paged',
                      icon: Icon(Icons.menu_book_outlined),
                      label: Text('Paged'),
                    ),
                  ],
                  selected: {settings.defaultComicMode},
                  onSelectionChanged: (sel) => vm.updateReaderAndUpdaterSettings(
                    defaultComicMode: sel.first,
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-Play Next Episode'),
                  value: settings.autoPlayNextEpisode,
                  onChanged: (v) => vm.updateReaderAndUpdaterSettings(
                    autoPlayNextEpisode: v,
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: AdBlockService.instance.enabledNotifier,
                  builder: (_, adEnabled, _) => SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: Icon(
                      adEnabled ? Icons.shield : Icons.shield_outlined,
                      color: adEnabled ? AppTheme.completedGreen : null,
                    ),
                    title: const Text('Video Ad Blocker (3-Layer Shield)'),
                    subtitle: const Text(
                      'Blocks ad domains, pop-under redirects, click-trap overlays, and anti-adblock modals inside the player.',
                    ),
                    value: adEnabled,
                    onChanged: (v) => AdBlockService.instance.setEnabled(v),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Fast Launch Animation'),
                  subtitle: const Text('Shortens the YoMiTsu entry animation from 2.2s to 0.85s.'),
                  value: settings.fastLaunchAnimation,
                  onChanged: (v) => vm.updateReaderAndUpdaterSettings(
                    fastLaunchAnimation: v,
                  ),
                ),
                const Divider(),
                Text('App Appearance', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                SegmentedButton<AppThemePreference>(
                  segments: const [
                    ButtonSegment(
                      value: AppThemePreference.dark,
                      icon: Icon(Icons.dark_mode_outlined),
                      label: Text('Dark'),
                    ),
                    ButtonSegment(
                      value: AppThemePreference.light,
                      icon: Icon(Icons.light_mode_outlined),
                      label: Text('Light'),
                    ),
                    ButtonSegment(
                      value: AppThemePreference.system,
                      icon: Icon(Icons.brightness_auto_outlined),
                      label: Text('System'),
                    ),
                  ],
                  selected: {settings.themePreference},
                  onSelectionChanged: (sel) => vm.setThemePreference(sel.first),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 3. Tracking & Notifications
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tracking & Notifications', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  isDesktop
                      ? 'Background check interval'
                      : 'Preferred check interval (Android WorkManager minimum is 15m)',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _intervals.map((item) {
                    return ChoiceChip(
                      label: Text(item.label),
                      selected: settings.pollIntervalMinutes == item.minutes,
                      onSelected: (_) => vm.updatePollInterval(item.minutes),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Alert on Initial Baseline'),
                  subtitle: const Text(
                    'When off, the first scraped chapter/episode is recorded quietly.',
                  ),
                  value: settings.notifyOnBaseline,
                  onChanged: vm.setNotifyOnBaseline,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable Quiet Hours'),
                  subtitle: Text(
                    settings.quietHoursEnabled
                        ? 'Silences alerts from ${_hourLabel(settings.quietHoursStartHour)} to ${_hourLabel(settings.quietHoursEndHour)}.'
                        : 'Receive notifications anytime.',
                  ),
                  value: settings.quietHoursEnabled,
                  onChanged: (v) => vm.updateQuietHours(enabled: v),
                ),
                if (settings.quietHoursEnabled) ...[
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: settings.quietHoursStartHour,
                          decoration: const InputDecoration(labelText: 'Start hour'),
                          items: List.generate(
                            24,
                            (h) => DropdownMenuItem(value: h, child: Text(_hourLabel(h))),
                          ),
                          onChanged: (v) {
                            if (v != null) vm.updateQuietHours(startHour: v);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: settings.quietHoursEndHour,
                          decoration: const InputDecoration(labelText: 'End hour'),
                          items: List.generate(
                            24,
                            (h) => DropdownMenuItem(value: h, child: Text(_hourLabel(h))),
                          ),
                          onChanged: (v) {
                            if (v != null) vm.updateQuietHours(endHour: v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () async {
                        try {
                          await vm.sendTestNotification();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Test notification dispatched to OS.'),
                            ),
                          );
                        } catch (exc) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Notification error: $exc')),
                          );
                        }
                      },
                      icon: const Icon(Icons.notifications_active_outlined),
                      label: const Text('Test Notification'),
                    ),
                    if (Platform.isAndroid)
                      FilledButton.tonalIcon(
                        onPressed: SystemBridge.openBatterySettings,
                        icon: const Icon(Icons.bolt),
                        label: const Text('Battery Settings'),
                      ),
                    if (Platform.isAndroid)
                      OutlinedButton.icon(
                        onPressed: SystemBridge.openAppSettings,
                        icon: const Icon(Icons.settings_applications_outlined),
                        label: const Text('App Info'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 4. Storage, Cache & Backup
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Storage, Cache & Backup', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  'SQLite DB (v4): ${_formatBytes(vm.dbSizeBytes)} • Temp/Cache: ${_formatBytes(vm.cacheSizeBytes)}',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Last full check: ${lastCheck != null ? DateFormat('yyyy-MM-dd HH:mm:ss').format(lastCheck) : 'Never'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => _exportBackup(context),
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Export Full Backup (.json)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _importBackup(context),
                      icon: const Icon(Icons.upload_file_outlined),
                      label: const Text('Import Backup (.json)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await vm.clearLocalCache();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Cleared image/reader cache.')),
                        );
                      },
                      icon: const Icon(Icons.cleaning_services_outlined),
                      label: const Text('Clear Image/Reader Cache'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Clear Reading History?'),
                            content: const Text(
                              'This removes all entries from the History tab without affecting your tracked Library.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTheme.errorRose,
                                ),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Clear History'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) {
                          await vm.clearHistory();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Reading history cleared.')),
                          );
                        }
                      },
                      icon: const Icon(Icons.delete_sweep_outlined),
                      label: const Text('Clear History'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText(
                  vm.databasePath ?? 'initializing…',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 5. About & Guide
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('About & Guide', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  'YoMiTsu (ヨミツ) v${vm.appVersion} — Read • Watch • Track\n'
                  'Inspired by Kotatsu-Redo, QuickNovel, and EverythingMoe.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => YoMiTsuLaunchScreen(
                              nextChild: const SizedBox.shrink(),
                              fastMode: settings.fastLaunchAnimation,
                              isReplay: true,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.replay),
                      label: const Text('Replay Entry Animation'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        showDialog<void>(
                          context: context,
                          builder: (_) => OnboardingDialog(
                            onComplete: () => vm.completeOnboarding(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.help_outline),
                      label: const Text('Open How-to-Use Guide'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        launchUrl(
                          Uri.parse(GitHubConfig.repositoryUrl),
                          mode: LaunchMode.externalApplication,
                        );
                      },
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('GitHub Repository'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
