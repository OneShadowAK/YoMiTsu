import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Strips Markdown syntax (`#`, `*`, `_`, `` ` ``, `[label](url)` -> `label`,
/// list bullets, blockquotes, and HTML tags) for clean single-line UI summaries.
String stripMarkdown(String input) {
  var out = input;
  // Convert links `[label](url)` -> `label`.
  out = out.replaceAllMapped(
    RegExp(r'\[([^\]]+)\]\([^)]+\)'),
    (m) => m.group(1) ?? '',
  );
  // Remove images `![alt](url)`.
  out = out.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]+\)'), '');
  // Remove ATX headings `# `, `## `, etc.
  out = out.replaceAll(RegExp(r'^\s{0,3}#{1,6}\s+', multiLine: true), '');
  // Remove blockquotes `> `.
  out = out.replaceAll(RegExp(r'^\s{0,3}>\s?', multiLine: true), '');
  // Remove bullet markers `- `, `* `, `+ `.
  out = out.replaceAll(RegExp(r'^\s*[-*+]\s+', multiLine: true), '');
  // Remove emphasis/strong/code markers (`**`, `__`, `*`, `_`, `` ` ``, `~~`).
  out = out.replaceAll(RegExp(r'[*_`~]+'), '');
  // Strip any stray HTML tags like `<br>` or `<b>`.
  out = out.replaceAll(RegExp(r'<[^>]+>'), ' ');
  // Collapse whitespace.
  out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
  return out;
}

/// Renders GitHub-style release notes and changelogs cleanly with headings,
/// bullet lists, **bold**, *italic*, inline `code` badges, and clickable links.
/// Zero raw `#` or `*` formatting markers appear in rendered output.
class FormattedMarkdownView extends StatelessWidget {
  const FormattedMarkdownView({
    super.key,
    required this.markdown,
    this.compact = false,
  });

  final String markdown;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    final widgets = <Widget>[];
    var inCodeBlock = false;
    final codeLines = <String>[];

