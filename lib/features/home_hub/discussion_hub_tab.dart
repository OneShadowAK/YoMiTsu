import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/bridge/yomitsu_bridge.dart';
import '../../core/config/github_config.dart';
import '../../core/storage/secure_vault.dart';
import '../../features/auth/social_auth_service.dart';
import '../portal/panel_status_notice_card.dart';
import '../../ui/core/yomitsu_toast.dart';

class DiscussionMessage {
  const DiscussionMessage({
    required this.id,
    this.serverId = 'yomitsu',
    required this.channel,
    required this.author,
    required this.badge,
    required this.body,
    required this.timestamp,
    this.embeddedCardTitle,
    this.attachmentKind,
    this.upvotes = 0,
    this.downvotes = 0,
    this.reactions = const {},
    this.replies = const [],
    this.edited = false,
  });

  final String id;
  final String serverId;
  final String channel;
  final String author;
  final String badge;
  final String body;
  final String timestamp;
  final String? embeddedCardTitle;
  final String? attachmentKind; // photo | poll | thread | series | file | gif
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
        serverId: serverId,
        channel: channel,
        author: author,
        badge: badge,
        body: body ?? this.body,
        timestamp: timestamp,
        embeddedCardTitle: embeddedCardTitle,
        attachmentKind: attachmentKind,
        upvotes: upvotes ?? this.upvotes,
        downvotes: downvotes ?? this.downvotes,
        reactions: reactions ?? this.reactions,
        replies: replies ?? this.replies,
        edited: edited ?? this.edited,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'serverId': serverId,
        'channel': channel,
        'author': author,
        'badge': badge,
        'body': body,
        'timestamp': timestamp,
        'embeddedCardTitle': embeddedCardTitle,
        'attachmentKind': attachmentKind,
        'upvotes': upvotes,
        'downvotes': downvotes,
        'reactions': reactions,
        'replies': replies.map((r) => r.toJson()).toList(),
        'edited': edited,
      };

  factory DiscussionMessage.fromJson(Map<String, dynamic> m) =>
      DiscussionMessage(
        id: m['id'] as String? ?? '',
        serverId: m['serverId'] as String? ?? 'yomitsu',
        channel: m['channel'] as String? ?? 'general',
        author: m['author'] as String? ?? 'Reader',
        badge: m['badge'] as String? ?? 'Member',
        body: m['body'] as String? ?? '',
        timestamp: m['timestamp'] as String? ?? '',
        embeddedCardTitle: m['embeddedCardTitle'] as String?,
        attachmentKind: m['attachmentKind'] as String?,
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

class _ServerDef {
  const _ServerDef({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.shortLabel,
    required this.color,
    this.unread = 0,
    this.isMascot = false,
  });

  final String id;
  final String name;
  final String subtitle;
  final String shortLabel;
  final Color color;
  final int unread;
  final bool isMascot;
}

class _ChannelDef {
  const _ChannelDef(this.id, this.label, {this.isAnnouncement = false, this.isRules = false});
  final String id;
  final String label;
  final bool isAnnouncement;
  final bool isRules;
}

/// Authentic Discord Mobile/Desktop Community Discussion Hub with:
/// - Far-left vertical Server/Group Icon Rail (DMs + YoMiTsu Hub + MTL World + custom group)
/// - Collapsible Channel List Drawer (`YOMITSU APP`, `INFORMATION`, `SERIES CHANNELS`)
///   + sticky bottom user profile bar (avatar, online dot, username, notification bell)
/// - Clean flat cardless Discord message stream (no bulky outer borders)
/// - Multi-line composer with `+` expandable tray (`Photos`, `Poll`, `Thread`, `@Series`, `Files`)
/// - Real platform-aware Google, Discord OAuth2 & Telegram Login via `SocialAuthService`
/// Dedicated standalone route wrapper for the Fluxer-inspired **YoMiTsu Discussion** panel.
class YoMiTsuDiscussionPanelPage extends StatelessWidget {
  const YoMiTsuDiscussionPanelPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'YoMiTsu Discussion',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: const [
          PanelStatusInfoPill(panel: YoMiTsuPanelId.discussion),
        ],
      ),
      body: const DiscussionHubTab(),
    );
  }
}

/// Fluxer-inspired YoMiTsu Discussion hub with isolated custom servers.
class DiscussionHubTab extends StatefulWidget {
  const DiscussionHubTab({super.key});

  @override
  State<DiscussionHubTab> createState() => _DiscussionHubTabState();
}

class _DiscussionHubTabState extends State<DiscussionHubTab> {
  static const _kMessages = 'v3_discussion_messages';
  static const _kProfileName = 'v3_discussion_nickname';

  static const _bgRail = Color(0xFF121318);
  static const _bgDrawer = Color(0xFF1A1B22);
  static const _bgChat = Color(0xFF1E1F27);
  static const _bgComposer = Color(0xFF2B2D38);
  static const _blurple = Color(0xFF5865F2);
  static const _quickEmojis = ['🔥', '❤️', '😂', '⚔️', '👑'];

