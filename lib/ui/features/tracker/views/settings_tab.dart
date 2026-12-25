import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/config/github_config.dart';
import '../../../../data/services/ad_block_service.dart';
import '../../../../data/services/catalogs/source_registry.dart';
import '../../../../data/services/system_bridge.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../core/app_theme.dart';
import '../../splash/yomitsu_launch_screen.dart';
import '../../stats/statistics_wrapped_page.dart';
import '../view_models/tracker_view_model.dart';
import 'onboarding_dialog.dart';
import 'whats_new_dialog.dart';

/// Kotatsu-style grouped & uncluttered **Settings** screen matching Screenshots #3 & #4.
/// Features a live search icon, clean section headers (`Reading`, `Finding series`,
/// `Your data`, `App`), and dedicated sub-pages for every preference category.
class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  bool _searching = false;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final s = vm.settings;
    final enabledCount = vm.enabledSources.length;
    final totalCount = kBuiltInSources.length;
    final q = _searchCtrl.text.trim().toLowerCase();

    final sections = <({String header, List<_PrefItem> items})>[
      (
        header: 'Reading',
        items: [
          _PrefItem(
            icon: Icons.auto_awesome_outlined,
            title: 'Your ${DateTime.now().year} Reading Wrap',
            subtitle: 'Statistics, streaks, RPG rank & story slides',
            onTap: () => _push(StatisticsWrappedPage(viewModel: vm)),
          ),
          _PrefItem(
            icon: Icons.menu_book_outlined,
            title: 'Reader & player settings',
            subtitle:
                '${s.defaultComicMode == 'webtoon' ? 'Webtoon' : 'Paged'}, auto-next chapter, CN→EN auto-translate',
            onTap: () => _push(_ReaderPlayerSettingsPage(viewModel: vm)),
          ),
          _PrefItem(
            icon: Icons.palette_outlined,
            title: 'Appearance',
            subtitle:
                '${s.themePreference.label} • ${s.accentPreset.label} • ${s.cardStyle.label}',
            onTap: () => _push(_AppearanceSettingsPage(viewModel: vm)),
          ),
        ],
      ),
      (
        header: 'Finding series',
        items: [
          _PrefItem(
            icon: Icons.collections_bookmark_outlined,
            title: 'Sources',
            subtitle: '$enabledCount of $totalCount on (tap to manage)',
            onTap: () => _push(_ManageSourcesPage(viewModel: vm)),
          ),
          _PrefItem(
            icon: Icons.shield_outlined,
            title: 'Content & safety',
            subtitle: s.hideAdultSources
                ? '18+ sources hidden • Video Ad Blocker on'
                : '18+ hubs visible • 3-Layer Video Ad Blocker',
            onTap: () => _push(_ContentSafetyPage(viewModel: vm)),
          ),
          _PrefItem(
            icon: Icons.rss_feed_outlined,
            title: 'New chapters & updates',
            subtitle: 'Check every ${s.pollIntervalMinutes} min • Auto app updates',
            onTap: () => _push(_UpdatesTrackingPage(viewModel: vm)),
          ),
        ],
      ),
      (
        header: 'Your data',
        items: [
          _PrefItem(
            icon: Icons.download_outlined,
            title: 'Downloads and storage',
            subtitle:
                'DB ${_formatBytes(vm.dbSizeBytes)} • Cache ${_formatBytes(vm.cacheSizeBytes)} • EPUB/CBZ',
            onTap: () => _push(_DownloadsStoragePage(viewModel: vm)),
          ),
          _PrefItem(
            icon: Icons.backup_outlined,
            title: 'Backup and restore',
            subtitle: 'Export or merge Library, History & pinned sources (.json)',
            onTap: () => _push(_BackupRestorePage(viewModel: vm)),
          ),
        ],
      ),
      (
        header: 'App',
        items: [
          _PrefItem(
            icon: Icons.notifications_none_outlined,
            title: 'Notifications',
            subtitle: s.quietHoursEnabled
                ? 'Quiet hours ${s.quietHoursStartHour}:00–${s.quietHoursEndHour}:00'
                : 'New chapter alerts, test notification',
            onTap: () => _push(_NotificationsPage(viewModel: vm)),
          ),
          _PrefItem(
            icon: Icons.help_outline,
            title: 'Welcome & App Guide',
            subtitle: 'Replay first-install guide & launch animation',
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => OnboardingDialog(
                onComplete: vm.completeOnboarding,
              ),
            ),
          ),
          _PrefItem(
            icon: Icons.info_outline,
            title: 'About',
            subtitle: 'Version ${vm.appVersion} • Changelog & GitHub',
            onTap: () => _push(_AboutPage(viewModel: vm)),
          ),
        ],
      ),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 6),
          child: Row(
            children: [
              if (_searching)
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Search settings…',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                )
              else
                Expanded(
                  child: Text(
                    'Settings',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
              IconButton(
                tooltip: _searching ? 'Close search' : 'Search settings',
                onPressed: () {
                  setState(() {
                    _searching = !_searching;
                    if (!_searching) _searchCtrl.clear();
                  });
                },
                icon: Icon(_searching ? Icons.close : Icons.search),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 28),
            children: [
              for (final sec in sections) ...[
                Builder(
                  builder: (ctx) {
                    final filtered = sec.items.where((it) {
                      if (q.isEmpty) return true;
                      return it.title.toLowerCase().contains(q) ||
                          it.subtitle.toLowerCase().contains(q);
                    }).toList();
                    if (filtered.isEmpty) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                          child: Text(
                            sec.header,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(ctx).colorScheme.primary,
                            ),
                          ),
                        ),
                        for (final item in filtered)
                          ListTile(
                            leading: Icon(item.icon),
                            title: Text(
                              item.title,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              item.subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            onTap: item.onTap,
                          ),
                        const Divider(height: 12, indent: 16, endIndent: 16),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PrefItem {
  const _PrefItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}

class _AppearanceSettingsPage extends StatelessWidget {
  const _AppearanceSettingsPage({required this.viewModel});
  final TrackerViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Appearance')),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) {
          final s = viewModel.settings;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Theme Mode', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppThemePreference.values.map((m) {
                  return ChoiceChip(
                    label: Text(m.label),
                    selected: s.themePreference == m,
                    onSelected: (_) =>
                        viewModel.updateAppearanceSettings(themePreference: m),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              Text('Accent Color Preset', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: AppAccentPreset.values.map((preset) {
                  final active = s.accentPreset == preset;
                  return ChoiceChip(
                    avatar: CircleAvatar(backgroundColor: Color(preset.argb)),
                    label: Text(preset.label),
                    selected: active,
                    onSelected: (_) =>
                        viewModel.updateAppearanceSettings(accentPreset: preset),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              Text('Card Style', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              SegmentedButton<AppCardStyle>(
                segments: AppCardStyle.values
                    .map((c) => ButtonSegment(value: c, label: Text(c.label)))
                    .toList(),
                selected: {s.cardStyle},
                onSelectionChanged: (sel) =>
                    viewModel.updateAppearanceSettings(cardStyle: sel.first),
              ),
              const SizedBox(height: 20),
              Text(
                'UI Font Scale (${(s.uiFontScale * 100).round()}%)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Slider(
                min: 0.85,
                max: 1.25,
                divisions: 8,
                value: s.uiFontScale.clamp(0.85, 1.25),
                label: '${(s.uiFontScale * 100).round()}%',
                onChanged: (v) =>
                    viewModel.updateAppearanceSettings(uiFontScale: v),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ContentSafetyPage extends StatelessWidget {
  const _ContentSafetyPage({required this.viewModel});
  final TrackerViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Content & safety')),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) {
          final s = viewModel.settings;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: SwitchListTile(
                  secondary: const Icon(Icons.visibility_off_outlined),
                  title: const Text('Hide Adult (18+) Sources'),
                  subtitle: const Text(
                    'Hides both Hentai Reading and Hentai Streaming hubs, updates, and search results.',
                  ),
                  value: s.hideAdultSources,
                  onChanged: (v) =>
                      viewModel.updateAppearanceSettings(hideAdultSources: v),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: ValueListenableBuilder<bool>(
                  valueListenable: AdBlockService.instance.enabledNotifier,
                  builder: (ctx, enabled, _) => SwitchListTile(
                    secondary: Icon(
                      enabled ? Icons.shield : Icons.shield_outlined,
                      color: enabled ? AppTheme.completedGreen : null,
                    ),
                    title: const Text('3-Layer Video Ad Blocker'),
                    subtitle: const Text(
                      'Blocks 140+ ad/pop-under/VAST domains, popups, redirects, and transparent click traps.',
                    ),
                    value: enabled,
                    onChanged: (v) => AdBlockService.instance.setEnabled(v),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ManageSourcesPage extends StatefulWidget {
  const _ManageSourcesPage({required this.viewModel});
  final TrackerViewModel viewModel;

  @override
  State<_ManageSourcesPage> createState() => _ManageSourcesPageState();
}

class _ManageSourcesPageState extends State<_ManageSourcesPage> {
  String _cat = SourceCategories.all;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage sources')),
      body: ListenableBuilder(
        listenable: widget.viewModel,
        builder: (context, _) {
          final vm = widget.viewModel;
          final disabled = vm.disabledSourceIds;
          final hideAdult = vm.settings.hideAdultSources;
          final q = _searchCtrl.text.trim().toLowerCase();

          final tabs = SourceCategories.tabs
              .where((c) => !hideAdult || !SourceCategories.isAdultCategory(c))
              .toList();
          final list = kBuiltInSources.where((s) {
            if (hideAdult && s.isAdult) return false;
            if (_cat != SourceCategories.all && s.category != _cat) return false;
            if (q.isNotEmpty &&
                !s.name.toLowerCase().contains(q) &&
                !s.subtitle.toLowerCase().contains(q)) {
              return false;
            }
            return true;
          }).toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: TextField(
                  controller: _searchCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Search sources',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: tabs.map((t) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(t),
                        selected: _cat == t,
                        onSelected: (_) => setState(() => _cat = t),
                      ),
                    );
                  }).toList(),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (ctx, i) {
                    final src = list[i];
                    final isOn = !disabled.contains(src.id);
                    return SwitchListTile(
                      title: Text(src.name),
                      subtitle: Text('${src.category} • ${src.subtitle}'),
                      value: isOn,
                      onChanged: (_) => vm.toggleSourceEnabled(src.id),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ReaderPlayerSettingsPage extends StatelessWidget {
  const _ReaderPlayerSettingsPage({required this.viewModel});
  final TrackerViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reader & player settings')),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) {
          final s = viewModel.settings;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Seamless next chapter (Comics)'),
                      subtitle: const Text(
                        'Automatically preload and append the next chapter as you scroll.',
                      ),
                      value: s.seamlessComicNextChapter,
                      onChanged: (v) => viewModel.updateAppearanceSettings(
                        seamlessComicNextChapter: v,
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('Auto-Translate Chinese Novels (Qidian)'),
                      value: s.autoTranslateChinese,
                      onChanged: (v) => viewModel.updateReaderAndUpdaterSettings(
                        autoTranslateChinese: v,
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('Auto-Play Next Episode'),
                      value: s.autoPlayNextEpisode,
                      onChanged: (v) => viewModel.updateReaderAndUpdaterSettings(
                        autoPlayNextEpisode: v,
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('Fast Launch Animation'),
                      value: s.fastLaunchAnimation,
                      onChanged: (v) => viewModel.updateReaderAndUpdaterSettings(
                        fastLaunchAnimation: v,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Default Comic Reading Mode',
                          style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(height: 8),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'webtoon', label: Text('Webtoon')),
                          ButtonSegment(value: 'paged', label: Text('Paged')),
                        ],
                        selected: {s.defaultComicMode},
                        onSelectionChanged: (sel) => viewModel
                            .updateReaderAndUpdaterSettings(defaultComicMode: sel.first),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Default Novel Font Size (${s.defaultNovelFontSize.round()} px)',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Slider(
                        min: 14,
                        max: 28,
                        divisions: 14,
                        value: s.defaultNovelFontSize.clamp(14.0, 28.0),
                        onChanged: (v) => viewModel.updateReaderAndUpdaterSettings(
                          defaultNovelFontSize: v,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _UpdatesTrackingPage extends StatelessWidget {
  const _UpdatesTrackingPage({required this.viewModel});
  final TrackerViewModel viewModel;

  static const _intervals = [
    (minutes: 10, label: '10m'),
    (minutes: 15, label: '15m'),
    (minutes: 30, label: '30m'),
    (minutes: 60, label: '1h'),
    (minutes: 180, label: '3h'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New chapters & updates')),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) {
          final s = viewModel.settings;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Background Poll Interval',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: _intervals.map((it) {
                          return ChoiceChip(
                            label: Text(it.label),
                            selected: s.pollIntervalMinutes == it.minutes,
                            onSelected: (_) =>
                                viewModel.updatePollInterval(it.minutes),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Auto-Check App Updates on Launch'),
                      subtitle: const Text(
                        'Checks GitHub Releases immediately on startup & resume.',
                      ),
                      value: s.autoCheckUpdatesOnLaunch,
                      onChanged: (v) => viewModel.updateReaderAndUpdaterSettings(
                        autoCheckUpdatesOnLaunch: v,
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('Alert on First Baseline Scrape'),
                      value: s.notifyOnBaseline,
                      onChanged: viewModel.setNotifyOnBaseline,
                    ),
                  ],
                ),
              ),
              if (Platform.isAndroid) ...[
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.battery_saver_outlined),
                    title: const Text('Android Battery Optimization'),
                    subtitle: const Text(
                      'Set YoMiTsu to Unrestricted so background checks run reliably.',
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: SystemBridge.openBatterySettings,
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _DownloadsStoragePage extends StatelessWidget {
  const _DownloadsStoragePage({required this.viewModel});
  final TrackerViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Downloads and storage')),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.storage_outlined),
                    title: const Text('Local SQLite Database'),
                    subtitle: Text(viewModel.databasePath ?? 'App support directory'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.cleaning_services_outlined),
                    title: const Text('Clear Image & Reader Cache'),
                    onTap: () async {
                      await viewModel.clearLocalCache();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Image & reader cache cleared.')),
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.history_toggle_off),
                    title: const Text('Clear Reading History'),
                    onTap: () async {
                      await viewModel.clearHistory();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('History cleared.')),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackupRestorePage extends StatelessWidget {
  const _BackupRestorePage({required this.viewModel});
  final TrackerViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Backup and restore')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.upload_file_outlined),
                  title: const Text('Export Full Backup (.json)'),
                  subtitle: const Text(
                    'Saves Library, History & pinned sources and copies JSON.',
                  ),
                  onTap: () async {
                    final res = await viewModel.exportBackupToFile();
                    await Clipboard.setData(ClipboardData(text: res.json));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Exported to ${res.filePath}')),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.download_for_offline_outlined),
                  title: const Text('Import Backup (.json)'),
                  subtitle: const Text('Merge a previously exported JSON backup.'),
                  onTap: () async {
                    final ctrl = TextEditingController();
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Import Backup JSON'),
                        content: TextField(
                          controller: ctrl,
                          maxLines: 6,
                          decoration: const InputDecoration(
                            hintText: '{"series": [...]}',
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Import'),
                          ),
                        ],
                      ),
                    );
                    final raw = ctrl.text.trim();
                    ctrl.dispose();
                    if (ok == true && raw.isNotEmpty) {
                      final sum = await viewModel.importBackupFromJson(raw);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Imported ${sum.importedCount}, skipped ${sum.skippedCount}.',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationsPage extends StatelessWidget {
  const _NotificationsPage({required this.viewModel});
  final TrackerViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) {
          final s = viewModel.settings;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Enable Quiet Hours'),
                      subtitle: Text(
                        '${s.quietHoursStartHour.toString().padLeft(2, '0')}:00 – '
                        '${s.quietHoursEndHour.toString().padLeft(2, '0')}:00',
                      ),
                      value: s.quietHoursEnabled,
                      onChanged: (v) => viewModel.updateQuietHours(enabled: v),
                    ),
                    ListTile(
                      leading: const Icon(Icons.notifications_active_outlined),
                      title: const Text('Send Test Notification'),
                      onTap: () async {
                        await viewModel.sendTestNotification();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Test notification sent!')),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AboutPage extends StatelessWidget {
  const _AboutPage({required this.viewModel});
  final TrackerViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About YoMiTsu')),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              height: 112,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                image: const DecorationImage(
                  image: AssetImage('assets/ui_backgrounds/changelog_banner_bg.png'),
                  fit: BoxFit.cover,
                ),
              ),
              child: Row(
                children: [
                  Image.asset('assets/yomitsu_mascot.png', width: 58, height: 58),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'YoMiTsu (ヨミツ)',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          'Version ${viewModel.appVersion} • Read • Watch • Track',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.system_update_alt),
                    title: const Text('Check for App Updates'),
                    onTap: () async {
                      final res = await viewModel.checkForAppUpdate(force: true);
                      if (!context.mounted) return;
                      final msg = res.error ??
                          (res.info?.updateAvailable == true
                              ? 'Update ${res.info!.tagName} available!'
                              : 'You are on the latest version.');
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(msg)),
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.article_outlined),
                    title: const Text('What\'s New / Changelog'),
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => WhatsNewDialog(
                        currentVersion: viewModel.appVersion,
                        loadHistory: viewModel.loadChangelogHistory,
                        isPostUpdateHighlight: false,
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.play_circle_outline),
                    title: const Text('Replay Entry Animation'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => YoMiTsuLaunchScreen(
                          fastMode: false,
                          isReplay: true,
                          nextChild: const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.code),
                    title: const Text('GitHub Repository'),
                    subtitle: const Text(GitHubConfig.repositoryUrl),
                    onTap: () async {
                      final uri = Uri.tryParse(GitHubConfig.repositoryUrl);
                      if (uri != null) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
