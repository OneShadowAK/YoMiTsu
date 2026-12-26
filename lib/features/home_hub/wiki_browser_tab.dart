import 'dart:convert';

import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:material_ui/material_ui.dart';

import 'community_wiki_creator.dart';
import '../portal/panel_status_notice_card.dart';
import '../../ui/core/yomitsu_toast.dart';

class SavedWikiSite {
  const SavedWikiSite({required this.name, required this.baseUrl});
  final String name;
  final String baseUrl;

  Map<String, dynamic> toJson() => {'name': name, 'baseUrl': baseUrl};
  factory SavedWikiSite.fromJson(Map<String, dynamic> m) => SavedWikiSite(
        name: m['name'] as String? ?? 'Wiki',
        baseUrl: m['baseUrl'] as String? ?? '',
      );
}

class WikiSearchResult {
  const WikiSearchResult({
    required this.title,
    required this.snippet,
    required this.pageUrl,
    required this.apiBaseUrl,
  });

  final String title;
  final String snippet;
  final String pageUrl;
  final String apiBaseUrl;
}

class BookmarkedWikiArticle {
  const BookmarkedWikiArticle({
    required this.title,
    required this.wikiName,
    required this.pageUrl,
    required this.plainText,
    required this.savedAtIso,
  });

  final String title;
  final String wikiName;
  final String pageUrl;
  final String plainText;
  final String savedAtIso;

  Map<String, dynamic> toJson() => {
        'title': title,
        'wiki_name': wikiName,
        'page_url': pageUrl,
        'plain_text': plainText,
        'saved_at': savedAtIso,
      };

  factory BookmarkedWikiArticle.fromJson(Map<String, dynamic> m) =>
      BookmarkedWikiArticle(
        title: (m['title'] ?? '').toString(),
        wikiName: (m['wiki_name'] ?? 'Wiki').toString(),
        pageUrl: (m['page_url'] ?? '').toString(),
        plainText: (m['plain_text'] ?? '').toString(),
        savedAtIso: (m['saved_at'] ?? '').toString(),
      );
}

class WikiArticleDossier {
  const WikiArticleDossier({
    required this.title,
    required this.wikiName,
    required this.pageUrl,
    required this.plainText,
    this.portraitUrl,
    this.badgeLabel = 'Codex Entry',
    this.stats = const [],
    this.biography = '',
    this.abilities = '',
    this.relationships = '',
    this.galleryUrls = const [],
  });

  final String title;
  final String wikiName;
  final String pageUrl;
  final String plainText;
  final String? portraitUrl;
  final String badgeLabel;
  final List<({String label, String value})> stats;
  final String biography;
  final String abilities;
  final String relationships;
  final List<String> galleryUrls;

  static String? _cleanImgUrl(String? raw, String baseUrl) {
    if (raw == null || raw.trim().isEmpty) return null;
    var u = raw.trim();
    if (u.startsWith('data:') || u.toLowerCase().contains('.svg')) return null;
    if (u.startsWith('//')) u = 'https:$u';
    if (u.startsWith('/')) {
      final base = Uri.tryParse(baseUrl);
      if (base != null && base.hasScheme) {
        u = '${base.scheme}://${base.host}$u';
      }
    }
    return u.startsWith('http') ? u : null;
  }

