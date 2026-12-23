import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../domain/models/media_type.dart';
import '../../../../domain/models/novel.dart';
import '../../../core/app_theme.dart';
import '../view_models/tracker_view_model.dart';

class NovelsTab extends StatefulWidget {
  const NovelsTab({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<NovelsTab> createState() => _NovelsTabState();
}

class _NovelsTabState extends State<NovelsTab> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _aliasController = TextEditingController();
  final TextEditingController _selectorController = TextEditingController();
  MediaType? _mediaTypeOverride;
  String? _selectedPreset;
  String _urlHint = 'Qidian ID, AsuraScans, MangaDex, AniList, RSS, or any URL';
  bool _showAdvanced = false;
  bool _adding = false;

  static const List<({String label, String hint, MediaType type})> _presets = [
    (
      label: 'Qidian',
      hint: 'https://www.qidian.com/book/1042108416/ or 1042108416',
      type: MediaType.novel,
    ),
    (
      label: 'AsuraScans',
      hint: 'https://asuracomic.net/series/<series-slug>',
      type: MediaType.comic,
    ),
    (
      label: 'MangaDex',
      hint: 'https://mangadex.org/title/<uuid>',
      type: MediaType.comic,
    ),
    (
      label: 'AniList',
      hint: 'https://anilist.co/anime/<id> or /manga/<id>',
      type: MediaType.donghua,
    ),
    (
      label: 'RSS / Blog',
      hint: 'https://www.royalroad.com/fiction/<id> or /feed/',
      type: MediaType.novel,
    ),
    (
      label: 'Any Website',
      hint: 'https://example.com/series/my-story',
      type: MediaType.custom,
    ),
  ];

  @override
  void dispose() {
    _urlController.dispose();
    _aliasController.dispose();
    _selectorController.dispose();
    super.dispose();
  }

  Future<void> _submitAdd() async {
    final urlOrId = _urlController.text.trim();
    if (urlOrId.isEmpty) return;

    setState(() => _adding = true);
    final error = await widget.viewModel.addNovel(
      urlOrId: urlOrId,
      aliasEn: _aliasController.text.trim(),
      mediaTypeOverride: _mediaTypeOverride,
      customSelector: _selectorController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _adding = false);

    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppTheme.errorRose),
      );
      return;
    }
    _urlController.clear();
    _aliasController.clear();
    _selectorController.clear();
    setState(() => _mediaTypeOverride = null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Series added — fetching latest release…')),
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open URL: $url')),
      );
    }
  }

  Future<void> _showEditDialog(Novel novel) async {
    final aliasCtrl = TextEditingController(text: novel.aliasEn);
    final selectorCtrl = TextEditingController(text: novel.customSelector ?? '');
    var selectedType = novel.mediaType;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Edit Series'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${novel.titleCn ?? novel.bookId} (${novel.platformBadge})',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: aliasCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'English Alias',
                    hintText: 'e.g., The Primordial Law',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<MediaType>(
                  initialValue: selectedType,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: MediaType.values
                      .map(
                        (m) => DropdownMenuItem(
                          value: m,
                          child: Text(m.label),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setDialogState(() => selectedType = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: selectorCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Advanced: Custom CSS Selector (optional)',
                    hintText: 'e.g., .chapter-list li:first-child a',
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
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    final alias = aliasCtrl.text.trim();
    final selector = selectorCtrl.text.trim();
    aliasCtrl.dispose();
    selectorCtrl.dispose();
    if (confirmed == true) {
      await widget.viewModel.updateSeries(
        novel.id,
        aliasEn: alias,
        mediaType: selectedType,
        customSelector: selector,
      );
    }
  }

  Future<void> _confirmDelete(Novel novel) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Tracked Series?'),
        content: Text(
          'Remove "${novel.displayName}" (${novel.platformBadge}) and all of its stored release history?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRose),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.viewModel.deleteNovel(novel.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final items = vm.novels;

    return RefreshIndicator(
      onRefresh: vm.checkAllActiveNovels,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Add Series Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Text(
                          'Quick Preset:',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(width: 8),
                        ..._presets.map((preset) {
                          final active = _selectedPreset == preset.label;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(preset.label),
                              selected: active,
                              onSelected: (selected) {
                                setState(() {
                                  if (selected) {
                                    _selectedPreset = preset.label;
                                    _urlHint = preset.hint;
                                    _mediaTypeOverride = preset.type;
                                  } else {
                                    _selectedPreset = null;
                                    _urlHint =
                                        'Qidian ID, AsuraScans, MangaDex, AniList, RSS, or any URL';
                                    _mediaTypeOverride = null;
                                  }
                                });
                              },
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 680;
                      final urlField = TextField(
                        controller: _urlController,
                        decoration: InputDecoration(
                          labelText: 'URL or Qidian Book ID',
                          hintText: _urlHint,
                          prefixIcon: const Icon(Icons.link),
                        ),
                        onSubmitted: (_) => _submitAdd(),
                      );
                      final aliasField = TextField(
                        controller: _aliasController,
                        decoration: const InputDecoration(
                          labelText: 'Custom Alias (optional)',
                          hintText: 'e.g., Lord of the Mysteries',
                          prefixIcon: Icon(Icons.translate),
                        ),
                        onSubmitted: (_) => _submitAdd(),
                      );
                      final addBtn = FilledButton.icon(
                        onPressed: _adding ? null : _submitAdd,
                        icon: _adding
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.add),
                        label: const Text('Add Series'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(134, 48),
                        ),
                      );

                      if (wide) {
                        return Row(
                          children: [
                            Expanded(flex: 3, child: urlField),
                            const SizedBox(width: 12),
                            Expanded(flex: 2, child: aliasField),
                            const SizedBox(width: 12),
                            addBtn,
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          urlField,
                          const SizedBox(height: 10),
                          aliasField,
                          const SizedBox(height: 10),
                          addBtn,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () =>
                          setState(() => _showAdvanced = !_showAdvanced),
                      icon: Icon(
                        _showAdvanced ? Icons.expand_less : Icons.tune,
                        size: 16,
                      ),
                      label: const Text(
                        'Advanced: Category & Custom CSS Selector',
                      ),
                    ),
                  ),
                  if (_showAdvanced) ...[
                    const SizedBox(height: 6),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final wide = constraints.maxWidth >= 600;
                        final selectorField = TextField(
                          controller: _selectorController,
                          decoration: const InputDecoration(
                            labelText: 'Custom CSS Selector (optional)',
                            hintText: 'e.g., .chapter-list li:first-child a',
                            prefixIcon: Icon(Icons.code),
                          ),
                        );
                        final categoryField = DropdownButtonFormField<MediaType?>(
                          initialValue: _mediaTypeOverride,
                          decoration: const InputDecoration(
                            labelText: 'Category Override (auto if blank)',
                            prefixIcon: Icon(Icons.category_outlined),
                          ),
                          items: [
                            const DropdownMenuItem<MediaType?>(
                              value: null,
                              child: Text('Auto-detect'),
                            ),
                            ...MediaType.values.map(
                              (m) => DropdownMenuItem<MediaType?>(
                                value: m,
                                child: Text(m.label),
                              ),
                            ),
                          ],
                          onChanged: (val) =>
                              setState(() => _mediaTypeOverride = val),
                        );
                        if (wide) {
                          return Row(
                            children: [
                              Expanded(flex: 2, child: selectorField),
                              const SizedBox(width: 12),
                              Expanded(child: categoryField),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            selectorField,
                            const SizedBox(height: 10),
                            categoryField,
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Category Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: Text('All (${vm.allNovels.length})'),
                  selected: vm.libraryMediaFilter == null,
                  onSelected: (_) => vm.setLibraryMediaFilter(null),
                ),
                const SizedBox(width: 8),
                ...MediaType.values.map((m) {
                  final count =
                      vm.allNovels.where((n) => n.mediaType == m).length;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text('${m.pluralLabel} ($count)'),
                      selected: vm.libraryMediaFilter == m,
                      onSelected: (_) => vm.setLibraryMediaFilter(
                        vm.libraryMediaFilter == m ? null : m,
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Summary Row
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatPill(
                icon: Icons.play_circle_outline,
                label: '${vm.activeNovelCount} active',
                color: AppTheme.completedGreen,
              ),
              _StatPill(
                icon: Icons.pending_actions,
                label: '${vm.pendingCount} pending',
                color: AppTheme.pendingAmber,
              ),
              if (vm.errorNovelCount > 0)
                _StatPill(
                  icon: Icons.error_outline,
                  label: '${vm.errorNovelCount} error(s)',
                  color: AppTheme.errorRose,
                ),
            ],
          ),
          const SizedBox(height: 14),

          if (items.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Center(
                  child: Text(
                    vm.allNovels.isEmpty
                        ? 'No series tracked yet. Paste a URL or Qidian Book ID above.'
                        : 'No tracked series in this category.',
                  ),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 900 ? 2 : 1;
                const spacing = 14.0;
                final itemWidth = columns == 1
                    ? constraints.maxWidth
                    : (constraints.maxWidth - spacing) / 2;

                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: items.map((novel) {
                    return SizedBox(
                      width: itemWidth,
                      child: _NovelCard(
                        novel: novel,
                        isChecking:
                            vm.isCheckingAll || vm.isNovelChecking(novel.id),
                        onCheck: () async {
                          final outcome = await vm.checkSingleNovel(novel.id);
                          if (!context.mounted || outcome == null) return;
                          final msg = outcome.ok
                              ? (outcome.newRelease != null
                                  ? '${outcome.isBaseline ? 'Baseline saved' : 'New release!'}: ${outcome.newRelease!.chapterTitle}'
                                  : 'Checked OK — no new release.')
                              : 'Check failed (${outcome.errorType?.code}): ${outcome.errorMessage}';
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(msg),
                              backgroundColor:
                                  outcome.ok ? null : AppTheme.errorRose,
                            ),
                          );
                        },
                        onEdit: () => _showEditDialog(novel),
                        onToggleMute: () => vm.toggleMute(novel),
                        onTogglePause: () => vm.togglePause(novel),
                        onDelete: () => _confirmDelete(novel),
                        onOpenUrl: _openUrl,
                      ),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
          ),
        ],
      ),
    );
  }
}

class _NovelCard extends StatelessWidget {
  const _NovelCard({
    required this.novel,
    required this.isChecking,
    required this.onCheck,
    required this.onEdit,
    required this.onToggleMute,
    required this.onTogglePause,
    required this.onDelete,
    required this.onOpenUrl,
  });

  final Novel novel;
  final bool isChecking;
  final VoidCallback onCheck;
  final VoidCallback onEdit;
  final VoidCallback onToggleMute;
  final VoidCallback onTogglePause;
  final VoidCallback onDelete;
  final ValueChanged<String> onOpenUrl;

  String _formatLastChecked(String? iso) {
    if (iso == null) return 'Never checked';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return DateFormat('MMM d, HH:mm').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final Color statusColor;
    final String statusLabel;
    if (novel.isPaused) {
      statusColor = AppTheme.pendingAmber;
      statusLabel = 'Paused';
    } else if (novel.lastStatus == 'rate_limited') {
      statusColor = AppTheme.pendingAmber;
      statusLabel = 'Rate Limited';
    } else if (novel.lastStatus == 'error') {
      statusColor = AppTheme.errorRose;
      statusLabel = 'Error';
    } else if (novel.lastStatus == 'ok') {
      statusColor = AppTheme.completedGreen;
      statusLabel = 'OK';
    } else {
      statusColor = scheme.outline;
      statusLabel = 'Pending';
    }

    final latestTarget = novel.latestChapterUrl ?? novel.pageUrl;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: novel.hasError
              ? AppTheme.errorRose.withValues(alpha: 0.55)
              : theme.cardTheme.shape is RoundedRectangleBorder
                  ? (theme.cardTheme.shape! as RoundedRectangleBorder).side.color
                  : scheme.outlineVariant,
        ),
      ),
      child: Opacity(
        opacity: novel.isPaused ? 0.78 : 1.0,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CoverThumbnail(
                    coverUrl: novel.coverUrl,
                    fallbackText: (novel.titleCn ?? novel.aliasEn).isNotEmpty
                        ? (novel.titleCn ?? novel.aliasEn).characters.first
                        : '★',
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                novel.displayName,
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: statusColor.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                statusLabel,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: statusColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (novel.aliasEn.isNotEmpty &&
                            novel.titleCn != null &&
                            novel.titleCn!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            novel.titleCn!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _MiniBadge(
                              label: novel.mediaType.label,
                              color: scheme.primary,
                            ),
                            _MiniBadge(
                              label: novel.platformBadge,
                              color: scheme.secondary,
                            ),
                            if (novel.notificationsMuted)
                              const _MiniBadge(
                                label: 'Muted',
                                color: AppTheme.pendingAmber,
                              ),
                            if (novel.pendingCount > 0)
                              _MiniBadge(
                                label: '${novel.pendingCount} pending',
                                color: AppTheme.pendingAmber,
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          children: [
                            if (novel.author != null && novel.author!.isNotEmpty)
                              Text(
                                novel.author!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            InkWell(
                              onTap: () => onOpenUrl(novel.pageUrl),
                              child: Text(
                                'Open source ↗',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: novel.latestChapterTitle != null
                    ? () => onOpenUrl(latestTarget)
                    : null,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'LATEST RELEASE',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        novel.latestChapterTitle ?? 'Not checked yet — tap Check Now',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: novel.latestChapterTitle != null
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 10,
                        runSpacing: 2,
                        children: [
                          if (novel.chapterCount != null)
                            Text(
                              '${novel.chapterCount} ${novel.latestCountLabel}',
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          if (novel.sourceUpdatedAt != null)
                            Text(
                              'Updated: ${novel.sourceUpdatedAt}',
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          Text(
                            'Checked: ${_formatLastChecked(novel.lastCheckedAt)}',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              if (novel.hasError) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppTheme.errorRose.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: AppTheme.errorRose.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    '${novel.lastErrorType ?? 'error'}: ${novel.lastError}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.errorRose,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: isChecking ? null : onCheck,
                    icon: isChecking
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh, size: 16),
                    label: Text(isChecking ? 'Checking…' : 'Check Now'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Edit'),
                  ),
                  IconButton(
                    tooltip: novel.notificationsMuted
                        ? 'Unmute notifications'
                        : 'Mute notifications',
                    onPressed: onToggleMute,
                    icon: Icon(
                      novel.notificationsMuted
                          ? Icons.notifications_off_outlined
                          : Icons.notifications_outlined,
                      color: novel.notificationsMuted
                          ? AppTheme.pendingAmber
                          : null,
                    ),
                  ),
                  IconButton(
                    tooltip: novel.isPaused ? 'Resume tracking' : 'Pause tracking',
                    onPressed: onTogglePause,
                    icon: Icon(novel.isPaused ? Icons.play_arrow : Icons.pause),
                  ),
                  IconButton(
                    tooltip: 'Delete series',
                    onPressed: onDelete,
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppTheme.errorRose,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

class _CoverThumbnail extends StatelessWidget {
  const _CoverThumbnail({required this.coverUrl, required this.fallbackText});

  final String? coverUrl;
  final String fallbackText;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: 62,
      height: 84,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: const LinearGradient(
          colors: [Color(0xFFEA580C), Color(0xFFF59E0B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        fallbackText,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    if (coverUrl == null || coverUrl!.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        coverUrl!,
        width: 62,
        height: 84,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : fallback,
      ),
    );
  }
}
