import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../data/services/system_bridge.dart';
import '../../../../domain/models/chapter_release.dart';
import '../../../../domain/models/media_type.dart';
import '../../../core/app_theme.dart';
import '../view_models/tracker_view_model.dart';

class ReleasesTab extends StatefulWidget {
  const ReleasesTab({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<ReleasesTab> createState() => _ReleasesTabState();
}

class _ReleasesTabState extends State<ReleasesTab> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openChapter(ChapterRelease release) async {
    final uri = Uri.tryParse(release.targetUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _shareOrCopy(ChapterRelease release) async {
    final shared = await SystemBridge.shareOrCopyLink(
      url: release.targetUrl,
      title: '${release.novelDisplayName} — ${release.chapterTitle}',
    );
    if (!mounted || shared) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Release link copied to clipboard.')),
    );
  }

  String _formatDate(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return DateFormat('MMM d, HH:mm').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusFilter = vm.releaseStatusFilter;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'all', label: Text('All')),
                      ButtonSegment(value: 'pending', label: Text('Pending')),
                      ButtonSegment(value: 'completed', label: Text('Completed')),
                    ],
                    selected: {
                      statusFilter == null ? 'all' : statusFilter.dbValue,
                    },
                    onSelectionChanged: (sel) {
                      final val = sel.first;
                      vm.setReleaseStatusFilter(switch (val) {
                        'pending' => ReleaseStatus.pending,
                        'completed' => ReleaseStatus.completed,
                        _ => null,
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          label: const Text('All'),
                          selected: vm.releaseMediaFilter == null,
                          onSelected: (_) => vm.setReleaseMediaFilter(null),
                        ),
                        const SizedBox(width: 6),
                        ...MediaType.values.map(
                          (m) => Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: FilterChip(
                              label: Text(m.pluralLabel),
                              selected: vm.releaseMediaFilter == m,
                              onSelected: (_) => vm.setReleaseMediaFilter(
                                vm.releaseMediaFilter == m ? null : m,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 600;
                      final search = TextField(
                        controller: _searchController,
                        decoration: const InputDecoration(
                          labelText: 'Search chapters, episodes, or series',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: vm.setReleaseSearchQuery,
                      );
                      final dropdown = DropdownButtonFormField<int?>(
                        initialValue: vm.releaseNovelFilterId,
                        decoration: const InputDecoration(
                          labelText: 'Filter by series',
                          prefixIcon: Icon(Icons.menu_book_outlined),
                        ),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('All series'),
                          ),
                          ...vm.allNovels.map(
                            (n) => DropdownMenuItem<int?>(
                              value: n.id,
                              child: Text(
                                n.displayName,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: vm.setReleaseNovelFilter,
                      );

                      if (wide) {
                        return Row(
                          children: [
                            Expanded(flex: 2, child: search),
                            const SizedBox(width: 12),
                            Expanded(child: dropdown),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          search,
                          const SizedBox(height: 10),
                          dropdown,
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: vm.releases.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No releases match the current filter.\nTap "Check Now" on Library to fetch latest updates.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                  itemCount: vm.releases.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final release = vm.releases[index];
                    final isDone = release.status == ReleaseStatus.completed;
                    final chipColor =
                        isDone ? AppTheme.completedGreen : AppTheme.pendingAmber;

                    return Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _openChapter(release),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              release.novelDisplayName,
                                              style: theme.textTheme.labelLarge
                                                  ?.copyWith(
                                                color: scheme.primary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: scheme.secondary
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                release.platformBadge,
                                                style: theme
                                                    .textTheme.labelSmall
                                                    ?.copyWith(
                                                  color: scheme.secondary,
                                                ),
                                              ),
                                            ),
                                            if (release.isBaseline)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: scheme
                                                      .surfaceContainerHighest,
                                                  borderRadius:
                                                      BorderRadius.circular(999),
                                                ),
                                                child: Text(
                                                  'Baseline',
                                                  style: theme
                                                      .textTheme.labelSmall,
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          release.bestChapterTitle,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (release.translatedTitle != null &&
                                            release.translatedTitle!.trim().isNotEmpty &&
                                            release.translatedTitle!.trim() !=
                                                release.chapterTitle.trim())
                                          Text(
                                            release.chapterTitle,
                                            style: theme.textTheme.bodySmall?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton.tonalIcon(
                                    onPressed: () =>
                                        vm.toggleReleaseStatus(release),
                                    style: FilledButton.styleFrom(
                                      backgroundColor:
                                          chipColor.withValues(alpha: 0.14),
                                      foregroundColor: chipColor,
                                    ),
                                    icon: Icon(
                                      isDone
                                          ? Icons.check_circle
                                          : Icons.schedule,
                                      size: 16,
                                    ),
                                    label: Text(release.status.label),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 12,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    'Detected: ${_formatDate(release.detectedAt)}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  if (release.sourceUpdatedAt != null)
                                    Text(
                                      'Source: ${release.sourceUpdatedAt}',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  if (release.chapterCountSnapshot != null)
                                    Text(
                                      '#${release.chapterCountSnapshot}',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  TextButton.icon(
                                    onPressed: () => _shareOrCopy(release),
                                    icon: const Icon(Icons.share_outlined, size: 15),
                                    label: const Text('Share / Copy'),
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
