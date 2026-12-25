import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/bridge/yomitsu_bridge.dart';
import '../../core/storage/secure_vault.dart';

/// Anonymous Device Key Sync, Discord Rich Presence, and 7 External Trackers.
class TrackersSyncPage extends StatefulWidget {
  const TrackersSyncPage({super.key});

  @override
  State<TrackersSyncPage> createState() => _TrackersSyncPageState();
}

class _TrackersSyncPageState extends State<TrackersSyncPage> {
  static const List<({String id, String name, String hint})> _trackers = [
    (id: 'anilist', name: 'AniList', hint: 'Anime, Donghua & Manga'),
    (id: 'kitsu', name: 'Kitsu', hint: 'Anime & Manga'),
    (id: 'mal', name: 'MyAnimeList', hint: 'Anime & Manga'),
    (id: 'shikimori', name: 'Shikimori', hint: 'Anime & Manga'),
    (id: 'comick', name: 'ComicK', hint: 'Manga & Manhwa'),
    (id: 'mangabaka', name: 'MangaBaka', hint: 'Comics & Doujin'),
    (id: 'hardcover', name: 'Hardcover', hint: 'Books & Web Novels'),
  ];

  final Map<String, bool> _autoTrack = {};
  final Set<String> _connected = {};
  bool _discordRpc = false;
  String? _deviceKey;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    var key = await SecureVault.instance.read(SecureVault.keySyncDeviceKey);
    if (key == null || key.isEmpty) {
      key = YoMiTsuBridge.instance.generateDeviceKey();
      await SecureVault.instance.write(SecureVault.keySyncDeviceKey, key);
    }
    if (!mounted) return;
    setState(() {
      _deviceKey = key;
      _discordRpc = prefs.getBool('v3_discord_rpc') ?? false;
      for (final t in _trackers) {
        _autoTrack[t.id] = prefs.getBool('v3_autotrack_${t.id}') ?? false;
        if (prefs.getBool('v3_connected_${t.id}') == true) {
          _connected.add(t.id);
        }
      }
    });
  }

  Future<void> _toggleConnected(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final next = !_connected.contains(id);
    setState(() {
      if (next) {
        _connected.add(id);
      } else {
        _connected.remove(id);
      }
    });
    await prefs.setBool('v3_connected_$id', next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Accounts, Trackers & Sync')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.sync_lock_rounded),
                      SizedBox(width: 8),
                      Text(
                        'Cross-Device Anonymous Sync',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Encrypted with ChaCha20-Poly1305 in native Rust builds. Zero email or password required.',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    _deviceKey == null
                        ? 'Generating device key...'
                        : 'Device Key: ${_deviceKey!.substring(0, 16)}…${_deviceKey!.substring(_deviceKey!.length - 8)}',
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _deviceKey == null
                            ? null
                            : () {
                                Clipboard.setData(ClipboardData(text: _deviceKey!));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Device Key copied')),
                                );
                              },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copy Key'),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () async {
                          final fresh = YoMiTsuBridge.instance.generateDeviceKey();
                          await SecureVault.instance
                              .write(SecureVault.keySyncDeviceKey, fresh);
                          if (mounted) setState(() => _deviceKey = fresh);
                        },
                        child: const Text('Rotate Key'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            title: const Text('Discord Rich Presence'),
            subtitle: const Text('Respects Auto-Incognito & Hide NSFW from Discord RPC'),
            value: _discordRpc,
            onChanged: (v) async {
              setState(() => _discordRpc = v);
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('v3_discord_rpc', v);
            },
          ),
          const Divider(height: 24),
          const Text(
            'External Trackers (7)',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ..._trackers.map((t) {
            final isConn = _connected.contains(t.id);
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(t.hint, style: Theme.of(context).textTheme.bodySmall),
                            ],
                          ),
                        ),
                        FilledButton.tonal(
                          onPressed: () => _toggleConnected(t.id),
                          child: Text(isConn ? 'Connected' : 'Link'),
                        ),
                      ],
                    ),
                    if (isConn)
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Auto-track when reading/watching'),
                        value: _autoTrack[t.id] ?? false,
                        onChanged: (v) async {
                          setState(() => _autoTrack[t.id] = v);
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setBool('v3_autotrack_${t.id}', v);
                        },
                      ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
