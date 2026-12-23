import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/github_config.dart';
import '../../../../data/services/app_update_service.dart';

/// Clean, dependency-free Markdown renderer for release notes and `CHANGELOG.md`.
/// Supports `#`/`##`/`###` headings, bullet lists, horizontal rules, inline
/// `**bold**`, `_italic_`, and `` `code` `` spans.
class SimpleMarkdownBody extends StatelessWidget {
  const SimpleMarkdownBody({super.key, required this.markdown});

  final String markdown;

  List<InlineSpan> _parseInline(String text, TextStyle base, ColorScheme scheme) {
    final spans = <InlineSpan>[];
    final tokenRegex = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`|_([^_]+)_');
    var cursor = 0;

    for (final match in tokenRegex.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start), style: base));
      }
      final bold = match.group(1);
      final code = match.group(2);
      final italic = match.group(3);
      if (bold != null) {
        spans.add(
          TextSpan(
            text: bold,
            style: base.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (code != null) {
        spans.add(
          TextSpan(
            text: ' $code ',
            style: base.copyWith(
              fontFamily: 'monospace',
              fontSize: (base.fontSize ?? 14) - 1,
              backgroundColor: scheme.surfaceContainerHighest,
              color: scheme.primary,
            ),
          ),
        );
      } else if (italic != null) {
        spans.add(
          TextSpan(
            text: italic,
            style: base.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor), style: base));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bodyStyle = theme.textTheme.bodyMedium ?? const TextStyle(fontSize: 14);
    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    final widgets = <Widget>[];

    for (final raw in lines) {
      final line = raw.trimRight();
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        widgets.add(const SizedBox(height: 6));
      } else if (trimmed == '---' || trimmed == '***') {
        widgets.add(const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Divider(height: 1),
        ));
      } else if (trimmed.startsWith('### ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Text(
              trimmed.substring(4).trim(),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: scheme.primary,
              ),
            ),
          ),
        );
      } else if (trimmed.startsWith('## ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 6),
            child: Text(
              trimmed.substring(3).trim(),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        );
      } else if (trimmed.startsWith('# ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Text(
              trimmed.substring(2).trim(),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        );
      } else if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7, right: 8, left: 2),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: scheme.secondary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: _parseInline(
                        trimmed.substring(2).trim(),
                        bodyStyle,
                        scheme,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text.rich(
              TextSpan(
                children: _parseInline(trimmed, bodyStyle, scheme),
              ),
            ),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }
}

/// Modal displaying either the post-update "What's New" highlight or the full
/// version history fetched from GitHub Releases (with bundled `CHANGELOG.md` fallback).
class WhatsNewDialog extends StatefulWidget {
  const WhatsNewDialog({
    super.key,
    required this.currentVersion,
    required this.loadHistory,
    this.isPostUpdateHighlight = false,
    this.onDismiss,
  });

  final String currentVersion;
  final Future<({List<ChangelogEntry> entries, bool usedOfflineFallback})> Function()
      loadHistory;
  final bool isPostUpdateHighlight;
  final VoidCallback? onDismiss;

  @override
  State<WhatsNewDialog> createState() => _WhatsNewDialogState();
}

class _WhatsNewDialogState extends State<WhatsNewDialog> {
  bool _loading = true;
  bool _usedFallback = false;
  List<ChangelogEntry> _entries = const [];
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await widget.loadHistory();
    if (!mounted) return;
    var index = 0;
    final cleanCurrent = widget.currentVersion.replaceFirst(RegExp(r'^[vV]'), '');
    final found = result.entries.indexWhere(
      (e) => e.version.replaceFirst(RegExp(r'^[vV]'), '') == cleanCurrent,
    );
    if (found >= 0) index = found;

    setState(() {
      _entries = result.entries;
      _usedFallback = result.usedOfflineFallback;
      _selectedIndex = index;
      _loading = false;
    });
  }

  void _close() {
    widget.onDismiss?.call();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected =
        _entries.isNotEmpty ? _entries[_selectedIndex.clamp(0, _entries.length - 1)] : null;

    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.asset(
                      'assets/app_icon.png',
                      width: 80,
                      height: 80,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.isPostUpdateHighlight
                              ? "What's New in v${widget.currentVersion}"
                              : 'Changelog & Releases',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Installed: v${widget.currentVersion}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            if (!_loading && _usedFallback)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  'Offline CHANGELOG',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _close,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_loading)
                const Expanded(
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_entries.isEmpty)
                const Expanded(
                  child: Center(
                    child: Text('No release notes available right now.'),
                  ),
                )
              else ...[
                if (_entries.length > 1)
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _entries.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, idx) {
                        final entry = _entries[idx];
                        return ChoiceChip(
                          label: Text(entry.tagName),
                          selected: idx == _selectedIndex,
                          onSelected: (_) => setState(() => _selectedIndex = idx),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 10),
                if (selected?.publishedAt != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${selected!.tagName} • ${selected.publishedAt}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                const Divider(height: 16),
                Expanded(
                  child: SingleChildScrollView(
                    child: SimpleMarkdownBody(
                      markdown: selected?.markdownBody ?? '',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () {
                      final target =
                          selected?.releaseUrl ?? GitHubConfig.releasesPageUrl;
                      launchUrl(
                        Uri.parse(target),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('GitHub'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _close,
                    child: Text(widget.isPostUpdateHighlight ? 'Got it' : 'Close'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
