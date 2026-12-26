import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../ui/core/yomitsu_toast.dart';
import '../auth/social_auth_service.dart';

class SeriesComment {
  const SeriesComment({
    required this.id,
    required this.author,
    required this.body,
    required this.createdAtLabel,
    this.parentId,
    this.replyToAuthor,
    this.rootThreadId,
    this.parentQuote,
    this.likes = 0,
    this.dislikes = 0,
    this.isSpoiler = false,
    this.replies = const [],
  });

  final String id;
  final String author;
  final String body;
  final String createdAtLabel;
  final String? parentId;
  final String? replyToAuthor;
  final String? rootThreadId;
  final String? parentQuote;
  final int likes;
  final int dislikes;
  final bool isSpoiler;
  final List<SeriesComment> replies;

  SeriesComment copyWith({
    int? likes,
    int? dislikes,
    List<SeriesComment>? replies,
  }) =>
      SeriesComment(
        id: id,
        author: author,
        body: body,
        createdAtLabel: createdAtLabel,
        parentId: parentId,
        replyToAuthor: replyToAuthor,
        rootThreadId: rootThreadId,
        parentQuote: parentQuote,
        likes: likes ?? this.likes,
        dislikes: dislikes ?? this.dislikes,
        isSpoiler: isSpoiler,
        replies: replies ?? this.replies,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'author': author,
        'body': body,
        'created_at': createdAtLabel,
        'parent_id': parentId,
        'reply_to_author': replyToAuthor,
        'root_thread_id': rootThreadId,
        'parent_quote': parentQuote,
        'likes': likes,
        'dislikes': dislikes,
        'is_spoiler': isSpoiler,
        'replies': replies.map((r) => r.toJson()).toList(),
      };

  factory SeriesComment.fromJson(Map<String, dynamic> m) => SeriesComment(
        id: (m['id'] ?? '').toString(),
        author: (m['author'] ?? 'Reader').toString(),
        body: (m['body'] ?? '').toString(),
        createdAtLabel: (m['created_at'] ?? 'Just now').toString(),
        parentId: m['parent_id']?.toString(),
        replyToAuthor: m['reply_to_author']?.toString(),
        rootThreadId: m['root_thread_id']?.toString(),
        parentQuote: m['parent_quote']?.toString(),
        likes: (m['likes'] as num?)?.toInt() ?? 0,
        dislikes: (m['dislikes'] as num?)?.toInt() ?? 0,
        isSpoiler: m['is_spoiler'] as bool? ?? false,
        replies: ((m['replies'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SeriesComment.fromJson)
            .toList(),
      );
}

/// Interactive Star Rating picker persisted per series across all panels.
Future<double?> showSeriesRatingDialog(
  BuildContext context, {
  required String seriesKey,
  required String title,
  required double currentRating,
}) async {
  var selected = currentRating.clamp(0.5, 5.0);
  final saved = await showDialog<double>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (_, setSt) => AlertDialog(
        title: Text('Rate $title', maxLines: 1, overflow: TextOverflow.ellipsis),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${selected.toStringAsFixed(1)} / 5.0',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Color(0xFFFFB300),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (i) {
                final val = (i + 1).toDouble();
                return IconButton(
                  icon: Icon(
                    selected >= val
                        ? Icons.star_rounded
                        : (selected >= val - 0.5
                            ? Icons.star_half_rounded
                            : Icons.star_outline_rounded),
                    size: 30,
                    color: const Color(0xFFFFB300),
                  ),
                  onPressed: () => setSt(() => selected = val),
                );
              }),
            ),
            Slider(
              min: 0.5,
              max: 5.0,
              divisions: 9,
              value: selected,
              onChanged: (v) => setSt(() => selected = v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, selected),
            child: const Text('Save Rating'),
          ),
        ],
      ),
    ),
  );
  if (saved != null) {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('v32_rating_$seriesKey', saved);
  }
  return saved;
}

/// Kotatsu-style threaded comments sheet (`Top`/`New`, thumbs up/down, nested
/// replies, spoiler eye toggle, and `Add a comment` composer).
class SeriesCommentsSheet extends StatefulWidget {
  const SeriesCommentsSheet({
    super.key,
    required this.seriesKey,
    required this.title,
  });

  final String seriesKey;
  final String title;

