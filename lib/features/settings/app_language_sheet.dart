import 'package:material_ui/material_ui.dart';

import '../../core/l10n/locale_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/core/yomitsu_toast.dart';

/// Device-aware **App Language** picker combining the device's configured
/// locales (`platformDispatcher.locales`) with all 16 bundled `.arb` locales.
/// Switches app language immediately with zero restart required.
class AppLanguageSheet extends StatefulWidget {
  const AppLanguageSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF121622),
      builder: (_) => const AppLanguageSheet(),
    );
  }

  @override
  State<AppLanguageSheet> createState() => _AppLanguageSheetState();
}

class _AppLanguageSheetState extends State<AppLanguageSheet> {
  bool _cachingDynamic = false;

  Map<String, String> _templateMap(AppLocalizations l10n) => {
        'navHistory': l10n.navHistory,
        'navWiki': l10n.navWiki,
        'navDiscussion': l10n.navDiscussion,
        'navSettings': l10n.navSettings,
        'navHome': l10n.navHome,
        'navSources': l10n.navSources,
        'navFeed': l10n.navFeed,
        'navStats': l10n.navStats,
        'actionGotIt': l10n.actionGotIt,
        'actionCancel': l10n.actionCancel,
        'actionClose': l10n.actionClose,
        'actionReportIssue': l10n.actionReportIssue,
        'settingsAppLanguage': l10n.settingsAppLanguage,
        'settingsCheckUpdates': l10n.settingsCheckUpdates,
        'settingsCommunity': l10n.settingsCommunity,
      };

  Future<void> _selectCode(String? code, String displayName) async {
    final l10n = AppLocalizations.of(context);
    final isDynamic =
        code != null && !LocaleController.bundledCodes.contains(code);
    if (isDynamic) setState(() => _cachingDynamic = true);
    await LocaleController.instance.setLocaleCode(
      code,
      fallbackEnglishStrings: l10n != null ? _templateMap(l10n) : null,
    );
    if (!mounted) return;
    if (isDynamic) setState(() => _cachingDynamic = false);
    YoMiTsuToast.show(context, 'Language: $displayName');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ctrl = LocaleController.instance;
    final deviceCodes = ctrl.deviceLocales
        .map((l) => l.languageCode.toLowerCase())
        .toSet()
        .toList();
    final extraDeviceCodes = deviceCodes
        .where((c) => c.isNotEmpty && !LocaleController.bundledCodes.contains(c))
        .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      maxChildSize: 0.92,
      minChildSize: 0.45,
      expand: false,
      builder: (_, sc) => ListenableBuilder(
        listenable: ctrl,
        builder: (context, _) => ListView(
          controller: sc,
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
          children: [
            Row(
              children: [
                const Icon(Icons.language_rounded, color: Color(0xFF00E5FF)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n?.settingsAppLanguage ?? 'App Language',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                ),
                if (_cachingDynamic)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Instant switching — zero restart required. RTL supported for Arabic & Urdu.',
              style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.68)),
            ),
            const SizedBox(height: 12),
            ListTile(
              key: const Key('app_lang_auto_tile'),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              tileColor: ctrl.isAuto
                  ? const Color(0xFF00E5FF).withValues(alpha: 0.16)
                  : const Color(0xFF191E2E),
              leading: const Icon(Icons.phonelink_setup_rounded, color: Color(0xFF00E5FF)),
              title: Text(
                l10n?.followDeviceLanguage ?? 'Follow Device Language (Auto)',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                'Device: ${deviceCodes.isEmpty ? "en" : deviceCodes.join(", ").toUpperCase()}',
              ),
              trailing: ctrl.isAuto
                  ? const Icon(Icons.check_circle_rounded, color: Color(0xFF00E5FF))
                  : null,
              onTap: () => _selectCode(null, 'Follow Device (Auto)'),
            ),
            if (extraDeviceCodes.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                'Device Languages (Auto-Cache Fallback)',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFFE8C068)),
              ),
              const SizedBox(height: 6),
              ...extraDeviceCodes.map(
                (code) => ListTile(
                  key: Key('app_lang_dynamic_$code'),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  leading: const Icon(Icons.translate_rounded, color: Color(0xFFE8C068)),
                  title: Text('${code.toUpperCase()} (Cached on first use)'),
                  trailing: ctrl.overrideCode == code
                      ? const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981))
                      : null,
                  onTap: () => _selectCode(code, code.toUpperCase()),
                ),
              ),
            ],
            const SizedBox(height: 14),
            const Text(
              'Bundled Languages (16)',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white70),
            ),
            const SizedBox(height: 6),
            ...LocaleController.bundledLanguages.map((lang) {
              final selected = !ctrl.isAuto && ctrl.overrideCode == lang.code;
              return Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 6),
                child: ListTile(
                  key: Key('app_lang_${lang.code}'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: selected ? const Color(0xFF00E5FF) : Colors.white10,
                    ),
                  ),
                  tileColor: selected
                      ? const Color(0xFF00E5FF).withValues(alpha: 0.14)
                      : const Color(0xFF171B28),
                  title: Text(
                    lang.nativeName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${lang.englishName}${lang.isRtl ? " • RTL" : ""}',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: selected
                      ? const Icon(Icons.check_circle_rounded, color: Color(0xFF00E5FF))
                      : null,
                  onTap: () => _selectCode(lang.code, lang.nativeName),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
