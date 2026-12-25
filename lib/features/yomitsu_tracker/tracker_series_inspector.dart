import 'package:material_ui/material_ui.dart';

import 'yomitsu_tracker_models.dart';

/// Detailed Series Tracking Inspector & Private Diary modal modeled on the
/// YoMiTsu Tracker desktop/mobile RPG inspector mockup.
class TrackerSeriesInspector extends StatefulWidget {
  const TrackerSeriesInspector({
    super.key,
    required this.entry,
    required this.onSave,
    required this.onDelete,
    this.onContinue,
  });

  final YoMiTsuTrackerEntry entry;
  final ValueChanged<YoMiTsuTrackerEntry> onSave;
  final VoidCallback onDelete;
  final VoidCallback? onContinue;

  @override
  State<TrackerSeriesInspector> createState() => _TrackerSeriesInspectorState();
}

class _TrackerSeriesInspectorState extends State<TrackerSeriesInspector> {
  static const Color _gold = Color(0xFFE8C068);
  static const Color _cyan = Color(0xFF22D3EE);
  static const Color _emerald = Color(0xFF10B981);

  late YoMiTsuTrackerStatus _status = widget.entry.status;
  late int _progress = widget.entry.progress;
  late double _score10 = widget.entry.score10;
  late int _rewatch = widget.entry.rewatchCount;
  late final Set<String> _linked = Set.from(widget.entry.linkedPlatforms);
  late final Set<String> _shelves = Set.from(widget.entry.shelves);
  late String? _startDate = widget.entry.startDate;
  late String? _finishDate = widget.entry.finishDate;
  YoMiTsuScoreScale _scoreScale = YoMiTsuScoreScale.decimal10;
  late final _notesCtrl = TextEditingController(text: widget.entry.diaryNotes);

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isStart) async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2035),
      initialDate: DateTime.now(),
    );
    if (picked == null) return;
    final iso = picked.toIso8601String().split('T').first;
    setState(() {
      if (isStart) {
        _startDate = iso;
      } else {
        _finishDate = iso;
      }
    });
  }

  Future<void> _addShelfDialog() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Custom Shelf'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'e.g., Peak Fiction'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await YoMiTsuTrackerStore.instance.addCustomShelf(name);
      setState(() => _shelves.add(name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0D1220),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _gold.withValues(alpha: 0.55)),
      ),
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 52,
                  height: 70,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: LinearGradient(
                      colors: [_emerald.withValues(alpha: 0.35), const Color(0xFF151C2E)],
                    ),
                    border: Border.all(color: _gold.withValues(alpha: 0.6)),
                  ),
                  child: const Icon(Icons.auto_stories_rounded, color: _gold),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.title.toUpperCase(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${e.unitLabel}. $_progress'
                        '${e.totalUnits > 0 ? ' / ${e.totalUnits}' : ''} • ${_status.label}',
                        style: const TextStyle(color: _emerald, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      if (e.tags.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: e.tags
                              .map(
                                (t) => Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(6),
                                    color: Colors.white.withValues(alpha: 0.08),
                                  ),
                                  child: Text(t, style: const TextStyle(fontSize: 10, color: Colors.white70)),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 22),
            const Text(
              'MULTI-TRACKER SYNC STATUS',
              style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: YoMiTsuTrackerPlatform.values.map((p) {
                final on = _linked.contains(p.id);
                return FilterChip(
                  label: Text(p.name, style: const TextStyle(fontSize: 11)),
                  selected: on,
                  selectedColor: _emerald.withValues(alpha: 0.25),
                  onSelected: (v) => setState(() {
                    if (v) {
                      _linked.add(p.id);
                    } else {
                      _linked.remove(p.id);
                    }
                  }),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Text(
                  'SCORE & PROGRESS',
                  style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0),
                ),
                const Spacer(),
                DropdownButton<YoMiTsuScoreScale>(
                  value: _scoreScale,
                  isDense: true,
                  items: YoMiTsuScoreScale.values
                      .map((s) => DropdownMenuItem(value: s, child: Text(s.label, style: const TextStyle(fontSize: 11))))
                      .toList(),
                  onChanged: (v) => setState(() => _scoreScale = v ?? _scoreScale),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Slider(
                    min: 0,
                    max: 10,
                    divisions: 20,
                    value: _score10,
                    activeColor: _gold,
                    onChanged: (v) => setState(() => _score10 = v),
                  ),
                ),
                Text(
                  _scoreScale.formatScore(_score10),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ],
            ),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<YoMiTsuTrackerStatus>(
                  value: _status,
                  items: YoMiTsuTrackerStatus.values
                      .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                      .toList(),
                  onChanged: (v) => setState(() => _status = v ?? _status),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton.outlined(
                      icon: const Icon(Icons.remove, size: 16),
                      onPressed: () => setState(() => _progress = (_progress - 1).clamp(0, 99999)),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text('${e.unitLabel}. $_progress', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    FilledButton.tonal(
                      onPressed: () => setState(() => _progress++),
                      child: const Text('+1'),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Rewatch/Reread: ', style: TextStyle(fontSize: 12)),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline, size: 18),
                      onPressed: () => setState(() => _rewatch = (_rewatch - 1).clamp(0, 99)),
                    ),
                    Text('${_rewatch}x', style: const TextStyle(fontWeight: FontWeight.w800)),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline, size: 18),
                      onPressed: () => setState(() => _rewatch++),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.calendar_today, size: 14),
                  label: Text('Start: ${_startDate ?? 'Set'}'),
                  onPressed: () => _pickDate(true),
                ),
                ActionChip(
                  avatar: const Icon(Icons.event_available, size: 14),
                  label: Text('Finish: ${_finishDate ?? 'Set'}'),
                  onPressed: () => _pickDate(false),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'CUSTOM SHELVES',
              style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ...YoMiTsuTrackerStore.instance.customShelves.map(
                  (s) => FilterChip(
                    label: Text(s, style: const TextStyle(fontSize: 11)),
                    selected: _shelves.contains(s),
                    onSelected: (v) => setState(() {
                      if (v) {
                        _shelves.add(s);
                      } else {
                        _shelves.remove(s);
                      }
                    }),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 14),
                  label: const Text('Add Shelf'),
                  onPressed: _addShelfDialog,
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'PRIVATE DIARY NOTES',
              style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _notesCtrl,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Write personal arc notes, translation observations...',
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: widget.onDelete,
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                  label: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
                ),
                if (widget.onContinue != null)
                  OutlinedButton.icon(
                    onPressed: widget.onContinue,
                    icon: const Icon(Icons.play_arrow_rounded, color: _cyan),
                    label: const Text('Continue'),
                  ),
                FilledButton.icon(
                  key: const Key('yomitsu_save_entry_button'),
                  onPressed: () {
                    widget.onSave(
                      e.copyWith(
                        status: _status,
                        progress: _progress,
                        score10: _score10,
                        rewatchCount: _rewatch,
                        startDate: _startDate,
                        finishDate: _finishDate,
                        shelves: _shelves.toList(),
                        diaryNotes: _notesCtrl.text.trim(),
                        linkedPlatforms: _linked,
                        updatedAtIso: DateTime.now().toUtc().toIso8601String(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.save_rounded),
                  label: const Text('Save Tracker Entry'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _emerald,
                    foregroundColor: Colors.black,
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
