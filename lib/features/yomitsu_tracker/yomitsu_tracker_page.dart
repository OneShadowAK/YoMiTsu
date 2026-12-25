import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/security/security_gatekeeper.dart';
import 'tracker_import_export.dart';
import 'tracker_series_inspector.dart';
import 'yomitsu_tracker_models.dart';

enum _YoMiTsuViewMode { cards, grid, table }

enum _YoMiTsuSort { lastUpdated, score, progressPct, titleAz, nextRelease }

/// `YoMiTsu Tracker` — 7th Circular Portal World dashboard modeled on the
/// cosmic gold-and-cyan RPG HUD specification.
class YoMiTsuTrackerPage extends StatefulWidget {
  const YoMiTsuTrackerPage({
    super.key,
    this.onOpenPortal,
    this.showSidebarAlways = false,
  });

  final VoidCallback? onOpenPortal;
  final bool showSidebarAlways;

  @override
  State<YoMiTsuTrackerPage> createState() => _YoMiTsuTrackerPageState();
}

class _YoMiTsuTrackerPageState extends State<YoMiTsuTrackerPage> {
  static const Color _gold = Color(0xFFE8C068);
  static const Color _goldBright = Color(0xFFFFE29A);
  static const Color _emerald = Color(0xFF10B981);
  static const Color _cyan = Color(0xFF22D3EE);

  final _searchCtrl = TextEditingController();
  YoMiTsuTrackerStatus? _statusFilter; // null = All
  String _worldFilter = 'all';
  _YoMiTsuSort _sort = _YoMiTsuSort.lastUpdated;
  _YoMiTsuViewMode _viewMode = _YoMiTsuViewMode.cards;

