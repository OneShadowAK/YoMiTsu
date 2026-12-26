import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/services/app_update_service.dart';
import '../../ui/core/formatted_markdown_view.dart';
import '../../ui/core/yomitsu_toast.dart';

/// Rich dark-themed illustrated in-app OTA update card featuring:
/// - Custom astral fox portal artwork (`assets/images/in_app_update_banner.png`)
/// - Version transition pill (`v3.5.0 → v3.5.1`), release date & asset size
/// - Scrollable **"What's New"** Markdown release notes
/// - Primary **`Download & Install Update`** button with live `MB/s` streaming progress
/// - Automatic in-app install & app restart flow (no external browser redirects)
class InAppUpdateCard extends StatefulWidget {
  const InAppUpdateCard({
    super.key,
    required this.info,
    this.service,
    this.onLater,
    this.compact = false,
  });

  final AppUpdateInfo info;
  final AppUpdateService? service;
  final VoidCallback? onLater;
  final bool compact;

  @override
  State<InAppUpdateCard> createState() => _InAppUpdateCardState();
}

class _InAppUpdateCardState extends State<InAppUpdateCard> {
  late final AppUpdateService _svc = widget.service ?? AppUpdateService();
  late final bool _ownsService = widget.service == null;
  UpdateDownloadProgress _progress = const UpdateDownloadProgress();

  @override
  void dispose() {
    if (_ownsService) _svc.close();
    super.dispose();
  }

  Future<void> _downloadAndInstall() async {
    final res = await _svc.downloadUpdateAsset(
      widget.info,
      onProgress: (p) {
        if (!mounted) return;
        setState(() => _progress = p);
      },
    );
    if (!mounted) return;
    if (res.state == UpdateDownloadState.readyToInstall && res.filePath != null) {
      await _install(File(res.filePath!));
    } else if (res.state == UpdateDownloadState.error) {
      YoMiTsuToast.show(context, res.errorMessage ?? 'Update download failed.');
    }
  }

  Future<void> _install(File file) async {
    setState(() {
      _progress = UpdateDownloadProgress(
        state: UpdateDownloadState.installing,
        fraction: 1.0,
        downloadedBytes: _progress.downloadedBytes,
        totalBytes: _progress.totalBytes,
        filePath: file.path,
      );
    });
    final res = await _svc.installAndRestart(downloadedFile: file);
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _progress = UpdateDownloadProgress(
          state: UpdateDownloadState.error,
          filePath: file.path,
          errorMessage: res.error ?? 'Could not apply update.',
        );
      });
      YoMiTsuToast.show(context, res.error ?? 'Could not apply update.');
    } else {
      YoMiTsuToast.show(context, 'Installing & restarting YoMiTsu...');
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final p = _progress;
    final isDownloading = p.state == UpdateDownloadState.downloading;
    final isInstalling = p.state == UpdateDownloadState.installing;
    final isReady = p.state == UpdateDownloadState.readyToInstall;
    final accent = info.updateAvailable
        ? const Color(0xFF00E5FF)
        : const Color(0xFF10B981);

    final speedPart = p.speedLabel.isNotEmpty ? ' • ${p.speedLabel}' : '';
    final statusText = switch (p.state) {
      UpdateDownloadState.downloading =>
        'Downloading... ${p.percentLabel}$speedPart (${p.sizeLabel})',
      UpdateDownloadState.installing => 'Installing & Restarting...',
      UpdateDownloadState.readyToInstall =>
        'Ready to install (100% • ${p.sizeLabel})',
      UpdateDownloadState.cancelled => 'Download cancelled.',
      UpdateDownloadState.error => p.errorMessage ?? 'Update failed.',
      UpdateDownloadState.idle => '',
    };

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF0E111B),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.18),
            blurRadius: 24,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Illustrated Banner Header
          SizedBox(
            height: widget.compact ? 128 : 168,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/images/in_app_update_banner.png',
                  fit: BoxFit.cover,
                  alignment: Alignment.centerRight,
                  errorBuilder: (_, _, _) => Container(color: const Color(0xFF131828)),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        const Color(0xEB0B0E17),
                        const Color(0x880B0E17),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: accent.withValues(alpha: 0.7)),
                        ),
                        child: Text(
                          info.updateAvailable ? 'NEW UPDATE READY' : 'UP TO DATE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.9,
                            color: accent,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        info.updateAvailable
                            ? 'v${info.currentVersion} → ${info.tagName}'
                            : 'YoMiTsu v${info.currentVersion}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 10,
                        children: [
                          if (info.publishedAt != null && info.publishedAt!.isNotEmpty)
                            Text(
                              info.publishedAt!,
                              style: const TextStyle(fontSize: 11.5, color: Colors.white70),
                            ),
                          if (info.assetSizeLabel.isNotEmpty)
                            Text(
                              'Size: ${info.assetSizeLabel}',
                              style: const TextStyle(fontSize: 11.5, color: Colors.white70),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Scrollable What's New
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "What's New",
                  style: TextStyle(
                    color: Color(0xFFE8C068),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: widget.compact ? 170 : 240),
                  child: SingleChildScrollView(
                    child: FormattedMarkdownView(
                      markdown: info.releaseNotes.isEmpty
                          ? 'Performance fixes and source reliability improvements.'
                          : info.releaseNotes,
                    ),
                  ),
                ),
                if (statusText.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 7,
                      value: isDownloading && p.totalBytes > 0
                          ? p.fraction
                          : (isReady || isInstalling ? 1.0 : null),
                      backgroundColor: Colors.white12,
                      color: p.state == UpdateDownloadState.error
                          ? const Color(0xFFF87171)
                          : accent,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    statusText,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: p.state == UpdateDownloadState.error
                          ? const Color(0xFFFCA5A5)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Actions (stay completely in-app!)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
            child: Row(
              children: [
                if (isDownloading)
                  TextButton.icon(
                    onPressed: _svc.cancelActiveDownload,
                    icon: const Icon(Icons.close_rounded, size: 17),
                    label: const Text('Cancel'),
                  )
                else if (widget.onLater != null && !isInstalling)
                  TextButton(
                    onPressed: widget.onLater,
                    child: const Text('Later'),
                  ),
                const Spacer(),
                if (info.updateAvailable && !Platform.isIOS)
                  FilledButton.icon(
                    key: const Key('in_app_update_primary_btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: const Color(0xFF0A0D14),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                    ),
                    onPressed: (isDownloading || isInstalling)
                        ? null
                        : (isReady && p.filePath != null
                            ? () => _install(File(p.filePath!))
                            : _downloadAndInstall),
                    icon: Icon(
                      isInstalling
                          ? Icons.restart_alt_rounded
                          : (isReady ? Icons.install_mobile_rounded : Icons.system_update_alt_rounded),
                      size: 18,
                    ),
                    label: Text(
                      isInstalling
                          ? 'Installing & Restarting...'
                          : isDownloading
                              ? 'Downloading ${p.percentLabel}'
                              : isReady
                                  ? 'Install & Restart'
                                  : 'Download & Install Update',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  )
                else if (info.updateAvailable && Platform.isIOS)
                  const Text(
                    'Install unsigned .IPA via AltStore / SideStore',
                    style: TextStyle(fontSize: 11.5, color: Colors.white70),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
