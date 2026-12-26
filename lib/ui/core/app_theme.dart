import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_settings.dart';

/// Kotatsu-inspired Material 3 theme engine supporting Light, Dark, and AMOLED Black,
/// 5 Accent Color Presets, and configurable Card Styles (`rounded` / `sharp` / `glass`).
abstract final class AppTheme {
  static const Color seed = Color(0xFF6366F1); // vibrant indigo
  static const Color amberGlow = Color(0xFFF59E0B);
  static const Color completedGreen = Color(0xFF10B981);
  static const Color pendingAmber = Color(0xFFF59E0B);
  static const Color errorRose = Color(0xFFF43F5E);
  static const Color cyanGlow = Color(0xFF00E5FF);

  static double _cardRadius(AppCardStyle style) => switch (style) {
        AppCardStyle.sharp => 6.0,
        AppCardStyle.glass => 20.0,
        AppCardStyle.rounded => 16.0,
      };

  static ThemeData light({
    AppAccentPreset accent = AppAccentPreset.violet,
    AppCardStyle cardStyle = AppCardStyle.rounded,
  }) {
    final seedColor = Color(accent.argb);
    final radius = _cardRadius(cardStyle);
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.light,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF2F4FA),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF2F4FA),
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardStyle == AppCardStyle.glass
            ? Colors.white.withValues(alpha: 0.85)
            : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: const BorderSide(color: Color(0xFFDCE2F0)),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF7F8FC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      ),
    );
  }

  static ThemeData dark({
    AppAccentPreset accent = AppAccentPreset.violet,
    AppCardStyle cardStyle = AppCardStyle.rounded,
    bool amoled = false,
  }) {
    final seedColor = Color(accent.argb);
    final radius = _cardRadius(cardStyle);
    final bg = amoled ? const Color(0xFF000000) : const Color(0xFF0A0D18);
    final surface = amoled ? const Color(0xFF0C0D12) : const Color(0xFF13182B);
    final navBg = amoled ? const Color(0xFF050507) : const Color(0xFF11162A);
    final border = amoled ? const Color(0xFF1F222B) : const Color(0xFF232C4A);
    final cardColor = cardStyle == AppCardStyle.glass
        ? surface.withValues(alpha: 0.72)
        : surface;

    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.dark,
      surface: surface,
      secondary: amberGlow,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF161923),
        contentTextStyle: const TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF2D3348)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: navBg,
        indicatorColor: seedColor.withValues(alpha: 0.24),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: amoled ? const Color(0xFF040406) : const Color(0xFF0E1324),
        indicatorColor: seedColor.withValues(alpha: 0.24),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(
            color: cardStyle == AppCardStyle.glass
                ? seedColor.withValues(alpha: 0.28)
                : border,
          ),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: amoled ? const Color(0xFF0A0B0F) : const Color(0xFF0F1426),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      ),
    );
  }
}
