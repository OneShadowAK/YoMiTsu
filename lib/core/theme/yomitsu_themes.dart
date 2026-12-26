import 'package:material_ui/material_ui.dart';

/// Complete v3.0 theme palette library: 5 core palettes + 20 curated themes (25 total).
enum YoMiTsuPalette {
  // Original 5 core palettes (preserved)
  totoro('totoro', 'Totoro', Color(0xFF4ADE80), Color(0xFF1E3A2F), Brightness.dark, Color(0xFF0B0E17), Color(0xFF121726)),
  dynamic('dynamic', 'Dynamic', Color(0xFF60A5FA), Color(0xFF1E293B), Brightness.dark, Color(0xFF0B0E17), Color(0xFF121726)),
  expressive('expressive', 'Expressive', Color(0xFFA78BFA), Color(0xFF2E1065), Brightness.dark, Color(0xFF0C0A18), Color(0xFF161329)),
  miku('miku', 'Miku', Color(0xFF2DD4BF), Color(0xFF042F2E), Brightness.dark, Color(0xFF071214), Color(0xFF0F2024)),
  crimsonFox('crimson_fox', 'Crimson Fox', Color(0xFFF43F5E), Color(0xFF3F121D), Brightness.dark, Color(0xFF0B0E17), Color(0xFF121726)),

  // 20 new curated themes
  mihonMidnight('mihon_midnight', 'Mihon / Tachiyomi Midnight', Color(0xFF3B82F6), Color(0xFF1E3A8A), Brightness.dark, Color(0xFF0F172A), Color(0xFF1E293B)),
  catppuccinMocha('catppuccin_mocha', 'Catppuccin Mocha', Color(0xFFCBA6F7), Color(0xFFFAB387), Brightness.dark, Color(0xFF1E1E2E), Color(0xFF313244)),
  catppuccinLatte('catppuccin_latte', 'Catppuccin Latte', Color(0xFF8839EF), Color(0xFFEA76CB), Brightness.light, Color(0xFFEFF1F5), Color(0xFFFFFFFF)),
  draculaVampire('dracula_vampire', 'Dracula Vampire', Color(0xFFFF79C6), Color(0xFF8BE9FD), Brightness.dark, Color(0xFF282A36), Color(0xFF343746)),
  nordArctic('nord_arctic', 'Nord Arctic Frost', Color(0xFF88C0D0), Color(0xFF81A1C1), Brightness.dark, Color(0xFF2E3440), Color(0xFF3B4252)),
  tokyoNightStorm('tokyo_night_storm', 'Tokyo Night Storm', Color(0xFF7AA2F7), Color(0xFFBB9AF7), Brightness.dark, Color(0xFF24283B), Color(0xFF2F3549)),
  gruvboxWarm('gruvbox_warm', 'Gruvbox Warm Dark', Color(0xFFFABD2F), Color(0xFFFE8019), Brightness.dark, Color(0xFF282828), Color(0xFF3C3836)),
  solarizedDeep('solarized_deep', 'Solarized Deep', Color(0xFF2AA198), Color(0xFFB58900), Brightness.dark, Color(0xFF002B36), Color(0xFF073642)),
  rosePine('rose_pine', 'Rosé Pine', Color(0xFFEBBCBA), Color(0xFFF6C177), Brightness.dark, Color(0xFF191724), Color(0xFF26233A)),
  cyberpunk2077('cyberpunk_2077', 'Cyberpunk 2077 Neon', Color(0xFFFCEE0A), Color(0xFF00F0FF), Brightness.dark, Color(0xFF0A0A0F), Color(0xFF14141F)),
  sakuraBlossom('sakura_blossom', 'Sakura Blossom', Color(0xFFF472B6), Color(0xFFFDA4AF), Brightness.dark, Color(0xFF1F121A), Color(0xFF2E1A26)),
  jadeImmortal('jade_immortal', 'Jade Immortal Cultivation', Color(0xFF34D399), Color(0xFF10B981), Brightness.dark, Color(0xFF071A14), Color(0xFF0E2920)),
  celestialXianxia('celestial_xianxia', 'Celestial Xianxia Gold', Color(0xFFE8C068), Color(0xFFB57C22), Brightness.dark, Color(0xFF0B0A08), Color(0xFF181510)),
  abyssalVoid('abyssal_void', 'Abyssal Void Obsidian', Color(0xFFA855F7), Color(0xFF6366F1), Brightness.dark, Color(0xFF090612), Color(0xFF130D24)),
  amoledPitchBlack('amoled_pitch_black', 'AMOLED Pitch Black', Color(0xFF22D3EE), Color(0xFF0891B2), Brightness.dark, Color(0xFF000000), Color(0xFF0A0A0D)),
  crimsonAkatsuki('crimson_akatsuki', 'Crimson Akatsuki', Color(0xFFEF4444), Color(0xFF991B1B), Brightness.dark, Color(0xFF0F090A), Color(0xFF1E1214)),
  lavenderTwilight('lavender_twilight', 'Lavender Twilight', Color(0xFFC4B5FD), Color(0xFFA78BFA), Brightness.dark, Color(0xFF161320), Color(0xFF221D32)),
  oceanicDeepTeal('oceanic_deep_teal', 'Oceanic Deep Teal', Color(0xFF2DD4BF), Color(0xFF0EA5E9), Brightness.dark, Color(0xFF061519), Color(0xFF0C262E)),
  monokaiPro('monokai_pro', 'Monokai Pro', Color(0xFFFFD866), Color(0xFFFF6188), Brightness.dark, Color(0xFF2D2A2E), Color(0xFF403E41)),
  ancientParchment('ancient_parchment', 'Ancient Parchment Sepia', Color(0xFF8B5E34), Color(0xFF6B4226), Brightness.light, Color(0xFFF4ECD8), Color(0xFFFAF4E6));

