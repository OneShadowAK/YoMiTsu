import 'dart:io';

import 'package:flutter/services.dart';

/// Platform helpers backed by `MainActivity.kt` on Android and clipboard fallback on Linux.
abstract final class SystemBridge {
  static const MethodChannel _channel = MethodChannel('com.qidiantracker/system');

  static Future<bool> openBatterySettings() async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('openBatterySettings');
      return ok ?? false;
    } catch (_) {
      return openAppSettings();
    }
  }

  static Future<bool> openAppSettings() async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('openAppSettings');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens Android 13+'s native per-app language picker (`Settings.ACTION_APP_LOCALE_SETTINGS`)
  /// matching Kotatsu-Redo. Returns `false` on older Android or Desktop/iOS so the caller
  /// falls straight back to the searchable in-app `AppLanguageSheet`.
  static Future<bool> openSystemAppLanguageSettings() async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('openSystemAppLanguageSettings');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Uses Android native share sheet on Android, or copies link to clipboard on desktop.
  /// Returns `true` if shared via OS sheet, `false` if copied to clipboard.
  static Future<bool> shareOrCopyLink({
    required String url,
    required String title,
  }) async {
    if (Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>(
          'shareText',
          {'text': '$title\n$url', 'subject': title},
        );
        if (ok == true) return true;
      } catch (_) {}
    }
    await Clipboard.setData(ClipboardData(text: url));
    return false;
  }

  /// Returns whether Android currently permits this app to launch APK installs.
  static Future<bool> canRequestPackageInstalls() async {
    if (!Platform.isAndroid) return true;
    try {
      final ok = await _channel.invokeMethod<bool>('canRequestPackageInstalls');
      return ok ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> openUnknownSourcesSettings() async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('openUnknownSourcesSettings');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Launches Android's system package installer for a downloaded APK via FileProvider.
  static Future<({bool ok, String? error, bool needsPermission})> installApk(
    String filePath,
  ) async {
    if (!Platform.isAndroid) {
      return (
        ok: false,
        error: 'APK installation is only available on Android.',
        needsPermission: false,
      );
    }
    try {
      final ok = await _channel.invokeMethod<bool>(
        'installApk',
        {'filePath': filePath},
      );
      return (
        ok: ok == true,
        error: ok == true ? null : 'Installer did not start.',
        needsPermission: false,
      );
    } on PlatformException catch (exc) {
      return (
        ok: false,
        error: exc.message ?? exc.code,
        needsPermission: exc.code == 'INSTALL_PERMISSION_REQUIRED',
      );
    } catch (exc) {
      return (ok: false, error: '$exc', needsPermission: false);
    }
  }
}
