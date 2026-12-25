import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'download_queue_service.dart';

/// Working Offline Downloads Manager with `Active Queue` (pause/resume/cancel + progress),
/// `Downloaded Series` grouped by world, and `Storage Manager`.
class OfflineDownloadsPage extends StatefulWidget {
  const OfflineDownloadsPage({super.key});

  @override
  State<OfflineDownloadsPage> createState() => _OfflineDownloadsPageState();
}

class _OfflineDownloadsPageState extends State<OfflineDownloadsPage> {
  @override
  void initState() {
    super.initState();
    DownloadQueueService.instance.ensureLoaded();
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: DownloadQueueService.instance,
      builder: (context, _) {
        final svc = DownloadQueueService.instance;
        final active = svc.activeTasks;
        final done = svc.completedTasks;

        final grouped = <String, List<DownloadQueueTask>>{};
        for (final t in done) {
          grouped.putIfAbsent(t.seriesTitle, () => []).add(t);
        }

        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: const Text(
                'Offline Downloads',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              bottom: TabBar(
                tabs: [
                  Tab(text: 'Queue (${active.length})'),
                  Tab(text: 'Library (${done.length})'),
                  const Tab(text: 'Storage'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                // 1. Active Queue
                active.isEmpty
                    ? const Center(
                        child: Text(
                          'No active downloads.\nTap Download on any chapter, episode, or series to queue offline copies.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: active.length,
                        itemBuilder: (_, i) {
                          final t = active[i];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${t.seriesTitle} • ${t.itemTitle}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: t.status == DownloadTaskStatus.paused
                                            ? 'Resume'
                                            : 'Pause',
                                        icon: Icon(
                                          t.status == DownloadTaskStatus.paused
                                              ? Icons.play_arrow_rounded
                                              : Icons.pause_rounded,
                                        ),
                                        onPressed: () => svc.togglePause(t.id),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: 'Cancel',
                                        icon: const Icon(Icons.close_rounded),
                                        onPressed: () => svc.cancelOrDelete(t.id),
                                      ),
                                    ],
                                  ),
                                  LinearProgressIndicator(value: t.progress),
                                  const SizedBox(height: 4),
                                  Text(
                                    t.error ??
                                        '${t.status.name.toUpperCase()} • ${(t.progress * 100).round()}%',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                // 2. Downloaded Series grouped
                grouped.isEmpty
                    ? const Center(
                        child: Text('No offline files downloaded yet.'),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(12),
                        children: grouped.entries.map((entry) {
                          final totalBytes = entry.value
                              .fold<int>(0, (s, x) => s + x.bytesDownloaded);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ExpansionTile(
                              leading: const Icon(Icons.offline_pin_rounded,
                                  color: Color(0xFF10B981)),
                              title: Text(
                                entry.key,
                                style:
                                    const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              subtitle: Text(
                                '${entry.value.length} item(s) • ${_formatBytes(totalBytes)}',
                              ),
                              children: entry.value
                                  .map(
                                    (t) => ListTile(
                                      dense: true,
                                      title: Text(t.itemTitle),
                                      subtitle: Text(t.outputPath ?? ''),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (t.outputPath != null)
                                            IconButton(
                                              icon: const Icon(
                                                  Icons.folder_open_rounded,
                                                  size: 18),
                                              onPressed: () => launchUrl(
                                                Uri.file(t.outputPath!),
                                              ),
                                            ),
                                          IconButton(
                                            icon: const Icon(
                                                Icons.delete_outline_rounded,
                                                size: 18),
                                            onPressed: () =>
                                                svc.cancelOrDelete(t.id),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          );
                        }).toList(),
                      ),
                // 3. Storage Manager
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.storage_rounded),
                          title: const Text('Offline Library Footprint'),
                          subtitle: Text(
                            '${done.length} saved file(s) • ${_formatBytes(svc.totalBytesStored)}',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: done.isEmpty ? null : svc.clearCompleted,
                        icon: const Icon(Icons.cleaning_services_rounded),
                        label: const Text('Clear All Offline Downloads'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