  static WikiArticleDossier parseHtml({
    required String htmlStr,
    required String title,
    required String wikiName,
    required String pageUrl,
    required String apiBaseUrl,
  }) {
    final doc = html_parser.parse(htmlStr);
    doc.querySelectorAll('script,style,.navbox,.mw-editsection,.toc').forEach((e) => e.remove());

    // Portrait from MediaWiki portable-infobox or classic infobox table
    String? portraitUrl;
    for (final sel in [
      '.pi-image-thumbnail',
      '.portable-infobox img',
      '.infobox img',
      '.thumbimage',
      'figure img',
    ]) {
      final img = doc.querySelector(sel);
      final candidate = _cleanImgUrl(
        img?.attributes['data-src'] ?? img?.attributes['src'],
        apiBaseUrl,
      );
      if (candidate != null) {
        portraitUrl = candidate;
        break;
      }
    }

    // Infobox stats
    final stats = <({String label, String value})>[];
    for (final item in doc.querySelectorAll('.pi-item.pi-data')) {
      final k = item.querySelector('.pi-data-label')?.text.trim() ?? '';
      final v = item.querySelector('.pi-data-value')?.text.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
      if (k.isNotEmpty && v.isNotEmpty && stats.length < 16) {
        stats.add((label: k, value: v));
      }
    }
    if (stats.isEmpty) {
      for (final row in doc.querySelectorAll('.infobox tr')) {
        final th = row.querySelector('th')?.text.trim() ?? '';
        final td = row.querySelector('td')?.text.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
        if (th.isNotEmpty && td.isNotEmpty && stats.length < 16) {
          stats.add((label: th, value: td));
        }
      }
    }

    // Gallery URLs
    final gallery = <String>[];
    for (final img in doc.querySelectorAll('img')) {
      final u = _cleanImgUrl(
        img.attributes['data-src'] ?? img.attributes['src'],
        apiBaseUrl,
      );
      if (u != null && !gallery.contains(u) && !u.contains('1x1')) {
        gallery.add(u);
      }
      if (gallery.length >= 12) break;
    }

    // Sectioned text extraction
    final bioBuf = <String>[];
    final abilBuf = <String>[];
    final relBuf = <String>[];
    var bucket = 'bio';
    final root = doc.querySelector('.mw-parser-output') ?? doc.body;
    if (root != null) {
      for (final el in root.children) {
        final tag = el.localName ?? '';
        final txt = el.text.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (txt.isEmpty) continue;
        if (tag == 'h2' || tag == 'h3') {
          final low = txt.toLowerCase();
          if (RegExp(r'abilit|power|skill|technique|cultivat|weapon|equip|magic|arsenal|capabilit').hasMatch(low)) {
            bucket = 'abil';
          } else if (RegExp(r'relat|allies|family|enem|rival|affiliat|friend|bond|romance').hasMatch(low)) {
            bucket = 'rel';
          } else if (RegExp(r'gallery|reference|external|navigation|trivia').hasMatch(low)) {
            continue;
          } else {
            bucket = 'bio';
          }
          if (bucket == 'abil') abilBuf.add('## $txt');
          if (bucket == 'rel') relBuf.add('## $txt');
          if (bucket == 'bio') bioBuf.add('## $txt');
        } else if (tag == 'p' || tag == 'ul' || tag == 'ol') {
          if (bucket == 'abil') {
            abilBuf.add(txt);
          } else if (bucket == 'rel') {
            relBuf.add(txt);
          } else {
            bioBuf.add(txt);
          }
        }
      }
    }

    final plainText = doc
        .querySelectorAll('p,h2,h3,li')
        .map((e) => e.text.trim())
        .where((t) => t.isNotEmpty)
        .join('\n\n');

    String badge = 'Codex Entry';
    for (final s in stats) {
      if (RegExp(r'status|rank|tier|race|species|realm|grade', caseSensitive: false)
          .hasMatch(s.label)) {
        badge = s.value.split(',').first.trim();
        if (badge.length > 22) badge = badge.substring(0, 22);
        break;
      }
    }

    return WikiArticleDossier(
      title: title,
      wikiName: wikiName,
      pageUrl: pageUrl,
      plainText: plainText.isNotEmpty
          ? plainText
          : 'Could not load article HTML via MediaWiki API. Use Open in Browser below.',
      portraitUrl: portraitUrl,
      badgeLabel: badge,
      stats: stats,
      biography: bioBuf.isNotEmpty ? bioBuf.join('\n\n') : plainText,
      abilities: abilBuf.isNotEmpty
          ? abilBuf.join('\n\n')
          : 'No dedicated abilities or techniques section detected for this entry.',
      relationships: relBuf.isNotEmpty
          ? relBuf.join('\n\n')
          : 'No dedicated relationships or affiliations section detected for this entry.',
      galleryUrls: gallery,
    );
  }
}

