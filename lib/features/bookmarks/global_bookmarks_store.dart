import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/media_type.dart';

@immutable
class BookmarkItem {
  const BookmarkItem({
    required this.id,
    required this.worldId, // yomitsu_one_novel | novel | comic | anime | donghua | drama
    required this.seriesKey,
    required this.sourceId,
    required this.mediaType,
    required this.seriesTitle,
    required this.itemTitle,
    required this.itemUrl,
    this.coverUrl,
    this.seriesUrl,
    this.folder = 'General',
    required this.savedAtIso,
  });

  final String id;
  final String worldId;
  final String seriesKey;
  final String sourceId;
  final MediaType mediaType;
  final String seriesTitle;
  final String itemTitle;
  final String itemUrl;
  final String? coverUrl;
  final String? seriesUrl;
  final String folder;
  final String savedAtIso;

  Map<String, dynamic> toJson() => {
        'id': id,
        'world_id': worldId,
        'series_key': seriesKey,
        'source_id': sourceId,
        'media_type': mediaType.name,
        'series_title': seriesTitle,
        'item_title': itemTitle,
        'item_url': itemUrl,
        'cover_url': coverUrl,
        'series_url': seriesUrl,
        'folder': folder,
        'saved_at': savedAtIso,
      };

  factory BookmarkItem.fromJson(Map<String, dynamic> m) {
    final mtName = (m['media_type'] ?? 'novel').toString();
    final mt = MediaType.values.firstWhere(
      (e) => e.name == mtName,
      orElse: () => MediaType.novel,
    );
    return BookmarkItem(
      id: (m['id'] ?? '').toString(),
      worldId: (m['world_id'] ?? 'novel').toString(),
      seriesKey: (m['series_key'] ?? '').toString(),
      sourceId: (m['source_id'] ?? '').toString(),
      mediaType: mt,
      seriesTitle: (m['series_title'] ?? '').toString(),
      itemTitle: (m['item_title'] ?? '').toString(),
      itemUrl: (m['item_url'] ?? '').toString(),
      coverUrl: m['cover_url'] as String?,
      seriesUrl: m['series_url'] as String?,
      folder: (m['folder'] ?? 'General').toString(),
      savedAtIso: (m['saved_at'] ?? '').toString(),
    );
  }
}

/// Reactive unified bookmark store across all 6 content worlds with custom folders.
class GlobalBookmarksStore extends ChangeNotifier {
  GlobalBookmarksStore._();
  static final GlobalBookmarksStore instance = GlobalBookmarksStore._();

  static const String _prefKey = 'v31_global_bookmarks_json';
  bool _loaded = false;
  final List<BookmarkItem> _items = [];

  List<BookmarkItem> get items => List.unmodifiable(_items);

  Set<String> get folders => {'General', ..._items.map((e) => e.folder)};

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _items
          ..clear()
          ..addAll(decoded
              .whereType<Map<String, dynamic>>()
              .map(BookmarkItem.fromJson));
      }
    } catch (_) {}
    notifyListeners();
  }

  bool isBookmarked(String itemUrl) => _items.any((e) => e.itemUrl == itemUrl);

  Future<bool> toggleBookmark(BookmarkItem item) async {
    await ensureLoaded();
    final idx = _items.indexWhere((e) => e.itemUrl == item.itemUrl);
    final added = idx < 0;
    if (added) {
      _items.insert(0, item);
    } else {
      _items.removeAt(idx);
    }
    await _persist();
    notifyListeners();
    return added;
  }

  Future<void> removeById(String id) async {
    _items.removeWhere((e) => e.id == id);
    await _persist();
    notifyListeners();
  }

  Future<void> moveFolder(String id, String folder) async {
    final idx = _items.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    final old = _items[idx];
    _items[idx] = BookmarkItem(
      id: old.id,
      worldId: old.worldId,
      seriesKey: old.seriesKey,
      sourceId: old.sourceId,
      mediaType: old.mediaType,
      seriesTitle: old.seriesTitle,
      itemTitle: old.itemTitle,
      itemUrl: old.itemUrl,
      coverUrl: old.coverUrl,
      seriesUrl: old.seriesUrl,
      folder: folder.trim().isEmpty ? 'General' : folder.trim(),
      savedAtIso: old.savedAtIso,
    );
    await _persist();
    notifyListeners();
  }

  List<BookmarkItem> byWorld(String worldId) => worldId == 'all'
      ? items
      : _items.where((e) => e.worldId == worldId).toList();

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefKey,
        jsonEncode(_items.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }
}
