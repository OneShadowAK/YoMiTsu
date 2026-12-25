import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/bridge/yomitsu_bridge.dart';
import '../../core/storage/secure_vault.dart';

class DiscussionMessage {
  const DiscussionMessage({
    required this.id,
    required this.channel,
    required this.author,
    required this.badge,
    required this.body,
    required this.timestamp,
    this.embeddedCardTitle,
  });

  final String id;
  final String channel;
  final String author;
  final String badge;
  final String body;
  final String timestamp;
  final String? embeddedCardTitle;

  Map<String, dynamic> toJson() => {
        'id': id,
        'channel': channel,
        'author': author,
        'badge': badge,
        'body': body,
        'timestamp': timestamp,
        'embeddedCardTitle': embeddedCardTitle,
      };

  factory DiscussionMessage.fromJson(Map<String, dynamic> m) =>
      DiscussionMessage(
        id: m['id'] as String? ?? '',
        channel: m['channel'] as String? ?? 'general',
        author: m['author'] as String? ?? 'Reader',
        badge: m['badge'] as String? ?? 'Member',
        body: m['body'] as String? ?? '',
        timestamp: m['timestamp'] as String? ?? '',
        embeddedCardTitle: m['embeddedCardTitle'] as String?,
      );
}

/// Discord-inspired Community Discussion Hub with profiles, topic channels,
/// embedded series cards, and cryptographic identity key backup/export/erasure.
class DiscussionHubTab extends StatefulWidget {
  const DiscussionHubTab({super.key});

  @override
  State<DiscussionHubTab> createState() => _DiscussionHubTabState();
}

class _DiscussionHubTabState extends State<DiscussionHubTab> {
  static const _kMessages = 'v3_discussion_messages';
  static const _kProfileName = 'v3_discussion_nickname';

  final List<String> _channels = ['general', 'spoilers', 'source-fixes'];
  String _activeChannel = 'general';
  String _nickname = 'Explorer';
  String? _identityKey;
  final _msgCtrl = TextEditingController();
  List<DiscussionMessage> _messages = const [
    DiscussionMessage(
      id: 'seed-1',
      channel: 'general',
      author: 'YoMiTsu Bot',
      badge: 'Official',
      body:
          'Welcome to YoMiTsu Discussion! Create your profile, pick a channel, or share embedded chapter recommendations.',
      timestamp: 'Now',
      embeddedCardTitle: 'YoMiTsu One Novel — Welcome Showcase',
    ),
    DiscussionMessage(
      id: 'seed-2',
      channel: 'source-fixes',
      author: 'Audit Bot',
      badge: 'Telemetry',
      body:
          'v3.0 source audit complete: 243 sources migrated to yomitsu-parsers/sources_bundle.json (148 live, 11 auto-repaired via mirror failover).',
      timestamp: 'Now',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final savedName = prefs.getString(_kProfileName);
    final rawMsgs = prefs.getString(_kMessages);
    var idKey = await SecureVault.instance.read(SecureVault.keyDiscussionIdentity);
    if (idKey == null || idKey.isEmpty) {
      idKey = YoMiTsuBridge.instance.generateDeviceKey();
      await SecureVault.instance.write(SecureVault.keyDiscussionIdentity, idKey);
    }
    if (!mounted) return;
    setState(() {
      if (savedName != null && savedName.isNotEmpty) _nickname = savedName;
      _identityKey = idKey;
      if (rawMsgs != null) {
        try {
          _messages = (jsonDecode(rawMsgs) as List<dynamic>)
              .map((e) => DiscussionMessage.fromJson(e as Map<String, dynamic>))
              .toList();
        } catch (_) {}
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    final msg = DiscussionMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      channel: _activeChannel,
      author: _nickname,
      badge: 'Reader',
      body: text,
      timestamp: TimeOfDay.now().format(context),
    );
    setState(() {
      _messages = [..._messages, msg];
      _msgCtrl.clear();
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kMessages,
      jsonEncode(_messages.map((m) => m.toJson()).toList()),
    );
  }

  Future<void> _showProfileAndKeyDialog() async {
    final ctrl = TextEditingController(text: _nickname);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Profile & Identity Key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(labelText: 'Nickname'),
            ),
            const SizedBox(height: 12),
            const Text(
              'Cryptographic Identity Key (encrypted in vault):',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            SelectableText(
              _identityKey == null
                  ? 'Loading...'
                  : '${_identityKey!.substring(0, 16)}…${_identityKey!.substring(_identityKey!.length - 8)}',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              if (_identityKey != null) {
                await Clipboard.setData(ClipboardData(text: _identityKey!));
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Copy Key'),
          ),
          TextButton(
            onPressed: () async {
              final fresh = YoMiTsuBridge.instance.generateDeviceKey();
              await SecureVault.instance
                  .write(SecureVault.keyDiscussionIdentity, fresh);
              if (mounted) setState(() => _identityKey = fresh);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Rotate / Erase'),
          ),
          FilledButton(
            onPressed: () async {
              final next = ctrl.text.trim();
              if (next.isNotEmpty) {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString(_kProfileName, next);
                if (mounted) setState(() => _nickname = next);
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _messages.where((m) => m.channel == _activeChannel).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _channels.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final ch = _channels[idx];
                      return ChoiceChip(
                        label: Text('#$ch'),
                        selected: ch == _activeChannel,
                        onSelected: (_) => setState(() => _activeChannel = ch),
                      );
                    },
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.key_rounded),
                tooltip: 'Profile & Cryptographic Identity Key',
                onPressed: _showProfileAndKeyDialog,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: visible.length,
            itemBuilder: (_, idx) {
              final m = visible[idx];
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            m.author,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              m.badge,
                              style: const TextStyle(fontSize: 10),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            m.timestamp,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(m.body),
                      if (m.embeddedCardTitle != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border(
                              left: BorderSide(
                                width: 3,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            color: Colors.white.withValues(alpha: 0.04),
                          ),
                          child: Text(
                            m.embeddedCardTitle!,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _msgCtrl,
                  onSubmitted: (_) => _sendMessage(),
                  decoration: InputDecoration(
                    hintText: 'Message #$_activeChannel...',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sendMessage,
                icon: const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