    void flushCodeBlock() {
      if (codeLines.isEmpty) return;
      widgets.add(
        Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF0B0E17),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: SelectableText(
            codeLines.join('\n'),
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: compact ? 11.5 : 12.5,
              color: const Color(0xFFE2E8F0),
            ),
          ),
        ),
      );
      codeLines.clear();
    }

    for (final raw in lines) {
      final line = raw.trimRight();
      final trimmed = line.trim();

      if (trimmed.startsWith('```')) {
        if (inCodeBlock) {
          flushCodeBlock();
          inCodeBlock = false;
        } else {
          inCodeBlock = true;
        }
        continue;
      }
      if (inCodeBlock) {
        codeLines.add(line);
        continue;
      }

      if (trimmed.isEmpty) {
        widgets.add(SizedBox(height: compact ? 4 : 6));
        continue;
      }

      // Horizontal rule
      if (RegExp(r'^[-*_]{3,}$').hasMatch(trimmed)) {
        widgets.add(const Divider(height: 16));
        continue;
      }

      // Headings (# .. ####)
      final headingMatch = RegExp(r'^(#{1,4})\s+(.*)$').firstMatch(trimmed);
      if (headingMatch != null) {
        final level = headingMatch.group(1)!.length;
        final headingText = headingMatch.group(2)!.trim();
        final baseStyle = switch (level) {
          1 => (textTheme.titleMedium ?? const TextStyle(fontSize: 17))
              .copyWith(fontWeight: FontWeight.w800, color: scheme.onSurface),
          2 => (textTheme.titleSmall ?? const TextStyle(fontSize: 15))
              .copyWith(fontWeight: FontWeight.w800, color: scheme.primary),
          _ => (textTheme.labelLarge ?? const TextStyle(fontSize: 13.5))
              .copyWith(fontWeight: FontWeight.w800, color: scheme.onSurface),
        };
        widgets.add(
          Padding(
            padding: EdgeInsets.only(top: compact ? 6 : 10, bottom: 3),
            child: _InlineMarkdownText(text: headingText, baseStyle: baseStyle),
          ),
        );
        continue;
      }

      // Blockquote
      if (trimmed.startsWith('>')) {
        final qText = trimmed.replaceFirst(RegExp(r'^>\s?'), '');
        widgets.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
              border: Border(left: BorderSide(color: scheme.primary, width: 3)),
              borderRadius: const BorderRadius.horizontal(right: Radius.circular(6)),
            ),
            child: _InlineMarkdownText(
              text: qText,
              baseStyle: (textTheme.bodySmall ?? const TextStyle(fontSize: 12.5))
                  .copyWith(
                color: scheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        );
        continue;
      }

      // Bullet list items (- / * / +)
      final bulletMatch = RegExp(r'^[-*+]\s+(.*)$').firstMatch(trimmed);
      if (bulletMatch != null) {
        final body = bulletMatch.group(1)!;
        final leadingSpaces = raw.length - raw.trimLeft().length;
        final indent = (leadingSpaces >= 2) ? 16.0 : 0.0;
        widgets.add(
          Padding(
            padding: EdgeInsets.only(left: 4 + indent, top: 2, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 8),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Expanded(
                  child: _InlineMarkdownText(
                    text: body,
                    baseStyle: (textTheme.bodyMedium ??
                            const TextStyle(fontSize: 13.5))
                        .copyWith(
                      fontSize: compact ? 12.5 : 13.5,
                      height: 1.38,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      // Numbered list items (1. ...)
      final numMatch = RegExp(r'^(\d+\.)\s+(.*)$').firstMatch(trimmed);
      if (numMatch != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 2, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    numMatch.group(1)!,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                      fontSize: compact ? 12.5 : 13.5,
                    ),
                  ),
                ),
                Expanded(
                  child: _InlineMarkdownText(
                    text: numMatch.group(2)!,
                    baseStyle: (textTheme.bodyMedium ??
                            const TextStyle(fontSize: 13.5))
                        .copyWith(
                      fontSize: compact ? 12.5 : 13.5,
                      height: 1.38,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      // Plain paragraph
      widgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: _InlineMarkdownText(
            text: trimmed,
            baseStyle: (textTheme.bodyMedium ?? const TextStyle(fontSize: 13.5))
                .copyWith(
              fontSize: compact ? 12.5 : 13.5,
              height: 1.38,
              color: scheme.onSurface,
            ),
          ),
        ),
      );
    }

    if (inCodeBlock) flushCodeBlock();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: widgets,
    );
  }
}

class _InlineMarkdownText extends StatefulWidget {
  const _InlineMarkdownText({required this.text, required this.baseStyle});

  final String text;
  final TextStyle baseStyle;

  @override
  State<_InlineMarkdownText> createState() => _InlineMarkdownTextState();
}

class _InlineMarkdownTextState extends State<_InlineMarkdownText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  List<InlineSpan> _parseSpans(BuildContext context, String text, TextStyle base) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final scheme = Theme.of(context).colorScheme;
    final tokenRegex = RegExp(
      r'(\[([^\]]+)\]\((https?://[^)\s]+)\))'
      r'|(\*\*([^*]+)\*\*)'
      r'|(__([^_]+)__)'
      r'|(`([^`]+)`)'
      r'|(\*([^*\n]+)\*)'
      r'|(_([^_\n]+)_)'
      r'|(https?://[^\s<>)]+)',
    );

    final spans = <InlineSpan>[];
    var cursor = 0;

    void addPlain(String s) {
      if (s.isNotEmpty) spans.add(TextSpan(text: s, style: base));
    }

    for (final m in tokenRegex.allMatches(text)) {
      if (m.start > cursor) {
        addPlain(text.substring(cursor, m.start));
      }

      if (m.group(1) != null) {
        // [label](url)
        final label = m.group(2)!;
        final url = m.group(3)!;
        final rec = TapGestureRecognizer()
          ..onTap = () => launchUrl(
                Uri.parse(url),
                mode: LaunchMode.externalApplication,
              );
        _recognizers.add(rec);
        spans.add(
          TextSpan(
            text: label,
            recognizer: rec,
            style: base.copyWith(
              color: const Color(0xFF00E5FF),
              decoration: TextDecoration.underline,
              decorationColor: const Color(0xFF00E5FF),
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      } else if (m.group(4) != null || m.group(6) != null) {
        final boldText = m.group(5) ?? m.group(7) ?? '';
        spans.add(
          TextSpan(
            text: boldText,
            style: base.copyWith(fontWeight: FontWeight.w800),
          ),
        );
      } else if (m.group(8) != null) {
        // Inline `code` badge
        final codeText = m.group(9)!;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.7),
                ),
              ),
              child: Text(
                codeText,
                style: base.copyWith(
                  fontFamily: 'monospace',
                  fontSize: (base.fontSize ?? 13) - 1,
                  color: const Color(0xFFFBBF24),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        );
      } else if (m.group(10) != null || m.group(12) != null) {
        final italicText = m.group(11) ?? m.group(13) ?? '';
        spans.add(
          TextSpan(
            text: italicText,
            style: base.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (m.group(14) != null) {
        final url = m.group(14)!;
        final rec = TapGestureRecognizer()
          ..onTap = () => launchUrl(
                Uri.parse(url),
                mode: LaunchMode.externalApplication,
              );
        _recognizers.add(rec);
        spans.add(
          TextSpan(
            text: url,
            recognizer: rec,
            style: base.copyWith(
              color: const Color(0xFF00E5FF),
              decoration: TextDecoration.underline,
              decorationColor: const Color(0xFF00E5FF),
            ),
          ),
        );
      }

      cursor = m.end;
    }

    if (cursor < text.length) {
      addPlain(text.substring(cursor));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(children: _parseSpans(context, widget.text, widget.baseStyle)),
    );
  }
}
