import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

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
  });

  final String title;
  final String snippet;
  final String pageUrl;
}

/// Built-in MediaWiki Action API (`api.php`) browser for Fandom, Miraheze, and custom wikis.
class WikiBrowserTab extends StatefulWidget {
  const WikiBrowserTab({super.key, this.initialQuery});
  final String? initialQuery;

  @override
  State<WikiBrowserTab> createState() => _WikiBrowserTabState();
}

class _WikiBrowserTabState extends State<WikiBrowserTab> {
  static const _kSavedWikis = 'v3_saved_wikis';

  final _searchCtrl = TextEditingController();
  List<SavedWikiSite> _wikis = const [
    SavedWikiSite(name: 'Cultivation Wiki', baseUrl: 'https://martial-world.fandom.com'),
    SavedWikiSite(name: 'MyAnimeList Wiki', baseUrl: 'https://en.wikipedia.org/w'),
    SavedWikiSite(name: 'Miraheze Central', baseUrl: 'https://meta.miraheze.org/w'),
  ];
  int _selectedWikiIdx = 0;
  List<WikiSearchResult> _results = const [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadWikis();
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

  Future<void> _loadWikis() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kSavedWikis);
    if (raw == null) return;
    try {
      final list = (jsonDecode(raw) as List<dynamic>)
          .map((e) => SavedWikiSite.fromJson(e as Map<String, dynamic>))
          .where((w) => w.baseUrl.startsWith('http'))
          .toList();
      if (list.isNotEmpty && mounted) {
        setState(() => _wikis = list);
      }
    } catch (_) {}
  }

  Future<void> _persistWikis() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kSavedWikis,
      jsonEncode(_wikis.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _addWikiDialog() async {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: 'https://');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Wiki by URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Wiki Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(
                labelText: 'MediaWiki / Fandom URL',
                hintText: 'https://my-series.fandom.com',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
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
    });
    try {
      final apiUri = Uri.parse(
        '${wiki.baseUrl}/api.php?action=query&list=search&srsearch=${Uri.encodeQueryComponent(q)}&format=json&srlimit=15',
      );
      final resp = await http
          .get(apiUri, headers: const {'User-Agent': 'YoMiTsuWiki/3.0'})
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) {
        throw Exception('HTTP ${resp.statusCode}');
      }
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final items =
          ((data['query'] as Map<String, dynamic>?)?['search'] as List<dynamic>?) ??
              const [];
      final baseOrigin = Uri.parse(wiki.baseUrl);
      setState(() {
        _results = items.map((raw) {
          final m = raw as Map<String, dynamic>;
          final title = m['title'] as String? ?? '';
          final snippet = (m['snippet'] as String? ?? '')
              .replaceAll(RegExp(r'<[^>]+>'), '')
              .replaceAll('&quot;', '"')
              .replaceAll('&amp;', '&');
          return WikiSearchResult(
            title: title,
            snippet: snippet,
            pageUrl:
                '${baseOrigin.scheme}://${baseOrigin.host}/wiki/${Uri.encodeComponent(title.replaceAll(' ', '_'))}',
          );
        }).toList();
      });
    } catch (e) {
      setState(() => _error = 'Wiki API lookup unavailable: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
                    'Saved Wikis',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: _addWikiDialog,
                  icon: const Icon(Icons.add_link_rounded, size: 18),
                  label: const Text('Add Wiki'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _wikis.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, idx) => ChoiceChip(
                  label: Text(_wikis[idx].name),
                  selected: idx == _selectedWikiIdx,
                  onSelected: (_) => setState(() => _selectedWikiIdx = idx),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _runSearch(),
              decoration: InputDecoration(
                hintText: 'Search MediaWiki / Fandom articles...',
                prefixIcon: const Icon(Icons.menu_book_rounded),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search_rounded),
                  onPressed: _runSearch,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_error!, style: const TextStyle(color: Colors.amber)),
              ),
            Expanded(
              child: _results.isEmpty
                  ? const Center(
                      child: Text(
                        'Select a saved wiki and search any character, realm, arc, or item.\nSupports Fandom, Miraheze, and custom MediaWiki API endpoints.',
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
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                            onTap: () => launchUrl(
                              Uri.parse(r.pageUrl),
                              mode: LaunchMode.externalApplication,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
