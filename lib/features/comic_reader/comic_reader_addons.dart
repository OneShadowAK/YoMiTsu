import 'package:material_ui/material_ui.dart';

import '../../core/bridge/yomitsu_bridge.dart';

/// Strict percentage-only (`0%` to `100%`) page loader pill.
/// NEVER formats or displays KB, MB, or transfer speeds anywhere in the comic reader UI.
class PercentageOnlyLoaderBadge extends StatelessWidget {
  const PercentageOnlyLoaderBadge({
    super.key,
    required this.percent,
  });

  final int percent;

  @override
  Widget build(BuildContext context) {
    final clamped = percent.clamp(0, 100);
    return Container(
      key: const Key('percentage_only_loader_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              value: clamped / 100.0,
              strokeWidth: 2.2,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$clamped%',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

/// Customizable 3×3 Tap-Zone Editor matching Kotatsu-Redo reader parity.
enum TapZoneAction {
  prevPage('Prev Page'),
  nextPage('Next Page'),
  toggleHud('Menu / HUD'),
  translate('Translate'),
  none('None');

  const TapZoneAction(this.label);
  final String label;
}

class TapZoneEditorDialog extends StatefulWidget {
  const TapZoneEditorDialog({
    super.key,
    required this.initialZones,
    required this.onSave,
  });

  final List<TapZoneAction> initialZones; // length 9
  final ValueChanged<List<TapZoneAction>> onSave;

  @override
  State<TapZoneEditorDialog> createState() => _TapZoneEditorDialogState();
}

class _TapZoneEditorDialogState extends State<TapZoneEditorDialog> {
  late List<TapZoneAction> _zones;

  @override
  void initState() {
    super.initState();
    _zones = List<TapZoneAction>.from(widget.initialZones);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('3×3 Tap-Zone Editor'),
      content: SizedBox(
        width: 300,
        child: GridView.builder(
          shrinkWrap: true,
          itemCount: 9,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
          ),
          itemBuilder: (_, idx) {
            final action = _zones[idx];
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                final nextIdx =
                    (action.index + 1) % TapZoneAction.values.length;
                setState(() => _zones[idx] = TapZoneAction.values[nextIdx]);
              },
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.16),
                  border: Border.all(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.45),
                  ),
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(4),
                child: Text(
                  action.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            widget.onSave(_zones);
            Navigator.pop(context);
          },
          child: const Text('Save Zones'),
        ),
      ],
    );
  }
}

/// Manages panel/ad hashes hidden via the Thumb Erase Gesture across a series.
class HiddenImagesManagerSheet extends StatelessWidget {
  const HiddenImagesManagerSheet({
    super.key,
    required this.hiddenHashes,
    required this.onRestore,
    required this.onClearAll,
    required this.onResetGestureTutorial,
  });

  final List<String> hiddenHashes;
  final ValueChanged<String> onRestore;
  final VoidCallback onClearAll;
  final VoidCallback onResetGestureTutorial;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Hidden Images Manager',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton(
                  onPressed: onResetGestureTutorial,
                  child: const Text('Reset Tutorial'),
                ),
              ],
            ),
            const Text(
              'Rub a thumb back and forth across any scanlator banner or ad panel to hide its hash across all chapters of this series.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            if (hiddenHashes.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text('No hidden panels yet.')),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: hiddenHashes.length,
                  itemBuilder: (_, idx) {
                    final hash = hiddenHashes[idx];
                    return ListTile(
                      leading: const Icon(Icons.visibility_off_rounded),
                      title: Text(
                        hash,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      ),
                      trailing: TextButton(
                        onPressed: () => onRestore(hash),
                        child: const Text('Restore'),
                      ),
                    );
                  },
                ),
              ),
            if (hiddenHashes.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                  onPressed: onClearAll,
                  child: const Text('Restore All'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Live `文A` Comic Translator HUD modeled on `koharu-rs/koharu` & `meangrinch/MangaTranslator`.
class ComicTranslatorHudSheet extends StatefulWidget {
  const ComicTranslatorHudSheet({
    super.key,
    required this.targetLanguage,
    required this.includeOsbSfx,
    required this.cleaningOnly,
    required this.holdToPeekOriginal,
    required this.fontPack,
    required this.externalServerUrl,
    required this.onApply,
  });

  final String targetLanguage;
  final bool includeOsbSfx;
  final bool cleaningOnly;
  final bool holdToPeekOriginal;
  final String fontPack;
  final String externalServerUrl;
  final void Function({
    required String targetLanguage,
    required bool includeOsbSfx,
    required bool cleaningOnly,
    required bool holdToPeekOriginal,
    required String fontPack,
    required String externalServerUrl,
  }) onApply;

  @override
  State<ComicTranslatorHudSheet> createState() =>
      _ComicTranslatorHudSheetState();
}

class _ComicTranslatorHudSheetState extends State<ComicTranslatorHudSheet> {
  late String _lang = widget.targetLanguage;
  late bool _osb = widget.includeOsbSfx;
  late bool _cleanOnly = widget.cleaningOnly;
  late bool _peek = widget.holdToPeekOriginal;
  late String _font = widget.fontPack;
  late final TextEditingController _urlCtrl =
      TextEditingController(text: widget.externalServerUrl);

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.translate_rounded),
                  SizedBox(width: 8),
                  Text(
                    'Comic Translator (文A)',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _lang,
                decoration: const InputDecoration(labelText: 'Target Language (100+)'),
                items: kYoMiTsuSupportedLanguages
                    .map(
                      (l) => DropdownMenuItem(
                        value: l.code,
                        child: Text('${l.name} (${l.code})'),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _lang = v ?? 'en'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _font,
                decoration: const InputDecoration(labelText: 'Comic Font Pack'),
                items: const [
                  DropdownMenuItem(value: 'Komika Hand', child: Text('Komika Hand')),
                  DropdownMenuItem(value: 'Comicka', child: Text('Comicka')),
                  DropdownMenuItem(value: 'Noto Sans CJK', child: Text('Multilingual Fallback')),
                ],
                onChanged: (v) => setState(() => _font = v ?? 'Komika Hand'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Outside-Bubble (SFX / Narration)'),
                value: _osb,
                onChanged: (v) => setState(() => _osb = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Cleaning-Only Mode (Inpaint without Text)'),
                value: _cleanOnly,
                onChanged: (v) => setState(() => _cleanOnly = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hold-to-Peek Original Image'),
                value: _peek,
                onChanged: (v) => setState(() => _peek = v),
              ),
              TextField(
                controller: _urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'External koharu / MangaTranslator Server URL (optional)',
                  hintText: 'http://192.168.1.50:8000',
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    widget.onApply(
                      targetLanguage: _lang,
                      includeOsbSfx: _osb,
                      cleaningOnly: _cleanOnly,
                      holdToPeekOriginal: _peek,
                      fontPack: _font,
                      externalServerUrl: _urlCtrl.text.trim(),
                    );
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.auto_fix_high_rounded),
                  label: const Text('Apply Translation Settings'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
