import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/github_config.dart';
import '../../data/services/app_update_service.dart';
import '../../ui/core/formatted_markdown_view.dart';

/// Dedicated `Check for Updates` screen querying `YoMitsuApp/YoMiTsu` GitHub Releases
/// with changelog rendering and 1-click installer download.
class CheckForUpdatesPage extends StatefulWidget {
  const CheckForUpdatesPage({super.key});

  @override
  State<CheckForUpdatesPage> createState() => _CheckForUpdatesPageState();
}

class _CheckForUpdatesPageState extends State<CheckForUpdatesPage> {
  final AppUpdateService _svc = AppUpdateService();
  AppUpdateInfo? _info;
  bool _checking = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final res = await _svc.checkLatestRelease();
      if (!mounted) return;
      setState(() {
        _info = res.info;
        _error = res.error;
        _checking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not reach GitHub Releases: $e';
        _checking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Check for Updates',
            style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Re-check',
            onPressed: _checking ? null : _check,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _checking
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Checking YoMitsuApp/YoMiTsu releases...'),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(_error!,
                          style: const TextStyle(color: Colors.amber)),
                    ),
                  )
                else if (info != null) ...[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: LinearGradient(
                        colors: [
                          (info.updateAvailable
                                  ? const Color(0xFFFFB300)
                                  : const Color(0xFF10B981))
                              .withValues(alpha: 0.22),
                          const Color(0xFF121622),
                        ],
                      ),
                      border: Border.all(
                        color: (info.updateAvailable
                                ? const Color(0xFFFFB300)
                                : const Color(0xFF10B981))
                            .withValues(alpha: 0.55),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          info.updateAvailable
                              ? 'Update Available: ${info.tagName}'
                              : 'You are up to date!',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Installed: v${info.currentVersion} • Latest: v${info.latestVersion}',
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            if (info.updateAvailable)
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () {
                                    final u = Uri.tryParse(info.downloadUrl);
                                    if (u != null) {
                                      launchUrl(u,
                                          mode: LaunchMode.externalApplication);
                                    }
                                  },
                                  icon: const Icon(Icons.download_rounded),
                                  label: const Text('Download Installer'),
                                ),
                              ),
                            if (info.updateAvailable) const SizedBox(width: 10),
                            OutlinedButton.icon(
                              onPressed: () => launchUrl(
                                Uri.parse(info.releasePageUrl.isNotEmpty
                                    ? info.releasePageUrl
                                    : GitHubConfig.releasesPageUrl),
                                mode: LaunchMode.externalApplication,
                              ),
                              icon: const Icon(Icons.open_in_new_rounded, size: 16),
                              label: const Text('GitHub'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Release Notes',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: FormattedMarkdownView(
                        markdown: info.releaseNotes.isEmpty
                            ? 'See GitHub Releases for full changelog.'
                            : info.releaseNotes,
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