  static const _appChannels = [
    _ChannelDef('commits', 'commits', isAnnouncement: true),
    _ChannelDef('release', 'release', isAnnouncement: true),
    _ChannelDef('changelog', 'changelog', isAnnouncement: true),
  ];
  static const _infoChannels = [
    _ChannelDef('announcements', 'announcements', isAnnouncement: true),
    _ChannelDef('rules', 'rules', isRules: true),
    _ChannelDef('general', 'general'),
    _ChannelDef('spoilers', 'spoilers'),
    _ChannelDef('source-fixes', 'source-fixes'),
    _ChannelDef('bug-reports', 'bug-reports'),
  ];
  static const _seriesChannels = [
    _ChannelDef('primordial-law', 'primordial-law'),
    _ChannelDef('night-without-borders', 'night-without-borders'),
  ];

  final Set<String> _revealedSpoilers = {};
  final Set<String> _collapsedCategories = {};
  final _msgCtrl = TextEditingController();
  final _channelSearchCtrl = TextEditingController();
  final _chatSearchCtrl = TextEditingController();

  String _activeServerId = 'yomitsu';
  String _activeChannel = 'general';
  bool _drawerOpenMobile = false;
  bool _trayOpen = false;
  bool _showChatSearch = false;
  String _activeTrayTab = 'Photos';
  DiscussionMessage? _replyingTo;
  String? _attachedMediaLabel;
  String? _attachedMediaKind;
  String _nickname = 'Explorer';
  String? _customGroupName;
  bool _customGroupPrivate = false;
  int _unreadReplies = 2;
  String? _identityKey;

  List<DiscussionMessage> _messages = const [
    DiscussionMessage(
      id: 'seed-1',
      serverId: 'yomitsu',
      channel: 'general',
      author: 'YoMiTsu Bot',
      badge: 'APP',
      body:
          'Welcome to YoMiTsu (ヨミツ) Discussion! Tap ← to browse servers & channels, use ||spoiler tags||, or tap + below for Photos, Polls, Threads, @Series, and Files.',
      timestamp: 'Today at 8:00 AM',
      embeddedCardTitle: 'YoMiTsu One Novel — Official Community Showcase',
      attachmentKind: 'series',
      upvotes: 12,
      reactions: {'🔥': 7, '👑': 5},
    ),
    DiscussionMessage(
      id: 'seed-2',
      serverId: 'yomitsu',
      channel: 'general',
      author: 'Shadow',
      badge: 'Creator',
      body:
          'Four worlds into one — Novels, Comics, Donghua, Anime & Drama with unified tracking and instant live translation. Enjoy v3.4.0!',
      timestamp: 'Today at 8:12 AM',
      upvotes: 9,
      reactions: {'⚔️': 4, '❤️': 6},
    ),
    DiscussionMessage(
      id: 'seed-3',
      serverId: 'yomitsu',
      channel: 'commits',
      author: 'GitHub CI',
      badge: 'BOT',
      body:
          'feat(v3.4.0): Kotatsu-Redo comic reader queue & placeholders, 14/14 Donghua sources verified, authentic Discord mobile UI + Social OAuth.',
      timestamp: 'Today at 8:18 AM',
      reactions: {'🔥': 9},
    ),
    DiscussionMessage(
      id: 'seed-4',
      serverId: 'yomitsu',
      channel: 'release',
      author: 'Release Bot',
      badge: 'BOT',
      body:
          'YoMiTsu v3.4.0 builds are triggered for Android APK, Linux tar.gz, Windows zip, macOS DMG, and iOS IPA.',
      timestamp: 'Today at 8:20 AM',
      reactions: {'👑': 8},
    ),
    DiscussionMessage(
      id: 'seed-5',
      serverId: 'yomitsu',
      channel: 'changelog',
      author: 'Changelog Bot',
      badge: 'BOT',
      body:
          '• Kotatsu-Redo sequential page queue & non-exiting chapter divider\n• All 14 Donghua sources verified live (DonghuaWorld API, DonghuaNation, WowTopix)\n• Discord mobile UI + OAuth2 loopback login\n• Unified dark glassmorphic YoMiTsuToast cards',
      timestamp: 'Today at 8:21 AM',
      reactions: {'❤️': 11},
    ),
    DiscussionMessage(
      id: 'seed-6',
      serverId: 'yomitsu',
      channel: 'night-without-borders',
      author: 'Amit',
      badge: 'Discord',
      body:
          'Oh boy, this four-into-one fusion is insane! Latest translated chapters of Night Without Borders are clean and fast.',
      timestamp: 'Today at 5:39 AM',
      reactions: {'🔥': 5, '⚔️': 3},
    ),
    DiscussionMessage(
      id: 'seed-7',
      serverId: 'yomitsu',
      channel: 'source-fixes',
      author: 'Audit Bot',
      badge: 'BOT',
      body:
          'All 14/14 Donghua sources passed live E2E checks: DonghuaWorld JSON API, DonghuaNation inline Dailymotion, WowTopix parent-series hop & MyDonghua defaultEmbed.',
      timestamp: 'Today at 8:15 AM',
      reactions: {'🔥': 6},
    ),
  ];

