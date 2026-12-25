import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/bridge/yomitsu_bridge.dart';
import '../../core/storage/secure_vault.dart';

/// Anonymous Device Key Sync, Discord Rich Presence, and 7 External Trackers
/// with real OAuth/Token storage inside `SecureVault`, live status badges, and
/// last-sync timestamps.
class TrackersSyncPage extends StatefulWidget {
  const TrackersSyncPage({super.key});

  @override
  State<TrackersSyncPage> createState() => _TrackersSyncPageState();
}

class _TrackersSyncPageState extends State<TrackersSyncPage> {
  static const List<({String id, String name, String hint, String authUrl})>
      _trackers = [
    (
      id: 'anilist',
      name: 'AniList',
      hint: 'Anime, Donghua & Manga (GraphQL Bearer)',
      authUrl: 'https://anilist.co/settings/developer',
    ),
    (
      id: 'mal',
      name: 'MyAnimeList',
      hint: 'Anime & Manga (OAuth2 Access Token)',
      authUrl: 'https://myanimelist.net/apiconfig',
    ),
    (
      id: 'kitsu',
      name: 'Kitsu',
      hint: 'Anime & Manga (Bearer Token)',
      authUrl: 'https://kitsu.io/settings/account',
    ),
    (
      id: 'shikimori',
      name: 'Shikimori',
      hint: 'Anime & Manga (OAuth Token)',
      authUrl: 'https://shikimori.one/oauth/applications',
    ),
    (
      id: 'comick',
      name: 'ComicK',
      hint: 'Manga & Manhwa (API Token)',
      authUrl: 'https://comick.io/',
    ),
    (
      id: 'mangabaka',
      name: 'MangaBaka',
      hint: 'Comics & Doujin (API Token)',
      authUrl: 'https://mangabaka.dev/',
    ),
    (
      id: 'hardcover',
      name: 'Hardcover',
      hint: 'Books & Web Novels (Bearer Token)',
      authUrl: 'https://hardcover.app/account/api',
    ),
  ];

  final Map<String, bool> _autoTrack = {};
  final Map<String, String> _lastSync = {};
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
    for (final t in _trackers) {
      final token = await SecureVault.instance.read('tracker_token_${t.id}');
      if (token != null && token.trim().isNotEmpty) {
        _connected.add(t.id);
      } else if (prefs.getBool('v3_connected_${t.id}') == true) {
        _connected.add(t.id);
      }
      _autoTrack[t.id] = prefs.getBool('v3_autotrack_${t.id}') ?? true;
      _lastSync[t.id] = prefs.getString('v31_lastsync_${t.id}') ?? 'Not synced yet';
    }
    if (!mounted) return;
    setState(() {
      _deviceKey = key;
      _discordRpc = prefs.getBool('v3_discord_rpc') ?? false;
    });
  }

  Future<void> _configureToken(
      ({String id, String name, String hint, String authUrl}) t) async {
    final existing = await SecureVault.instance.read('tracker_token_${t.id}');
    final ctrl = TextEditingController(text: existing ?? '');
    if (!mounted) return;
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Connect ${t.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Paste your ${t.name} OAuth/API token (stored encrypted in local SecureVault).',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 8),
            SelectableText(
              t.authUrl,
              style: const TextStyle(fontSize: 11, color: Color(0xFF00E5FF)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: '${t.name} Access Token',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          if (_connected.contains(t.id))
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'disconnect'),
              child: const Text('Disconnect',
                  style: TextStyle(color: Colors.redAccent)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Save Token'),
          ),
        ],
      ),
    );

    final prefs = await SharedPreferences.getInstance();
    if (action == 'disconnect') {
      await SecureVault.instance.delete('tracker_token_${t.id}');
      await prefs.setBool('v3_connected_${t.id}', false);
      setState(() => _connected.remove(t.id));
    } else if (action == 'save' && ctrl.text.trim().isNotEmpty) {
      await SecureVault.instance.write('tracker_token_${t.id}', ctrl.text.trim());
      await prefs.setBool('v3_connected_${t.id}', true);
      final now = DateTime.now().toIso8601String().substring(0, 16).replaceFirst('T', ' ');
      await prefs.setString('v31_lastsync_${t.id}', now);
      setState(() {
        _connected.add(t.id);
        _lastSync[t.id] = now;
      });
    }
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
                    'Encrypted with ChaCha20-Poly1305 in native Rust builds.',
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
            subtitle: const Text('Respects Auto-Incognito & Hide NSFW'),
            value: _discordRpc,
            onChanged: (v) async {
              setState(() => _discordRpc = v);
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('v3_discord_rpc', v);
            },
          ),
          const Divider(height: 24),
          const Text(
            'External Trackers (7) — OAuth / Token Setup',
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
                        Icon(
                          isConn
                              ? Icons.verified_rounded
                              : Icons.link_off_rounded,
                          color: isConn
                              ? const Color(0xFF10B981)
                              : Colors.white38,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              Text(
                                isConn
                                    ? 'Connected • Last sync: ${_lastSync[t.id]}'
                                    : t.hint,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        FilledButton.tonal(
                          onPressed: () => _configureToken(t),
                          child: Text(isConn ? 'Manage' : 'Link'),
                        ),
                      ],
                    ),
                    if (isConn)
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Auto-scrobble on chapter / 80%+ ep'),
                        value: _autoTrack[t.id] ?? true,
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
