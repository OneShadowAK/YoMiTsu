import 'package:material_ui/material_ui.dart';

/// v3.0 color palettes matching the unified appearance specification.
enum KoMitsuPalette {
  totoro('totoro', 'Totoro', Color(0xFF4ADE80), Color(0xFF1E3A2F)),
  dynamic('dynamic', 'Dynamic', Color(0xFF60A5FA), Color(0xFF1E293B)),
  expressive('expressive', 'Expressive', Color(0xFFA78BFA), Color(0xFF2E1065)),
  miku('miku', 'Miku', Color(0xFF2DD4BF), Color(0xFF042F2E)),
  crimsonFox('crimson_fox', 'Crimson Fox', Color(0xFFF43F5E), Color(0xFF3F121D));

  const KoMitsuPalette(this.dbValue, this.label, this.primary, this.tint);
  final String dbValue;
  final String label;
  final Color primary;
  final Color tint;

  static KoMitsuPalette fromDb(String? raw) => values.firstWhere(
        (p) => p.dbValue == raw,
        orElse: () => KoMitsuPalette.crimsonFox,
      );
}

/// Builds light, dark, and AMOLED themes from a [KoMitsuPalette].
abstract final class KoMitsuThemeFactory {
  static ThemeData build({
    required KoMitsuPalette palette,
    required Brightness brightness,
    bool amoled = false,
  }) {
    final isDark = brightness == Brightness.dark;
    final scaffoldBg = isDark
        ? (amoled ? const Color(0xFF000000) : const Color(0xFF0B0E17))
        : const Color(0xFFF4F6FA);
    final surface = isDark
        ? (amoled ? const Color(0xFF0A0A0D) : const Color(0xFF121726))
        : Colors.white;
    final surfaceHigh = isDark
        ? (amoled ? const Color(0xFF141418) : const Color(0xFF1A2136))
        : const Color(0xFFEAEEF6);

    final scheme = ColorScheme.fromSeed(
      seedColor: palette.primary,
      brightness: brightness,
      primary: palette.primary,
      surface: surface,
    ).copyWith(
      surfaceContainerHighest: surfaceHigh,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: palette.primary.withValues(alpha: 0.2),
      ),
    );
  }
}