  @override
  void initState() {
    super.initState();
    SocialAuthService.instance.ensureLoaded();
    _loadState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      PanelStatusNoticeCard.maybeShowOnce(context, YoMiTsuPanelId.discussion);
    });
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _channelSearchCtrl.dispose();
    _chatSearchCtrl.dispose();
    super.dispose();
  }

  List<_ServerDef> get _servers => [
        const _ServerDef(
          id: 'yomitsu',
          name: 'YoMiTsu (ヨミツ)',
          subtitle: '142 Members • Community',
          shortLabel: 'Y',
          color: Color(0xFF5865F2),
          isMascot: true,
        ),
        const _ServerDef(
          id: 'mtl',
          name: 'MTL WORLD',
          subtitle: '35 Members • Community',
          shortLabel: 'MW',
          color: Color(0xFF0EA5E9),
          unread: 1,
        ),
        if (_customGroupName != null)
          _ServerDef(
            id: 'custom_$_customGroupName',
            name: _customGroupName!.toUpperCase(),
            subtitle: _customGroupPrivate ? 'Private Group • 1 Member' : 'Public Group • 1 Member',
            shortLabel: _customGroupName!.substring(0, 1).toUpperCase(),
            color: const Color(0xFF10B981),
          ),
      ];

  _ServerDef get _activeServer => _servers.firstWhere(
        (s) => s.id == _activeServerId,
        orElse: () => _servers.first,
      );

  String get _effectiveDisplayName {
    final p = SocialAuthService.instance.profile;
    return p != null ? p.displayName : _nickname;
  }

  String get _effectiveBadge {
    final p = SocialAuthService.instance.profile;
    return p != null ? p.provider.label : 'Reader';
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
          final parsed = (jsonDecode(rawMsgs) as List<dynamic>)
              .map((e) => DiscussionMessage.fromJson(e as Map<String, dynamic>))
              .toList();
          if (parsed.isNotEmpty) _messages = parsed;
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
      serverId: _activeServerId,
      channel: _activeChannel,
      author: _effectiveDisplayName,
      badge: _effectiveBadge,
      body: text.isEmpty ? (_attachedMediaLabel ?? '') : text,
      timestamp: TimeOfDay.now().format(context),
      embeddedCardTitle: _attachedMediaLabel,
      attachmentKind: _attachedMediaKind,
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
      _attachedMediaKind = null;
      _trayOpen = false;
      _msgCtrl.clear();
    });
    await _persistMessages();
    if (parent != null && mounted) {
      YoMiTsuToast.show(
        context,
        'Replied to ${parent.author}',
        subtitle: 'Added in-thread inside #$_activeChannel',
        kind: YoMiTsuToastKind.tracker,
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
          backgroundColor: const Color(0xFF1A1B22),
          title: Text(_customGroupName == null ? 'Create Discussion Server (1/User)' : 'Manage Your Server'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                decoration: const InputDecoration(
                  labelText: 'Server / Group Name',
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
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      final clean = ctrl.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9-]+'), '-');
      setState(() {
        _customGroupName = clean;
        _customGroupPrivate = isPrivate;
        _activeServerId = 'custom_$clean';
        _activeChannel = 'general';
        _drawerOpenMobile = false;
      });
      if (mounted) {
        YoMiTsuToast.show(
          context,
          'Server "$clean" ready',
          subtitle: isPrivate ? 'Private invite-only group' : 'Public community group',
          kind: YoMiTsuToastKind.success,
        );
      }
    }
  }

  Future<void> _openSocialAuthSheet() async {
    final auth = SocialAuthService.instance;
    await auth.ensureLoaded();
    if (!mounted) return;
    final discordClientCtrl = TextEditingController(text: await auth.getDiscordClientId());
    final discordUserCtrl = TextEditingController();
    final googleClientCtrl = TextEditingController(text: await auth.getGoogleClientId());
    final googleNameCtrl = TextEditingController();
    final googleEmailCtrl = TextEditingController();
    final tgUserCtrl = TextEditingController();
    final tgTokenCtrl = TextEditingController();
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF161923),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => ListenableBuilder(
        listenable: auth,
        builder: (_, _) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              0,
              18,
              18 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Sign In to YoMiTsu Community',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Persists across Discussion, Series Comments, Wiki & Reply Alerts.',
                    style: TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  if (auth.profile != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1F2433),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Color(auth.profile!.provider.argb).withValues(alpha: 0.6)),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: Color(auth.profile!.provider.argb),
                            child: Text(
                              auth.profile!.displayName.characters.first.toUpperCase(),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  auth.profile!.displayName,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  '${auth.profile!.provider.label}${auth.profile!.handle != null ? ' • ${auth.profile!.handle}' : ''}',
                                  style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await auth.signOut();
                              if (mounted) {
                                YoMiTsuToast.show(context, 'Signed out', kind: YoMiTsuToastKind.info);
                              }
                            },
                            child: const Text('Sign out'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  // Discord OAuth2
                  ExpansionTile(
                    initiallyExpanded: true,
                    tilePadding: EdgeInsets.zero,
                    leading: const Icon(Icons.discord_rounded, color: Color(0xFF5865F2)),
                    title: const Text('Discord OAuth2', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    subtitle: const Text('Loopback browser OAuth or instant handle link', style: TextStyle(color: Colors.white54, fontSize: 11)),
                    children: [
                      TextField(
                        controller: discordUserCtrl,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Discord Username (instant link)',
                          hintText: 'e.g. shadowknight',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: discordClientCtrl,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Optional Discord OAuth Client ID (real browser login)',
                          hintText: 'Uses loopback http://127.0.0.1 callback',
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF5865F2)),
                          onPressed: auth.isBusy
                              ? null
                              : () async {
                                  final res = await auth.signInWithDiscord(
                                    customClientId: discordClientCtrl.text,
                                    fallbackUsername: discordUserCtrl.text,
                                  );
                                  if (!mounted) return;
                                  if (res.ok) {
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    YoMiTsuToast.show(
                                      context,
                                      'Signed in via Discord',
                                      subtitle: 'Welcome back, ${res.profile!.displayName}!',
                                      kind: YoMiTsuToastKind.success,
                                    );
                                    setState(() {});
                                  } else {
                                    YoMiTsuToast.show(
                                      context,
                                      res.error ?? 'Discord login failed',
                                      kind: YoMiTsuToastKind.error,
                                    );
                                  }
                                },
                          icon: auth.isBusy
                              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.login_rounded, size: 18),
                          label: const Text('Continue with Discord'),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                  // Google OAuth2
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    leading: const Icon(Icons.g_mobiledata_rounded, color: Color(0xFF4285F4), size: 30),
                    title: const Text('Google Sign-In', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    subtitle: const Text('OAuth2 Client ID flow or verified profile link', style: TextStyle(color: Colors.white54, fontSize: 11)),
                    children: [
                      TextField(
                        controller: googleNameCtrl,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Display Name',
                          hintText: 'e.g. Amit',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: googleEmailCtrl,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Google Email',
                          hintText: 'name@gmail.com',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: googleClientCtrl,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Optional Google OAuth Client ID',
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF4285F4)),
                          onPressed: auth.isBusy
                              ? null
                              : () async {
                                  final res = await auth.signInWithGoogle(
                                    customClientId: googleClientCtrl.text,
                                    fallbackDisplayName: googleNameCtrl.text,
                                    fallbackEmail: googleEmailCtrl.text,
                                  );
                                  if (!mounted) return;
                                  if (res.ok) {
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    YoMiTsuToast.show(
                                      context,
                                      'Signed in via Google',
                                      subtitle: 'Profile linked as ${res.profile!.displayName}',
                                      kind: YoMiTsuToastKind.success,
                                    );
                                    setState(() {});
                                  } else {
                                    YoMiTsuToast.show(
                                      context,
                                      res.error ?? 'Google sign-in failed',
                                      kind: YoMiTsuToastKind.error,
                                    );
                                  }
                                },
                          icon: const Icon(Icons.login_rounded, size: 18),
                          label: const Text('Continue with Google'),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                  // Telegram Login
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    leading: const Icon(Icons.telegram_rounded, color: Color(0xFF2AABEE)),
                    title: const Text('Telegram Login', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    subtitle: const Text('Live bot token check or @username link', style: TextStyle(color: Colors.white54, fontSize: 11)),
                    children: [
                      TextField(
                        controller: tgUserCtrl,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Telegram @username',
                          hintText: '@yomitsu_reader',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: tgTokenCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Optional Bot Token (verifies via getMe)',
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2AABEE)),
                          onPressed: auth.isBusy
                              ? null
                              : () async {
                                  final res = await auth.signInWithTelegram(
                                    username: tgUserCtrl.text,
                                    botToken: tgTokenCtrl.text,
                                  );
                                  if (!mounted) return;
                                  if (res.ok) {
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    YoMiTsuToast.show(
                                      context,
                                      'Signed in via Telegram',
                                      subtitle: 'Linked ${res.profile!.handle ?? res.profile!.displayName}',
                                      kind: YoMiTsuToastKind.success,
                                    );
                                    setState(() {});
                                  } else {
                                    YoMiTsuToast.show(
                                      context,
                                      res.error ?? 'Telegram sign-in failed',
                                      kind: YoMiTsuToastKind.error,
                                    );
                                  }
                                },
                          icon: const Icon(Icons.login_rounded, size: 18),
                          label: const Text('Continue with Telegram'),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showProfileAndKeyDialog() async {
    final ctrl = TextEditingController(text: _effectiveDisplayName);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1B22),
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
            onPressed: () {
              Navigator.pop(ctx);
              _openSocialAuthSheet();
            },
            child: const Text('Google / Discord / TG'),
          ),
          TextButton(
            onPressed: () async {
              if (_identityKey != null) {
                await Clipboard.setData(ClipboardData(text: _identityKey!));
                if (mounted) {
                  YoMiTsuToast.show(context, 'Identity key copied', kind: YoMiTsuToastKind.success);
                }
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Copy Key'),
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

  void _openSeriesTagPicker() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xFF161923),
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
              'A Good Day to Ascend [Donghua]',
            ])
              ListTile(
                leading: const Icon(Icons.alternate_email_rounded, color: Color(0xFF00E5FF)),
                title: Text(s),
                onTap: () {
                  setState(() {
                    _attachedMediaLabel = '@$s';
                    _attachedMediaKind = 'series';
                    _trayOpen = false;
                  });
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCreatePollDialog() async {
    final qCtrl = TextEditingController();
    final opt1 = TextEditingController(text: 'Yes');
    final opt2 = TextEditingController(text: 'No');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1B22),
        title: const Text('Create Poll'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: qCtrl, decoration: const InputDecoration(labelText: 'Question')),
            const SizedBox(height: 8),
            TextField(controller: opt1, decoration: const InputDecoration(labelText: 'Option 1')),
            const SizedBox(height: 8),
            TextField(controller: opt2, decoration: const InputDecoration(labelText: 'Option 2')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Attach')),
        ],
      ),
    );
    if (ok == true && qCtrl.text.trim().isNotEmpty) {
      setState(() {
        _attachedMediaLabel = '[POLL] ${qCtrl.text.trim()} • ${opt1.text.trim()} / ${opt2.text.trim()}';
        _attachedMediaKind = 'poll';
        _trayOpen = false;
      });
    }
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
        backgroundColor: const Color(0xFF1A1B22),
        title: const Text('Edit message'),
        content: TextField(
          controller: editCtrl,
          minLines: 2,
          maxLines: 8,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, editCtrl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (updated != null && updated.isNotEmpty) {
      setState(() {
        _messages = _messages
            .map((m) => m.id == target.id ? m.copyWith(body: updated, edited: true) : m)
            .toList();
      });
      await _persistMessages();
    }
  }

  Future<void> _deleteMessage(String msgId) async {
    setState(() => _messages = _messages.where((m) => m.id != msgId).toList());
    await _persistMessages();
    if (mounted) {
      YoMiTsuToast.show(context, 'Message deleted', kind: YoMiTsuToastKind.info);
    }
  }

  Color _authorColor(String badge) => switch (badge) {
        'BOT' || 'APP' => const Color(0xFF818CF8),
        'Creator' => const Color(0xFFE8C068),
        'Discord' => const Color(0xFF7289DA),
        'Google' => const Color(0xFF60A5FA),
        'Telegram' => const Color(0xFF38BDF8),
        _ => const Color(0xFFF1F5F9),
      };

  Widget _buildRichBody(String msgId, String body) {
    final re = RegExp(r'\|\|(.+?)\|\|', dotAll: true);
    final matches = re.allMatches(body).toList();
    if (matches.isEmpty) {
      return SelectableText(
        body,
        style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 14.5, height: 1.42),
      );
    }
    final widgets = <Widget>[];
    var cursor = 0;
    for (var i = 0; i < matches.length; i++) {
      final m = matches[i];
      if (m.start > cursor) {
        widgets.add(Text(
          body.substring(cursor, m.start),
          style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 14.5, height: 1.42),
        ));
      }
      final key = '${msgId}_$i';
      final revealed = _revealedSpoilers.contains(key);
      final inner = m.group(1) ?? '';
      widgets.add(
        InkWell(
          onTap: () => setState(() {
            if (!_revealedSpoilers.remove(key)) _revealedSpoilers.add(key);
          }),
          borderRadius: BorderRadius.circular(5),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              color: revealed ? Colors.white12 : const Color(0xFF2B2D38),
            ),
            child: Text(
              revealed ? inner : 'SPOILER',
              style: TextStyle(
                color: revealed ? Colors.white : Colors.white54,
                fontSize: revealed ? 14 : 11,
                fontWeight: revealed ? FontWeight.w400 : FontWeight.w800,
              ),
            ),
          ),
        ),
      );
      cursor = m.end;
    }
    if (cursor < body.length) {
      widgets.add(Text(
        body.substring(cursor),
        style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 14.5, height: 1.42),
      ));
    }
    return Wrap(spacing: 4, runSpacing: 4, children: widgets);
  }

  Widget _buildServerRail() {
    return Container(
      width: 64,
      color: _bgRail,
      child: Column(
        children: [
          const SizedBox(height: 10),
          // Top DMs / Global icon matching Discord screenshot #1
          InkWell(
            onTap: () => setState(() {
              _activeServerId = 'yomitsu';
              _activeChannel = 'general';
              _drawerOpenMobile = false;
            }),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: const Color(0xFF2B2D38),
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: const Icon(Icons.chat_bubble_rounded, color: Colors.white70, size: 22),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Divider(height: 1, color: Colors.white12),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                ..._servers.map((srv) {
                  final active = srv.id == _activeServerId;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (active)
                          Positioned(
                            left: 0,
                            child: Container(
                              width: 4,
                              height: 34,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.horizontal(right: Radius.circular(4)),
                              ),
                            ),
                          ),
                        InkWell(
                          onTap: () => setState(() {
                            _activeServerId = srv.id;
                            if (!_allChannelIds.contains(_activeChannel)) {
                              _activeChannel = 'general';
                            }
                          }),
                          borderRadius: BorderRadius.circular(active ? 16 : 24),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: srv.isMascot ? const Color(0xFF141829) : srv.color,
                              borderRadius: BorderRadius.circular(active ? 15 : 23),
                              border: active
                                  ? Border.all(color: Colors.white24, width: 1.5)
                                  : null,
                            ),
                            clipBehavior: Clip.antiAlias,
                            alignment: Alignment.center,
                            child: srv.isMascot
                                ? Image.asset('assets/yomitsu_mascot.png', fit: BoxFit.cover)
                                : Text(
                                    srv.shortLabel,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                    ),
                                  ),
                          ),
                        ),
                        if (srv.unread > 0)
                          Positioned(
                            right: 6,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: _bgRail, width: 2),
                              ),
                              child: Text(
                                '${srv.unread}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
                // Add Server button
                Center(
                  child: InkWell(
                    onTap: _openCreateGroupDialog,
                    borderRadius: BorderRadius.circular(23),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: const Color(0xFF232530),
                        borderRadius: BorderRadius.circular(23),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.add_rounded, color: Color(0xFF22C55E), size: 24),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<String> get _allChannelIds => [
        ..._appChannels.map((c) => c.id),
        ..._infoChannels.map((c) => c.id),
        ..._seriesChannels.map((c) => c.id),
      ];

  Widget _buildChannelPanel({required bool isMobileOverlay}) {
    final q = _channelSearchCtrl.text.trim().toLowerCase();
    final srv = _activeServer;
    final auth = SocialAuthService.instance;

    Widget buildCategory(String key, String label, List<_ChannelDef> items) {
      final filtered = q.isEmpty
          ? items
          : items.where((c) => c.label.toLowerCase().contains(q)).toList();
      if (filtered.isEmpty) return const SizedBox.shrink();
      final collapsed = _collapsedCategories.contains(key);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() {
              if (!_collapsedCategories.remove(key)) _collapsedCategories.add(key);
            }),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
              child: Row(
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    collapsed ? Icons.keyboard_arrow_right_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: const Color(0xFF94A3B8),
                  ),
                ],
              ),
            ),
          ),
          if (!collapsed)
            ...filtered.map((ch) {
              final active = ch.id == _activeChannel;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                child: InkWell(
                  onTap: () => setState(() {
                    _activeChannel = ch.id;
                    if (isMobileOverlay) _drawerOpenMobile = false;
                  }),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFF31333E) : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          ch.isAnnouncement
                              ? Icons.campaign_rounded
                              : (ch.isRules ? Icons.verified_user_outlined : Icons.tag_rounded),
                          size: 18,
                          color: active ? Colors.white : const Color(0xFF94A3B8),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            ch.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: active ? Colors.white : const Color(0xFFCBD5E1),
                              fontSize: 14,
                              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      );
    }

    return Container(
      color: _bgDrawer,
      child: Column(
        children: [
          // Server header matching Discord screenshot #1
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              srv.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          const Icon(Icons.verified_rounded, color: Colors.white70, size: 16),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        srv.subtitle,
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                if (isMobileOverlay)
                  IconButton(
                    icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white70),
                    onPressed: () => setState(() => _drawerOpenMobile = false),
                  ),
              ],
            ),
          ),
          // Search bar + quick icons
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF121318),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.search_rounded, size: 17, color: Color(0xFF94A3B8)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _channelSearchCtrl,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                            decoration: const InputDecoration(
                              isDense: true,
                              hintText: 'Search',
                              hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              fillColor: Colors.transparent,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Create / Manage Server',
                  onPressed: _openCreateGroupDialog,
                  icon: const Icon(Icons.person_add_alt_1_rounded, color: Colors.white70, size: 20),
                ),
                IconButton(
                  tooltip: 'Sign In (Google / Discord / Telegram)',
                  onPressed: _openSocialAuthSheet,
                  icon: const Icon(Icons.login_rounded, color: Colors.white70, size: 20),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                if (_activeServerId == 'yomitsu') ...[
                  buildCategory('app', 'YoMiTsu (ヨミツ) APP', _appChannels),
                  buildCategory('info', '📜 INFORMATION', _infoChannels),
                  buildCategory('series', '📚 SERIES CHANNELS', _seriesChannels),
                ] else ...[
                  buildCategory('custom_info', 'SERVER', const [
                    _ChannelDef('announcements', 'announcements', isAnnouncement: true),
                  ]),
                  buildCategory('custom_text', 'TEXT CHANNELS', const [
                    _ChannelDef('general', 'general'),
                  ]),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 12, 8),
                    child: Text(
                      'Isolated custom server — zero official YoMiTsu APP channels leaked here.',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                ],
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 10, 12),
                  child: InkWell(
                    key: const Key('discussion_telegram_community_link'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => launchUrl(
                      Uri.parse(GitHubConfig.telegramCommunityUrl),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: Container(
                      padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 9),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2AABEE).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF2AABEE).withValues(alpha: 0.45)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.telegram_rounded, color: Color(0xFF2AABEE), size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'YoMiTsu Community',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Color(0xFFE2E8F0),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Icon(Icons.open_in_new_rounded, color: Color(0xFF2AABEE), size: 14),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          // Sticky bottom user profile bar matching Discord screenshot #1
          ListenableBuilder(
            listenable: auth,
            builder: (_, _) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFF14151B),
                border: Border(top: BorderSide(color: Colors.white10)),
              ),
              child: Row(
                children: [
                  InkWell(
                    onTap: _openSocialAuthSheet,
                    borderRadius: BorderRadius.circular(20),
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: auth.profile != null
                              ? Color(auth.profile!.provider.argb)
                              : const Color(0xFF5865F2),
                          child: Text(
                            _effectiveDisplayName.characters.first.toUpperCase(),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: const Color(0xFF22C55E),
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFF14151B), width: 2),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: _showProfileAndKeyDialog,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  _effectiveDisplayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800),
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: Colors.white70),
                            ],
                          ),
                          Text(
                            auth.profile != null ? 'Online • ${auth.profile!.provider.label}' : 'Online • Tap to Sign In',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Reply Notifications',
                    onPressed: () {
                      setState(() => _unreadReplies = 0);
                      YoMiTsuToast.show(context, 'Notifications cleared', kind: YoMiTsuToastKind.info);
                    },
                    icon: Badge(
                      isLabelVisible: _unreadReplies > 0,
                      label: Text('$_unreadReplies'),
                      child: const Icon(Icons.notifications_rounded, color: Colors.white70, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatView({required bool showDrawerToggle}) {
    final searchQ = _chatSearchCtrl.text.trim().toLowerCase();
    final visible = _messages.where((m) {
      if (m.channel != _activeChannel) return false;
      if (searchQ.isNotEmpty) {
        return m.body.toLowerCase().contains(searchQ) ||
            m.author.toLowerCase().contains(searchQ);
      }
      return true;
    }).toList();

    return Container(
      color: _bgChat,
      child: Column(
        children: [
          // Authentic Discord mobile chat top bar matching screenshot #2
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: const BoxDecoration(
              color: _bgChat,
              border: Border(bottom: BorderSide(color: Colors.white10)),
            ),
            child: Row(
              children: [
                if (showDrawerToggle)
                  IconButton(
                    tooltip: 'Servers & Channels',
                    onPressed: () => setState(() => _drawerOpenMobile = true),
                    icon: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        const Icon(Icons.arrow_back_rounded, color: Colors.white),
                        if (_unreadReplies > 0)
                          Positioned(
                            right: -6,
                            bottom: -4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                '$_unreadReplies',
                                style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900),
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                else
                  const SizedBox(width: 10),
                const Icon(Icons.tag_rounded, color: Colors.white70, size: 20),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              _activeChannel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: Colors.white54, size: 17),
                        ],
                      ),
                      const Row(
                        children: [
                          Icon(Icons.circle, size: 8, color: Color(0xFF22C55E)),
                          SizedBox(width: 5),
                          Text(
                            '9 Online',
                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Search messages',
                  onPressed: () => setState(() => _showChatSearch = !_showChatSearch),
                  icon: const Icon(Icons.search_rounded, color: Colors.white70),
                ),
                IconButton(
                  tooltip: 'Sign In (Google / Discord / Telegram)',
                  onPressed: _openSocialAuthSheet,
                  icon: const Icon(Icons.account_circle_outlined, color: Colors.white70),
                ),
              ],
            ),
          ),
          if (_showChatSearch)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: TextField(
                controller: _chatSearchCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search in #$_activeChannel...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () => setState(() {
                      _chatSearchCtrl.clear();
                      _showChatSearch = false;
                    }),
                  ),
                ),
              ),
            ),
          // Flat cardless Discord message stream
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: const BoxDecoration(
                            color: Color(0xFF2B2D38),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.tag_rounded, color: Colors.white70, size: 30),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Welcome to #$_activeChannel!',
                          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Start the conversation below.',
                          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: visible.length,
                    itemBuilder: (_, idx) => _buildFlatMessageRow(visible[idx]),
                  ),
          ),
          // Reply bar
          if (_replyingTo != null)
            Container(
              color: const Color(0xFF14151B),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.reply_rounded, size: 15, color: Color(0xFF5865F2)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Replying to ${_replyingTo!.author}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 16, color: Colors.white70),
                    onPressed: () => setState(() => _replyingTo = null),
                  ),
                ],
              ),
            ),
          if (_attachedMediaLabel != null)
            Container(
              color: const Color(0xFF232530),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.attachment_rounded, size: 15, color: Color(0xFFE8C068)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _attachedMediaLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFFFFE29A), fontSize: 12),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 16, color: Colors.white70),
                    onPressed: () => setState(() {
                      _attachedMediaLabel = null;
                      _attachedMediaKind = null;
                    }),
                  ),
                ],
              ),
            ),
          // Discord bottom composer matching screenshot #2
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                InkWell(
                  onTap: () => setState(() => _trayOpen = !_trayOpen),
                  borderRadius: BorderRadius.circular(22),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: _bgComposer,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      _trayOpen ? Icons.close_rounded : Icons.add_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 40, maxHeight: 140),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    decoration: BoxDecoration(
                      color: _bgComposer,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _msgCtrl,
                            minLines: 1,
                            maxLines: 5,
                            style: const TextStyle(color: Colors.white, fontSize: 14),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: 'Message #$_activeChannel',
                              hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              fillColor: Colors.transparent,
                              contentPadding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Insert ||spoiler||',
                          onPressed: () {
                            _msgCtrl.text = '${_msgCtrl.text}||spoiler||';
                            _msgCtrl.selection = TextSelection.collapsed(offset: _msgCtrl.text.length);
                          },
                          icon: const Icon(Icons.sentiment_satisfied_alt_rounded, color: Colors.white70, size: 22),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: _sendMessage,
                  borderRadius: BorderRadius.circular(22),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: _blurple,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.send_rounded, color: Colors.white, size: 19),
                  ),
                ),
              ],
            ),
          ),
          // Collapsible bottom tool tray matching Discord screenshot #2
          if (_trayOpen) _buildBottomMediaTray(),
        ],
      ),
    );
  }

  Widget _buildFlatMessageRow(DiscussionMessage m) {
    final isMine = m.author == _effectiveDisplayName;
    final nameColor = _authorColor(m.badge);
    return InkWell(
      onLongPress: () => setState(() => _replyingTo = m),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 19,
              backgroundColor: nameColor.withValues(alpha: 0.24),
              child: Text(
                m.author.isNotEmpty ? m.author.characters.first.toUpperCase() : '?',
                style: TextStyle(color: nameColor, fontWeight: FontWeight.w900, fontSize: 15),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          m.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: nameColor,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: _blurple.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          m.badge.toUpperCase(),
                          style: const TextStyle(
                            color: Color(0xFFE0E7FF),
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${m.timestamp}${m.edited ? ' (edited)' : ''}',
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5),
                      ),
                      const Spacer(),
                      if (isMine)
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.more_horiz_rounded, size: 16, color: Colors.white38),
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
                  const SizedBox(height: 3),
                  _buildRichBody(m.id, m.body),
                  if (m.embeddedCardTitle != null) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF14151B),
                        borderRadius: BorderRadius.circular(6),
                        border: const Border(
                          left: BorderSide(width: 3, color: _blurple),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.auto_stories_rounded, size: 15, color: Color(0xFF00E5FF)),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              m.embeddedCardTitle!,
                              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ...m.reactions.entries.map(
                        (e) => InkWell(
                          onTap: () => _toggleReaction(m.id, e.key),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2B2D38),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.white10),
                            ),
                            child: Text(
                              '${e.key} ${e.value}',
                              style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'React',
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.add_reaction_outlined, size: 16, color: Colors.white54),
                        onSelected: (e) => _toggleReaction(m.id, e),
                        itemBuilder: (_) => _quickEmojis.map((e) => PopupMenuItem(value: e, child: Text(e))).toList(),
                      ),
                      InkWell(
                        onTap: () => setState(() => _replyingTo = m),
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.reply_rounded, size: 14, color: Colors.white54),
                              const SizedBox(width: 3),
                              Text(
                                m.replies.isEmpty ? 'Reply' : '${m.replies.length}',
                                style: const TextStyle(color: Colors.white54, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (m.replies.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.only(left: 10),
                      decoration: const BoxDecoration(
                        border: Border(left: BorderSide(color: Colors.white24, width: 2)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: m.replies
                            .map((r) => Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: '${r.author}: ',
                                          style: const TextStyle(
                                            color: Color(0xFF00E5FF),
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                        TextSpan(
                                          text: r.body,
                                          style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                ))
                            .toList(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomMediaTray() {
    final quickShots = [
      ('Camera', Icons.photo_camera_rounded, null),
      ('Latest Ch.', Icons.menu_book_rounded, '[Photo] Latest Chapter Snapshot'),
      ('Panel', Icons.collections_rounded, '[Photo] Comic Panel Screenshot'),
      ('GIF', Icons.gif_box_rounded, '[GIF] Epic Battle Moment'),
    ];
    Widget toolBtn(String label, IconData icon, VoidCallback onTap) {
      final active = _activeTrayTab == label;
      return Expanded(
        child: InkWell(
          onTap: () {
            setState(() => _activeTrayTab = label);
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: active ? Colors.white : Colors.white60, size: 22),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: TextStyle(
                    color: active ? Colors.white : Colors.white60,
                    fontSize: 11,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF1A1B22),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        border: Border(top: BorderSide(color: Colors.white12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(99)),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 86,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              scrollDirection: Axis.horizontal,
              itemCount: quickShots.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final q = quickShots[idx];
                return InkWell(
                  onTap: () {
                    setState(() {
                      _attachedMediaLabel = q.$3 ?? '[Photo] Camera Capture';
                      _attachedMediaKind = 'photo';
                      _trayOpen = false;
                    });
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 86,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2B2D38),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(q.$2, color: Colors.white70, size: 26),
                        const SizedBox(height: 4),
                        Text(q.$1, style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const Divider(height: 12, color: Colors.white10),
          Row(
            children: [
              toolBtn('Photos', Icons.photo_library_outlined, () {
                setState(() {
                  _attachedMediaLabel = '[Photo] Device gallery image';
                  _attachedMediaKind = 'photo';
                });
              }),
              toolBtn('Poll', Icons.poll_outlined, _openCreatePollDialog),
              toolBtn('Thread', Icons.forum_outlined, () {
                setState(() {
                  _attachedMediaLabel = '[Thread] New topic in #$_activeChannel';
                  _attachedMediaKind = 'thread';
                  _trayOpen = false;
                });
              }),
              toolBtn('@Series', Icons.auto_stories_rounded, _openSeriesTagPicker),
              toolBtn('Files', Icons.attach_file_rounded, () {
                setState(() {
                  _attachedMediaLabel = '[File] Attached EPUB / CBZ / JSON';
                  _attachedMediaKind = 'file';
                  _trayOpen = false;
                });
              }),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        if (wide) {
          return Row(
            children: [
              _buildServerRail(),
              SizedBox(width: 248, child: _buildChannelPanel(isMobileOverlay: false)),
              const VerticalDivider(width: 1, color: Colors.white10),
              Expanded(child: _buildChatView(showDrawerToggle: false)),
            ],
          );
        }
        // Authentic Discord mobile layout: full-bleed chat + slide-over server rail + channel list
        return Stack(
          children: [
            _buildChatView(showDrawerToggle: true),
            if (_drawerOpenMobile)
              Positioned.fill(
                child: Row(
                  children: [
                    _buildServerRail(),
                    Expanded(child: _buildChannelPanel(isMobileOverlay: true)),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
