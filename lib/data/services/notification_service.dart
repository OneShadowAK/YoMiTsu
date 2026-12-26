import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/models/chapter_release.dart';
import '../../domain/models/novel.dart';
import 'app_update_service.dart';

/// Native OS notifications wrapper for Android, Linux D-Bus, macOS, and iOS.
class NotificationService {
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _androidChannelId = 'universal_release_alerts';
  static const String _androidChannelName = 'YoMiTsu Alerts';
  static const String _androidChannelDescription =
      'YoMiTsu (ヨミツ) alerts when tracked novels, comics, donghua, anime, drama, or creator feeds update.';

  /// Callback invoked when the user taps an in-app update notification so YoMiTsu
  /// navigates straight to the in-app OTA updater instead of launching an external browser.
  static void Function(String tagName)? onAppUpdateNotificationTap;

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  Future<bool> initialize({bool requestPermissions = true}) async {
    if (_initialized) return true;
    if (!Platform.isAndroid &&
        !Platform.isLinux &&
        !Platform.isMacOS &&
        !Platform.isIOS) {
      return false;
    }

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const linuxSettings = LinuxInitializationSettings(
      defaultActionName: 'Open Release',
    );
    final darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: requestPermissions,
      requestSoundPermission: requestPermissions,
      requestBadgePermission: requestPermissions,
    );
    final settings = InitializationSettings(
      android: androidSettings,
      linux: linuxSettings,
      macOS: darwinSettings,
      iOS: darwinSettings,
    );

    final ok = await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload == null || payload.isEmpty) return;
        if (payload.startsWith('app_update:')) {
          final tag = payload.substring('app_update:'.length);
          onAppUpdateNotificationTap?.call(tag);
          return;
        }
        if (payload.startsWith('http')) {
          final uri = Uri.tryParse(payload);
          if (uri != null) {
            launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        }
      },
    );
    _initialized = ok ?? true;

    if (requestPermissions && Platform.isAndroid) {
      await this.requestPermissions();
    }
    return _initialized;
  }

  Future<bool> requestPermissions() async {
    if (!Platform.isAndroid) return true;
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final granted = await androidImpl?.requestNotificationsPermission();
    return granted ?? true;
  }

  NotificationDetails _details() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        _androidChannelId,
        _androidChannelName,
        channelDescription: _androidChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      ),
      linux: LinuxNotificationDetails(
        urgency: LinuxNotificationUrgency.normal,
      ),
      macOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
      iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
    );
  }

  Future<void> showNewChapterNotification({
    required Novel novel,
    required ChapterRelease release,
  }) async {
    if (!_initialized) {
      final ready = await initialize(requestPermissions: false);
      if (!ready) return;
    }

    final title = '[${novel.platformBadge}] ${novel.displayName}';
    final body = release.bestChapterTitle;
    final notificationId = release.id & 0x7fffffff;

    await _plugin.show(
      id: notificationId,
      title: title,
      body: body,
      notificationDetails: _details(),
      payload: release.targetUrl,
    );
  }

  Future<void> showAppUpdateNotification(AppUpdateInfo info) async {
    if (!_initialized) {
      final ready = await initialize(requestPermissions: false);
      if (!ready) return;
    }
    await _plugin.show(
      id: 900002,
      title: 'YoMiTsu Update Available: ${info.tagName}',
      body: 'Tap to open the in-app updater, download & auto-restart.',
      notificationDetails: _details(),
      payload: 'app_update:${info.tagName}',
    );
  }

  Future<void> showTestNotification({String? sampleNovelTitle}) async {
    if (!_initialized) {
      await initialize(requestPermissions: true);
    }
    final platformName = Platform.operatingSystem;
    await _plugin.show(
      id: 900001,
      title: 'YoMiTsu (ヨミツ) — Test Alert',
      body: sampleNovelTitle != null
          ? 'Native $platformName notifications work! Tracking "$sampleNovelTitle".'
          : 'Native $platformName notifications are configured and working.',
      notificationDetails: _details(),
    );
  }
}
