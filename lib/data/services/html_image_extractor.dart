import 'package:html/dom.dart' as dom;

/// Extracts clean, resolved HTTP image URLs from HTML `<img>` / `<source>` elements.
///
/// Checks lazy-loading attributes in priority order:
/// `data-src` → `data-lazy-src` → `data-original` → `data-cfsrc` → highest-res `srcset` → `src`.
/// Ignores 1×1 tracking pixels, blank/spacer GIFs, and inline `data:image` placeholders.
abstract final class HtmlImageExtractor {
  static const List<String> _lazyAttrs = [
    'data-src',
    'data-lazy-src',
    'data-original',
    'data-cfsrc',
    'data-full-url',
    'data-bg',
  ];

  static String? extractFromElement(dom.Element? element, String baseUrl) {
    if (element == null) return null;

    // 1. Check lazy-load attributes first.
    for (final attr in _lazyAttrs) {
      final candidate = _normalize(element.attributes[attr], baseUrl);
      if (candidate != null) return candidate;
    }

    // 2. Check srcset / data-srcset and pick highest resolution candidate.
    for (final attr in const ['data-srcset', 'srcset']) {
      final rawSet = element.attributes[attr];
      if (rawSet != null && rawSet.trim().isNotEmpty) {
        final best = pickHighestResFromSrcset(rawSet, baseUrl);
        if (best != null) return best;
      }
    }

    // 3. Fallback to standard `src`.
    return _normalize(element.attributes['src'], baseUrl);
  }

  /// Searches inside a `<picture>` or card container for the best cover `<img>` / `<source>`.
  static String? extractFirstFromContainer(dom.Element? container, String baseUrl) {
    if (container == null) return null;
    if (container.localName == 'img' || container.localName == 'source') {
      return extractFromElement(container, baseUrl);
    }
    for (final el in container.querySelectorAll('picture source, img')) {
      final found = extractFromElement(el, baseUrl);
      if (found != null) return found;
    }
    // Check inline CSS background-image: url(...)
    for (final el in container.querySelectorAll('[style*="background-image"]')) {
      final style = el.attributes['style'] ?? '';
      final match = RegExp(r'''url\(\s*['"]?([^'")]+)['"]?\s*\)''').firstMatch(style);
      if (match != null) {
        final found = _normalize(match.group(1), baseUrl);
        if (found != null) return found;
      }
    }
    return null;
  }

  /// Parses an HTML `srcset` attribute and returns the highest-width/density valid URL.
  static String? pickHighestResFromSrcset(String srcset, String baseUrl) {
    String? bestUrl;
    double bestWeight = -1;

    for (final rawEntry in srcset.split(',')) {
      final entry = rawEntry.trim();
      if (entry.isEmpty) continue;
      final parts = entry.split(RegExp(r'\s+'));
      final candidate = _normalize(parts.first, baseUrl);
      if (candidate == null) continue;

      double weight = 1;
      if (parts.length >= 2) {
        final desc = parts[1].toLowerCase();
        if (desc.endsWith('w')) {
          weight = double.tryParse(desc.substring(0, desc.length - 1)) ?? 1;
        } else if (desc.endsWith('x')) {
          weight = (double.tryParse(desc.substring(0, desc.length - 1)) ?? 1) * 1000;
        }
      }
      if (weight >= bestWeight) {
        bestWeight = weight;
        bestUrl = candidate;
      }
    }
    return bestUrl;
  }

  /// Resolves relative/`//` URLs against [baseUrl] and rejects blank/1×1 placeholders.
  static String? resolveImageUrl(String? raw, String baseUrl) => _normalize(raw, baseUrl);

  static String? _normalize(String? raw, String baseUrl) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();

    // Reject inline data URIs (1x1 SVG/GIF/PNG lazy placeholders).
    if (lower.startsWith('data:') || lower.startsWith('javascript:')) {
      return null;
    }
    if (lower.contains('1x1') ||
        lower.contains('spacer.gif') ||
        lower.contains('blank.gif') ||
        lower.contains('pixel.gif') ||
        lower.contains('transparent.png') ||
        lower.contains('loading.gif') ||
        lower.contains('lazy-load') ||
        lower.contains('placeholder')) {
      return null;
    }

    final schemeFixed = trimmed.startsWith('//') ? 'https:$trimmed' : trimmed;
    final parsed = Uri.tryParse(schemeFixed);
    if (parsed == null) return null;

    Uri resolved;
    if (parsed.hasScheme) {
      resolved = parsed;
    } else {
      final base = Uri.tryParse(baseUrl);
      if (base == null || !base.hasScheme) return null;
      resolved = base.resolveUri(parsed);
    }

    if ((resolved.scheme != 'http' && resolved.scheme != 'https') ||
        resolved.host.isEmpty) {
      return null;
    }
    return resolved.toString();
  }
}
