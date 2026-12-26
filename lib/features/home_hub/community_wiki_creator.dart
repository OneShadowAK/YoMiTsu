import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 26 modular Community Wiki creation pills accessible from the upper-right
/// 3-line drawer inside every Community Wiki page.
const List<({String id, String label, IconData icon, List<String> fields})>
    kWikiModularPills = [
  (id: 'character', label: 'Character', icon: Icons.person_rounded, fields: ['Name', 'Pinyin / Alias', 'Age', 'Debut', 'Role', 'Bio']),
  (id: 'relations', label: 'Relations', icon: Icons.people_rounded, fields: ['Character A', 'Relationship', 'Character B', 'Notes']),
  (id: 'cultivation', label: 'Cultivation / Ranks', icon: Icons.trending_up_rounded, fields: ['Realm Name', 'Sub-stages', 'Lifespan', 'Description']),
  (id: 'abilities', label: 'Abilities / Skills', icon: Icons.bolt_rounded, fields: ['Skill Name', 'Grade', 'Owner', 'Effect']),
  (id: 'artifacts', label: 'Weapons / Artifacts', icon: Icons.shield_rounded, fields: ['Item Name', 'Rank', 'Wielder', 'Lore']),
  (id: 'factions', label: 'Factions / Sects', icon: Icons.account_balance_rounded, fields: ['Sect Name', 'Leader', 'Alignment', 'Territory']),
  (id: 'realms', label: 'Realms / Locations', icon: Icons.public_rounded, fields: ['Location Name', 'Region', 'Danger Level', 'Description']),
  (id: 'arcs', label: 'Chapters / Arcs', icon: Icons.menu_book_rounded, fields: ['Arc Title', 'Chapter Range', 'Summary']),
  (id: 'bestiary', label: 'Creatures / Bestiary', icon: Icons.pets_rounded, fields: ['Species', 'Rank', 'Habitat', 'Abilities']),
  (id: 'gallery', label: 'Gallery', icon: Icons.collections_rounded, fields: ['Caption', 'Image URL or Path', 'Artist / Credit']),
  (id: 'timeline', label: 'Timeline', icon: Icons.timeline_rounded, fields: ['Era / Year', 'Event Title', 'Details']),
  (id: 'bloodlines', label: 'Bloodlines', icon: Icons.water_drop_rounded, fields: ['Bloodline', 'Origin', 'Traits']),
  (id: 'laws', label: 'Laws / Dao', icon: Icons.auto_awesome_rounded, fields: ['Dao / Law', 'Comprehension Tier', 'Effects']),
  (id: 'alchemy', label: 'Alchemy / Pills', icon: Icons.science_rounded, fields: ['Pill Name', 'Grade', 'Ingredients', 'Effect']),
  (id: 'formations', label: 'Formations', icon: Icons.grid_goldenratio_rounded, fields: ['Formation Name', 'Type', 'Requirements', 'Effect']),
  (id: 'talismans', label: 'Talismans', icon: Icons.style_rounded, fields: ['Talisman', 'Rank', 'Function']),
  (id: 'mounts', label: 'Pets / Mounts', icon: Icons.cruelty_free_rounded, fields: ['Name', 'Species', 'Master', 'Skills']),
  (id: 'titles', label: 'Titles & Epithets', icon: Icons.military_tech_rounded, fields: ['Title', 'Holder', 'Origin']),
  (id: 'orgs', label: 'Organizations', icon: Icons.corporate_fare_rounded, fields: ['Name', 'Goal', 'Notable Members']),
  (id: 'events', label: 'Historical Events', icon: Icons.event_note_rounded, fields: ['Event', 'Participants', 'Outcome']),
  (id: 'quotes', label: 'Quotes', icon: Icons.format_quote_rounded, fields: ['Speaker', 'Quote', 'Chapter']),
  (id: 'trivia', label: 'Trivia', icon: Icons.lightbulb_rounded, fields: ['Topic', 'Fact']),
  (id: 'geography', label: 'Geography', icon: Icons.terrain_rounded, fields: ['Landform', 'Coordinates / Region', 'Lore']),
  (id: 'economy', label: 'Economy / Currency', icon: Icons.paid_rounded, fields: ['Currency', 'Conversion', 'Notes']),
  (id: 'magic', label: 'Magic / Power Systems', icon: Icons.auto_fix_high_rounded, fields: ['System Name', 'Core Rules', 'Costs']),
  (id: 'lore', label: 'Lore Notes', icon: Icons.history_edu_rounded, fields: ['Heading', 'Content']),
];

class CommunityWikiEntryCard {
  const CommunityWikiEntryCard({
    required this.id,
    required this.pillId,
    required this.pillLabel,
    required this.title,
    required this.fields,
    this.imagePathOrUrl,
  });

  final String id;
  final String pillId;
  final String pillLabel;
  final String title;
  final Map<String, String> fields;
  final String? imagePathOrUrl;

  Map<String, dynamic> toJson() => {
        'id': id,
        'pill_id': pillId,
        'pill_label': pillLabel,
        'title': title,
        'fields': fields,
        'image': imagePathOrUrl,
      };

