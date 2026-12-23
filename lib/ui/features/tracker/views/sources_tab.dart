import 'package:material_ui/material_ui.dart';

import '../../../../data/services/catalogs/source_registry.dart';
import '../../../core/app_theme.dart';
import '../view_models/tracker_view_model.dart';
import 'source_catalog_page.dart';

/// Categorized Sources hub rendering bespoke 800x250 halftone illustrated banner
/// cards across 5 categories with slanted uppercase titles and glowing accent bars.
class SourcesTab extends StatefulWidget {
  const SourcesTab({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<SourcesTab> createState() => _SourcesTabState();
}

class _SourcesTabState extends State<SourcesTab> {
  String _selectedCategory = SourceCategories.all;
  final Set<String> _collapsed = <String>{};

  void _openCatalog(SourceDefinition source) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SourceCatalogPage(
          source: source,
          viewModel: widget.viewModel,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final pinnedIds = vm.pinnedSourceIds;

    final visibleCategories = _selectedCategory == SourceCategories.all
        ? SourceCategories.orderedSections
        : [_selectedCategory];

    final pinnedSources = kBuiltInSources
        .where(
          (s) =>
              pinnedIds.contains(s.id) &&
              (_selectedCategory == SourceCategories.all ||
                  s.category == _selectedCategory),
        )
        .toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 1060
            ? 3
            : constraints.maxWidth >= 660
                ? 2
                : 1;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: SourceCategories.tabs.map((cat) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(cat),
                      selected: _selectedCategory == cat,
                      onSelected: (_) => setState(() => _selectedCategory = cat),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),

            if (pinnedSources.isNotEmpty) ...[
              _SectionHeader(
                title: 'PINNED FAVORITES',
                count: pinnedSources.length,
                accent: AppTheme.amberGlow,
                collapsed: false,
                collapsible: false,
                onToggle: () {},
              ),
              const SizedBox(height: 10),
              _BannerGrid(
                sources: pinnedSources,
                cols: cols,
                pinnedIds: pinnedIds,
                onTap: _openCatalog,
                onTogglePin: vm.togglePinnedSource,
              ),
              const SizedBox(height: 20),
            ],

            for (final category in visibleCategories) ...[
              Builder(
                builder: (context) {
                  final list = kBuiltInSources
                      .where((s) => s.category == category)
                      .toList();
                  final isCollapsed = _collapsed.contains(category);
                  final accent = list.isNotEmpty
                      ? list.first.accentColor
                      : Theme.of(context).colorScheme.primary;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionHeader(
                        title: category.toUpperCase(),
                        count: list.length,
                        accent: accent,
                        collapsed: isCollapsed,
                        collapsible: _selectedCategory == SourceCategories.all,
                        onToggle: () => setState(() {
                          if (!_collapsed.remove(category)) {
                            _collapsed.add(category);
                          }
                        }),
                      ),
                      if (!isCollapsed) ...[
                        const SizedBox(height: 10),
                        if (category == SourceCategories.videoMembership)
                          ..._buildVideoMembershipSubgroups(list, cols, pinnedIds, vm)
                        else
                          _BannerGrid(
                            sources: list,
                            cols: cols,
                            pinnedIds: pinnedIds,
                            onTap: _openCatalog,
                            onTogglePin: vm.togglePinnedSource,
                          ),
                      ],
                      const SizedBox(height: 20),
                    ],
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _buildVideoMembershipSubgroups(
    List<SourceDefinition> list,
    int cols,
    Set<String> pinnedIds,
    TrackerViewModel vm,
  ) {
    final subgroups = <String, List<SourceDefinition>>{};
    for (final s in list) {
      final key = s.subgroup ?? 'Other';
      subgroups.putIfAbsent(key, () => []).add(s);
    }
    final widgets = <Widget>[];
    for (final entry in subgroups.entries) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8, top: 4),
          child: Text(
            entry.key,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
      );
      widgets.add(
        _BannerGrid(
          sources: entry.value,
          cols: cols,
          pinnedIds: pinnedIds,
          onTap: _openCatalog,
          onTogglePin: vm.togglePinnedSource,
        ),
      );
      widgets.add(const SizedBox(height: 12));
    }
    return widgets;
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    required this.accent,
    required this.collapsed,
    required this.collapsible,
    required this.onToggle,
  });

  final String title;
  final int count;
  final Color accent;
  final bool collapsed;
  final bool collapsible;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: collapsible ? onToggle : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 16,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$title ($count)',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                    color: Colors.white.withValues(alpha: 0.92),
                  ),
            ),
            const Spacer(),
            if (collapsible)
              Icon(
                collapsed ? Icons.expand_more : Icons.expand_less,
                size: 20,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}

class _BannerGrid extends StatelessWidget {
  const _BannerGrid({
    required this.sources,
    required this.cols,
    required this.pinnedIds,
    required this.onTap,
    required this.onTogglePin,
  });

  final List<SourceDefinition> sources;
  final int cols;
  final Set<String> pinnedIds;
  final void Function(SourceDefinition) onTap;
  final void Function(String) onTogglePin;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        childAspectRatio: 3.1,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: sources.length,
      itemBuilder: (context, idx) {
        final src = sources[idx];
        return _SourceBannerCard(
          source: src,
          isPinned: pinnedIds.contains(src.id),
          onTap: () => onTap(src),
          onTogglePin: () => onTogglePin(src.id),
        );
      },
    );
  }
}

class _SourceBannerCard extends StatelessWidget {
  const _SourceBannerCard({
    required this.source,
    required this.isPinned,
    required this.onTap,
    required this.onTogglePin,
  });

  final SourceDefinition source;
  final bool isPinned;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0F111A),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: source.accentColor.withValues(alpha: 0.32),
              width: 1.2,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                source.bannerAsset,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    Container(color: const Color(0xFF0F111A)),
              ),
              // Subtle dark scrim on left edge for maximum typography contrast
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: const [0.0, 0.44, 0.72],
                    colors: [
                      const Color(0xFF0F111A).withValues(alpha: 0.96),
                      const Color(0xFF0F111A).withValues(alpha: 0.72),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              // Slanted bold uppercase condensed title + glowing accent underline bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 52, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform(
                      transform: Matrix4.skewX(-0.14),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          source.bannerTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.1,
                            height: 1.0,
                            shadows: [
                              Shadow(color: Colors.black87, blurRadius: 8),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Transform(
                      transform: Matrix4.skewX(-0.35),
                      child: Container(
                        width: 92,
                        height: 4,
                        decoration: BoxDecoration(
                          color: source.accentColor,
                          borderRadius: BorderRadius.circular(2),
                          boxShadow: [
                            BoxShadow(
                              color: source.accentColor.withValues(alpha: 0.85),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      source.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.76),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              // Top-right pin button
              Positioned(
                top: 6,
                right: 6,
                child: IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.55),
                    minimumSize: const Size(32, 32),
                    padding: const EdgeInsets.all(6),
                  ),
                  tooltip: isPinned ? 'Unpin source' : 'Pin source',
                  onPressed: onTogglePin,
                  icon: Icon(
                    isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                    size: 16,
                    color: isPinned ? AppTheme.amberGlow : Colors.white70,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
