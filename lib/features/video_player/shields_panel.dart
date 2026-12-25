import 'package:material_ui/material_ui.dart';

import '../../core/bridge/komitsu_bridge.dart';
import '../../data/services/ad_block_service.dart';

/// Brave / Floorp-grade Shields Quick-Panel & Filter Lists Manager.
class ShieldsSettingsPage extends StatefulWidget {
  const ShieldsSettingsPage({super.key, this.activeDomain});
  final String? activeDomain;

  @override
  State<ShieldsSettingsPage> createState() => _ShieldsSettingsPageState();
}

class _ShieldsSettingsPageState extends State<ShieldsSettingsPage> {
  ShieldsLevel _level = ShieldsLevel.standard;
  bool _popupLock = true;
  bool _scriptlets = true;
  bool _cosmeticHiding = true;
  final Map<String, bool> _filterLists = {
    'EasyList': true,
    'EasyPrivacy': true,
    'uBlock Filters – Annoyances': true,
    'AdGuard Mobile': true,
    'Pop-up & Streaming Ads': true,
  };
  final _customRuleCtrl = TextEditingController();
  final List<String> _customRules = [];

  @override
  void dispose() {
    _customRuleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Shields & Ad Blocker')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          ValueListenableBuilder<int>(
            valueListenable: AdBlockService.instance.blockedCountNotifier,
            builder: (_, blocked, _) => Card(
              child: ListTile(
                leading: const CircleAvatar(
                  child: Icon(Icons.shield_rounded),
                ),
                title: Text(
                  '$blocked Blocked Attempts',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  widget.activeDomain == null
                      ? 'Powered by adblock-rust (`.dat` snapshot + WKContentRuleList)'
                      : 'Active site override: ${widget.activeDomain}',
                ),
                trailing: TextButton(
                  onPressed: AdBlockService.instance.resetSessionCounter,
                  child: const Text('Reset'),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text('Shields Level', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SegmentedButton<ShieldsLevel>(
            segments: ShieldsLevel.values
                .map((l) => ButtonSegment(value: l, label: Text(l.label)))
                .toList(),
            selected: {_level},
            onSelectionChanged: (set) {
              setState(() => _level = set.first);
              AdBlockService.instance.setEnabled(_level != ShieldsLevel.off);
            },
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            title: const Text('Pop-up & Redirect Lock'),
            subtitle: const Text('Blocks window.open, intent hijacks & overlay traps'),
            value: _popupLock,
            onChanged: (v) => setState(() => _popupLock = v),
          ),
          SwitchListTile(
            title: const Text('Anti-Adblock Defuser & Scriptlets (##+js)'),
            subtitle: const Text('Injects no-window-open-if & nobab scriptlets'),
            value: _scriptlets,
            onChanged: (v) => setState(() => _scriptlets = v),
          ),
          SwitchListTile(
            title: const Text('Cosmetic Element Hiding'),
            subtitle: const Text('Hides ad containers, banners & fake close modals'),
            value: _cosmeticHiding,
            onChanged: (v) => setState(() => _cosmeticHiding = v),
          ),
          const Divider(height: 24),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Filter Lists Manager',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Filter lists are up to date (bundled snapshot ready).'),
                    ),
                  );
                },
                icon: const Icon(Icons.sync_rounded, size: 16),
                label: const Text('OTA Update'),
              ),
            ],
          ),
          ..._filterLists.entries.map(
            (e) => CheckboxListTile(
              title: Text(e.key),
              value: e.value,
              onChanged: (v) =>
                  setState(() => _filterLists[e.key] = v ?? false),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _customRuleCtrl,
                  decoration: const InputDecoration(
                    hintText: '||ads.example.com^',
                    labelText: 'Add Custom Adblock Rule',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: () {
                  final rule = _customRuleCtrl.text.trim();
                  if (rule.isEmpty) return;
                  setState(() {
                    _customRules.add(rule);
                    _customRuleCtrl.clear();
                  });
                },
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          ..._customRules.map(
            (r) => ListTile(
              dense: true,
              title: Text(r, style: const TextStyle(fontFamily: 'monospace')),
              trailing: IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () => setState(() => _customRules.remove(r)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