  factory CommunityWikiEntryCard.fromJson(Map<String, dynamic> m) =>
      CommunityWikiEntryCard(
        id: (m['id'] ?? '').toString(),
        pillId: (m['pill_id'] ?? 'lore').toString(),
        pillLabel: (m['pill_label'] ?? 'Lore').toString(),
        title: (m['title'] ?? 'Entry').toString(),
        fields: ((m['fields'] as Map?) ?? const {}).map(
          (k, v) => MapEntry(k.toString(), v.toString()),
        ),
        imagePathOrUrl: m['image'] as String?,
      );
}

class CommunityWiki {
  const CommunityWiki({
    required this.id,
    required this.title,
    required this.seriesLink,
    required this.summary,
    this.coverPathOrUrl,
    this.entries = const [],
  });

  final String id;
  final String title;
  final String seriesLink;
  final String summary;
  final String? coverPathOrUrl;
  final List<CommunityWikiEntryCard> entries;

  CommunityWiki copyWith({List<CommunityWikiEntryCard>? entries}) => CommunityWiki(
        id: id,
        title: title,
        seriesLink: seriesLink,
        summary: summary,
        coverPathOrUrl: coverPathOrUrl,
        entries: entries ?? this.entries,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'series_link': seriesLink,
        'summary': summary,
        'cover': coverPathOrUrl,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  factory CommunityWiki.fromJson(Map<String, dynamic> m) => CommunityWiki(
        id: (m['id'] ?? '').toString(),
        title: (m['title'] ?? 'Untitled Wiki').toString(),
        seriesLink: (m['series_link'] ?? '').toString(),
        summary: (m['summary'] ?? '').toString(),
        coverPathOrUrl: m['cover'] as String?,
        entries: ((m['entries'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CommunityWikiEntryCard.fromJson)
            .toList(),
      );
}

class CommunityWikiStore extends ChangeNotifier {
  CommunityWikiStore._();
  static final CommunityWikiStore instance = CommunityWikiStore._();

  static const _kStoreKey = 'v33_community_wikis';
  bool _loaded = false;
  List<CommunityWiki> _wikis = const [];

  List<CommunityWiki> get wikis => _wikis;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kStoreKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        _wikis = (jsonDecode(raw) as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(CommunityWiki.fromJson)
            .toList();
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> addWiki(CommunityWiki wiki) async {
    _wikis = [wiki, ..._wikis];
    notifyListeners();
    await _persist();
  }

  Future<void> addEntry(String wikiId, CommunityWikiEntryCard entry) async {
    _wikis = _wikis
        .map((w) => w.id == wikiId ? w.copyWith(entries: [entry, ...w.entries]) : w)
        .toList();
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kStoreKey,
      jsonEncode(_wikis.map((w) => w.toJson()).toList()),
    );
  }
}

Widget _renderCover(String? src, {double? w, double? h}) {
  if (src == null || src.trim().isEmpty) {
    return Container(
      width: w,
      height: h,
      color: const Color(0xFF1A2238),
      alignment: Alignment.center,
      child: const Icon(Icons.auto_stories_rounded, color: Color(0xFFE8C068), size: 32),
    );
  }
  final clean = src.trim();
  if (clean.startsWith('http')) {
    return Image.network(
      clean,
      width: w,
      height: h,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => Container(
        width: w,
        height: h,
        color: const Color(0xFF1A2238),
        child: const Icon(Icons.broken_image_outlined, color: Colors.white38),
      ),
    );
  }
  final f = File(clean);
  if (f.existsSync()) {
    return Image.file(f, width: w, height: h, fit: BoxFit.cover);
  }
  return Container(
    width: w,
    height: h,
    color: const Color(0xFF1A2238),
    child: const Icon(Icons.image_outlined, color: Colors.white38),
  );
}

/// `+ Add/Start a Wiki` illustrated modal form publishing to the shared Community Wiki hub.
Future<CommunityWiki?> showCreateCommunityWikiDialog(BuildContext context) async {
  final titleCtrl = TextEditingController();
  final seriesCtrl = TextEditingController();
  final coverCtrl = TextEditingController();
  final summaryCtrl = TextEditingController();
  final created = await showModalBottomSheet<CommunityWiki>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: const Color(0xFF111625),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          20 + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Start a Community Wiki',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFFFFE29A)),
            ),
            const SizedBox(height: 4),
            const Text(
              'Shared openly in the Community Wiki section — editable with 26 modular pills.',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Wiki Title *', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: seriesCtrl,
              decoration: const InputDecoration(labelText: 'Linked Series Name / URL', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: coverCtrl,
              decoration: const InputDecoration(
                labelText: 'Cover Image (Device file path or URL)',
                hintText: '/storage/emulated/0/... or https://...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: summaryCtrl,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(labelText: 'Lore Summary', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  if (titleCtrl.text.trim().isEmpty) return;
                  Navigator.pop(
                    ctx,
                    CommunityWiki(
                      id: 'cw_${DateTime.now().microsecondsSinceEpoch}',
                      title: titleCtrl.text.trim(),
                      seriesLink: seriesCtrl.text.trim(),
                      summary: summaryCtrl.text.trim(),
                      coverPathOrUrl: coverCtrl.text.trim().isEmpty ? null : coverCtrl.text.trim(),
                    ),
                  );
                },
                icon: const Icon(Icons.publish_rounded),
                label: const Text('Publish to Community Wiki'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (created != null) {
    await CommunityWikiStore.instance.addWiki(created);
  }
  return created;
}

class CommunityWikiDetailPage extends StatelessWidget {
  const CommunityWikiDetailPage({super.key, required this.wikiId});
  final String wikiId;

  Future<void> _openPillForm(
    BuildContext context,
    ({String id, String label, IconData icon, List<String> fields}) pill,
  ) async {
    final ctrls = {for (final f in pill.fields) f: TextEditingController()};
    final imgCtrl = TextEditingController();
    final saved = await showModalBottomSheet<CommunityWikiEntryCard>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF121728),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            18,
            0,
            18,
            20 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(pill.icon, color: const Color(0xFFE8C068)),
                  const SizedBox(width: 8),
                  Text(
                    'Add ${pill.label} Card',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final f in pill.fields) ...[
                TextField(
                  controller: ctrls[f],
                  minLines: (f == 'Bio' || f == 'Description' || f == 'Summary' || f == 'Content' || f == 'Notes') ? 2 : 1,
                  maxLines: 5,
                  decoration: InputDecoration(labelText: f, border: const OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: imgCtrl,
                decoration: const InputDecoration(
                  labelText: 'Card Image (URL or device path)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    final firstKey = pill.fields.first;
                    final title = ctrls[firstKey]!.text.trim();
                    if (title.isEmpty) return;
                    Navigator.pop(
                      ctx,
                      CommunityWikiEntryCard(
                        id: 'cwe_${DateTime.now().microsecondsSinceEpoch}',
                        pillId: pill.id,
                        pillLabel: pill.label,
                        title: title,
                        fields: {
                          for (final e in ctrls.entries)
                            if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
                        },
                        imagePathOrUrl: imgCtrl.text.trim().isEmpty ? null : imgCtrl.text.trim(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_card_rounded),
                  label: const Text('Save Illustrated Card'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved != null) {
      await CommunityWikiStore.instance.addEntry(wikiId, saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: CommunityWikiStore.instance,
      builder: (context, _) {
        final wiki = CommunityWikiStore.instance.wikis.where((w) => w.id == wikiId).firstOrNull;
        if (wiki == null) {
          return const Scaffold(body: Center(child: Text('Community Wiki not found.')));
        }
        return Scaffold(
          backgroundColor: const Color(0xFF0A0D16),
          appBar: AppBar(
            title: Text(wiki.title),
            actions: [
              Builder(
                builder: (ctx) => IconButton(
                  tooltip: 'Modular Wiki Builder (26 Pills)',
                  icon: const Icon(Icons.menu_rounded),
                  onPressed: () => Scaffold.of(ctx).openEndDrawer(),
                ),
              ),
            ],
          ),
          endDrawer: Drawer(
            backgroundColor: const Color(0xFF0E1322),
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
                    child: Text(
                      'Modular Creation Pills (26)',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFFFFE29A)),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'Tap any module to append an illustrated card to this wiki.',
                      style: TextStyle(fontSize: 11.5, color: Colors.white60),
                    ),
                  ),
                  const Divider(),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: kWikiModularPills
                            .map(
                              (pill) => ActionChip(
                                avatar: Icon(pill.icon, size: 15, color: const Color(0xFF00E5FF)),
                                label: Text(pill.label, style: const TextStyle(fontSize: 11.5)),
                                onPressed: () {
                                  Navigator.pop(context);
                                  _openPillForm(context, pill);
                                },
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(
                  height: 150,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _renderCover(wiki.coverPathOrUrl),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0xDD0A0D16)],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 12,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(wiki.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white)),
                            if (wiki.summary.isNotEmpty)
                              Text(wiki.summary, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (wiki.entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No wiki entries yet. Open the upper-right menu (≡) to add illustrated cards using 26 modular pills!',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white60),
                  ),
                )
              else
                ...wiki.entries.map(
                  (e) => Card(
                    color: const Color(0xFF13192A),
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (e.imagePathOrUrl != null) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: _renderCover(e.imagePathOrUrl, w: 64, h: 86),
                            ),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    color: const Color(0xFF00E5FF).withValues(alpha: 0.16),
                                  ),
                                  child: Text(e.pillLabel, style: const TextStyle(fontSize: 10, color: Color(0xFF00E5FF), fontWeight: FontWeight.w800)),
                                ),
                                const SizedBox(height: 4),
                                Text(e.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                                const SizedBox(height: 4),
                                for (final kv in e.fields.entries.skip(1))
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 2),
                                    child: Text(
                                      '${kv.key}: ${kv.value}',
                                      style: const TextStyle(fontSize: 12, color: Colors.white70),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
