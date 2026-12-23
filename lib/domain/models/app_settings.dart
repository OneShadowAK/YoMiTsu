import 'package:flutter/foundation.dart';

enum AppThemePreference {
  system,
  dark,
  light;

  static AppThemePreference fromDb(String? raw) {
    return switch (raw) {
      'dark' => AppThemePreference.dark,
      'light' => AppThemePreference.light,
      _ => AppThemePreference.system,
    };
  }
}

/// Persisted settings stored in SQLite `app_meta` so background isolates share them cleanly.
@immutable
class AppSettings {
  const AppSettings({
    this.pollIntervalMinutes = 10,
    this.notifyOnBaseline = false,
    this.themePreference = AppThemePreference.dark,
    this.onboardingCompleted = false,
    this.quietHoursEnabled = false,
    this.quietHoursStartHour = 23,
    this.quietHoursEndHour = 7,
    this.lastGlobalCheckAt,
    this.lastAppUpdateCheckAt,
    this.lastNotifiedAppVersion,
    this.dismissedAppUpdateVersion,
    this.lastSeenAppVersion,
  });

  final int pollIntervalMinutes;
  final bool notifyOnBaseline;
  final AppThemePreference themePreference;
  final bool onboardingCompleted;
  final bool quietHoursEnabled;
  final int quietHoursStartHour;
  final int quietHoursEndHour;
  final String? lastGlobalCheckAt;
  final String? lastAppUpdateCheckAt;
  final String? lastNotifiedAppVersion;
  final String? dismissedAppUpdateVersion;
  final String? lastSeenAppVersion;

  /// Evaluates whether [localTime] falls inside the configured quiet hours window.
  /// Handles both overnight spans (e.g., 23 -> 7) and daytime spans (e.g., 9 -> 17).
  bool isWithinQuietHours(DateTime localTime) {
    if (!quietHoursEnabled) return false;
    final start = quietHoursStartHour.clamp(0, 23);
    final end = quietHoursEndHour.clamp(0, 23);
    final hour = localTime.hour;
    if (start == end) return false;
    if (start < end) {
      return hour >= start && hour < end;
    }
    return hour >= start || hour < end;
  }

  AppSettings copyWith({
    int? pollIntervalMinutes,
    bool? notifyOnBaseline,
    AppThemePreference? themePreference,
    bool? onboardingCompleted,
    bool? quietHoursEnabled,
    int? quietHoursStartHour,
    int? quietHoursEndHour,
    String? lastGlobalCheckAt,
    String? lastAppUpdateCheckAt,
    String? lastNotifiedAppVersion,
    String? dismissedAppUpdateVersion,
    String? lastSeenAppVersion,
  }) {
    return AppSettings(
      pollIntervalMinutes: pollIntervalMinutes ?? this.pollIntervalMinutes,
      notifyOnBaseline: notifyOnBaseline ?? this.notifyOnBaseline,
      themePreference: themePreference ?? this.themePreference,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietHoursStartHour: quietHoursStartHour ?? this.quietHoursStartHour,
      quietHoursEndHour: quietHoursEndHour ?? this.quietHoursEndHour,
      lastGlobalCheckAt: lastGlobalCheckAt ?? this.lastGlobalCheckAt,
      lastAppUpdateCheckAt: lastAppUpdateCheckAt ?? this.lastAppUpdateCheckAt,
      lastNotifiedAppVersion: lastNotifiedAppVersion ?? this.lastNotifiedAppVersion,
      dismissedAppUpdateVersion:
          dismissedAppUpdateVersion ?? this.dismissedAppUpdateVersion,
      lastSeenAppVersion: lastSeenAppVersion ?? this.lastSeenAppVersion,
    );
  }
}
