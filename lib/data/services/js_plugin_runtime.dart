import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_js/flutter_js.dart';

/// Standard metadata entry representing an LNReader / HnDK0 / MiruTime plugin.
@immutable
class JsNovelPluginDescriptor {
  const JsNovelPluginDescriptor({
    required this.id,
    required this.name,
    required this.site,
    this.version = '1.0.0',
    this.lang = 'en',
    this.runtime = 'quickjs_lnreader',
  });

  final String id;
  final String name;
  final String site;
  final String version;
  final String lang;
  final String runtime;

  factory JsNovelPluginDescriptor.fromJson(Map<String, dynamic> j) =>
      JsNovelPluginDescriptor(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        site: (j['site'] ?? '').toString(),
        version: (j['version'] ?? '1.0.0').toString(),
        lang: (j['lang'] ?? 'en').toString(),
        runtime: (j['runtime'] ?? 'quickjs_lnreader').toString(),
      );
}

/// Headless QuickJS plugin sandbox powered by `flutter_js` across Android, iOS,
/// Linux, Windows, and macOS.
///
/// Runs LNReader / HnDK0 / MiruTime JavaScript plugins implementing:
/// - `popularNovels(page)`
/// - `latestNovels(page)`
/// - `searchNovels(query, page)`
/// - `parseNovel(novelPath)`
/// - `parseChapter(chapterPath)`
class JsPluginRuntime {
  JsPluginRuntime._();
  static final JsPluginRuntime instance = JsPluginRuntime._();

  JavascriptRuntime? _runtime;
  bool _available = true;
  bool get isAvailable => _available;

  final Map<String, String> _loadedPlugins = {};

  JavascriptRuntime? _ensureRuntime() {
    if (!_available) return null;
    if (_runtime != null) return _runtime;
    try {
      final rt = getJavascriptRuntime(xhr: true);
      // Lightweight polyfill globals expected by LNReader / MiruTime plugins.
      rt.evaluate('''
        globalThis.__yomitsuPlugins = globalThis.__yomitsuPlugins || {};
        globalThis.console = globalThis.console || { log: function(){}, warn: function(){}, error: function(){} };
      ''');
      _runtime = rt;
      return rt;
    } catch (_) {
      // Headless `flutter test` VM may not load native libquickjs.
      _available = false;
      return null;
    }
  }

  /// Registers a JavaScript plugin module exporting an LNReader-compatible object.
  bool registerPlugin(String pluginId, String jsSource) {
    final rt = _ensureRuntime();
    if (rt == null) return false;
    try {
      final wrapped = '''
        (function() {
          var exports = {};
          var module = { exports: exports };
          $jsSource
          globalThis.__yomitsuPlugins[${jsonEncode(pluginId)}] =
            (module.exports && module.exports.default) ? module.exports.default : module.exports;
          return true;
        })();
      ''';
      final res = rt.evaluate(wrapped);
      if (!res.isError) {
        _loadedPlugins[pluginId] = jsSource;
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  List<String> get loadedPluginIds => List.unmodifiable(_loadedPlugins.keys);

  /// Calls `popularNovels`, `latestNovels`, `searchNovels`, `parseNovel`, or `parseChapter`.
  Future<dynamic> invokeMethod(
    String pluginId,
    String method, [
    List<Object?> args = const [],
  ]) async {
    final rt = _ensureRuntime();
    if (rt == null || !_loadedPlugins.containsKey(pluginId)) return null;
    try {
      final encodedArgs = args.map(jsonEncode).join(', ');
      final js = '''
        (function() {
          var p = globalThis.__yomitsuPlugins[${jsonEncode(pluginId)}];
          if (!p || typeof p[${jsonEncode(method)}] !== 'function') return JSON.stringify(null);
          return JSON.stringify(p[${jsonEncode(method)}]($encodedArgs));
        })();
      ''';
      final res = rt.evaluate(js);
      if (res.isError || res.stringResult.isEmpty) return null;
      return jsonDecode(res.stringResult);
    } catch (_) {
      return null;
    }
  }

  void dispose() {
    _runtime?.dispose();
    _runtime = null;
    _loadedPlugins.clear();
  }
}
