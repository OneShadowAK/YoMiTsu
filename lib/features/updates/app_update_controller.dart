import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/services/app_update_service.dart';
import '../../ui/core/yomitsu_toast.dart';
import 'in_app_update_card.dart';

/// Global reactive update controller driving:
/// - Automatic startup & resume GitHub Release check
/// - Automatic one-time-per-session `InAppUpdateCard` popup when a newer version is live
/// - Persistent top-header Download/Update icon button with unread badge & live `%` ring
class AppUpdateController extends ChangeNotifier {
  AppUpdateController._();
  static final AppUpdateController instance = AppUpdateController._();

  final AppUpdateService _service = AppUpdateService();
  AppUpdateInfo? _availableUpdate;
  UpdateDownloadProgress _progress = const UpdateDownloadProgress();
  bool _checking = false;
  bool _autoPromptedThisVersion = false;
  String _promptedTag = '';

  AppUpdateInfo? get availableUpdate =>
      (_availableUpdate?.updateAvailable == true) ? _availableUpdate : null;
  UpdateDownloadProgress get progress => _progress;
  bool get checking => _checking;

  Future<AppUpdateInfo?> checkNow({String? overrideCurrentVersion}) async {
    if (_checking) return _availableUpdate;
    _checking = true;
    notifyListeners();
    try {
      final res = await _service.checkLatestRelease(
        overrideCurrentVersion: overrideCurrentVersion,
      );
      if (res.info != null) {
        _availableUpdate = res.info;
      }
      return res.info;
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  /// Auto-opens [InAppUpdateCard] immediately when a newer release exists (once per tag/session).
  Future<void> checkAndAutoPrompt(BuildContext context) async {
    final info = await checkNow();
    if (!context.mounted || info == null || !info.updateAvailable) return;
    if (_autoPromptedThisVersion && _promptedTag == info.tagName) return;
    _autoPromptedThisVersion = true;
    _promptedTag = info.tagName;
    await showUpdateModal(context, info);
  }

  Future<void> showUpdateModal(BuildContext context, [AppUpdateInfo? override]) async {
    final info = override ?? availableUpdate;
    if (info == null) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: InAppUpdateCard(
            info: info,
            service: _service,
            compact: true,
            onLater: () => Navigator.of(dialogCtx).pop(),
          ),
        ),
      ),
    );
  }

  Future<void> startDownload(BuildContext context) async {
    final info = availableUpdate;
    if (info == null) return;
    final res = await _service.downloadUpdateAsset(
      info,
      onProgress: (p) {
        _progress = p;
        notifyListeners();
      },
    );
    if (!context.mounted) return;
    if (res.state == UpdateDownloadState.readyToInstall && res.filePath != null) {
      await _service.installAndRestart(downloadedFile: File(res.filePath!));
    } else if (res.state == UpdateDownloadState.error) {
      YoMiTsuToast.show(context, res.errorMessage ?? 'Update download failed.');
    }
  }

  void setUpdateForTesting(AppUpdateInfo? info, {UpdateDownloadProgress? progress}) {
    _availableUpdate = info;
    if (progress != null) _progress = progress;
    notifyListeners();
  }
}

/// Persistent glowing top-header update button shown whenever a newer release
/// is available (even after tapping "Later" on the startup modal).
class HeaderUpdateButton extends StatelessWidget {
  const HeaderUpdateButton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppUpdateController.instance,
      builder: (context, _) {
        final ctrl = AppUpdateController.instance;
        final info = ctrl.availableUpdate;
        if (info == null) return const SizedBox.shrink();
        final p = ctrl.progress;
        final downloading = p.state == UpdateDownloadState.downloading;

        return IconButton(
          key: const Key('header_update_available_btn'),
          tooltip: 'Update available: ${info.tagName}',
          onPressed: () => ctrl.showUpdateModal(context, info),
          icon: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (downloading)
                SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    value: p.totalBytes > 0 ? p.fraction : null,
                    strokeWidth: 2.5,
                    color: const Color(0xFF00E5FF),
                  ),
                ),
              Icon(
                downloading
                    ? Icons.downloading_rounded
                    : Icons.system_update_rounded,
                size: downloading ? 15 : 22,
                color: const Color(0xFF00E5FF),
              ),
              if (!downloading)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF43F5E),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
