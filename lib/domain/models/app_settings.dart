import 'package:flutter/foundation.dart';

enum AppThemePreference {
  system,
  dark,
  light,
  amoled;

  static AppThemePreference fromDb(String? raw) {
    return switch (raw) {
      'dark' => AppThemePreference.dark,
      'light' => AppThemePreference.light,
      'amoled' => AppThemePreference.amoled,
      _ => AppThemePreference.system,
    };
  }

  String get label => switch (this) {
        AppThemePreference.system => 'System',
        AppThemePreference.light => 'Light',
        AppThemePreference.dark => 'Dark',
        AppThemePreference.amoled => 'AMOLED Black',
      };
}

enum AppAccentPreset {
  crimson('crimson', 'Crimson Fox', 0xFFF43F5E),
  cyan('cyan', 'Cyber Cyan', 0xFF00E5FF),
  violet('violet', 'Royal Violet', 0xFF8B5CF6),
  emerald('emerald', 'Emerald Jade', 0xFF10B981),
  amber('amber', 'Amber Gold', 0xFFF59E0B);

  const AppAccentPreset(this.dbValue, this.label, this.argb);
  final String dbValue;
  final String label;
  final int argb;

  static AppAccentPreset fromDb(String? raw) {
    return AppAccentPreset.values.firstWhere(
      (e) => e.dbValue == raw,
      orElse: () => AppAccentPreset.violet,
    );
  }
}

enum AppCardStyle {
  rounded('rounded', 'Rounded'),
  sharp('sharp', 'Sharp'),
  glass('glass', 'Glass');

  const AppCardStyle(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static AppCardStyle fromDb(String? raw) {
    return AppCardStyle.values.firstWhere(
      (e) => e.dbValue == raw,
      orElse: () => AppCardStyle.rounded,
    );
  }
}

/// Persisted settings stored in SQLite `app_meta` so background isolates share them cleanly.
@immutable
class AppSettings {
  const AppSettings({
    this.pollIntervalMinutes = 10,
    this.notifyOnBaseline = false,
    this.themePreference = AppThemePreference.dark,
    this.accentPreset = AppAccentPreset.violet,
    this.cardStyle = AppCardStyle.rounded,
    this.uiFontScale = 1.0,
    this.hideAdultSources = false,
    this.seamlessComicNextChapter = true,
    this.onboardingCompleted = false,
    this.quietHoursEnabled = false,
    this.quietHoursStartHour = 23,
    this.quietHoursEndHour = 7,
    this.autoCheckUpdatesOnLaunch = true,
    this.defaultNovelTheme = 'midnight',
    this.defaultNovelFontSize = 18.0,
    this.autoTranslateChinese = true,
    this.defaultComicMode = 'webtoon',
    this.autoPlayNextEpisode = true,
    this.fastLaunchAnimation = false,
    this.lastGlobalCheckAt,
    this.lastAppUpdateCheckAt,
    this.lastNotifiedAppVersion,
    this.dismissedAppUpdateVersion,
    this.lastSeenAppVersion,
  });

  final int pollIntervalMinutes;
  final bool notifyOnBaseline;
  final AppThemePreference themePreference;
  final AppAccentPreset accentPreset;
  final AppCardStyle cardStyle;
  final double uiFontScale;
  final bool hideAdultSources;
  final bool seamlessComicNextChapter;
  final bool onboardingCompleted;
  final bool quietHoursEnabled;
  final int quietHoursStartHour;
  final int quietHoursEndHour;
  final bool autoCheckUpdatesOnLaunch;
  final String defaultNovelTheme; // midnight | amoled | sepia | light
  final double defaultNovelFontSize; // 14..28
  final bool autoTranslateChinese;
  final String defaultComicMode; // webtoon | paged
  final bool autoPlayNextEpisode;
  final bool fastLaunchAnimation;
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
    AppAccentPreset? accentPreset,
    AppCardStyle? cardStyle,
    double? uiFontScale,
    bool? hideAdultSources,
    bool? seamlessComicNextChapter,
    bool? onboardingCompleted,
    bool? quietHoursEnabled,
    int? quietHoursStartHour,
    int? quietHoursEndHour,
    bool? autoCheckUpdatesOnLaunch,
    String? defaultNovelTheme,
    double? defaultNovelFontSize,
    bool? autoTranslateChinese,
    String? defaultComicMode,
    bool? autoPlayNextEpisode,
    bool? fastLaunchAnimation,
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
      accentPreset: accentPreset ?? this.accentPreset,
      cardStyle: cardStyle ?? this.cardStyle,
      uiFontScale: uiFontScale ?? this.uiFontScale,
      hideAdultSources: hideAdultSources ?? this.hideAdultSources,
      seamlessComicNextChapter:
          seamlessComicNextChapter ?? this.seamlessComicNextChapter,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietHoursStartHour: quietHoursStartHour ?? this.quietHoursStartHour,
      quietHoursEndHour: quietHoursEndHour ?? this.quietHoursEndHour,
      autoCheckUpdatesOnLaunch:
          autoCheckUpdatesOnLaunch ?? this.autoCheckUpdatesOnLaunch,
      defaultNovelTheme: defaultNovelTheme ?? this.defaultNovelTheme,
      defaultNovelFontSize: defaultNovelFontSize ?? this.defaultNovelFontSize,
      autoTranslateChinese: autoTranslateChinese ?? this.autoTranslateChinese,
      defaultComicMode: defaultComicMode ?? this.defaultComicMode,
      autoPlayNextEpisode: autoPlayNextEpisode ?? this.autoPlayNextEpisode,
      fastLaunchAnimation: fastLaunchAnimation ?? this.fastLaunchAnimation,
      lastGlobalCheckAt: lastGlobalCheckAt ?? this.lastGlobalCheckAt,
      lastAppUpdateCheckAt: lastAppUpdateCheckAt ?? this.lastAppUpdateCheckAt,
      lastNotifiedAppVersion: lastNotifiedAppVersion ?? this.lastNotifiedAppVersion,
      dismissedAppUpdateVersion:
          dismissedAppUpdateVersion ?? this.dismissedAppUpdateVersion,
      lastSeenAppVersion: lastSeenAppVersion ?? this.lastSeenAppVersion,
    );
  }
}