  const YoMiTsuPalette(
    this.dbValue,
    this.label,
    this.primary,
    this.tint,
    this.defaultBrightness,
    this.scaffoldColor,
    this.surfaceColor,
  );

  final String dbValue;
  final String label;
  final Color primary;
  final Color tint;
  final Brightness defaultBrightness;
  final Color scaffoldColor;
  final Color surfaceColor;

  static YoMiTsuPalette fromDb(String? raw) => values.firstWhere(
        (p) => p.dbValue == raw,
        orElse: () => YoMiTsuPalette.crimsonFox,
      );
}

/// Builds complete Material 3 themes from any of the 25 [YoMiTsuPalette] presets.
abstract final class YoMiTsuThemeFactory {
  static ThemeData build({
    required YoMiTsuPalette palette,
    Brightness? brightness,
    bool amoled = false,
  }) {
    final effectiveBrightness = brightness ?? palette.defaultBrightness;
    final isDark = effectiveBrightness == Brightness.dark;
    final scaffoldBg = isDark
        ? (amoled || palette == YoMiTsuPalette.amoledPitchBlack
            ? const Color(0xFF000000)
            : palette.scaffoldColor)
        : (palette.defaultBrightness == Brightness.light
            ? palette.scaffoldColor
            : const Color(0xFFF4F6FA));
    final surface = isDark
        ? (amoled || palette == YoMiTsuPalette.amoledPitchBlack
            ? const Color(0xFF0A0A0D)
            : palette.surfaceColor)
        : (palette.defaultBrightness == Brightness.light
            ? palette.surfaceColor
            : Colors.white);
    final surfaceHigh = Color.lerp(
      surface,
      isDark ? Colors.white : Colors.black,
      isDark ? 0.06 : 0.05,
    )!;

    final scheme = ColorScheme.fromSeed(
      seedColor: palette.primary,
      brightness: effectiveBrightness,
      primary: palette.primary,
      secondary: palette.tint,
      surface: surface,
    ).copyWith(surfaceContainerHighest: surfaceHigh);

    return ThemeData(
      useMaterial3: true,
      brightness: effectiveBrightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.black.withValues(alpha: 0.07),
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFF161923) : const Color(0xFF1E2230),
        contentTextStyle: const TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF2D3348)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: palette.primary.withValues(alpha: 0.22),
      ),
    );
  }
}