  static Future<void> show(
    BuildContext context, {
    required String seriesKey,
    required String title,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0E1017),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SeriesCommentsSheet(seriesKey: seriesKey, title: title),
    );
  }

  @override
  State<SeriesCommentsSheet> createState() => _SeriesCommentsSheetState();
}

class _SeriesCommentsSheetState extends State<SeriesCommentsSheet> {
  final _ctrl = TextEditingController();
  List<SeriesComment> _comments = const [];
  final Set<String> _revealedSpoilers = {};
  final Set<String> _collapsedThreads = {};
  bool _sortTop = true;
  bool _isSpoilerDraft = false;
  SeriesComment? _replyTarget;

  int _countDescendants(SeriesComment c) {
    var total = c.replies.length;
    for (final r in c.replies) {
      total += _countDescendants(r);
    }
    return total;
  }

  String _quoteSnippet(String raw) {
    final clean = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean.length > 64 ? '${clean.substring(0, 63)}…' : clean;
  }

  String get _prefKey => 'v32_comments_${widget.seriesKey}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefKey);
    if (!mounted) return;
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        setState(() {
          _comments = decoded
              .whereType<Map<String, dynamic>>()
              .map(SeriesComment.fromJson)
              .toList();
        });
      } catch (_) {}
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefKey,
      jsonEncode(_comments.map((c) => c.toJson()).toList()),
    );
  }

  Future<void> _submit() async {
    final body = _ctrl.text.trim();
    if (body.isEmpty) return;
    await SocialAuthService.instance.ensureLoaded();
    final social = SocialAuthService.instance.profile;
    final prefs = await SharedPreferences.getInstance();
    final nick = social?.displayName ?? prefs.getString('v3_discussion_nickname') ?? 'Shadow';
    final parent = _replyTarget;
    final fresh = SeriesComment(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      author: social != null ? '$nick [${social.provider.label}]' : '$nick#yomi',
      body: body,
      createdAtLabel: 'Just now',
      parentId: parent?.id,
      replyToAuthor: parent?.author,
      rootThreadId: parent?.rootThreadId ?? parent?.id,
      parentQuote: parent != null ? _quoteSnippet(parent.body) : null,
      isSpoiler: _isSpoilerDraft || body.contains('||'),
    );
    SeriesComment appendReply(SeriesComment node) {
      if (node.id == parent?.id) {
        return node.copyWith(replies: [...node.replies, fresh]);
      }
      if (node.replies.isEmpty) return node;
      return node.copyWith(replies: node.replies.map(appendReply).toList());
    }

    final wasReply = parent != null;
    setState(() {
      if (wasReply) {
        _collapsedThreads.remove(parent.id);
        _comments = _comments.map(appendReply).toList();
      } else {
        _comments = [fresh, ..._comments];
      }
      _ctrl.clear();
      _isSpoilerDraft = false;
      _replyTarget = null;
    });
    await _persist();
    if (wasReply && mounted) {
      YoMiTsuToast.show(context, 'Replied to ${parent.author}');
    }
  }

  void _vote(String id, {required bool up}) {
    SeriesComment applyVote(SeriesComment c) {
      if (c.id == id) {
        return c.copyWith(
          likes: up ? c.likes + 1 : c.likes,
          dislikes: up ? c.dislikes : c.dislikes + 1,
        );
      }
      if (c.replies.isEmpty) return c;
      return c.copyWith(replies: c.replies.map(applyVote).toList());
    }

    setState(() {
      _comments = _comments.map(applyVote).toList();
    });
    _persist();
  }

  Widget _commentTile(SeriesComment c, {int depth = 0}) {
    final hidden = c.isSpoiler && !_revealedSpoilers.contains(c.id);
    final isNested = depth > 0;
    final visualIndent = depth == 0 ? 0.0 : (depth.clamp(1, 4) * 14.0);
    final isCollapsed = _collapsedThreads.contains(c.id);
    final replyCount = _countDescendants(c);

    return Container(
      margin: EdgeInsets.only(left: visualIndent, bottom: 8),
      padding: EdgeInsets.fromLTRB(isNested ? 10 : 8, 8, 8, 8),
      decoration: BoxDecoration(
        color: isNested
            ? const Color(0xFF151923).withValues(alpha: depth >= 4 ? 0.85 : 0.72)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: isNested
            ? const Border(
                left: BorderSide(color: Color(0x6600E5FF), width: 2),
              )
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: isNested ? 11 : 13,
                backgroundColor: const Color(0xFF4A3142),
                child: Text(
                  c.author.isNotEmpty ? c.author[0].toUpperCase() : 'R',
                  style: TextStyle(fontSize: isNested ? 10.5 : 12, color: Colors.white),
                ),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  c.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: isNested ? 12 : 12.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                c.createdAtLabel,
                style: const TextStyle(fontSize: 10.5, color: Colors.white54),
              ),
            ],
          ),
          if (c.replyToAuthor != null && c.replyToAuthor!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFF00E5FF).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.reply_rounded, size: 12, color: Color(0xFF00E5FF)),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      '@${c.replyToAuthor}${c.parentQuote != null && c.parentQuote!.isNotEmpty ? ' · "${c.parentQuote}"' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF7CEBFF),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          InkWell(
            onTap: c.isSpoiler
                ? () => setState(() => _revealedSpoilers.add(c.id))
                : null,
            child: Text(
              hidden ? '[Spoiler — tap to reveal]' : c.body,
              style: TextStyle(
                fontSize: 13.5,
                color: hidden ? const Color(0xFFFFB300) : Colors.white.withValues(alpha: 0.92),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.thumb_up_outlined, size: 15),
                onPressed: () => _vote(c.id, up: true),
              ),
              Text('${c.likes}', style: const TextStyle(fontSize: 11.5)),
              const SizedBox(width: 4),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.thumb_down_outlined, size: 15),
                onPressed: () => _vote(c.id, up: false),
              ),
              Text('${c.dislikes}', style: const TextStyle(fontSize: 11.5)),
              const SizedBox(width: 6),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                ),
                onPressed: () => setState(() => _replyTarget = c),
                child: const Text('Reply', style: TextStyle(fontSize: 12)),
              ),
              if (c.replies.isNotEmpty)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  ),
                  onPressed: () => setState(() {
                    if (isCollapsed) {
                      _collapsedThreads.remove(c.id);
                    } else {
                      _collapsedThreads.add(c.id);
                    }
                  }),
                  icon: Icon(
                    isCollapsed ? Icons.expand_more_rounded : Icons.expand_less_rounded,
                    size: 15,
                  ),
                  label: Text(
                    isCollapsed ? 'View $replyCount replies' : 'Hide replies',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
            ],
          ),
          if (c.replies.isNotEmpty && !isCollapsed)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final r in c.replies) _commentTile(r, depth: depth + 1),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sorted = List<SeriesComment>.of(_comments);
    if (_sortTop) {
      sorted.sort((a, b) => (b.likes - b.dislikes).compareTo(a.likes - a.dislikes));
    }

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, sc) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Comments · ${_comments.length}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('Top'),
                    selected: _sortTop,
                    onSelected: (_) => setState(() => _sortTop = true),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: const Text('New'),
                    selected: !_sortTop,
                    onSelected: (_) => setState(() => _sortTop = false),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: sorted.isEmpty
                  ? const Center(
                      child: Text(
                        'No comments yet. Start the discussion!',
                        style: TextStyle(color: Colors.white60),
                      ),
                    )
                  : ListView.builder(
                      controller: sc,
                      padding: const EdgeInsets.all(14),
                      itemCount: sorted.length,
                      itemBuilder: (_, i) => _commentTile(sorted[i]),
                    ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              color: const Color(0xFF141824),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_replyTarget != null)
                      Row(
                        children: [
                          const Icon(Icons.reply_rounded, size: 14, color: Color(0xFF00E5FF)),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'Replying to @${_replyTarget!.author} · "${_quoteSnippet(_replyTarget!.body)}"',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, color: Color(0xFF00E5FF)),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close, size: 15),
                            onPressed: () => setState(() => _replyTarget = null),
                          ),
                        ],
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _ctrl,
                            minLines: 1,
                            maxLines: 4,
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: 'Add a comment',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton.filledTonal(
                          tooltip: 'Mark spoiler',
                          isSelected: _isSpoilerDraft,
                          icon: Icon(
                            _isSpoilerDraft ? Icons.visibility_off : Icons.visibility,
                            size: 18,
                          ),
                          onPressed: () =>
                              setState(() => _isSpoilerDraft = !_isSpoilerDraft),
                        ),
                        const SizedBox(width: 4),
                        IconButton.filled(
                          tooltip: 'Post comment',
                          icon: const Icon(Icons.send_rounded, size: 18),
                          onPressed: _submit,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
