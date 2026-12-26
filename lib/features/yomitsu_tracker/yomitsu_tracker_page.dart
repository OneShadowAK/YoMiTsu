import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../core/security/security_gatekeeper.dart';
import '../../ui/core/yomitsu_toast.dart';
import '../portal/animated_portal_carousel.dart';
import '../portal/panel_status_notice_card.dart';
import '../updates/app_update_controller.dart';
import 'tracker_import_export.dart';
import 'tracker_series_inspector.dart';
import 'yomitsu_tracker_models.dart';

enum _YoMiTsuViewMode { cards, grid, table }

enum _YoMiTsuSort { lastUpdated, score, progressPct, titleAz, nextRelease }

/// `YoMiTsu Tracker` — 7th Circular Portal World dashboard modeled on the
/// cosmic gold-and-cyan RPG HUD specification.
class YoMiTsuTrackerPage extends StatefulWidget {
  const YoMiTsuTrackerPage({
    super.key,
    this.onOpenPortal,
    this.showSidebarAlways = false,
  });

  final VoidCallback? onOpenPortal;
  final bool showSidebarAlways;

  @override
  State<YoMiTsuTrackerPage> createState() => _YoMiTsuTrackerPageState();
}

class _YoMiTsuTrackerPageState extends State<YoMiTsuTrackerPage> {
  static const Color _gold = Color(0xFFE8C068);
  static const Color _goldBright = Color(0xFFFFE29A);
  static const Color _emerald = Color(0xFF10B981);
  static const Color _cyan = Color(0xFF22D3EE);

  int _navTab = 0; // 0=Home, 1=Updates, 2=Sources, 3=Settings
  String _activeSourceCode = 'CK'; // AL, MAL, KT, SH, CK, MB, HC
  String _sourceCategoryFilter = 'All';
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _searchCtrl = TextEditingController();
  final _externalSearchCtrl = TextEditingController();
  YoMiTsuTrackerStatus? _statusFilter; // null = All
  String _worldFilter = 'all';
  _YoMiTsuSort _sort = _YoMiTsuSort.lastUpdated;
  _YoMiTsuViewMode _viewMode = _YoMiTsuViewMode.cards;
  bool _loadingExternal = false;
  String? _externalError;
  final Map<String, List<_ExternalTrackerCard>> _sourceCache = {};
  List<_ExternalTrackerCard> _comickItems = const [];
  List<_ExternalTrackerCard> _anilistItems = const [];
  List<_ExternalTrackerCard> _malItems = const [];
  String _syncConflictPolicy = 'highest';
  bool _pushReleaseAlerts = true;

