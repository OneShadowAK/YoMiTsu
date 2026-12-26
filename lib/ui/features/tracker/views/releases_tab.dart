import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../data/services/system_bridge.dart';
import '../../../../core/widgets/illustrated_pill.dart';
import '../../../../domain/models/chapter_release.dart';
import '../../../../domain/models/media_type.dart';
import '../../../../features/portal/media_world_kind.dart';
import '../../../core/app_theme.dart';
import '../../../core/referer_network_image.dart';
import '../view_models/tracker_view_model.dart';
import 'history_tab.dart';
import '../../../core/yomitsu_toast.dart';

enum UpdatesViewMode {
  cards('Cards', Icons.view_agenda_outlined),
  grid('Grid', Icons.grid_view_outlined),
  compact('Compact', Icons.view_list_outlined);

  const UpdatesViewMode(this.label, this.iconData);
  final String label;
  final IconData iconData;
}

/// Upgraded `Updates` tab featuring `Cards | Grid | Compact` view modes,
/// category filter chips respecting `hideAdultSources`, and a rich detail modal
/// sheet on tap with cover poster, release info, and direct Read/Watch launch.
class ReleasesTab extends StatefulWidget {
  const ReleasesTab({super.key, required this.viewModel, this.worldScope});

  final TrackerViewModel viewModel;
  final MediaWorldKind? worldScope;

  @override
  State<ReleasesTab> createState() => _ReleasesTabState();
}

class _ReleasesTabState extends State<ReleasesTab> {
  final TextEditingController _searchController = TextEditingController();
  UpdatesViewMode _viewMode = UpdatesViewMode.cards;
  static const String _viewPrefKey = 'updates_view_mode_v2';

