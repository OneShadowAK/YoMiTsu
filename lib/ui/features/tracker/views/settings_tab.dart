import 'dart:io';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/github_config.dart';
import '../../../../data/services/system_bridge.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../core/app_theme.dart';
import '../view_models/tracker_view_model.dart';
import 'whats_new_dialog.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  static const List<int> _intervals = [5, 10, 15, 30, 60];

  String _hourLabel(int hour) => '${hour.toString().padLeft(2, '0')}:00';

  Future<void> _exportBackup(BuildContext context) async {
    try {
      final result = await viewModel.exportBackupToFile();
      await Clipboard.setData(ClipboardData(text: result.json));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Exported backup to:\n${result.filePath}\n(JSON also copied to clipboard)',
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
        title: const Text('Import Tracked List (.json)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste backup JSON below or enter the full path to a .json backup file. Duplicates are skipped automatically.',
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
                  hintText: '{"series": [...]}',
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
            'Imported ${summary.importedCount} series (${summary.skippedCount} skipped as duplicates/invalid).',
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
    final isDesktop = Platform.isLinux || Platform.isWindows || Platform.isMacOS;
    final lastCheck = settings.lastGlobalCheckAt != null
        ? DateTime.tryParse(settings.lastGlobalCheckAt!)?.toLocal()
        : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Appearance
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Appearance', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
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

        // Notifications & Quiet Hours
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Notifications & Quiet Hours',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Notify on initial baseline check'),
                  subtitle: const Text(
                    'When off, the first release stored for a new series is saved quietly as Baseline.',
                  ),
                  value: settings.notifyOnBaseline,
                  onChanged: vm.setNotifyOnBaseline,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable Quiet Hours'),
                  subtitle: Text(
                    settings.quietHoursEnabled
                        ? 'Silences alerts from ${_hourLabel(settings.quietHoursStartHour)} to ${_hourLabel(settings.quietHoursEndHour)} (local time).'
                        : 'Receive notifications anytime.',
                  ),
                  value: settings.quietHoursEnabled,
                  onChanged: (v) => vm.updateQuietHours(enabled: v),
                ),
                if (settings.quietHoursEnabled) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: settings.quietHoursStartHour,
                          decoration: const InputDecoration(labelText: 'Start hour'),
                          items: List.generate(
                            24,
                            (h) => DropdownMenuItem(
                              value: h,
                              child: Text(_hourLabel(h)),
                            ),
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
                            (h) => DropdownMenuItem(
                              value: h,
                              child: Text(_hourLabel(h)),
                            ),
                          ),
                          onChanged: (v) {
                            if (v != null) vm.updateQuietHours(endHour: v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                const Divider(),
                const SizedBox(height: 6),
                Text(
                  isDesktop
                      ? 'Desktop auto-check interval'
                      : 'Android background check schedule',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                if (isDesktop) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _intervals.map((minutes) {
                      final selected = settings.pollIntervalMinutes == minutes;
                      return ChoiceChip(
                        label: Text('$minutes min'),
                        selected: selected,
                        onSelected: (_) => vm.updatePollInterval(minutes),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Closing the window minimizes to the system tray so polling stays active. Use "Quit" in the tray menu to exit.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ] else
                  Text(
                    'WorkManager runs every 15 minutes when connected, even when the app is closed or swiped away.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 14),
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
              ],
            ),
          ),
        ),

        // Android Battery Optimization Tip
        if (Platform.isAndroid) ...[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.battery_saver_outlined,
                        color: AppTheme.pendingAmber,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Battery Optimization Tip',
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'To avoid delayed background notifications from Android Doze, set this app to "Unrestricted" under Battery settings.',
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: SystemBridge.openBatterySettings,
                        icon: const Icon(Icons.bolt),
                        label: const Text('Battery Settings'),
                      ),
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
        ],

        const SizedBox(height: 14),

        // Backup & Restore
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Backup & Share List', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  'Export your tracked series to a portable .json file or import and merge a shared list without creating duplicates.',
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
                      label: const Text('Export Tracked List (.json)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _importBackup(context),
                      icon: const Icon(Icons.upload_file_outlined),
                      label: const Text('Import Tracked List (.json)'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // App Updates (GitHub Releases)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('App Updates', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  'Current version: v${vm.appVersion}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Checks ${GitHubConfig.owner}/${GitHubConfig.repo} automatically every 6 hours.',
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
                                msg =
                                    'Update available: ${res.info!.tagName}! Use the banner at the top to download.';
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
                        vm.isCheckingUpdate
                            ? 'Checking…'
                            : 'Check for App Updates',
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
                      label: const Text("What's New / Changelog"),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        final uri = Uri.parse(GitHubConfig.releasesPageUrl);
                        launchUrl(uri, mode: LaunchMode.externalApplication);
                      },
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('GitHub Releases'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Local Storage Info
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Local Storage & Status', style: theme.textTheme.titleMedium),
                const SizedBox(height: 10),
                Text(
                  'Last full check: ${lastCheck != null ? DateFormat('yyyy-MM-dd HH:mm:ss').format(lastCheck) : 'Never'}',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 6),
                SelectableText(
                  'SQLite DB (v3): ${vm.databasePath ?? 'initializing…'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