  @override
  void initState() {
    super.initState();
    YoMiTsuTrackerStore.instance.ensureLoaded();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      PanelStatusNoticeCard.maybeShowOnce(context, YoMiTsuPanelId.tracker);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _externalSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSourceByCode(String code, {String query = '', bool force = false}) async {
    final q = query.trim();
    final cacheKey = '$code:$q';
    if (!force && _sourceCache.containsKey(cacheKey)) {
      setState(() {
        _activeSourceCode = code;
        _externalError = null;
      });
      return;
    }
    setState(() {
      _activeSourceCode = code;
      _loadingExternal = true;
      _externalError = null;
    });
    try {
      final parsed = <_ExternalTrackerCard>[];
      if (code == 'CK') {
        // Fixed repeated comic_types query params (eliminates ComicK HTTP 400!)
        final uri = q.isEmpty
            ? Uri.parse('https://api.comick.dev/top?type=trending&comic_types=manga&comic_types=manhwa&comic_types=manhua')
            : Uri.parse('https://api.comick.dev/v1.0/search?q=${Uri.encodeQueryComponent(q)}&limit=24');
        final resp = await http
            .get(uri, headers: const {'User-Agent': 'YoMiTsu/3.5.3', 'Accept': 'application/json'})
            .timeout(const Duration(seconds: 20));
        if (resp.statusCode != 200) throw Exception('ComicK HTTP ${resp.statusCode}');
        final raw = jsonDecode(utf8.decode(resp.bodyBytes));
        final list = raw is List
            ? raw
            : (raw is Map
                ? (raw['rank'] ?? raw['data'] ?? const <dynamic>[]) as List
                : const <dynamic>[]);
        for (final item in list.whereType<Map<String, dynamic>>().take(24)) {
          final title = (item['title'] ?? 'Untitled').toString();
          final covers = item['md_covers'];
          String? cover;
          if (covers is List && covers.isNotEmpty && covers.first is Map) {
            final bkey = (covers.first as Map)['b2key']?.toString();
            if (bkey != null && bkey.isNotEmpty) {
              cover = 'https://meo.comick.pictures/$bkey';
            }
          }
          parsed.add(
            _ExternalTrackerCard(
              id: 'comick_${item['slug'] ?? item['id'] ?? title.hashCode}',
              title: title,
              worldId: 'comic',
              category: 'Manhua',
              subtitle: 'ComicK • ${item['last_chapter'] != null ? 'Ch. ${item['last_chapter']}' : 'Series'}',
              description: (item['desc'] ?? '').toString(),
              score: double.tryParse('${item['rating'] ?? item['bayesian_rating'] ?? 0}') ?? 0,
              totalUnits: int.tryParse('${item['last_chapter'] ?? 0}') ?? 0,
              coverUrl: cover,
            ),
          );
        }
        _comickItems = parsed;
      } else if (code == 'AL') {
        // Longer timeout + single retry eliminates AniList TimeoutException after 10s
        final gql = q.isEmpty
            ? r'query { Page(page:1, perPage:24) { media(sort:TRENDING_DESC) { id title { english romaji } format countryOfOrigin averageScore episodes chapters description(asHtml:false) coverImage { large } nextAiringEpisode { episode } } } }'
            : r'query($search:String) { Page(page:1, perPage:24) { media(search:$search, sort:POPULARITY_DESC) { id title { english romaji } format countryOfOrigin averageScore episodes chapters description(asHtml:false) coverImage { large } nextAiringEpisode { episode } } } }';
        http.Response? resp;
        for (var attempt = 0; attempt < 2; attempt++) {
          try {
            resp = await http
                .post(
                  Uri.parse('https://graphql.anilist.co'),
                  headers: const {
                    'Content-Type': 'application/json',
                    'Accept': 'application/json',
                    'User-Agent': 'YoMiTsu/3.5.3',
                  },
                  body: jsonEncode({'query': gql, if (q.isNotEmpty) 'variables': {'search': q}}),
                )
                .timeout(const Duration(seconds: 22));
            if (resp.statusCode == 200) break;
          } catch (_) {
            if (attempt == 1) rethrow;
          }
        }
        if (resp == null || resp.statusCode != 200) {
          throw Exception('AniList HTTP ${resp?.statusCode ?? 0}');
        }
        final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
        final media = (((data['data'] as Map?)?['Page'] as Map?)?['media'] as List?) ?? const [];
        for (final m in media.whereType<Map<String, dynamic>>()) {
          final t = (m['title'] as Map?) ?? const {};
          final title = (t['english'] ?? t['romaji'] ?? 'Untitled').toString();
          final country = (m['countryOfOrigin'] ?? '').toString();
          final fmt = (m['format'] ?? '').toString();
          final isManga = fmt == 'MANGA' || fmt == 'ONE_SHOT' || fmt == 'NOVEL';
          final worldId = isManga
              ? (fmt == 'NOVEL' ? 'novel' : 'comic')
              : (country == 'CN' ? 'donghua' : 'anime');
          final cat = isManga
              ? (fmt == 'NOVEL' ? 'Novel' : (country == 'CN' ? 'Manhua' : 'Manga'))
              : (country == 'CN' ? 'Donghua' : 'Anime');
          final nextEp = (m['nextAiringEpisode'] as Map?)?['episode'];
          parsed.add(
            _ExternalTrackerCard(
              id: 'anilist_${m['id']}',
              title: title,
              worldId: worldId,
              category: cat,
              subtitle: 'AniList • ${nextEp != null ? 'Next Ep $nextEp' : (fmt.isNotEmpty ? fmt : cat)}',
              description: (m['description'] ?? '').toString().replaceAll(RegExp(r'<[^>]+>'), ''),
              score: ((m['averageScore'] as num?)?.toDouble() ?? 0) / 10.0,
              totalUnits: (m['episodes'] ?? m['chapters'] ?? 0) as int? ?? 0,
              coverUrl: (m['coverImage'] as Map?)?['large']?.toString(),
            ),
          );
        }
        _anilistItems = parsed;
      } else if (code == 'KT') {
        final uri = q.isEmpty
            ? Uri.parse('https://kitsu.io/api/edge/anime?page[limit]=20&sort=popularityRank')
            : Uri.parse('https://kitsu.io/api/edge/anime?filter[text]=${Uri.encodeQueryComponent(q)}&page[limit]=20');
        final resp = await http
            .get(uri, headers: const {
              'User-Agent': 'YoMiTsu/3.5.3',
              'Accept': 'application/vnd.api+json',
            })
            .timeout(const Duration(seconds: 20));
        if (resp.statusCode != 200) throw Exception('Kitsu HTTP ${resp.statusCode}');
        final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
        for (final item in ((data['data'] as List?) ?? const []).whereType<Map<String, dynamic>>()) {
          final attr = (item['attributes'] as Map?) ?? const {};
          final titles = (attr['titles'] as Map?) ?? const {};
          final title = (attr['canonicalTitle'] ?? titles['en'] ?? titles['en_jp'] ?? 'Untitled').toString();
          final poster = (attr['posterImage'] as Map?)?['medium']?.toString();
          parsed.add(
            _ExternalTrackerCard(
              id: 'kitsu_${item['id']}',
              title: title,
              worldId: 'anime',
              category: 'Anime',
              subtitle: 'Kitsu • ${attr['episodeCount'] ?? '?'} ep',
              description: (attr['synopsis'] ?? '').toString(),
              score: (double.tryParse('${attr['averageRating'] ?? 0}') ?? 0) / 10.0,
              totalUnits: (attr['episodeCount'] as num?)?.toInt() ?? 0,
              coverUrl: poster,
            ),
          );
        }
      } else if (code == 'SH') {
        final uri = q.isEmpty
            ? Uri.parse('https://shikimori.io/api/animes?limit=20&order=popularity')
            : Uri.parse('https://shikimori.io/api/animes?search=${Uri.encodeQueryComponent(q)}&limit=20');
        final resp = await http
            .get(uri, headers: const {'User-Agent': 'YoMiTsu/3.5.3'})
            .timeout(const Duration(seconds: 20));
        if (resp.statusCode != 200) throw Exception('Shikimori HTTP ${resp.statusCode}');
        final list = jsonDecode(utf8.decode(resp.bodyBytes)) as List<dynamic>;
        for (final m in list.whereType<Map<String, dynamic>>()) {
          final img = (m['image'] as Map?)?['preview']?.toString() ?? '';
          parsed.add(
            _ExternalTrackerCard(
              id: 'shiki_${m['id']}',
              title: (m['name'] ?? 'Untitled').toString(),
              worldId: 'anime',
              category: 'Anime',
              subtitle: 'Shikimori • ${m['episodes'] ?? 0} ep',
              score: double.tryParse('${m['score'] ?? 0}') ?? 0,
              totalUnits: (m['episodes'] as num?)?.toInt() ?? 0,
              coverUrl: img.startsWith('/') ? 'https://shikimori.io$img' : img,
            ),
          );
        }
      } else if (code == 'MAL') {
        // Try Jikan v4 first, fall back cleanly to Shikimori/MAL index if Jikan times out
        try {
          final uri = q.isEmpty
              ? Uri.parse('https://api.jikan.moe/v4/top/anime?limit=20')
              : Uri.parse('https://api.jikan.moe/v4/anime?q=${Uri.encodeQueryComponent(q)}&limit=20');
          final resp = await http
              .get(uri, headers: const {'User-Agent': 'YoMiTsu/3.5.3'})
              .timeout(const Duration(seconds: 16));
          if (resp.statusCode != 200) throw Exception('Jikan HTTP ${resp.statusCode}');
          final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
          for (final m in ((data['data'] as List?) ?? const []).whereType<Map<String, dynamic>>()) {
            final imgs = (m['images'] as Map?)?['jpg'] as Map?;
            parsed.add(
              _ExternalTrackerCard(
                id: 'mal_${m['mal_id']}',
                title: (m['title_english'] ?? m['title'] ?? 'Untitled').toString(),
                worldId: 'anime',
                category: 'Anime',
                subtitle: 'MAL • ${m['episodes'] != null ? '${m['episodes']} ep' : (m['status'] ?? 'Ongoing')}',
                description: (m['synopsis'] ?? '').toString(),
                score: (m['score'] as num?)?.toDouble() ?? 0,
                totalUnits: (m['episodes'] as num?)?.toInt() ?? 0,
                coverUrl: imgs?['large_image_url']?.toString() ?? imgs?['image_url']?.toString(),
              ),
            );
          }
        } catch (_) {
          // Live mirror fallback via Shikimori (which mirrors MAL IDs & scores)
          final uri = q.isEmpty
              ? Uri.parse('https://shikimori.io/api/animes?limit=20&order=ranked')
              : Uri.parse('https://shikimori.io/api/animes?search=${Uri.encodeQueryComponent(q)}&limit=20');
          final resp = await http
              .get(uri, headers: const {'User-Agent': 'YoMiTsu/3.5.3'})
              .timeout(const Duration(seconds: 18));
          if (resp.statusCode == 200) {
            final list = jsonDecode(utf8.decode(resp.bodyBytes)) as List<dynamic>;
            for (final m in list.whereType<Map<String, dynamic>>()) {
              final img = (m['image'] as Map?)?['preview']?.toString() ?? '';
              parsed.add(
                _ExternalTrackerCard(
                  id: 'mal_${m['id']}',
                  title: (m['name'] ?? 'Untitled').toString(),
                  worldId: 'anime',
                  category: 'Anime',
                  subtitle: 'MAL (mirror) • ${m['episodes'] ?? 0} ep',
                  score: double.tryParse('${m['score'] ?? 0}') ?? 0,
                  totalUnits: (m['episodes'] as num?)?.toInt() ?? 0,
                  coverUrl: img.startsWith('/') ? 'https://shikimori.io$img' : img,
                ),
              );
            }
          } else {
            throw Exception('MyAnimeList/Jikan temporarily unreachable');
          }
        }
        _malItems = parsed;
      } else {
        // MB (MangaBaka) & HC (Hardcover) live community entries + ComicK/OpenLibrary bridge
        final uri = code == 'HC'
            ? Uri.parse('https://openlibrary.org/search.json?q=${Uri.encodeQueryComponent(q.isEmpty ? "fantasy novel" : q)}&limit=18')
            : Uri.parse('https://api.comick.dev/v1.0/search?q=${Uri.encodeQueryComponent(q.isEmpty ? "action" : q)}&limit=18');
        final resp = await http
            .get(uri, headers: const {'User-Agent': 'YoMiTsu/3.5.3'})
            .timeout(const Duration(seconds: 18));
        if (resp.statusCode == 200) {
          if (code == 'HC') {
            final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
            for (final doc in ((data['docs'] as List?) ?? const []).whereType<Map<String, dynamic>>().take(18)) {
              final cid = doc['cover_i'];
              parsed.add(
                _ExternalTrackerCard(
                  id: 'hc_${doc['key'] ?? doc['title']}',
                  title: (doc['title'] ?? 'Untitled').toString(),
                  worldId: 'novel',
                  category: 'Novel',
                  subtitle: 'Hardcover • ${(doc['author_name'] is List && (doc['author_name'] as List).isNotEmpty) ? doc['author_name'][0] : 'Novel'}',
                  score: 0,
                  totalUnits: 0,
                  coverUrl: cid != null ? 'https://covers.openlibrary.org/b/id/$cid-M.jpg' : null,
                ),
              );
            }
          } else {
            final list = jsonDecode(utf8.decode(resp.bodyBytes)) as List<dynamic>;
            for (final item in list.whereType<Map<String, dynamic>>()) {
              final covers = item['md_covers'];
              final bkey = (covers is List && covers.isNotEmpty && covers.first is Map)
                  ? (covers.first as Map)['b2key']?.toString()
                  : null;
              parsed.add(
                _ExternalTrackerCard(
                  id: 'mb_${item['slug'] ?? item['id']}',
                  title: (item['title'] ?? 'Untitled').toString(),
                  worldId: 'comic',
                  category: 'Manga',
                  subtitle: 'MangaBaka • Ch. ${item['last_chapter'] ?? '?'}',
                  description: (item['desc'] ?? '').toString(),
                  score: double.tryParse('${item['rating'] ?? 0}') ?? 0,
                  totalUnits: int.tryParse('${item['last_chapter'] ?? 0}') ?? 0,
                  coverUrl: bkey != null ? 'https://meo.comick.pictures/$bkey' : null,
                ),
              );
            }
          }
        }
      }
      _sourceCache[cacheKey] = parsed;
    } catch (e) {
      if (mounted) setState(() => _externalError = '$e');
    } finally {
      if (mounted) setState(() => _loadingExternal = false);
    }
  }

  Future<void> _openExternalCardDetail(_ExternalTrackerCard c) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF0E1424),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: c.coverUrl != null
                        ? Image.network(
                            c.coverUrl!,
                            width: 78,
                            height: 112,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              width: 78,
                              height: 112,
                              color: const Color(0xFF1A2238),
                              child: const Icon(Icons.auto_stories_rounded, color: _gold),
                            ),
                          )
                        : Container(
                            width: 78,
                            height: 112,
                            color: const Color(0xFF1A2238),
                            child: const Icon(Icons.auto_stories_rounded, color: _gold),
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(c.subtitle, style: const TextStyle(color: _cyan, fontSize: 12)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Chip(label: Text(c.category, style: const TextStyle(fontSize: 10.5))),
                            const SizedBox(width: 6),
                            if (c.score > 0)
                              Chip(
                                avatar: const Icon(Icons.star_rounded, color: Color(0xFFFBBF24), size: 14),
                                label: Text(c.score.toStringAsFixed(1), style: const TextStyle(fontSize: 10.5)),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (c.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 160),
                  child: SingleChildScrollView(
                    child: Text(
                      c.description,
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.5),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () async {
                    await _trackExternalCard(c);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  icon: const Icon(Icons.track_changes_rounded),
                  label: const Text('+ Add to YoMiTsu Tracker'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _gold,
                    foregroundColor: const Color(0xFF1A1205),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _trackExternalCard(_ExternalTrackerCard c) async {
    final platform = switch (_activeSourceCode) {
      'CK' => 'comick',
      'AL' => 'anilist',
      'MAL' => 'mal',
      'KT' => 'kitsu',
      'SH' => 'shikimori',
      'MB' => 'mangabaka',
      _ => 'hardcover',
    };
    await YoMiTsuTrackerStore.instance.upsertEntry(
      YoMiTsuTrackerEntry(
        id: c.id,
        title: c.title,
        worldId: c.worldId,
        coverUrl: c.coverUrl,
        status: YoMiTsuTrackerStatus.planToStart,
        progress: 0,
        totalUnits: c.totalUnits > 0 ? c.totalUnits : 0,
        score10: c.score > 0 ? c.score.clamp(0.0, 10.0) : 0.0,
        linkedPlatforms: {platform},
        nextReleaseLabel: c.subtitle,
        updatedAtIso: DateTime.now().toUtc().toIso8601String(),
      ),
    );
    if (mounted) {
      YoMiTsuToast.show(
        context,
        'Added "${c.title}" to YoMiTsu Tracker',
        subtitle: 'Release alerts enabled',
        kind: YoMiTsuToastKind.tracker,
      );
    }
  }

  List<YoMiTsuTrackerEntry> _filtered(List<YoMiTsuTrackerEntry> raw) {
    final hideAdult = SecurityGatekeeper.instance.hide18Content;
    final q = _searchCtrl.text.trim().toLowerCase();
    final list = raw.where((e) {
      if (hideAdult && e.isAdult) return false;
      if (_statusFilter != null && e.status != _statusFilter) return false;
      if (_worldFilter != 'all' && e.worldId != _worldFilter) return false;
      if (q.isNotEmpty) {
        final hay = '${e.title} ${e.tags.join(' ')} ${e.shelves.join(' ')}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    switch (_sort) {
      case _YoMiTsuSort.lastUpdated:
        list.sort((a, b) => b.updatedAtIso.compareTo(a.updatedAtIso));
      case _YoMiTsuSort.score:
        list.sort((a, b) => b.score10.compareTo(a.score10));
      case _YoMiTsuSort.progressPct:
        list.sort((a, b) => b.progressRatio.compareTo(a.progressRatio));
      case _YoMiTsuSort.titleAz:
        list.sort((a, b) => a.title.compareTo(b.title));
      case _YoMiTsuSort.nextRelease:
        list.sort(
          (a, b) => (a.nextReleaseLabel ?? 'zzz').compareTo(b.nextReleaseLabel ?? 'zzz'),
        );
    }
    return list;
  }

  Future<void> _openInspector(YoMiTsuTrackerEntry entry) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680, maxHeight: 720),
          child: TrackerSeriesInspector(
            entry: entry,
            onSave: (updated) async {
              await YoMiTsuTrackerStore.instance.upsertEntry(updated);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            onDelete: () async {
              await YoMiTsuTrackerStore.instance.deleteEntry(entry.id);
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ),
      ),
    );
  }

  Future<void> _openImportExportSheet() async {
    final store = YoMiTsuTrackerStore.instance;
    final ctrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Universal Tracker Import / Export',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: () {
                      final data = TrackerImportExport.exportMalXml(store.entries);
                      Clipboard.setData(ClipboardData(text: data));
                      Navigator.pop(ctx);
                      YoMiTsuToast.show(context, 'Copied MAL XML export', kind: YoMiTsuToastKind.success);
                    },
                    child: const Text('Export MAL XML'),
                  ),
                  FilledButton.tonal(
                    onPressed: () {
                      final data = TrackerImportExport.exportAniListJson(store.entries);
                      Clipboard.setData(ClipboardData(text: data));
                      Navigator.pop(ctx);
                      YoMiTsuToast.show(context, 'Copied AniList JSON export', kind: YoMiTsuToastKind.success);
                    },
                    child: const Text('Export AniList JSON'),
                  ),
                  FilledButton.tonal(
                    onPressed: () {
                      final data = TrackerImportExport.exportCsv(store.entries);
                      Clipboard.setData(ClipboardData(text: data));
                      Navigator.pop(ctx);
                      YoMiTsuToast.show(context, 'Copied CSV export', kind: YoMiTsuToastKind.success);
                    },
                    child: const Text('Export CSV'),
                  ),
                  FilledButton.tonal(
                    onPressed: () {
                      final data = TrackerImportExport.exportYoMiTsuJson(store.entries);
                      Clipboard.setData(ClipboardData(text: data));
                      Navigator.pop(ctx);
                      YoMiTsuToast.show(context, 'Copied YoMiTsu Backup JSON', kind: YoMiTsuToastKind.success);
                    },
                    child: const Text('Export Backup JSON'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Paste MAL XML, AniList JSON, CSV, or Backup JSON to import...',
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () async {
                    try {
                      final imported = TrackerImportExport.importAny(ctrl.text);
                      final n = await store.replaceOrMergeEntries(imported);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) {
                        YoMiTsuToast.show(
                          context,
                          'Imported $n tracker entry(s)',
                          kind: YoMiTsuToastKind.success,
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        YoMiTsuToast.show(
                          context,
                          'Import failed',
                          subtitle: '$e',
                          kind: YoMiTsuToastKind.error,
                        );
                      }
                    }
                  },
                  child: const Text('Import List'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        YoMiTsuTrackerStore.instance,
        SecurityGatekeeper.instance,
      ]),
      builder: (context, _) {
        final store = YoMiTsuTrackerStore.instance;
        final items = _filtered(store.entries);

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: const Color(0xFF070B14),
          endDrawer: _buildTrackerHamburgerDrawer(store),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 960;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTopBar(store, wide),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_navTab == 0) ...[
                              _buildKpiRow(store, wide),
                              const SizedBox(height: 10),
                              _buildQuickFilterStrip(wide),
                              const SizedBox(height: 10),
                              Expanded(
                                child: wide || widget.showSidebarAlways
                                    ? Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Expanded(flex: 3, child: _buildSeriesArea(items, wide)),
                                          const SizedBox(width: 12),
                                          SizedBox(width: 270, child: _buildSidebar(store)),
                                        ],
                                      )
                                    : _buildSeriesArea(items, false),
                              ),
                            ] else if (_navTab == 1)
                              Expanded(child: _buildTrackerUpdatesView(store))
                            else if (_navTab == 2) ...[
                              _buildTrackerSourcesBar(),
                              const SizedBox(height: 8),
                              Expanded(child: _buildExternalPlatformView(wide)),
                            ] else
                              Expanded(child: _buildTrackerSettingsView(store)),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          bottomNavigationBar: _buildTrackerBottomNav(),
        );
      },
    );
  }

  Widget _buildTrackerBottomNav() {
    Widget btn(int idx, IconData icon, String label) {
      final selected = _navTab == idx;
      final color = selected ? _goldBright : Colors.white60;
      return Expanded(
        child: InkWell(
          key: Key('tracker_nav_${label.toLowerCase()}'),
          onTap: () {
            setState(() => _navTab = idx);
            if (idx == 2 && !_sourceCache.containsKey('$_activeSourceCode:')) {
              _loadSourceByCode(_activeSourceCode);
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 22, color: color),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0C1220),
        border: Border(top: BorderSide(color: _gold.withValues(alpha: 0.3))),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            btn(0, Icons.home_rounded, 'Home'),
            btn(1, Icons.new_releases_rounded, 'Updates'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: PortalCenterButton(
                size: 48,
                accentColor: _gold,
                onTap: () => widget.onOpenPortal?.call(),
              ),
            ),
            btn(2, Icons.explore_rounded, 'Sources'),
            btn(3, Icons.settings_rounded, 'Settings'),
          ],
        ),
      ),
    );
  }

  Widget _buildTrackerUpdatesView(YoMiTsuTrackerStore store) {
    final upcoming = store.entries.where((e) => e.nextReleaseLabel != null).toList();
    return ListView(
      children: [
        const Text(
          'NEW RELEASES & AIRING COUNTDOWNS',
          style: TextStyle(color: _gold, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.0),
        ),
        const SizedBox(height: 8),
        ...upcoming.map(
          (e) => Card(
            color: const Color(0xFF0E1424),
            child: ListTile(
              leading: const Icon(Icons.notifications_active_rounded, color: _emerald),
              title: Text(e.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              subtitle: Text('${e.worldId} • ${e.progressText}', style: const TextStyle(color: Colors.white70)),
              trailing: Text(e.nextReleaseLabel ?? '', style: const TextStyle(color: _cyan, fontWeight: FontWeight.w700)),
              onTap: () => _openInspector(e),
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'RECENT SYNC ACTIVITY',
          style: TextStyle(color: _gold, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.0),
        ),
        const SizedBox(height: 8),
        ...store.activity.map(
          (a) => ListTile(
            dense: true,
            leading: const Icon(Icons.check_circle_outline_rounded, color: _emerald, size: 18),
            title: Text(a.message, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
            trailing: Text(a.timestampLabel, style: const TextStyle(color: Colors.white38, fontSize: 11)),
          ),
        ),
      ],
    );
  }

  Widget _buildTrackerSettingsView(YoMiTsuTrackerStore store) {
    return ListView(
      children: [
        SwitchListTile(
          title: const Text('Push New Release Notifications', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          subtitle: const Text('Alerts whenever a tracked title releases a new chapter or episode', style: TextStyle(color: Colors.white60)),
          value: _pushReleaseAlerts,
          onChanged: (v) => setState(() => _pushReleaseAlerts = v),
        ),
        ListTile(
          title: const Text('Sync Conflict Resolution', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          trailing: DropdownButton<String>(
            value: _syncConflictPolicy,
            dropdownColor: const Color(0xFF151C2E),
            items: const [
              DropdownMenuItem(value: 'highest', child: Text('Highest Progress Wins')),
              DropdownMenuItem(value: 'local', child: Text('Local Wins')),
              DropdownMenuItem(value: 'remote', child: Text('Remote Wins')),
            ],
            onChanged: (v) => setState(() => _syncConflictPolicy = v ?? 'highest'),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.import_export_rounded, color: _cyan),
          title: const Text('Import / Export Lists (MAL XML, AniList JSON, CSV)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          onTap: _openImportExportSheet,
        ),
        const Divider(color: Colors.white12),
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('CONNECTED PLATFORMS (7)', style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w900)),
        ),
        ...YoMiTsuTrackerPlatform.values.map((p) {
          final ok = store.connectedPlatforms.contains(p.id);
          return SwitchListTile(
            title: Text('${p.shortCode} • ${p.name}', style: const TextStyle(color: Colors.white)),
            value: ok,
            onChanged: (_) => store.togglePlatformConnection(p.id),
          );
        }),
      ],
    );
  }

  Widget _buildTrackerSourcesBar() {
    const sources = [
      ('AL', 'AniList'),
      ('MAL', 'MyAnimeList'),
      ('KT', 'Kitsu'),
      ('SH', 'Shikimori'),
      ('CK', 'ComicK'),
      ('MB', 'MangaBaka'),
      ('HC', 'Hardcover'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: sources.map((s) {
              final active = _activeSourceCode == s.$1;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  key: Key('tracker_source_${s.$1.toLowerCase()}'),
                  label: Text(
                    '${s.$1} • ${s.$2}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                      color: active ? const Color(0xFF1A1205) : Colors.white,
                    ),
                  ),
                  selected: active,
                  selectedColor: _gold,
                  backgroundColor: const Color(0xFF101728),
                  onSelected: (_) => _loadSourceByCode(s.$1, query: _externalSearchCtrl.text),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: const ['All', 'Anime', 'Donghua', 'Manga', 'Manhua', 'Novel'].map((cat) {
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  label: Text(cat, style: const TextStyle(fontSize: 10.5)),
                  selected: _sourceCategoryFilter == cat,
                  onSelected: (_) => setState(() => _sourceCategoryFilter = cat),
                  visualDensity: VisualDensity.compact,
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildExternalPlatformView(bool wide) {
    final label = switch (_activeSourceCode) {
      'CK' => 'ComicK (api.comick.dev)',
      'AL' => 'AniList (graphql.anilist.co)',
      'MAL' => 'MyAnimeList (Jikan v4 + Shikimori mirror)',
      'KT' => 'Kitsu (api/edge)',
      'SH' => 'Shikimori (shikimori.io)',
      'MB' => 'MangaBaka',
      _ => 'Hardcover (OpenLibrary bridge)',
    };
    final q = _externalSearchCtrl.text.trim();
    final raw = _sourceCache['$_activeSourceCode:$q'] ??
        switch (_activeSourceCode) {
          'CK' => _comickItems,
          'AL' => _anilistItems,
          'MAL' => _malItems,
          _ => const <_ExternalTrackerCard>[],
        };
    final items = _sourceCategoryFilter == 'All'
        ? raw
        : raw.where((c) => c.category.toLowerCase() == _sourceCategoryFilter.toLowerCase()).toList();
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _externalSearchCtrl,
                textInputAction: TextInputAction.search,
                onSubmitted: (val) => _loadSourceByCode(_activeSourceCode, query: val, force: true),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search $label...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              onPressed: () => _loadSourceByCode(_activeSourceCode, query: _externalSearchCtrl.text, force: true),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Fetch'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_loadingExternal) const LinearProgressIndicator(),
        if (_externalError != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(_externalError!, style: const TextStyle(color: Colors.amber)),
          ),
        Expanded(
          child: items.isEmpty && !_loadingExternal
              ? Center(
                  child: Text(
                    'Tap Fetch or search to load live entries from $label.',
                    style: const TextStyle(color: Colors.white70),
                  ),
                )
              : GridView.builder(
                  itemCount: items.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: wide ? 4 : 2,
                    childAspectRatio: 0.72,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemBuilder: (_, idx) {
                    final c = items[idx];
                    return InkWell(
                      onTap: () => _openExternalCardDetail(c),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: const Color(0xFF101625),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(13)),
                                child: c.coverUrl != null
                                    ? Image.network(
                                        c.coverUrl!,
                                        width: double.infinity,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => Container(
                                          color: const Color(0xFF1A2238),
                                          alignment: Alignment.center,
                                          child: const Icon(Icons.broken_image_outlined, color: Colors.white38),
                                        ),
                                      )
                                    : Container(
                                        color: const Color(0xFF1A2238),
                                        alignment: Alignment.center,
                                        child: const Icon(Icons.auto_stories_rounded, color: _gold),
                                      ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    c.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white60, fontSize: 10.5),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      if (c.score > 0) ...[
                                        const Icon(Icons.star_rounded, color: Color(0xFFFBBF24), size: 13),
                                        Text(
                                          c.score.toStringAsFixed(1),
                                          style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                                        ),
                                      ],
                                      const Spacer(),
                                      InkWell(
                                        onTap: () => _trackExternalCard(c),
                                        borderRadius: BorderRadius.circular(999),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(999),
                                            color: _gold,
                                          ),
                                          child: const Text(
                                            '+ Track',
                                            style: TextStyle(color: Color(0xFF1A1205), fontSize: 10, fontWeight: FontWeight.w900),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// Exact YoMiTsu Main Portal Top Bar: Fox Mascot + YoMiTsu + Global search pill + Hamburger menu.
  Widget _buildTopBar(YoMiTsuTrackerStore store, bool wide) {
    final activeCtrl = _navTab == 2 ? _externalSearchCtrl : _searchCtrl;
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: Color(0xFF0B0E17),
        border: Border(bottom: BorderSide(color: Colors.white10)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 34,
              height: 34,
              color: const Color(0xFF141829),
              child: Image.asset('assets/yomitsu_mascot.png', fit: BoxFit.cover),
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'YoMiTsu',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF141826),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded, size: 18, color: Colors.white54),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: activeCtrl,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (val) {
                        if (_navTab == 2) {
                          _loadSourceByCode(_activeSourceCode, query: val, force: true);
                        }
                      },
                      style: const TextStyle(color: Colors.white, fontSize: 13.5),
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: 'Global search...',
                        hintStyle: TextStyle(color: Colors.white54, fontSize: 13.5),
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
          const SizedBox(width: 4),
          const HeaderUpdateButton(),
          const PanelStatusInfoPill(panel: YoMiTsuPanelId.tracker),
          IconButton(
            key: const Key('tracker_hamburger_menu'),
            tooltip: 'Tracker Controls & Sync',
            icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 26),
            onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
          ),
        ],
      ),
    );
  }

  /// Right-hand slide-over hamburger drawer holding Portal shortcut, Sync All,
  /// 7-platform Tracker Source Switcher, and all Filters/Sort/View Mode controls.
  Widget _buildTrackerHamburgerDrawer(YoMiTsuTrackerStore store) {
    const worlds = [
      ('all', 'All Worlds'),
      ('yomitsu_one_novel', 'One Novel'),
      ('novel', 'Novel'),
      ('comic', 'Comic'),
      ('anime', 'Anime'),
      ('donghua', 'Donghua'),
      ('drama', 'Drama'),
    ];
    return Drawer(
      width: 320,
      backgroundColor: const Color(0xFF0C111E),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            Row(
              children: [
                const Icon(Icons.track_changes_rounded, color: _emerald, size: 22),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'YOMITSU TRACKER',
                    style: TextStyle(
                      color: _goldBright,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.9,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (widget.onOpenPortal != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onOpenPortal!();
                  },
                  icon: const Icon(Icons.arrow_back_rounded, size: 16),
                  label: const Text('← Back to Portal'),
                ),
              ),
            FilledButton.icon(
              key: const Key('yomitsu_sync_all_button'),
              onPressed: () async {
                Navigator.pop(context);
                final n = await store.syncAll();
                if (mounted) {
                  YoMiTsuToast.show(
                    context,
                    'Synced $n connected platform(s)',
                    subtitle: 'All progress up to date',
                    kind: YoMiTsuToastKind.tracker,
                  );
                }
              },
              icon: const Icon(Icons.sync_rounded, size: 18),
              label: const Text('Sync All Platforms'),
              style: FilledButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: const Color(0xFF1A1205),
                textStyle: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: () {
                Navigator.pop(context);
                _openImportExportSheet();
              },
              icon: const Icon(Icons.import_export_rounded, size: 18),
              label: const Text('Import / Export Lists'),
            ),
            const Divider(height: 24, color: Colors.white12),
            const Text(
              'TRACKER SOURCES (7)',
              style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.9),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: YoMiTsuTrackerPlatform.values.map((p) {
                final connected = store.connectedPlatforms.contains(p.id);
                return InkWell(
                  onTap: () => store.togglePlatformConnection(p.id),
                  onLongPress: () {
                    Navigator.pop(context);
                    setState(() => _navTab = 2);
                    _loadSourceByCode(p.shortCode);
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: connected
                          ? Color(p.argb).withValues(alpha: 0.16)
                          : Colors.white.withValues(alpha: 0.05),
                      border: Border.all(
                        color: connected
                            ? Color(p.argb).withValues(alpha: 0.65)
                            : Colors.white12,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.circle,
                          size: 7,
                          color: connected ? const Color(0xFF4ADE80) : Colors.white24,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${p.shortCode} • ${p.name}',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const Divider(height: 24, color: Colors.white12),
            const Text(
              'STATUS FILTER',
              style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.9),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('All', style: TextStyle(fontSize: 11)),
                  selected: _statusFilter == null,
                  onSelected: (_) => setState(() => _statusFilter = null),
                ),
                ...YoMiTsuTrackerStatus.values.map(
                  (s) => ChoiceChip(
                    label: Text(s.label, style: const TextStyle(fontSize: 11)),
                    selected: _statusFilter == s,
                    onSelected: (_) => setState(() => _statusFilter = s),
                  ),
                ),
              ],
            ),
            const Divider(height: 24, color: Colors.white12),
            const Text(
              'WORLD FILTER',
              style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.9),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: worlds
                  .map(
                    (w) => FilterChip(
                      label: Text(w.$2, style: const TextStyle(fontSize: 11)),
                      selected: _worldFilter == w.$1,
                      onSelected: (_) => setState(() => _worldFilter = w.$1),
                    ),
                  )
                  .toList(),
            ),
            const Divider(height: 24, color: Colors.white12),
            const Text(
              'SORT & VIEW MODE',
              style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.9),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<_YoMiTsuSort>(
              initialValue: _sort,
              dropdownColor: const Color(0xFF151C2E),
              decoration: const InputDecoration(isDense: true, labelText: 'Sort By'),
              items: const [
                DropdownMenuItem(value: _YoMiTsuSort.lastUpdated, child: Text('Last Updated')),
                DropdownMenuItem(value: _YoMiTsuSort.score, child: Text('Score')),
                DropdownMenuItem(value: _YoMiTsuSort.progressPct, child: Text('Progress %')),
                DropdownMenuItem(value: _YoMiTsuSort.titleAz, child: Text('Title A–Z')),
                DropdownMenuItem(value: _YoMiTsuSort.nextRelease, child: Text('Next Airing')),
              ],
              onChanged: (v) => setState(() => _sort = v ?? _sort),
            ),
            const SizedBox(height: 12),
            SegmentedButton<_YoMiTsuViewMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _YoMiTsuViewMode.cards, icon: Icon(Icons.view_agenda_outlined, size: 16), label: Text('Cards')),
                ButtonSegment(value: _YoMiTsuViewMode.grid, icon: Icon(Icons.grid_view_rounded, size: 16), label: Text('Grid')),
                ButtonSegment(value: _YoMiTsuViewMode.table, icon: Icon(Icons.table_rows_rounded, size: 16), label: Text('List')),
              ],
              selected: {_viewMode},
              onSelectionChanged: (s) => setState(() => _viewMode = s.first),
            ),
          ],
        ),
      ),
    );
  }

  /// Compact 1-row quick status strip replacing the tall multi-row filter wall.
  Widget _buildQuickFilterStrip(bool wide) {
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: const Text('All', style: TextStyle(fontSize: 11.5)),
              selected: _statusFilter == null,
              onSelected: (_) => setState(() => _statusFilter = null),
            ),
          ),
          ...YoMiTsuTrackerStatus.values.map(
            (s) => Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(s.label, style: const TextStyle(fontSize: 11.5)),
                selected: _statusFilter == s,
                onSelected: (_) => setState(() => _statusFilter = s),
              ),
            ),
          ),
          const SizedBox(width: 6),
          ActionChip(
            avatar: const Icon(Icons.tune_rounded, size: 15, color: _gold),
            label: const Text('Filters & Sync', style: TextStyle(fontSize: 11.5)),
            onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiRow(YoMiTsuTrackerStore store, bool wide) {
    Widget card(String value, String label, IconData icon, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              colors: [color.withValues(alpha: 0.16), const Color(0xFF0E1424)],
            ),
            border: Border.all(color: _gold.withValues(alpha: 0.42)),
          ),
          child: Row(
            children: [
              Icon(icon, color: color, size: wide ? 24 : 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      value,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: wide ? 19 : 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

    if (wide) {
      return Row(
        children: [
          Expanded(child: card('${store.activeCount}', 'Active', Icons.menu_book_rounded, _cyan)),
          const SizedBox(width: 8),
          Expanded(child: card('${store.completedCount}', 'Completed', Icons.verified_rounded, _emerald)),
          const SizedBox(width: 8),
          Expanded(child: card('${store.totalUnitsLogged}', 'Ch/Ep Logged', Icons.layers_rounded, _gold)),
          const SizedBox(width: 8),
          Expanded(child: card(store.meanScore.toStringAsFixed(1), 'Mean Score', Icons.star_rounded, const Color(0xFFFBBF24))),
        ],
      );
    }

    // 2x2 grid on mobile prevents label truncation (`Com...`, `Mea...`, `33...`).
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: card('${store.activeCount}', 'Active', Icons.menu_book_rounded, _cyan)),
            const SizedBox(width: 8),
            Expanded(child: card('${store.completedCount}', 'Completed', Icons.verified_rounded, _emerald)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: card('${store.totalUnitsLogged}', 'Ch/Ep Logged', Icons.layers_rounded, _gold)),
            const SizedBox(width: 8),
            Expanded(child: card(store.meanScore.toStringAsFixed(1), 'Mean Score', Icons.star_rounded, const Color(0xFFFBBF24))),
          ],
        ),
      ],
    );
  }

  Widget _buildSeriesArea(List<YoMiTsuTrackerEntry> items, bool wide) {
    if (items.isEmpty) {
      return const Center(child: Text('No tracked series match the current filters.'));
    }
    if (_viewMode == _YoMiTsuViewMode.table) {
      return ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (_, idx) {
          final e = items[idx];
          return ListTile(
            dense: true,
            title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${e.worldId} • ${e.progressText} • ★ ${e.score10.toStringAsFixed(1)}'),
            trailing: FilledButton.tonal(
              onPressed: () => YoMiTsuTrackerStore.instance.incrementProgress(e.id),
              child: const Text('+1'),
            ),
            onTap: () => _openInspector(e),
          );
        },
      );
    }

    final cols = _viewMode == _YoMiTsuViewMode.grid ? (wide ? 4 : 2) : (wide ? 3 : 1);
    return GridView.builder(
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        childAspectRatio: _viewMode == _YoMiTsuViewMode.grid ? 1.05 : (wide ? 1.65 : 2.5),
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemBuilder: (_, idx) => _YoMiTsuSeriesCard(
        entry: items[idx],
        onTap: () => _openInspector(items[idx]),
        onIncrement: () => YoMiTsuTrackerStore.instance.incrementProgress(items[idx].id),
      ),
    );
  }

  Widget _buildSidebar(YoMiTsuTrackerStore store) {
    final upcoming = store.entries.where((e) => e.nextReleaseLabel != null).toList();
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: const Color(0xFF0E1424),
            border: Border.all(color: _gold.withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'WEEKLY AIRING SCHEDULE',
                style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0),
              ),
              const SizedBox(height: 8),
              ...upcoming.map(
                (e) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          e.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 11.5),
                        ),
                      ),
                      Text(
                        e.nextReleaseLabel!,
                        style: const TextStyle(color: _emerald, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: const Color(0xFF0E1424),
              border: Border.all(color: _gold.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'RECENT SYNC ACTIVITY',
                  style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.builder(
                    itemCount: store.activity.length,
                    itemBuilder: (_, idx) {
                      final a = store.activity[idx];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '✓ ${a.message} • ${a.timestampLabel}',
                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ExternalTrackerCard {
  const _ExternalTrackerCard({
    required this.id,
    required this.title,
    required this.worldId,
    required this.subtitle,
    required this.score,
    required this.totalUnits,
    this.category = 'Anime',
    this.description = '',
    this.coverUrl,
  });

  final String id;
  final String title;
  final String worldId;
  final String subtitle;
  final double score;
  final int totalUnits;
  final String category;
  final String description;
  final String? coverUrl;
}

class _YoMiTsuSeriesCard extends StatelessWidget {
  const _YoMiTsuSeriesCard({
    required this.entry,
    required this.onTap,
    required this.onIncrement,
  });

  final YoMiTsuTrackerEntry entry;
  final VoidCallback onTap;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final completed = entry.status == YoMiTsuTrackerStatus.completed;
    return InkWell(
      key: Key('yomitsu_card_${entry.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: const Color(0xFF111829),
          border: Border.all(
            color: completed
                ? const Color(0xFF10B981).withValues(alpha: 0.7)
                : Colors.white.withValues(alpha: 0.12),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 62,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF1E3A5F), Color(0xFF0C1220)],
                      ),
                    ),
                    alignment: Alignment.center,
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: entry.progressRatio.clamp(0.0, 1.0),
                            strokeWidth: 3.2,
                            backgroundColor: Colors.white12,
                            color: completed
                                ? const Color(0xFF10B981)
                                : const Color(0xFF22D3EE),
                          ),
                          Text(
                            '${(entry.progressRatio * 100).round()}%',
                            style: const TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '[${entry.worldId}] • ${entry.progressText}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                        ),
                        if (completed)
                          const Text(
                            '[COMPLETED]',
                            style: TextStyle(color: Color(0xFF4ADE80), fontSize: 9.5, fontWeight: FontWeight.w800),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: entry.progressRatio,
                minHeight: 5,
                backgroundColor: Colors.white12,
                color: completed ? const Color(0xFF10B981) : const Color(0xFF22D3EE),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.star_rounded, color: Color(0xFFFBBF24), size: 14),
                const SizedBox(width: 2),
                Text(
                  entry.score10.toStringAsFixed(1),
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                InkWell(
                  key: Key('yomitsu_plus1_${entry.id}'),
                  onTap: onIncrement,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: const Color(0xFFE8C068),
                    ),
                    child: const Text(
                      '+1',
                      style: TextStyle(color: Color(0xFF1A1205), fontSize: 11, fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
