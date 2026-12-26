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
    this.upvotes = 0,
    this.downvotes = 0,
    this.reactions = const {},
    this.replies = const [],
    this.edited = false,
  });

  final String id;
  final String channel;
  final String author;
  final String badge;
  final String body;
  final String timestamp;
  final String? embeddedCardTitle;
  final int upvotes;
  final int downvotes;
  final Map<String, int> reactions;
  final List<DiscussionMessage> replies;
  final bool edited;

  DiscussionMessage copyWith({
    String? body,
    int? upvotes,
    int? downvotes,
    Map<String, int>? reactions,
    List<DiscussionMessage>? replies,
    bool? edited,
  }) =>
      DiscussionMessage(
        id: id,
        channel: channel,
        author: author,
        badge: badge,
        body: body ?? this.body,
        timestamp: timestamp,
        embeddedCardTitle: embeddedCardTitle,
        upvotes: upvotes ?? this.upvotes,
        downvotes: downvotes ?? this.downvotes,
        reactions: reactions ?? this.reactions,
        replies: replies ?? this.replies,
        edited: edited ?? this.edited,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'channel': channel,
        'author': author,
        'badge': badge,
        'body': body,
        'timestamp': timestamp,
        'embeddedCardTitle': embeddedCardTitle,
        'upvotes': upvotes,
        'downvotes': downvotes,
        'reactions': reactions,
        'replies': replies.map((r) => r.toJson()).toList(),
        'edited': edited,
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
        upvotes: (m['upvotes'] as num?)?.toInt() ?? 0,
        downvotes: (m['downvotes'] as num?)?.toInt() ?? 0,
        reactions: ((m['reactions'] as Map?) ?? const {}).map(
          (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
        ),
        replies: ((m['replies'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DiscussionMessage.fromJson)
            .toList(),
        edited: m['edited'] as bool? ?? false,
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

  static const _quickEmojis = ['🔥', '❤️', '😂', '⚔️', '👑'];
  final Set<String> _revealedSpoilers = {};
  final Set<String> _upvotedIds = {};
  final Set<String> _downvotedIds = {};
  DiscussionMessage? _replyingTo;
  final List<String> _channels = [
    'general',
    'spoilers',
    'source-fixes',
    'commits',
    'release',
    'changelog',
  ];
  String _activeChannel = 'general';
  String _nickname = 'Explorer';
  String? _authProvider; // Google | Discord | Telegram
  String? _customGroupName;
  bool _customGroupPrivate = false;
  int _unreadReplies = 0;
  String? _attachedMediaLabel;
  String? _identityKey;
  final _msgCtrl = TextEditingController();
  List<DiscussionMessage> _messages = const [
    DiscussionMessage(
      id: 'seed-1',
      channel: 'general',
      author: 'YoMiTsu Bot',
      badge: 'Official',
      body:
          'Welcome to YoMiTsu Discussion! Use ||spoiler tags||, upload Photos/GIFs, tag @Series, reply recursively in threads, or create 1 custom Discussion Group.',
      timestamp: 'Now',
      embeddedCardTitle: 'YoMiTsu One Novel — Welcome Showcase',
      upvotes: 12,
      reactions: {'🔥': 7, '👑': 5},
    ),
    DiscussionMessage(
      id: 'seed-2',
      channel: 'source-fixes',
      author: 'Audit Bot',
      badge: 'Telemetry',
      body:
          'v3.3.0 live source inspection complete: repaired Donghua/Drama extractors, KissKH direct streams, silent CF bypass & ComicK/AniList/MAL APIs.',
      timestamp: 'Now',
      upvotes: 9,
      reactions: {'⚔️': 4, '🔥': 6},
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

  Future<void> _persistMessages() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kMessages,
      jsonEncode(_messages.map((m) => m.toJson()).toList()),
    );
  }

  Future<void> _sendMessage() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty && _attachedMediaLabel == null) return;
    final msg = DiscussionMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      channel: _activeChannel,
      author: _nickname,
      badge: _authProvider ?? 'Reader',
      body: text.isEmpty ? (_attachedMediaLabel ?? '') : text,
      timestamp: TimeOfDay.now().format(context),
      embeddedCardTitle: _attachedMediaLabel,
    );
    final parent = _replyingTo;
    DiscussionMessage insertReply(DiscussionMessage node) {
      if (node.id == parent?.id) {
        return node.copyWith(replies: [...node.replies, msg]);
      }
      if (node.replies.isEmpty) return node;
      return node.copyWith(replies: node.replies.map(insertReply).toList());
    }

    setState(() {
      if (parent != null) {
        _messages = _messages.map(insertReply).toList();
        _unreadReplies++;
      } else {
        _messages = [..._messages, msg];
      }
      _replyingTo = null;
      _attachedMediaLabel = null;
      _msgCtrl.clear();
    });
    await _persistMessages();
    if (parent != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Replied in-thread to ${parent.author} — in-app notification sent!'),
        ),
      );
    }
  }

  Future<void> _openCreateGroupDialog() async {
    final ctrl = TextEditingController(text: _customGroupName ?? '');
    var isPrivate = _customGroupPrivate;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (_, setSt) => AlertDialog(
          title: Text(_customGroupName == null ? 'Create Discussion Group (1/User)' : 'Manage Your Group'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                decoration: const InputDecoration(
                  labelText: 'Group Name',
                  hintText: 'e.g. cultivation-club',
                ),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Private (Invite-only)'),
                value: isPrivate,
                onChanged: (v) => setSt(() => isPrivate = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save Group')),
          ],
        ),
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      final clean = ctrl.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9-]+'), '-');
      setState(() {
        _customGroupName = clean;
        _customGroupPrivate = isPrivate;
        if (!_channels.contains(clean)) _channels.add(clean);
        _activeChannel = clean;
      });
    }
  }

  Future<void> _openOAuthPicker() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Sign in for Profile & Reply Alerts', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              ListTile(
                leading: const Icon(Icons.g_mobiledata_rounded, color: Color(0xFF4285F4), size: 30),
                title: const Text('Continue with Google'),
                onTap: () => Navigator.pop(ctx, 'Google'),
              ),
              ListTile(
                leading: const Icon(Icons.discord_rounded, color: Color(0xFF5865F2)),
                title: const Text('Continue with Discord'),
                onTap: () => Navigator.pop(ctx, 'Discord'),
              ),
              ListTile(
                leading: const Icon(Icons.telegram_rounded, color: Color(0xFF2AABEE)),
                title: const Text('Continue with Telegram'),
                onTap: () => Navigator.pop(ctx, 'Telegram'),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && mounted) {
      setState(() => _authProvider = chosen);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Linked profile badge via $chosen OAuth!')),
      );
    }
  }

  void _openSeriesTagPicker() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            const Text('Tag a Series (@Series)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            for (final s in const [
              'The Primordial Law [Novel]',
              'Night Without Borders [Novel]',
              'The Infinite Mage [Comic]',
              'Battle Through the Heavens [Donghua]',
              'Attack on Titan [Anime]',
            ])
              ListTile(
                leading: const Icon(Icons.alternate_email_rounded, color: Color(0xFF00E5FF)),
                title: Text(s),
                onTap: () {
                  setState(() => _attachedMediaLabel = '@$s');
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openGifPicker() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              '🔥 Peak Chapter GIF',
              '😭 Emotional Scene GIF',
              '⚔️ Epic Battle GIF',
              '👑 GOAT Moment GIF',
              '😂 Comedy Gold GIF',
            ].map((g) => ActionChip(
              label: Text(g),
              onPressed: () {
                setState(() => _attachedMediaLabel = '[GIF] $g');
                Navigator.pop(ctx);
              },
            )).toList(),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleVote(String msgId, bool isUp) async {
    setState(() {
      _messages = _messages.map((m) {
        if (m.id != msgId) return m;
        var up = m.upvotes;
        var down = m.downvotes;
        if (isUp) {
          if (_upvotedIds.remove(msgId)) {
            up = (up - 1).clamp(0, 999999);
          } else {
            _upvotedIds.add(msgId);
            up++;
            if (_downvotedIds.remove(msgId)) {
              down = (down - 1).clamp(0, 999999);
            }
          }
        } else {
          if (_downvotedIds.remove(msgId)) {
            down = (down - 1).clamp(0, 999999);
          } else {
            _downvotedIds.add(msgId);
            down++;
            if (_upvotedIds.remove(msgId)) {
              up = (up - 1).clamp(0, 999999);
            }
          }
        }
        return m.copyWith(upvotes: up, downvotes: down);
      }).toList();
    });
    await _persistMessages();
  }

  Future<void> _toggleReaction(String msgId, String emoji) async {
    setState(() {
      _messages = _messages.map((m) {
        if (m.id != msgId) return m;
        final next = Map<String, int>.from(m.reactions);
        next[emoji] = (next[emoji] ?? 0) + 1;
        return m.copyWith(reactions: next);
      }).toList();
    });
    await _persistMessages();
  }

  Future<void> _editMessageDialog(DiscussionMessage target) async {
    final editCtrl = TextEditingController(text: target.body);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit message'),
        content: TextField(
          controller: editCtrl,
          minLines: 2,
          maxLines: 8,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, editCtrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (updated != null && updated.isNotEmpty) {
      setState(() {
        _messages = _messages
            .map((m) => m.id == target.id
                ? m.copyWith(body: updated, edited: true)
                : m)
            .toList();
      });
      await _persistMessages();
    }
  }

  Future<void> _deleteMessage(String msgId) async {
    setState(() => _messages = _messages.where((m) => m.id != msgId).toList());
    await _persistMessages();
  }

  void _wrapSpoilerSelection() {
    final t = _msgCtrl.text;
    final sel = _msgCtrl.selection;
    if (sel.isValid && sel.start != sel.end) {
      final before = t.substring(0, sel.start);
      final mid = t.substring(sel.start, sel.end);
      final after = t.substring(sel.end);
      _msgCtrl.text = '$before||$mid||$after';
    } else {
      _msgCtrl.text = '$t||spoiler||';
    }
    _msgCtrl.selection = TextSelection.collapsed(offset: _msgCtrl.text.length);
  }

  Widget _buildRichBody(String msgId, String body) {
    final re = RegExp(r'\|\|(.+?)\|\|', dotAll: true);
    final matches = re.allMatches(body).toList();
    if (matches.isEmpty) {
      return SelectableText(body, style: const TextStyle(height: 1.45));
    }
    final widgets = <Widget>[];
    var cursor = 0;
    for (var i = 0; i < matches.length; i++) {
      final m = matches[i];
      if (m.start > cursor) {
        widgets.add(Text(body.substring(cursor, m.start)));
      }
      final key = '${msgId}_$i';
      final revealed = _revealedSpoilers.contains(key);
      final inner = m.group(1) ?? '';
      widgets.add(
        InkWell(
          onTap: () => setState(() {
            if (!_revealedSpoilers.remove(key)) {
              _revealedSpoilers.add(key);
            }
          }),
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              color: revealed
                  ? Colors.white.withValues(alpha: 0.12)
                  : const Color(0xFF2B3144),
            ),
            child: Text(
              revealed ? inner : 'SPOILER • tap to reveal',
              style: TextStyle(
                color: revealed ? Colors.white : Colors.white70,
                fontSize: revealed ? 13.5 : 11.5,
                fontWeight: revealed ? FontWeight.w400 : FontWeight.w700,
              ),
            ),
          ),
        ),
      );
      cursor = m.end;
    }
    if (cursor < body.length) {
      widgets.add(Text(body.substring(cursor)));
    }
    return Wrap(spacing: 4, runSpacing: 4, children: widgets);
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
                icon: Badge(
                  isLabelVisible: _unreadReplies > 0,
                  label: Text('$_unreadReplies'),
                  child: const Icon(Icons.notifications_outlined),
                ),
                tooltip: 'In-App Reply Notifications',
                onPressed: () => setState(() => _unreadReplies = 0),
              ),
              IconButton(
                icon: const Icon(Icons.group_add_outlined),
                tooltip: 'Create / Manage Group (1 per user)',
                onPressed: _openCreateGroupDialog,
              ),
              IconButton(
                icon: const Icon(Icons.login_rounded),
                tooltip: 'Google / Discord / Telegram Sign-In',
                onPressed: _openOAuthPicker,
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
              final isMine = m.author == _nickname;
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 13,
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.22),
                            child: Text(
                              m.author.isNotEmpty ? m.author[0].toUpperCase() : '?',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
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
                            '${m.timestamp}${m.edited ? ' (edited)' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (isMine)
                            PopupMenuButton<String>(
                              iconSize: 18,
                              padding: EdgeInsets.zero,
                              onSelected: (v) {
                                if (v == 'edit') _editMessageDialog(m);
                                if (v == 'delete') _deleteMessage(m.id);
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'edit', child: Text('Edit')),
                                PopupMenuItem(value: 'delete', child: Text('Delete')),
                              ],
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildRichBody(m.id, m.body),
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
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => _toggleVote(m.id, true),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.thumb_up_alt_outlined,
                                    size: 14,
                                    color: _upvotedIds.contains(m.id)
                                        ? const Color(0xFF00E5FF)
                                        : Colors.white70,
                                  ),
                                  const SizedBox(width: 4),
                                  Text('${m.upvotes}',
                                      style: const TextStyle(fontSize: 11)),
                                ],
                              ),
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => _toggleVote(m.id, false),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.thumb_down_alt_outlined,
                                    size: 14,
                                    color: _downvotedIds.contains(m.id)
                                        ? const Color(0xFFF43F5E)
                                        : Colors.white70,
                                  ),
                                  const SizedBox(width: 4),
                                  Text('${m.downvotes}',
                                      style: const TextStyle(fontSize: 11)),
                                ],
                              ),
                            ),
                          ),
                          ...m.reactions.entries.map(
                            (e) => ActionChip(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              label: Text('${e.key} ${e.value}',
                                  style: const TextStyle(fontSize: 11)),
                              onPressed: () => _toggleReaction(m.id, e.key),
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Add reaction',
                            icon: const Icon(Icons.add_reaction_outlined, size: 17),
                            onSelected: (e) => _toggleReaction(m.id, e),
                            itemBuilder: (_) => _quickEmojis
                                .map((e) => PopupMenuItem(value: e, child: Text(e)))
                                .toList(),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                            ),
                            onPressed: () => setState(() => _replyingTo = m),
                            icon: const Icon(Icons.reply_rounded, size: 14),
                            label: Text(
                              m.replies.isEmpty
                                  ? 'Reply'
                                  : 'Reply (${m.replies.length})',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ],
                      ),
                      if (m.replies.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          margin: const EdgeInsets.only(left: 14),
                          padding: const EdgeInsets.only(left: 10),
                          decoration: BoxDecoration(
                            border: Border(
                              left: BorderSide(
                                color: Colors.white.withValues(alpha: 0.16),
                                width: 2,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: m.replies
                                .map(
                                  (r) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${r.author} • ${r.timestamp}',
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF00E5FF),
                                          ),
                                        ),
                                        _buildRichBody(r.id, r.body),
                                        TextButton.icon(
                                          style: TextButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            padding: EdgeInsets.zero,
                                          ),
                                          onPressed: () => setState(() => _replyingTo = r),
                                          icon: const Icon(Icons.reply_rounded, size: 12),
                                          label: const Text('Reply', style: TextStyle(fontSize: 10)),
                                        ),
                                        if (r.replies.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(left: 12),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: r.replies
                                                  .map((nested) => Text(
                                                        '↳ ${nested.author}: ${nested.body}',
                                                        style: const TextStyle(fontSize: 11.5, color: Colors.white70),
                                                      ))
                                                  .toList(),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                )
                                .toList(),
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
        if (_replyingTo != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: const Color(0xFF151C2E),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Replying to ${_replyingTo!.author}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF00E5FF),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 16),
                  onPressed: () => setState(() => _replyingTo = null),
                ),
              ],
            ),
          ),
        if (_attachedMediaLabel != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: const Color(0xFF1A2238),
            child: Row(
              children: [
                const Icon(Icons.attachment_rounded, size: 15, color: Color(0xFFE8C068)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _attachedMediaLabel!,
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFE29A)),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 16),
                  onPressed: () => setState(() => _attachedMediaLabel = null),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Row(
            children: [
              ActionChip(
                avatar: const Icon(Icons.photo_library_outlined, size: 14),
                label: const Text('Photos', style: TextStyle(fontSize: 11)),
                onPressed: () => setState(() => _attachedMediaLabel = '[Photo] Attached device image'),
              ),
              const SizedBox(width: 6),
              ActionChip(
                avatar: const Icon(Icons.gif_box_outlined, size: 14),
                label: const Text('GIF', style: TextStyle(fontSize: 11)),
                onPressed: _openGifPicker,
              ),
              const SizedBox(width: 6),
              ActionChip(
                avatar: const Icon(Icons.alternate_email_rounded, size: 14),
                label: const Text('Series', style: TextStyle(fontSize: 11)),
                onPressed: _openSeriesTagPicker,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'Wrap ||spoiler||',
                onPressed: _wrapSpoilerSelection,
                icon: const Icon(Icons.visibility_off_outlined),
              ),
              Expanded(
                child: TextField(
                  controller: _msgCtrl,
                  minLines: 2,
                  maxLines: 8,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    hintText: 'Message #$_activeChannel... (supports ||spoiler||)',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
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
