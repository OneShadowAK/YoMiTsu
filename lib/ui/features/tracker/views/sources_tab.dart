import 'package:material_ui/material_ui.dart';

import '../../../core/app_theme.dart';
import '../view_models/tracker_view_model.dart';
import 'source_catalog_page.dart';

/// Kotatsu-style Sources catalog hub with category chips and pinnable favorites.
class SourcesTab extends StatefulWidget {
  const SourcesTab({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<SourcesTab> createState() => _SourcesTabState();
}

class _SourcesTabState extends State<SourcesTab> {
  static const List<String> _categories = [
    'All',
    'Novels',
    'Comics / Manhwa',
    'Donghua & Anime',
    'Custom Web',
  ];

  String _selectedCategory = 'All';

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
    final pinned = vm.pinnedSourceIds;
    final filtered = _selectedCategory == 'All'
        ? kBuiltInSources
        : kBuiltInSources.where((s) => s.category == _selectedCategory).toList();

    final pinnedSources = filtered.where((s) => pinned.contains(s.id)).toList();
    final otherSources = filtered.where((s) => !pinned.contains(s.id)).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _categories.map((cat) {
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
          Text(
            'PINNED FAVORITES',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppTheme.amberGlow,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
          ),
          const SizedBox(height: 8),
          ...pinnedSources.map((s) => _buildSourceTile(s, true)),
          const SizedBox(height: 14),
        ],

        Text(
          _selectedCategory == 'All'
              ? 'ALL SOURCES'
              : _selectedCategory.toUpperCase(),
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
        ),
        const SizedBox(height: 8),
        ...otherSources.map((s) => _buildSourceTile(s, false)),
      ],
    );
  }

  Widget _buildSourceTile(SourceDefinition src, bool isPinned) {
    final scheme = Theme.of(context).colorScheme;
    final icon = switch (src.category) {
      'Novels' => Icons.menu_book_outlined,
      'Comics / Manhwa' => Icons.auto_stories_outlined,
      'Donghua & Anime' => Icons.play_circle_outline,
      _ => Icons.language_outlined,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: scheme.primary),
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  src.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              if (src.supportsLiveCatalog) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.completedGreen.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'LIVE CATALOG',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.completedGreen,
                    ),
                  ),
                ),
              ],
            ],
          ),
          subtitle: Text(src.subtitle),
          trailing: IconButton(
            tooltip: isPinned ? 'Unpin source' : 'Pin source',
            onPressed: () => widget.viewModel.togglePinnedSource(src.id),
            icon: Icon(
              isPinned ? Icons.push_pin : Icons.push_pin_outlined,
              color: isPinned ? AppTheme.amberGlow : scheme.onSurfaceVariant,
            ),
          ),
          onTap: () => _openCatalog(src),
        ),
      ),
    );
  }
}
