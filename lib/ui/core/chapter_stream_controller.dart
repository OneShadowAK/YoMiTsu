import 'package:flutter/foundation.dart';

/// Represents a single chapter/episode inside a reader's seamless chronological stream.
@immutable
class StreamChapterRef {
  const StreamChapterRef({
    required this.title,
    required this.url,
    this.chapterId,
    this.translatedTitle,
  });

  final String title;
  final String url;
  final String? chapterId;
  final String? translatedTitle;

  String get displayTitle =>
      (translatedTitle != null && translatedTitle!.trim().isNotEmpty)
          ? translatedTitle!
          : title;
}

/// Manages chronological ordering (`Ch. 1 -> Ch. 2 -> Ch. 3`) regardless of whether
/// the user views the chapter list in `Asc` or `Desc` order, plus lookahead
/// thresholds (`85%` scroll) for seamless multi-chapter appending.
class ChapterStreamController {
  ChapterStreamController({
    required List<StreamChapterRef> rawChapters,
    required String initialUrl,
    this.appendThreshold = 0.85,
  }) : chronologicalChapters = normalizeChronological(rawChapters) {
    final idx = chronologicalChapters.indexWhere((c) => c.url == initialUrl);
    _activeIndex = idx >= 0 ? idx : 0;
    if (chronologicalChapters.isNotEmpty) {
      _loadedIndices.add(_activeIndex);
    }
  }

  /// Always ordered oldest -> newest (`Ch. 1, Ch. 2, Ch. 3 ...`) so scrolling
  /// forward never accidentally jumps backward when a site lists chapters `Desc`.
  final List<StreamChapterRef> chronologicalChapters;
  final double appendThreshold;

  int _activeIndex = 0;
  final List<int> _loadedIndices = [];

  int get activeIndex => _activeIndex;
  int get totalCount => chronologicalChapters.length;
  List<int> get loadedIndices => List.unmodifiable(_loadedIndices);

  StreamChapterRef? get activeChapter =>
      chronologicalChapters.isNotEmpty ? chronologicalChapters[_activeIndex] : null;

  StreamChapterRef? get nextChapterToAppend {
    if (_loadedIndices.isEmpty) return null;
    final last = _loadedIndices.last;
    if (last + 1 < chronologicalChapters.length) {
      return chronologicalChapters[last + 1];
    }
    return null;
  }

  StreamChapterRef? get previousChapterToPrepend {
    if (_loadedIndices.isEmpty) return null;
    final first = _loadedIndices.first;
    if (first - 1 >= 0) {
      return chronologicalChapters[first - 1];
    }
    return null;
  }

  bool get hasNextFromActive => _activeIndex + 1 < chronologicalChapters.length;
  bool get hasPrevFromActive => _activeIndex - 1 >= 0;

  bool shouldAppendNext(double scrollFraction) =>
      scrollFraction >= appendThreshold && nextChapterToAppend != null;

  bool shouldPrependPrevious(double scrollFraction) =>
      scrollFraction <= 0.05 && previousChapterToPrepend != null;

  StreamChapterRef? markNextAppended() {
    if (_loadedIndices.isEmpty) return null;
    final nextIdx = _loadedIndices.last + 1;
    if (nextIdx >= chronologicalChapters.length) return null;
    if (!_loadedIndices.contains(nextIdx)) _loadedIndices.add(nextIdx);
    return chronologicalChapters[nextIdx];
  }

  StreamChapterRef? markPreviousPrepended() {
    if (_loadedIndices.isEmpty) return null;
    final prevIdx = _loadedIndices.first - 1;
    if (prevIdx < 0) return null;
    if (!_loadedIndices.contains(prevIdx)) _loadedIndices.insert(0, prevIdx);
    return chronologicalChapters[prevIdx];
  }

  void setActiveByUrl(String url) {
    final idx = chronologicalChapters.indexWhere((c) => c.url == url);
    if (idx >= 0) _activeIndex = idx;
  }

  void setActiveIndex(int index) {
    if (chronologicalChapters.isEmpty) return;
    _activeIndex = index.clamp(0, chronologicalChapters.length - 1);
  }

  static final RegExp _numRe = RegExp(
    r'(?:chapter|ch\.?|episode|ep\.?|第)\s*(\d+(?:\.\d+)?)',
    caseSensitive: false,
  );

  static double? extractChapterNumber(String title) {
    final m = _numRe.firstMatch(title);
    if (m != null) return double.tryParse(m.group(1)!);
    final trailing = RegExp(r'(\d+(?:\.\d+)?)\s*$').firstMatch(title.trim());
    return trailing != null ? double.tryParse(trailing.group(1)!) : null;
  }

  /// Detects if a source supplied chapters newest-first (`Ch. 120, Ch. 119, ...`)
  /// and normalizes them into ascending chronological order (`Ch. 1, Ch. 2, ...`).
  static List<StreamChapterRef> normalizeChronological(List<StreamChapterRef> raw) {
    if (raw.length < 2) return List.of(raw);
    final firstNum = extractChapterNumber(raw.first.title);
    final lastNum = extractChapterNumber(raw.last.title);
    if (firstNum != null && lastNum != null && firstNum > lastNum) {
      return raw.reversed.toList();
    }
    return List.of(raw);
  }
}