  @override
  void initState() {
    super.initState();
    YoMiTsuTrackerStore.instance.ensureLoaded();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<YoMiTsuTrackerEntry> _filtered(List<YoMiTsuTrackerEntry> raw) {
    final hideAdult = SecurityGatekeeper.instance.hide18Content;
    final q = _searchCtrl.text.trim().toLowerCase();
    final list = raw.where((e) {
      if (hideAdult && e.isAdult) return false;
      if (_statusFilter != null && e.status != _statusFilter) return false;
      if (_worldFilter != 'all' && e.worldId != _worldFilter) return false;
      if (q.isNotEmpty) {
        final hay = '${e.title} ${e.tags.join(' ')} ${e.shelves.join(' ')}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    switch (_sort) {
      case _YoMiTsuSort.lastUpdated:
        list.sort((a, b) => b.updatedAtIso.compareTo(a.updatedAtIso));
      case _YoMiTsuSort.score:
        list.sort((a, b) => b.score10.compareTo(a.score10));
      case _YoMiTsuSort.progressPct:
        list.sort((a, b) => b.progressRatio.compareTo(a.progressRatio));
      case _YoMiTsuSort.titleAz:
        list.sort((a, b) => a.title.compareTo(b.title));
      case _YoMiTsuSort.nextRelease:
        list.sort(
          (a, b) => (a.nextReleaseLabel ?? 'zzz').compareTo(b.nextReleaseLabel ?? 'zzz'),
        );
    }
    return list;
  }

  Future<void> _openInspector(YoMiTsuTrackerEntry entry) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680, maxHeight: 720),
          child: TrackerSeriesInspector(
            entry: entry,
            onSave: (updated) async {
              await YoMiTsuTrackerStore.instance.upsertEntry(updated);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            onDelete: () async {
              await YoMiTsuTrackerStore.instance.deleteEntry(entry.id);
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ),
      ),
    );
  }

  Future<void> _openImportExportSheet() async {
    final store = YoMiTsuTrackerStore.instance;
    final ctrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Universal Tracker Import / Export',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: () {
                      final data = TrackerImportExport.exportMalXml(store.entries);
                      Clipboard.setData(ClipboardData(text: data));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Copied MAL XML export')),
                      );
                    },
                    child: const Text('Export MAL XML'),
                  ),
                  FilledButton.tonal(
                    onPressed: () {
                      final data = TrackerImportExport.exportAniListJson(store.entries);
                      Clipboard.setData(ClipboardData(text: data));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Copied AniList JSON export')),
                      );
                    },
                    child: const Text('Export AniList JSON'),
                  ),
                  FilledButton.tonal(
                    onPressed: () {
                      final data = TrackerImportExport.exportCsv(store.entries);
                      Clipboard.setData(ClipboardData(text: data));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Copied CSV export')),
                      );
                    },
                    child: const Text('Export CSV'),
                  ),
                  FilledButton.tonal(
                    onPressed: () {
                      final data = TrackerImportExport.exportYoMiTsuJson(store.entries);
                      Clipboard.setData(ClipboardData(text: data));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Copied YoMiTsu Backup JSON')),
                      );
                    },
                    child: const Text('Export Backup JSON'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Paste MAL XML, AniList JSON, CSV, or Backup JSON to import...',
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () async {
                    try {
                      final imported = TrackerImportExport.importAny(ctrl.text);
                      final n = await store.replaceOrMergeEntries(imported);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Imported/merged $n tracker entry(s)')),
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Import failed: $e')),
                        );
                      }
                    }
                  },
                  child: const Text('Import List'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        YoMiTsuTrackerStore.instance,
        SecurityGatekeeper.instance,
      ]),
      builder: (context, _) {
        final store = YoMiTsuTrackerStore.instance;
        final items = _filtered(store.entries);

        return Scaffold(
          backgroundColor: const Color(0xFF070B14),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 960;
                return Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTopBar(store, wide),
                      const SizedBox(height: 10),
                      _buildKpiRow(store, wide),
                      const SizedBox(height: 10),
                      _buildFilters(wide),
                      const SizedBox(height: 10),
                      Expanded(
                        child: wide || widget.showSidebarAlways
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 3, child: _buildSeriesArea(items, wide)),
                                  const SizedBox(width: 12),
                                  SizedBox(width: 270, child: _buildSidebar(store)),
                                ],
                              )
                            : _buildSeriesArea(items, false),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopBar(YoMiTsuTrackerStore store, bool wide) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: const Color(0xFF0E1424),
        border: Border.all(color: _gold.withValues(alpha: 0.45)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.onOpenPortal != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: OutlinedButton.icon(
                    onPressed: widget.onOpenPortal,
                    icon: const Icon(Icons.arrow_back_rounded, size: 16),
                    label: const Text('Portal'),
                  ),
                ),
              const Icon(Icons.track_changes_rounded, color: _emerald, size: 22),
              const SizedBox(width: 6),
              const Text(
                'YOMITSU TRACKER',
                style: TextStyle(
                  color: _goldBright,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: YoMiTsuTrackerPlatform.values.map((p) {
              final connected = store.connectedPlatforms.contains(p.id);
              return InkWell(
                onTap: () => store.togglePlatformConnection(p.id),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: connected
                        ? Color(p.argb).withValues(alpha: 0.16)
                        : Colors.white.withValues(alpha: 0.05),
                    border: Border.all(
                      color: connected
                          ? Color(p.argb).withValues(alpha: 0.65)
                          : Colors.white12,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.circle,
                        size: 7,
                        color: connected ? const Color(0xFF4ADE80) : Colors.white24,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        wide ? p.name : p.shortCode,
                        style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Import / Export Lists',
                icon: const Icon(Icons.import_export_rounded, color: _cyan),
                onPressed: _openImportExportSheet,
              ),
              FilledButton.icon(
                key: const Key('yomitsu_sync_all_button'),
                onPressed: () async {
                  final n = await store.syncAll();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Synced $n connected platform(s)')),
                    );
                  }
                },
                icon: const Icon(Icons.sync_rounded, size: 16),
                label: const Text('Sync All'),
                style: FilledButton.styleFrom(
                  backgroundColor: _gold,
                  foregroundColor: const Color(0xFF1A1205),
                  textStyle: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKpiRow(YoMiTsuTrackerStore store, bool wide) {
    Widget card(String value, String label, IconData icon, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(
                colors: [color.withValues(alpha: 0.16), const Color(0xFF0E1424)],
              ),
              border: Border.all(color: _gold.withValues(alpha: 0.42)),
            ),
            child: Row(
              children: [
                Icon(icon, color: color, size: wide ? 26 : 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: wide ? 20 : 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

    return Row(
      children: [
        card('${store.activeCount}', 'Active', Icons.menu_book_rounded, _cyan),
        const SizedBox(width: 8),
        card('${store.completedCount}', 'Completed', Icons.verified_rounded, _emerald),
        const SizedBox(width: 8),
        card('${store.totalUnitsLogged}', 'Ch/Ep', Icons.layers_rounded, _gold),
        const SizedBox(width: 8),
        card(store.meanScore.toStringAsFixed(1), 'Mean Score', Icons.star_rounded, const Color(0xFFFBBF24)),
      ],
    );
  }

  Widget _buildFilters(bool wide) {
    final worlds = const [
      ('all', 'All Worlds'),
      ('yomitsu_one_novel', 'One Novel'),
      ('novel', 'Novel'),
      ('comic', 'Comic'),
      ('anime', 'Anime'),
      ('donghua', 'Donghua'),
      ('drama', 'Drama'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: const Text('All', style: TextStyle(fontSize: 11)),
                  selected: _statusFilter == null,
                  onSelected: (_) => setState(() => _statusFilter = null),
                ),
              ),
              ...YoMiTsuTrackerStatus.values.map(
                (s) => Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(s.label, style: const TextStyle(fontSize: 11)),
                    selected: _statusFilter == s,
                    onSelected: (_) => setState(() => _statusFilter = s),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ...worlds.map(
              (w) => FilterChip(
                label: Text(w.$2, style: const TextStyle(fontSize: 10.5)),
                selected: _worldFilter == w.$1,
                onSelected: (_) => setState(() => _worldFilter = w.$1),
                visualDensity: VisualDensity.compact,
              ),
            ),
            SizedBox(
              width: wide ? 200 : 150,
              height: 34,
              child: TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontSize: 12),
                decoration: InputDecoration(
                  hintText: 'Search tracking...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 16),
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            DropdownButton<_YoMiTsuSort>(
              value: _sort,
              isDense: true,
              items: const [
                DropdownMenuItem(value: _YoMiTsuSort.lastUpdated, child: Text('Last Updated', style: TextStyle(fontSize: 11))),
                DropdownMenuItem(value: _YoMiTsuSort.score, child: Text('Score', style: TextStyle(fontSize: 11))),
                DropdownMenuItem(value: _YoMiTsuSort.progressPct, child: Text('Progress %', style: TextStyle(fontSize: 11))),
                DropdownMenuItem(value: _YoMiTsuSort.titleAz, child: Text('Title A–Z', style: TextStyle(fontSize: 11))),
                DropdownMenuItem(value: _YoMiTsuSort.nextRelease, child: Text('Next Airing', style: TextStyle(fontSize: 11))),
              ],
              onChanged: (v) => setState(() => _sort = v ?? _sort),
            ),
            SegmentedButton<_YoMiTsuViewMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _YoMiTsuViewMode.cards, icon: Icon(Icons.view_agenda_outlined, size: 15)),
                ButtonSegment(value: _YoMiTsuViewMode.grid, icon: Icon(Icons.grid_view_rounded, size: 15)),
                ButtonSegment(value: _YoMiTsuViewMode.table, icon: Icon(Icons.table_rows_rounded, size: 15)),
              ],
              selected: {_viewMode},
              onSelectionChanged: (s) => setState(() => _viewMode = s.first),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSeriesArea(List<YoMiTsuTrackerEntry> items, bool wide) {
    if (items.isEmpty) {
      return const Center(child: Text('No tracked series match the current filters.'));
    }
    if (_viewMode == _YoMiTsuViewMode.table) {
      return ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (_, idx) {
          final e = items[idx];
          return ListTile(
            dense: true,
            title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${e.worldId} • ${e.progressText} • ★ ${e.score10.toStringAsFixed(1)}'),
            trailing: FilledButton.tonal(
              onPressed: () => YoMiTsuTrackerStore.instance.incrementProgress(e.id),
              child: const Text('+1'),
            ),
            onTap: () => _openInspector(e),
          );
        },
      );
    }

    final cols = _viewMode == _YoMiTsuViewMode.grid ? (wide ? 4 : 2) : (wide ? 3 : 1);
    return GridView.builder(
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        childAspectRatio: _viewMode == _YoMiTsuViewMode.grid ? 1.05 : (wide ? 1.65 : 2.5),
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemBuilder: (_, idx) => _YoMiTsuSeriesCard(
        entry: items[idx],
        onTap: () => _openInspector(items[idx]),
        onIncrement: () => YoMiTsuTrackerStore.instance.incrementProgress(items[idx].id),
      ),
    );
  }

  Widget _buildSidebar(YoMiTsuTrackerStore store) {
    final upcoming = store.entries.where((e) => e.nextReleaseLabel != null).toList();
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: const Color(0xFF0E1424),
            border: Border.all(color: _gold.withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'WEEKLY AIRING SCHEDULE',
                style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0),
              ),
              const SizedBox(height: 8),
              ...upcoming.map(
                (e) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          e.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 11.5),
                        ),
                      ),
                      Text(
                        e.nextReleaseLabel!,
                        style: const TextStyle(color: _emerald, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: const Color(0xFF0E1424),
              border: Border.all(color: _gold.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'RECENT SYNC ACTIVITY',
                  style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.builder(
                    itemCount: store.activity.length,
                    itemBuilder: (_, idx) {
                      final a = store.activity[idx];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '✓ ${a.message} • ${a.timestampLabel}',
                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      );
                    },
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

class _YoMiTsuSeriesCard extends StatelessWidget {
  const _YoMiTsuSeriesCard({
    required this.entry,
    required this.onTap,
    required this.onIncrement,
  });

  final YoMiTsuTrackerEntry entry;
  final VoidCallback onTap;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final completed = entry.status == YoMiTsuTrackerStatus.completed;
    return InkWell(
      key: Key('yomitsu_card_${entry.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: const Color(0xFF111829),
          border: Border.all(
            color: completed
                ? const Color(0xFF10B981).withValues(alpha: 0.7)
                : Colors.white.withValues(alpha: 0.12),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 62,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF1E3A5F), Color(0xFF0C1220)],
                      ),
                    ),
                    alignment: Alignment.center,
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: entry.progressRatio.clamp(0.0, 1.0),
                            strokeWidth: 3.2,
                            backgroundColor: Colors.white12,
                            color: completed
                                ? const Color(0xFF10B981)
                                : const Color(0xFF22D3EE),
                          ),
                          Text(
                            '${(entry.progressRatio * 100).round()}%',
                            style: const TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '[${entry.worldId}] • ${entry.progressText}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                        ),
                        if (completed)
                          const Text(
                            '[COMPLETED]',
                            style: TextStyle(color: Color(0xFF4ADE80), fontSize: 9.5, fontWeight: FontWeight.w800),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: entry.progressRatio,
                minHeight: 5,
                backgroundColor: Colors.white12,
                color: completed ? const Color(0xFF10B981) : const Color(0xFF22D3EE),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.star_rounded, color: Color(0xFFFBBF24), size: 14),
                const SizedBox(width: 2),
                Text(
                  entry.score10.toStringAsFixed(1),
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                InkWell(
                  key: Key('yomitsu_plus1_${entry.id}'),
                  onTap: onIncrement,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: const Color(0xFFE8C068),
                    ),
                    child: const Text(
                      '+1',
                      style: TextStyle(color: Color(0xFF1A1205), fontSize: 11, fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