  @override
  void initState() {
    super.initState();
    _restoreViewMode();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _restoreViewMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_viewPrefKey);
      if (raw != null && mounted) {
        final match = UpdatesViewMode.values.where((v) => v.name == raw);
        if (match.isNotEmpty) setState(() => _viewMode = match.first);
      }
    } catch (_) {}
  }

  Future<void> _setViewMode(UpdatesViewMode mode) async {
    setState(() => _viewMode = mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_viewPrefKey, mode.name);
    } catch (_) {}
  }

  Future<void> _openChapterExternal(ChapterRelease release) async {
    final uri = Uri.tryParse(release.targetUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openInAppReader(ChapterRelease release) async {
    final target = release.targetUrl;
    if (target.isEmpty) return;
    openInBuiltInViewer(
      context: context,
      viewModel: widget.viewModel,
      seriesKey: 'tracked:${release.novelId}',
      sourceId: release.providerType.dbValue,
      mediaType: release.mediaType,
      seriesTitle: release.novelDisplayName,
      coverUrl: release.coverUrl,
      seriesUrl: release.sourceUrl,
      itemTitle: release.bestChapterTitle,
      itemUrl: target,
    );
  }

  Future<void> _shareOrCopy(ChapterRelease release) async {
    final shared = await SystemBridge.shareOrCopyLink(
      url: release.targetUrl,
      title: '${release.novelDisplayName} — ${release.chapterTitle}',
    );
    if (!mounted || shared) return;
    YoMiTsuToast.show(context, 'Release link copied to clipboard.');
  }

  String _formatDate(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return DateFormat('MMM d, HH:mm').format(dt);
  }

  void _showReleaseDetailSheet(ChapterRelease release) {
    final isDone = release.status == ReleaseStatus.completed;
    final chipColor = isDone ? AppTheme.completedGreen : AppTheme.pendingAmber;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 82,
                    height: 118,
                    child: RefererAwareNetworkImage(
                      url: release.coverUrl,
                      title: release.novelDisplayName,
                      mediaType: release.mediaType,
                      sourceUrl: release.sourceUrl,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: chipColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${release.platformBadge} • ${release.status.label}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: chipColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          release.novelDisplayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          release.bestChapterTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Detected ${_formatDate(release.detectedAt)}',
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (release.translatedTitle != null &&
                  release.translatedTitle!.trim().isNotEmpty &&
                  release.translatedTitle!.trim() != release.chapterTitle.trim()) ...[
                const SizedBox(height: 12),
                Text(
                  'Original: ${release.chapterTitle}',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openInAppReader(release);
                      },
                      icon: Icon(
                        release.mediaType == MediaType.donghua ||
                                release.mediaType == MediaType.anime ||
                                release.mediaType == MediaType.drama ||
                                release.mediaType == MediaType.hentaiStreaming
                            ? Icons.play_arrow
                            : Icons.menu_book,
                      ),
                      label: Text(
                        release.mediaType == MediaType.donghua ||
                                release.mediaType == MediaType.anime ||
                                release.mediaType == MediaType.drama ||
                                release.mediaType == MediaType.hentaiStreaming
                            ? 'Watch Now'
                            : 'Read Now',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      await widget.viewModel.toggleReleaseStatus(release);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: Icon(isDone ? Icons.undo : Icons.check_circle_outline),
                    label: Text(isDone ? 'Pending' : 'Complete'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _shareOrCopy(release);
                    },
                    icon: const Icon(Icons.share_outlined, size: 17),
                    label: const Text('Share'),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openChapterExternal(release);
                    },
                    icon: const Icon(Icons.open_in_new, size: 17),
                    label: const Text('Open in Browser'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusFilter = vm.releaseStatusFilter;
    final hideAdult = vm.settings.hideAdultSources;

    final scope = widget.worldScope;
    final visibleTypes = MediaType.values
        .where((m) => !hideAdult || !m.isAdult)
        .where((m) => scope == null || scope.acceptsMediaType(m, includeAdult: !hideAdult))
        .toList();
    final releases = vm.releases
        .where((r) => !hideAdult || !r.mediaType.isAdult)
        .where((r) => scope == null || scope.acceptsMediaType(r.mediaType, includeAdult: !hideAdult))
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: IllustratedSortBar<String>(
                            options: const [
                              IllustratedSortOption(value: 'all', label: 'All'),
                              IllustratedSortOption(value: 'pending', label: 'Pending'),
                              IllustratedSortOption(value: 'completed', label: 'Done'),
                            ],
                            selected: statusFilter == null ? 'all' : statusFilter.dbValue,
                            onChanged: (val) {
                              vm.setReleaseStatusFilter(switch (val) {
                                'pending' => ReleaseStatus.pending,
                                'completed' => ReleaseStatus.completed,
                                _ => null,
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: UpdatesViewMode.values.map((m) {
                            final active = m == _viewMode;
                            return Tooltip(
                              message: m.label,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: () => _setViewMode(m),
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: active ? scheme.primary : Colors.transparent,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Icon(
                                    m.iconData,
                                    size: 16,
                                    color: active
                                        ? scheme.onPrimary
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        IllustratedPill(
                          label: 'All',
                          selected: vm.releaseMediaFilter == null,
                          onTap: () => vm.setReleaseMediaFilter(null),
                        ),
                        const SizedBox(width: 8),
                        ...visibleTypes.map(
                          (m) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: IllustratedPill(
                              label: m.pluralLabel,
                              selected: vm.releaseMediaFilter == m,
                              onTap: () => vm.setReleaseMediaFilter(
                                vm.releaseMediaFilter == m ? null : m,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      labelText: 'Search chapters, episodes, or series',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: vm.setReleaseSearchQuery,
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: releases.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No releases match the current filter.\nNew chapters & episodes appear here automatically.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : switch (_viewMode) {
                  UpdatesViewMode.grid => GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 170,
                        childAspectRatio: 0.68,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                      ),
                      itemCount: releases.length,
                      itemBuilder: (context, i) {
                        final r = releases[i];
                        final isDone = r.status == ReleaseStatus.completed;
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            onTap: () => _showReleaseDetailSheet(r),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                RefererAwareNetworkImage(
                                  url: r.coverUrl,
                                  title: r.novelDisplayName,
                                  mediaType: r.mediaType,
                                  sourceUrl: r.sourceUrl,
                                  fit: BoxFit.cover,
                                ),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Colors.black.withValues(alpha: 0.88),
                                      ],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: Icon(
                                    isDone ? Icons.check_circle : Icons.fiber_new,
                                    color: isDone
                                        ? AppTheme.completedGreen
                                        : AppTheme.amberGlow,
                                    size: 18,
                                  ),
                                ),
                                Positioned(
                                  left: 8,
                                  right: 8,
                                  bottom: 8,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        r.novelDisplayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                      Text(
                                        r.bestChapterTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  UpdatesViewMode.compact => ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: releases.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, i) {
                        final r = releases[i];
                        final isDone = r.status == ReleaseStatus.completed;
                        return Card(
                          child: ListTile(
                            dense: true,
                            onTap: () => _showReleaseDetailSheet(r),
                            leading: SizedBox(
                              width: 38,
                              height: 38,
                              child: RefererAwareNetworkImage(
                                url: r.coverUrl,
                                title: r.novelDisplayName,
                                mediaType: r.mediaType,
                                sourceUrl: r.sourceUrl,
                                borderRadius: BorderRadius.circular(8),
                                cacheWidth: 120,
                              ),
                            ),
                            title: Text(
                              '${r.novelDisplayName} • ${r.bestChapterTitle}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              '${r.platformBadge} • ${_formatDate(r.detectedAt)}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: Icon(
                              isDone ? Icons.check_circle : Icons.schedule,
                              size: 18,
                              color: isDone
                                  ? AppTheme.completedGreen
                                  : AppTheme.pendingAmber,
                            ),
                          ),
                        );
                      },
                    ),
                  UpdatesViewMode.cards => ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                      itemCount: releases.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final release = releases[index];
                        final isDone = release.status == ReleaseStatus.completed;
                        final chipColor = isDone
                            ? AppTheme.completedGreen
                            : AppTheme.pendingAmber;

                        return Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _showReleaseDetailSheet(release),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 54,
                                    height: 76,
                                    child: RefererAwareNetworkImage(
                                      url: release.coverUrl,
                                      title: release.novelDisplayName,
                                      mediaType: release.mediaType,
                                      sourceUrl: release.sourceUrl,
                                      borderRadius: BorderRadius.circular(10),
                                      cacheWidth: 180,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          release.novelDisplayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelLarge?.copyWith(
                                            color: scheme.primary,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          release.bestChapterTitle,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleSmall?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            Text(
                                              release.platformBadge,
                                              style: theme.textTheme.labelSmall?.copyWith(
                                                color: scheme.secondary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              _formatDate(release.detectedAt),
                                              style: theme.textTheme.bodySmall?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: isDone ? 'Mark pending' : 'Mark complete',
                                    onPressed: () => vm.toggleReleaseStatus(release),
                                    icon: Icon(
                                      isDone ? Icons.check_circle : Icons.schedule,
                                      color: chipColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                },
        ),
      ],
    );
  }
}
