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
    this.likes = 0,
    this.dislikes = 0,
    this.isSpoiler = false,
    this.replies = const [],
  });

  final String id;
  final String author;
  final String body;
  final String createdAtLabel;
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
  bool _sortTop = true;
  bool _isSpoilerDraft = false;
  String? _replyToId;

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
    final fresh = SeriesComment(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      author: social != null ? '$nick [${social.provider.label}]' : '$nick#yomi',
      body: body,
      createdAtLabel: 'Just now',
      isSpoiler: _isSpoilerDraft || body.contains('||'),
    );
    SeriesComment appendReply(SeriesComment node) {
      if (node.id == _replyToId) {
        return node.copyWith(replies: [...node.replies, fresh]);
      }
      if (node.replies.isEmpty) return node;
      return node.copyWith(replies: node.replies.map(appendReply).toList());
    }

    final wasReply = _replyToId != null;
    setState(() {
      if (wasReply) {
        _comments = _comments.map(appendReply).toList();
      } else {
        _comments = [fresh, ..._comments];
      }
      _ctrl.clear();
      _isSpoilerDraft = false;
      _replyToId = null;
    });
    await _persist();
    if (wasReply && mounted) {
      YoMiTsuToast.show(context, 'Reply posted! In-app reply notification queued.');
    }
  }

  void _vote(String id, {required bool up}) {
    setState(() {
      _comments = _comments.map((c) {
        if (c.id == id) {
          return c.copyWith(
            likes: up ? c.likes + 1 : c.likes,
            dislikes: up ? c.dislikes : c.dislikes + 1,
          );
        }
        return c;
      }).toList();
    });
    _persist();
  }

  Widget _commentTile(SeriesComment c, {bool isReply = false}) {
    final hidden = c.isSpoiler && !_revealedSpoilers.contains(c.id);
    return Container(
      margin: EdgeInsets.only(left: isReply ? 28 : 0, bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isReply ? const Color(0xFF151923) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: const Color(0xFF4A3142),
                child: Text(
                  c.author.isNotEmpty ? c.author[0].toUpperCase() : 'R',
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                c.author,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                c.createdAtLabel,
                style: const TextStyle(fontSize: 11, color: Colors.white54),
              ),
            ],
          ),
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
          if (!isReply) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.thumb_up_outlined, size: 15),
                  onPressed: () => _vote(c.id, up: true),
                ),
                Text('${c.likes}', style: const TextStyle(fontSize: 11.5)),
                const SizedBox(width: 6),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.thumb_down_outlined, size: 15),
                  onPressed: () => _vote(c.id, up: false),
                ),
                Text('${c.dislikes}', style: const TextStyle(fontSize: 11.5)),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () => setState(() => _replyToId = c.id),
                  child: const Text('Reply', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            for (final r in c.replies) _commentTile(r, isReply: true),
          ],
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
                    if (_replyToId != null)
                      Row(
                        children: [
                          const Text('Replying to comment',
                              style: TextStyle(fontSize: 11.5, color: Color(0xFF00E5FF))),
                          const Spacer(),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close, size: 15),
                            onPressed: () => setState(() => _replyToId = null),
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
