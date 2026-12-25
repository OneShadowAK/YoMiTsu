import 'package:material_ui/material_ui.dart';

class SourceOption {
  const SourceOption({
    required this.sourceId,
    required this.sourceName,
    required this.seriesUrl,
    this.chapterCount = 0,
    this.status = 'live',
  });

  final String sourceId;
  final String sourceName;
  final String seriesUrl;
  final int chapterCount;
  final String status;
}

/// Cross-source switcher dropdown embedded inside Series Detail pages and
/// Reader/Player quick-settings while retaining exact chapter/episode progress.
class SourceSwitcherDropdown extends StatelessWidget {
  const SourceSwitcherDropdown({
    super.key,
    required this.options,
    required this.activeSourceId,
    required this.onChanged,
  });

  final List<SourceOption> options;
  final String activeSourceId;
  final ValueChanged<SourceOption> onChanged;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    final active = options.firstWhere(
      (o) => o.sourceId == activeSourceId,
      orElse: () => options.first,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
        ),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: const Key('source_switcher_dropdown'),
          isExpanded: true,
          value: active.sourceId,
          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
          items: options
              .map(
                (o) => DropdownMenuItem<String>(
                  value: o.sourceId,
                  child: Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 8,
                        color: switch (o.status) {
                          'live' => const Color(0xFF10B981),
                          'slow' => const Color(0xFFF59E0B),
                          'challenge' => const Color(0xFF38BDF8),
                          _ => const Color(0xFFEF4444),
                        },
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          o.sourceName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (o.chapterCount > 0)
                        Text(
                          '${o.chapterCount} ch',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              )
              .toList(),
          onChanged: (nextId) {
            if (nextId == null) return;
            final found = options.firstWhere(
              (o) => o.sourceId == nextId,
              orElse: () => active,
            );
            onChanged(found);
          },
        ),
      ),
    );
  }
}

/// Direct internal storage download pill shown whenever a `.mp4`/`.m3u8` stream is detected.
class DirectStreamDownloadPill extends StatelessWidget {
  const DirectStreamDownloadPill({
    super.key,
    required this.streamUrl,
    required this.onDownload,
  });

  final String streamUrl;
  final VoidCallback onDownload;

  bool get isDirectStream {
    final lower = streamUrl.toLowerCase();
    return lower.contains('.mp4') || lower.contains('.m3u8');
  }

  @override
  Widget build(BuildContext context) {
    if (!isDirectStream) return const SizedBox.shrink();
    return ActionChip(
      key: const Key('direct_stream_download_pill'),
      avatar: const Icon(Icons.download_rounded, size: 16),
      label: const Text('Save Episode'),
      onPressed: onDownload,
    );
  }
}
