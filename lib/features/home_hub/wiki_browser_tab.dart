import 'dart:convert';

import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:material_ui/material_ui.dart';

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
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _searchCtrl.text = widget.initialQuery!;
      _runSearch();
    }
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
    String plainText = '';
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
        final doc = html_parser.parse(htmlStr);
        doc.querySelectorAll('script,style,.navbox,.mw-editsection').forEach((e) => e.remove());
        plainText = doc.querySelectorAll('p,h2,h3,li').map((e) => e.text.trim()).where((t) => t.isNotEmpty).join('\n\n');
      }
    } catch (_) {}
    if (!mounted) return;
    Navigator.pop(context); // dismiss spinner
    if (plainText.isEmpty) {
      plainText = 'Could not load article HTML via MediaWiki API. Use Open in Browser below.';
    }
    _pushArticleReader(
      title: result.title,
      wikiName: wikiName,
      pageUrl: result.pageUrl,
      plainText: plainText,
    );
  }

  void _pushArticleReader({
    required String title,
    required String wikiName,
    required String pageUrl,
    required String plainText,
  }) {
    final already = _bookmarks.any((b) => b.pageUrl == pageUrl);
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: const Color(0xFF0C101A),
          appBar: AppBar(
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: already ? 'Bookmarked offline' : 'Bookmark offline',
                icon: Icon(
                  already ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                  color: already ? const Color(0xFFFFB300) : null,
                ),
                onPressed: () async {
                  setState(() {
                    if (_bookmarks.any((b) => b.pageUrl == pageUrl)) {
                      _bookmarks = _bookmarks.where((b) => b.pageUrl != pageUrl).toList();
                    } else {
                      _bookmarks = [
                        BookmarkedWikiArticle(
                          title: title,
                          wikiName: wikiName,
                          pageUrl: pageUrl,
                          plainText: plainText,
                          savedAtIso: DateTime.now().toUtc().toIso8601String(),
                        ),
                        ..._bookmarks,
                      ];
                    }
                  });
                  await _persistBookmarks();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Updated offline wiki bookmark.')),
                    );
                  }
                },
              ),
              IconButton(
                tooltip: 'Open in browser',
                icon: const Icon(Icons.open_in_new_rounded),
                onPressed: () => launchUrl(
                  Uri.parse(pageUrl),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              plainText,
              style: const TextStyle(
                fontSize: 15,
                height: 1.65,
                color: Color(0xFFE5E7EB),
              ),
            ),
          ),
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
                      ? const Center(
                          child: Text(
                            'Uses MediaWiki Action API (`opensearch` + `parse`) for fast,\nad-free dark-mode wiki reading and offline bookmarking.',
                            textAlign: TextAlign.center,
                          ),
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
    );
  }
}