/// Real MediaWiki Action API browser (`action=opensearch` + `action=parse&format=json&origin=*`)
/// with preset wikis, full-text article search, clean dark-mode article reader, and offline
/// article bookmarking.
class WikiBrowserTab extends StatefulWidget {
  const WikiBrowserTab({super.key, this.initialQuery});
  final String? initialQuery;

  @override
  State<WikiBrowserTab> createState() => _WikiBrowserTabState();
}

class _WikiBrowserTabState extends State<WikiBrowserTab> {
  static const _kSavedWikis = 'v31_saved_wikis';
  static const _kBookmarkedArticles = 'v31_wiki_bookmarks';
  static const _ua = 'YoMiTsu-MediaWiki/3.1 (https://github.com/YoMitsuApp/YoMiTsu)';

  final _searchCtrl = TextEditingController();
  List<SavedWikiSite> _wikis = const [
    SavedWikiSite(name: 'Martial World', baseUrl: 'https://martial-world.fandom.com'),
    SavedWikiSite(name: 'Lord of Mysteries', baseUrl: 'https://lordofthemysteries.fandom.com'),
    SavedWikiSite(name: 'Wikipedia', baseUrl: 'https://en.wikipedia.org/w'),
    SavedWikiSite(name: 'Miraheze', baseUrl: 'https://meta.miraheze.org/w'),
  ];
  List<BookmarkedWikiArticle> _bookmarks = const [];
  int _selectedWikiIdx = 0;
  List<WikiSearchResult> _results = const [];
  bool _loading = false;
  bool _showBookmarks = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPersisted();
    CommunityWikiStore.instance.ensureLoaded();
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _searchCtrl.text = widget.initialQuery!;
      _runSearch();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      PanelStatusNoticeCard.maybeShowOnce(context, YoMiTsuPanelId.wiki);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPersisted() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kSavedWikis);
    final rawBm = prefs.getString(_kBookmarkedArticles);
    if (!mounted) return;
    setState(() {
      if (raw != null) {
        try {
          final list = (jsonDecode(raw) as List<dynamic>)
              .map((e) => SavedWikiSite.fromJson(e as Map<String, dynamic>))
              .where((w) => w.baseUrl.startsWith('http'))
              .toList();
          if (list.isNotEmpty) _wikis = list;
        } catch (_) {}
      }
      if (rawBm != null) {
        try {
          _bookmarks = (jsonDecode(rawBm) as List<dynamic>)
              .whereType<Map<String, dynamic>>()
              .map(BookmarkedWikiArticle.fromJson)
              .toList();
        } catch (_) {}
      }
    });
  }

  Future<void> _persistWikis() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kSavedWikis,
      jsonEncode(_wikis.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _persistBookmarks() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kBookmarkedArticles,
      jsonEncode(_bookmarks.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _addWikiDialog() async {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: 'https://');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Fandom / MediaWiki'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 6,
              children: [
                ActionChip(
                  label: const Text('Solo Leveling'),
                  onPressed: () {
                    nameCtrl.text = 'Solo Leveling';
                    urlCtrl.text = 'https://solo-leveling.fandom.com';
                  },
                ),
                ActionChip(
                  label: const Text('BTTH'),
                  onPressed: () {
                    nameCtrl.text = 'BTTH Wiki';
                    urlCtrl.text = 'https://battle-through-the-heavens.fandom.com';
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Wiki Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(
                labelText: 'Base URL',
                hintText: 'https://my-series.fandom.com',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true && urlCtrl.text.trim().startsWith('http')) {
      setState(() {
        _wikis = [
          ..._wikis,
          SavedWikiSite(
            name: nameCtrl.text.trim().isEmpty
                ? (Uri.tryParse(urlCtrl.text.trim())?.host ?? 'Custom Wiki')
                : nameCtrl.text.trim(),
            baseUrl: urlCtrl.text.trim().replaceAll(RegExp(r'/+$'), ''),
          ),
        ];
        _selectedWikiIdx = _wikis.length - 1;
      });
      await _persistWikis();
    }
  }

  Future<void> _runSearch() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty || _wikis.isEmpty) return;
    final wiki = _wikis[_selectedWikiIdx.clamp(0, _wikis.length - 1)];
    setState(() {
      _loading = true;
      _error = null;
      _showBookmarks = false;
    });
    try {
      final apiUri = Uri.parse(
        '${wiki.baseUrl}/api.php?action=opensearch&search=${Uri.encodeQueryComponent(q)}&limit=15&format=json&origin=*',
      );
      final resp = await http
          .get(apiUri, headers: const {'User-Agent': _ua})
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      if (data is List && data.length >= 4) {
        final titles = (data[1] as List).map((e) => e.toString()).toList();
        final descs = (data[2] as List).map((e) => e.toString()).toList();
        final urls = (data[3] as List).map((e) => e.toString()).toList();
        setState(() {
          _results = [
            for (var i = 0; i < titles.length; i++)
              WikiSearchResult(
                title: titles[i],
                snippet: i < descs.length && descs[i].isNotEmpty
                    ? descs[i]
                    : 'Tap to read full dark-mode article via MediaWiki API',
                pageUrl: i < urls.length ? urls[i] : '${wiki.baseUrl}/wiki/${titles[i]}',
                apiBaseUrl: wiki.baseUrl,
              ),
          ];
        });
      }
    } catch (e) {
      setState(() => _error = 'MediaWiki API lookup unavailable: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openArticle(WikiSearchResult result, String wikiName) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    WikiArticleDossier? dossier;
    try {
      final parseUri = Uri.parse(
        '${result.apiBaseUrl}/api.php?action=parse&page=${Uri.encodeQueryComponent(result.title)}&prop=text&format=json&origin=*',
      );
      final resp = await http
          .get(parseUri, headers: const {'User-Agent': _ua})
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
        final htmlStr =
            ((j['parse'] as Map<String, dynamic>?)?['text'] as Map<String, dynamic>?)?['*']
                    ?.toString() ??
                '';
        dossier = WikiArticleDossier.parseHtml(
          htmlStr: htmlStr,
          title: result.title,
          wikiName: wikiName,
          pageUrl: result.pageUrl,
          apiBaseUrl: result.apiBaseUrl,
        );
      }
    } catch (_) {}
    if (!mounted) return;
    Navigator.pop(context); // dismiss spinner
    dossier ??= WikiArticleDossier(
      title: result.title,
      wikiName: wikiName,
      pageUrl: result.pageUrl,
      plainText: 'Could not load article HTML via MediaWiki API. Use Open in Browser below.',
      biography: 'Could not load article HTML via MediaWiki API. Use Open in Browser below.',
    );
    _pushDossierReader(dossier);
  }

  void _pushArticleReader({
    required String title,
    required String wikiName,
    required String pageUrl,
    required String plainText,
  }) {
    _pushDossierReader(
      WikiArticleDossier(
        title: title,
        wikiName: wikiName,
        pageUrl: pageUrl,
        plainText: plainText,
        biography: plainText,
      ),
    );
  }

  void _pushDossierReader(WikiArticleDossier dossier) {
    final already = _bookmarks.any((b) => b.pageUrl == dossier.pageUrl);
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _WikiDossierPage(
          dossier: dossier,
          initiallyBookmarked: already,
          onToggleBookmark: () async {
            setState(() {
              if (_bookmarks.any((b) => b.pageUrl == dossier.pageUrl)) {
                _bookmarks = _bookmarks
                    .where((b) => b.pageUrl != dossier.pageUrl)
                    .toList();
              } else {
                _bookmarks = [
                  BookmarkedWikiArticle(
                    title: dossier.title,
                    wikiName: dossier.wikiName,
                    pageUrl: dossier.pageUrl,
                    plainText: dossier.plainText,
                    savedAtIso: DateTime.now().toUtc().toIso8601String(),
                  ),
                  ..._bookmarks,
                ];
              }
            });
            await _persistBookmarks();
            if (mounted) {
              YoMiTsuToast.show(context, 'Updated offline wiki bookmark.');
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeWiki =
        _wikis.isNotEmpty ? _wikis[_selectedWikiIdx.clamp(0, _wikis.length - 1)] : null;
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Fandom & MediaWiki',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: 'Offline Saved Articles',
                  isSelected: _showBookmarks,
                  icon: Badge(
                    isLabelVisible: _bookmarks.isNotEmpty,
                    label: Text('${_bookmarks.length}'),
                    child: const Icon(Icons.bookmarks_rounded),
                  ),
                  onPressed: () => setState(() => _showBookmarks = !_showBookmarks),
                ),
                FilledButton.tonalIcon(
                  onPressed: _addWikiDialog,
                  icon: const Icon(Icons.add_link_rounded, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _wikis.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, idx) => ChoiceChip(
                  label: Text(_wikis[idx].name, style: const TextStyle(fontSize: 12)),
                  selected: idx == _selectedWikiIdx,
                  onSelected: (_) => setState(() => _selectedWikiIdx = idx),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _runSearch(),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search ${activeWiki?.name ?? 'MediaWiki'} via API...',
                prefixIcon: const Icon(Icons.menu_book_rounded, size: 18),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search_rounded),
                  onPressed: _runSearch,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(_error!, style: const TextStyle(color: Colors.amber)),
              ),
            Expanded(
              child: _showBookmarks
                  ? (_bookmarks.isEmpty
                      ? const Center(child: Text('No offline wiki articles bookmarked yet.'))
                      : ListView.builder(
                          itemCount: _bookmarks.length,
                          itemBuilder: (_, i) {
                            final bm = _bookmarks[i];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: const Icon(Icons.offline_pin_rounded,
                                    color: Color(0xFF10B981)),
                                title: Text(bm.title,
                                    style: const TextStyle(fontWeight: FontWeight.w700)),
                                subtitle: Text(bm.wikiName),
                                onTap: () => _pushArticleReader(
                                  title: bm.title,
                                  wikiName: bm.wikiName,
                                  pageUrl: bm.pageUrl,
                                  plainText: bm.plainText,
                                ),
                              ),
                            );
                          },
                        ))
                  : (_results.isEmpty
                      ? ListenableBuilder(
                          listenable: CommunityWikiStore.instance,
                          builder: (context, _) {
                            final cw = CommunityWikiStore.instance.wikis;
                            return ListView(
                              padding: const EdgeInsets.only(bottom: 84),
                              children: [
                                if (cw.isNotEmpty) ...[
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 6),
                                    child: Text(
                                      'Community Wikis',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFFFFE29A),
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    height: 150,
                                    child: ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      itemCount: cw.length,
                                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                                      itemBuilder: (_, idx) {
                                        final wiki = cw[idx];
                                        return InkWell(
                                          borderRadius: BorderRadius.circular(14),
                                          onTap: () => Navigator.push(
                                            context,
                                            MaterialPageRoute<void>(
                                              builder: (_) => CommunityWikiDetailPage(wikiId: wiki.id),
                                            ),
                                          ),
                                          child: Container(
                                            width: 140,
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              borderRadius: BorderRadius.circular(14),
                                              color: const Color(0xFF141A2B),
                                              border: Border.all(
                                                color: const Color(0xFFE8C068).withValues(alpha: 0.45),
                                              ),
                                            ),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              mainAxisAlignment: MainAxisAlignment.end,
                                              children: [
                                                const Icon(Icons.public_rounded, color: Color(0xFFFFE29A)),
                                                const Spacer(),
                                                Text(
                                                  wiki.title,
                                                  maxLines: 2,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                                                ),
                                                Text(
                                                  '${wiki.entries.length} card(s)',
                                                  style: const TextStyle(fontSize: 10.5, color: Color(0xFF00E5FF)),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                // Categorized Multi-Wiki Character Grids
                                for (var wi = 0; wi < _wikis.length; wi++) ...[
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 6),
                                    child: Row(
                                      children: [
                                        Text(
                                          _wikis[wi].name,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        const Spacer(),
                                        TextButton(
                                          onPressed: () {
                                            setState(() => _selectedWikiIdx = wi);
                                            _searchCtrl.text = _wikis[wi].name.split(' ').first;
                                            _runSearch();
                                          },
                                          child: const Text('Browse'),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(
                                    height: 82,
                                    child: ListView(
                                      scrollDirection: Axis.horizontal,
                                      children: [
                                        for (final topic in _quickTopicsFor(_wikis[wi].name))
                                          Padding(
                                            padding: const EdgeInsets.only(right: 8),
                                            child: InkWell(
                                              borderRadius: BorderRadius.circular(14),
                                              onTap: () {
                                                setState(() => _selectedWikiIdx = wi);
                                                _searchCtrl.text = topic;
                                                _runSearch();
                                              },
                                              child: Container(
                                                width: 128,
                                                padding: const EdgeInsets.all(10),
                                                decoration: BoxDecoration(
                                                  borderRadius: BorderRadius.circular(14),
                                                  gradient: const LinearGradient(
                                                    colors: [Color(0xFF1A2238), Color(0xFF111624)],
                                                  ),
                                                  border: Border.all(color: Colors.white12),
                                                ),
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  mainAxisAlignment: MainAxisAlignment.center,
                                                  children: [
                                                    const Icon(Icons.person_search_rounded, size: 18, color: Color(0xFF00E5FF)),
                                                    const SizedBox(height: 6),
                                                    Text(
                                                      topic,
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            );
                          },
                        )
                      : ListView.builder(
                          itemCount: _results.length,
                          itemBuilder: (context, idx) {
                            final r = _results[idx];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  child: Icon(Icons.article_rounded, size: 18),
                                ),
                                title: Text(
                                  r.title,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                subtitle: Text(
                                  r.snippet,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: const Icon(Icons.chevron_right_rounded),
                                onTap: () =>
                                    _openArticle(r, activeWiki?.name ?? 'Wiki'),
                              ),
                            );
                          },
                        )),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('wiki_create_community_fab'),
        onPressed: () async {
          final created = await showCreateCommunityWikiDialog(context);
          if (created != null && context.mounted) {
            Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => CommunityWikiDetailPage(wikiId: created.id),
              ),
            );
          }
        },
        icon: const Icon(Icons.add_circle_outline_rounded),
        label: const Text('+ Add/Start a Wiki'),
      ),
    );
  }

  List<String> _quickTopicsFor(String wikiName) {
    final low = wikiName.toLowerCase();
    if (low.contains('martial')) {
      return const ['Lin Ming', 'Mu Qianyu', 'Sheng Mei', 'Cultivation'];
    }
    if (low.contains('mysteries')) {
      return const ['Klein Moretti', 'Audrey Hall', 'Amon', 'Pathways'];
    }
    if (low.contains('solo')) {
      return const ['Sung Jinwoo', 'Cha Hae-In', 'Shadow Army'];
    }
    return const ['Main Character', 'Abilities', 'Power System', 'World'];
  }
}

class _WikiDossierPage extends StatefulWidget {
  const _WikiDossierPage({
    required this.dossier,
    required this.initiallyBookmarked,
    required this.onToggleBookmark,
  });

  final WikiArticleDossier dossier;
  final bool initiallyBookmarked;
  final Future<void> Function() onToggleBookmark;

  @override
  State<_WikiDossierPage> createState() => _WikiDossierPageState();
}

class _WikiDossierPageState extends State<_WikiDossierPage>
    with SingleTickerProviderStateMixin {
  late bool _bookmarked = widget.initiallyBookmarked;
  late final TabController _tabCtrl = TabController(length: 4, vsync: this);

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Widget _renderSectionText(String text) {
    final blocks = text.split('\n\n').where((b) => b.trim().isNotEmpty).toList();
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: blocks.length,
      itemBuilder: (_, i) {
        final b = blocks[i].trim();
        if (b.startsWith('## ')) {
          return Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8C068),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    b.substring(3),
                    style: const TextStyle(
                      color: Color(0xFFFFE29A),
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: const Color(0xFF131929),
            border: Border.all(color: Colors.white12),
          ),
          child: SelectableText(
            b,
            style: const TextStyle(
              fontSize: 14.5,
              height: 1.65,
              color: Color(0xFFE5E7EB),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dossier;
    return Scaffold(
      backgroundColor: const Color(0xFF0A0D16),
      appBar: AppBar(
        title: Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: _bookmarked ? 'Bookmarked offline' : 'Bookmark offline',
            icon: Icon(
              _bookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              color: _bookmarked ? const Color(0xFFFFB300) : null,
            ),
            onPressed: () async {
              await widget.onToggleBookmark();
              if (mounted) setState(() => _bookmarked = !_bookmarked);
            },
          ),
          IconButton(
            tooltip: 'Open in browser',
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () => launchUrl(
              Uri.parse(d.pageUrl),
              mode: LaunchMode.externalApplication,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Game-Style Character Poster & Dossier Header
          Container(
            margin: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1A2238), Color(0xFF0F1320)],
              ),
              border: Border.all(
                color: const Color(0xFFE8C068).withValues(alpha: 0.55),
                width: 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF00E5FF).withValues(alpha: 0.14),
                  blurRadius: 18,
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 84,
                        height: 112,
                        decoration: BoxDecoration(
                          color: const Color(0xFF111728),
                          border: Border.all(
                            color: const Color(0xFFE8C068).withValues(alpha: 0.6),
                          ),
                        ),
                        child: d.portraitUrl != null
                            ? Image.network(
                                d.portraitUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.person_rounded,
                                  size: 40,
                                  color: Colors.white38,
                                ),
                              )
                            : const Icon(
                                Icons.shield_moon_rounded,
                                size: 40,
                                color: Color(0xFFE8C068),
                              ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: const Color(0xFFE8C068).withValues(alpha: 0.2),
                              border: Border.all(
                                color: const Color(0xFFE8C068).withValues(alpha: 0.7),
                              ),
                            ),
                            child: Text(
                              d.badgeLabel.toUpperCase(),
                              style: const TextStyle(
                                color: Color(0xFFFFE29A),
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            d.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${d.wikiName} Archive • Character Dossier',
                            style: const TextStyle(
                              color: Color(0xFF00E5FF),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (d.stats.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      childAspectRatio: 3.1,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 6,
                    ),
                    itemCount: d.stats.length > 6 ? 6 : d.stats.length,
                    itemBuilder: (_, idx) {
                      final s = d.stats[idx];
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(s.label),
                            content: SelectableText(s.value),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            color: Colors.white.withValues(alpha: 0.05),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                s.label.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                s.value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          TabBar(
            controller: _tabCtrl,
            isScrollable: false,
            indicatorColor: const Color(0xFFE8C068),
            labelColor: const Color(0xFFFFE29A),
            unselectedLabelColor: Colors.white60,
            labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            tabs: const [
              Tab(text: 'Biography'),
              Tab(text: 'Abilities'),
              Tab(text: 'Relations'),
              Tab(text: 'Gallery'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                _renderSectionText(d.biography),
                _renderSectionText(d.abilities),
                _renderSectionText(d.relationships),
                d.galleryUrls.isEmpty
                    ? const Center(
                        child: Text(
                          'No gallery images found on this wiki entry.',
                          style: TextStyle(color: Colors.white54),
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.all(14),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: 0.9,
                        ),
                        itemCount: d.galleryUrls.length,
                        itemBuilder: (_, idx) => ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.network(
                            d.galleryUrls[idx],
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              color: const Color(0xFF151C2E),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.broken_image_outlined,
                                color: Colors.white38,
                              ),
                            ),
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
}
