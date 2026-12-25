/// Strict numeric chapter/episode parser preventing mixed/scrambled sorting
/// (`Ch. 652, Ch. 542.1, Ch. 1300, Ch. 2, Ch. 3`).
abstract final class ChapterNumberParser {
  static final RegExp _prefixedRe = RegExp(
    r'(?:chapter|chap\.?|ch\.?|episode|ep\.?|part|vol\.?\s*\d+\s*ch\.?|第)\s*#?\s*(\d+(?:\.\d+)?)',
    caseSensitive: false,
  );
  static final RegExp _plainLeadingRe = RegExp(r'^\s*(\d+(?:\.\d+)?)\b');
  static final RegExp _trailingDateRe = RegExp(
    r'\b(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\s+\d{1,2},?\s+\d{4}\b',
    caseSensitive: false,
  );

  /// Extracts a numeric chapter/episode number (`"Ch. 10.5"` -> `10.5`,
  /// `"Episode 04"` -> `4.0`, `"Chapter 223 Mar 19, 2026"` -> `223.0`).
  /// Returns `null` for unnumbered specials/extras.
  static double? parse(String rawTitle) {
    final cleaned = rawTitle.replaceAll(_trailingDateRe, '').trim();
    if (cleaned.isEmpty) return null;
    final m = _prefixedRe.firstMatch(cleaned);
    if (m != null) return double.tryParse(m.group(1)!);
    final lead = _plainLeadingRe.firstMatch(cleaned);
    if (lead != null) return double.tryParse(lead.group(1)!);
    return null;
  }

  /// Sorts items strictly numerically (`Asc` or `Desc`). Unnumbered items keep
  /// deterministic DOM order (`reversed` when ascending so prologue/extras stay grouped).
  static List<T> sortStrictly<T>(
    List<T> items, {
    required String Function(T item) titleOf,
    required bool ascending,
  }) {
    final indexed = [
      for (var i = 0; i < items.length; i++)
        (item: items[i], num: parse(titleOf(items[i])), dom: i),
    ];
    indexed.sort((a, b) {
      if (a.num != null && b.num != null) {
        final cmp = ascending ? a.num!.compareTo(b.num!) : b.num!.compareTo(a.num!);
        if (cmp != 0) return cmp;
      } else if (a.num != null) {
        return ascending ? 1 : -1;
      } else if (b.num != null) {
        return ascending ? -1 : 1;
      }
      return ascending ? b.dom.compareTo(a.dom) : a.dom.compareTo(b.dom);
    });
    return indexed.map((e) => e.item).toList();
  }
}
