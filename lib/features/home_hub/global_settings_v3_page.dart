import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/animations/ambient_background_overlay.dart';
import '../../core/bridge/yomitsu_bridge.dart';
import '../../core/config/github_config.dart';
import '../../core/l10n/locale_controller.dart';
import '../../core/security/security_gatekeeper.dart';
import '../../core/theme/yomitsu_themes.dart';
import '../../l10n/app_localizations.dart';
import '../creator_cms/creator_cms_dashboard.dart';
import '../downloads/download_queue_service.dart';
import '../downloads/offline_downloads_page.dart';
import '../settings/app_language_sheet.dart';
import '../trackers/trackers_sync_page.dart';
import '../video_player/shields_panel.dart';
import '../feedback/github_feedback_reporter_page.dart';
import 'check_for_updates_page.dart';
import 'ota_sources_service.dart';
import '../../ui/core/yomitsu_toast.dart';

/// RPG / Glassmorphic Tactical HUD Settings screen with categorized icon cards
/// opening clean, focused sub-pages (eliminating ungrouped chip dumps).
class GlobalSettingsV3Page extends StatefulWidget {
  const GlobalSettingsV3Page({
    super.key,
    required this.onPaletteChanged,
    this.activePalette = YoMiTsuPalette.crimsonFox,
    this.amoledEnabled = false,
    this.onAmoledChanged,
  });

  final YoMiTsuPalette activePalette;
  final ValueChanged<YoMiTsuPalette> onPaletteChanged;
  final bool amoledEnabled;
  final ValueChanged<bool>? onAmoledChanged;

  @override
  State<GlobalSettingsV3Page> createState() => _GlobalSettingsV3PageState();
}

class _GlobalSettingsV3PageState extends State<GlobalSettingsV3Page> {
  final _searchCtrl = TextEditingController();
  int _aboutTapCount = 0;
  bool _seamlessScroll = true;
  int _preloadPages = 5;
  String _defaultTranslateLang = 'en';

  @override
  void initState() {
    super.initState();
    OtaSourcesService.instance.ensureLoaded();
    SecurityGatekeeper.instance.ensureLoaded();
    DownloadQueueService.instance.ensureLoaded();
    _loadExtraPrefs();
  }

  Future<void> _loadExtraPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _seamlessScroll = prefs.getBool('v31_seamless_scroll') ?? true;
      _preloadPages = prefs.getInt('v31_preload_pages') ?? 5;
      _defaultTranslateLang = prefs.getString('v31_translate_lang') ?? 'en';
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleAboutTap() async {
    _aboutTapCount++;
    if (_aboutTapCount >= 7) {
      _aboutTapCount = 0;
      await showDialog<void>(
        context: context,
        builder: (_) => const CreatorKeyVaultDialog(),
      );
    }
  }

  void _openAppearanceSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF121622),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        minChildSize: 0.45,
        expand: false,
        builder: (_, sc) => ListView(
          controller: sc,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(
              'Appearance & ${YoMiTsuPalette.values.length} Themes',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.contrast_rounded),
              title: const Text('AMOLED Pure Black'),
              value: widget.amoledEnabled,
              onChanged: widget.onAmoledChanged,
            ),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 2.8,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: YoMiTsuPalette.values.length,
              itemBuilder: (_, idx) {
                final p = YoMiTsuPalette.values[idx];
                final selected = p == widget.activePalette;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => widget.onPaletteChanged(p),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: selected
                          ? p.primary.withValues(alpha: 0.25)
                          : const Color(0xFF191E2E),
                      border: Border.all(
                        color: selected ? p.primary : Colors.white12,
                        width: selected ? 1.8 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: p.primary,
                            border: Border.all(color: p.tint, width: 2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            p.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openAmbientSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF121622),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        minChildSize: 0.5,
        expand: false,
        builder: (_, sc) => ListenableBuilder(
          listenable: AmbientAnimationController.instance,
          builder: (_, _) {
            final anim = AmbientAnimationController.instance;
            return ListView(
              controller: sc,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                SwitchListTile(
                  key: const Key('settings_ambient_master_toggle'),
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.auto_awesome_rounded),
                  title: const Text(
                    '18 Ambient Background FX',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  subtitle: Text('Active: ${anim.preset.label}'),
                  value: anim.enabled,
                  onChanged: anim.setEnabled,
                ),
                const SizedBox(height: 8),
                AmbientAnimationPreviewCard(
                  preset: anim.preset,
                  density: anim.density,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: AmbientAnimationPreset.values
                      .map(
                        (preset) => ChoiceChip(
                          avatar: Icon(preset.icon, size: 15),
                          label: Text(
                            preset.label,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          selected: anim.preset == preset,
                          onSelected: (_) => anim.setPreset(preset),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                SegmentedButton<AmbientDensity>(
                  segments: AmbientDensity.values
                      .map((d) => ButtonSegment(value: d, label: Text(d.label)))
                      .toList(),
                  selected: {anim.density},
                  onSelectionChanged: (s) => anim.setDensity(s.first),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-Pause During Video / Reading'),
                  value: anim.autoPauseDuringMedia,
                  onChanged: anim.setAutoPauseDuringMedia,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _openReaderSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xFF121622),
      builder: (ctx) => StatefulBuilder(
        builder: (_, setSt) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                title: const Text('Seamless Multi-Chapter Scroll'),
                subtitle: const Text('Silently attaches next chapter past 85%'),
                value: _seamlessScroll,
                onChanged: (v) async {
                  setSt(() => _seamlessScroll = v);
                  setState(() => _seamlessScroll = v);
                  final p = await SharedPreferences.getInstance();
                  await p.setBool('v31_seamless_scroll', v);
                },
              ),
              ListTile(
                title: const Text('Comic Lookahead Pre-Decode'),
                subtitle: Text('Pre-fetch $_preloadPages pages ahead (zero white gaps)'),
                trailing: DropdownButton<int>(
                  value: _preloadPages,
                  items: const [3, 5, 8, 12]
                      .map((n) => DropdownMenuItem(value: n, child: Text('N+$n')))
                      .toList(),
                  onChanged: (v) async {
                    final n = v ?? 5;
                    setSt(() => _preloadPages = n);
                    setState(() => _preloadPages = n);
                    final p = await SharedPreferences.getInstance();
                    await p.setInt('v31_preload_pages', n);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openTranslationSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xFF121622),
      builder: (ctx) => StatefulBuilder(
        builder: (_, setSt) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'TTS & Translation Engines',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.translate_rounded, color: Color(0xFF00E5FF)),
                title: const Text('YoMiTsu-NovelTranslator'),
                subtitle: Text('Free keyless Google Translate + Glossary • Target: $_defaultTranslateLang'),
                trailing: DropdownButton<String>(
                  value: _defaultTranslateLang,
                  items: const [
                    ('en', 'EN'),
                    ('es', 'ES'),
                    ('fr', 'FR'),
                    ('de', 'DE'),
                    ('id', 'ID'),
                    ('hi', 'HI'),
                    ('ja', 'JA'),
                  ].map((e) => DropdownMenuItem(value: e.$1, child: Text(e.$2))).toList(),
                  onChanged: (v) async {
                    final l = v ?? 'en';
                    setSt(() => _defaultTranslateLang = l);
                    setState(() => _defaultTranslateLang = l);
                    final p = await SharedPreferences.getInstance();
                    await p.setString('v31_translate_lang', l);
                  },
                ),
              ),
              const ListTile(
                leading: Icon(Icons.auto_awesome_mosaic_rounded, color: Color(0xFF8B5CF6)),
                title: Text('YoMiTsu-ComicTranslator'),
                subtitle: Text('Koharu & MangaTranslator bridge + keyless fallback'),
              ),
              const ListTile(
                leading: Icon(Icons.record_voice_over_rounded, color: Color(0xFF10B981)),
                title: Text('YoMiTsu-TTS'),
                subtitle: Text('Native system voices, pitch/rate, Linux espeak-ng/spd-say'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hudCard({
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailing,
    Key? tileKey,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.14),
            const Color(0xFF121622),
          ],
        ),
        border: Border.all(color: accent.withValues(alpha: 0.34)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
        key: tileKey,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: accent.withValues(alpha: 0.18),
            border: Border.all(color: accent.withValues(alpha: 0.45)),
          ),
          child: Icon(icon, color: accent, size: 22),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
        ),
        subtitle: Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.7)),
        ),
        trailing: trailing ?? const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    bool matches(String s) => q.isEmpty || s.toLowerCase().contains(q);

    return ListenableBuilder(
      listenable: Listenable.merge([
        SecurityGatekeeper.instance,
        AmbientAnimationController.instance,
        DownloadQueueService.instance,
        LocaleController.instance,
      ]),
      builder: (context, _) {
        final gate = SecurityGatekeeper.instance;
        final anim = AmbientAnimationController.instance;
        final ota = OtaSourcesService.instance;
        final dl = DownloadQueueService.instance;
        final localeCtrl = LocaleController.instance;
        final l10n = AppLocalizations.of(context);

        final cards = <({String search, Widget widget})>[
          (
            search: 'general hide 18+ auto incognito screenshot flag secure vault',
            widget: Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: const Color(0xFF121622),
                border: Border.all(color: Colors.white12),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                children: [
                  SwitchListTile(
                    key: const Key('settings_hide_18_toggle'),
                    secondary: const Icon(Icons.visibility_off_rounded,
                        color: Color(0xFFF43F5E)),
                    title: const Text('Hide 18+ Content',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text(
                        'Removes 18+ sources & history everywhere'),
                    value: gate.hide18Content,
                    onChanged: gate.setHide18Content,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    key: const Key('settings_auto_incognito_toggle'),
                    secondary: const Icon(Icons.policy_rounded,
                        color: Color(0xFFF59E0B)),
                    title: const Text('Auto-Incognito for 18+',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('Zero history, stats or RPC for 18+'),
                    value: gate.autoIncognitoFor18Plus,
                    onChanged: gate.setAutoIncognitoFor18Plus,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.screenshot_outlined),
                    title: const Text('Screenshot Policy (FLAG_SECURE)',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    value: gate.flagSecureEnabled,
                    onChanged: gate.setFlagSecure,
                  ),
                ],
              ),
              ),
            ),
          ),
          (
            search: 'appearance themes 25 palette amoled color',
            widget: _hudCard(
              icon: Icons.palette_rounded,
              accent: widget.activePalette.primary,
              title: localeCtrl.resolve('settingsAppearance', l10n?.settingsAppearance ?? 'Appearance & Themes'),
              subtitle:
                  '${YoMiTsuPalette.values.length} palettes • ${widget.activePalette.label}${widget.amoledEnabled ? ' • AMOLED' : ''}',
              onTap: _openAppearanceSheet,
            ),
          ),
          (
            search: 'app language locale translation rtl arabic hindi spanish japanese auto device',
            widget: _hudCard(
              tileKey: const Key('settings_app_language_tile'),
              icon: Icons.language_rounded,
              accent: const Color(0xFF00E5FF),
              title: localeCtrl.resolve('settingsAppLanguage', l10n?.settingsAppLanguage ?? 'App Language'),
              subtitle: '${localeCtrl.currentLabel} • 16 bundled + auto-cache',
              onTap: () => AppLanguageSheet.show(context),
            ),
          ),
          (
            search: 'ambient background fx animations 18 snow sakura nebula aurora',
            widget: _hudCard(
              icon: Icons.auto_awesome_rounded,
              accent: const Color(0xFF00E5FF),
              title: '18 Ambient FX',
              subtitle: anim.enabled ? '${anim.preset.label} • ${anim.density.label}' : 'Off',
              onTap: _openAmbientSheet,
            ),
          ),
          (
            search: 'reader seamless scroll preload lookahead webtoon novel comic',
            widget: _hudCard(
              icon: Icons.auto_stories_rounded,
              accent: const Color(0xFF8B5CF6),
              title: 'Reader & Seamless Scroll',
              subtitle:
                  '${_seamlessScroll ? 'Auto-Next past 85%' : 'Single chapter'} • N+$_preloadPages lookahead',
              onTap: _openReaderSheet,
            ),
          ),
          (
            search: 'tts translation engine google glossary koharu mangatranslator voice',
            widget: _hudCard(
              icon: Icons.translate_rounded,
              accent: const Color(0xFF10B981),
              title: 'TTS & Translation Engines',
              subtitle: 'NovelTranslator • ComicTranslator • YoMiTsu-TTS ($_defaultTranslateLang)',
              onTap: _openTranslationSheet,
            ),
          ),
          (
            search: 'sources shields ad blocker brave network proxy doh easylist',
            widget: _hudCard(
              icon: Icons.shield_rounded,
              accent: const Color(0xFFF97316),
              title: 'Sources, Shields & 18+ Vault',
              subtitle:
                  '${ota.sourceCount} OTA sources • Backend: ${YoMiTsuBridge.instance.backendLabel}',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const ShieldsSettingsPage()),
              ),
            ),
          ),
          (
            search: 'downloads storage offline epub cbz mp4 queue manager',
            widget: _hudCard(
              icon: Icons.download_for_offline_rounded,
              accent: const Color(0xFF38BDF8),
              title: 'Downloads & Storage',
              subtitle:
                  '${dl.completedTasks.length} offline • ${dl.activeTasks.length} queued',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const OfflineDownloadsPage()),
              ),
            ),
          ),
          (
            search: 'trackers sync backup anilist mal kitsu shikimori comick mangabaka hardcover discord rpc',
            widget: _hudCard(
              icon: Icons.sync_lock_rounded,
              accent: const Color(0xFFE8C068),
              title: 'Trackers & Backup',
              subtitle: '7 OAuth/Token trackers, Device Sync & Discord RPC',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const TrackersSyncPage()),
              ),
            ),
          ),
          (
            search: 'community telegram forum chat releases support group invite',
            widget: _hudCard(
              tileKey: const Key('settings_telegram_community_tile'),
              icon: Icons.telegram_rounded,
              accent: const Color(0xFF2AABEE),
              title: localeCtrl.resolve('settingsCommunity', l10n?.settingsCommunity ?? 'YoMiTsu Community (Telegram)'),
              subtitle: 'Releases, Source Health, Support & Discussion',
              onTap: () => launchUrl(
                Uri.parse(GitHubConfig.telegramCommunityUrl),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ),
          (
            search: 'report bug broken source feature request feedback issue screenshot github',
            widget: _hudCard(
              tileKey: const Key('settings_report_issue_tile'),
              icon: Icons.bug_report_rounded,
              accent: const Color(0xFFF43F5E),
              title: localeCtrl.resolve('settingsReportIssue', l10n?.settingsReportIssue ?? 'Report Bug / Broken Source / Feature'),
              subtitle: 'Attach screenshot & file directly to GitHub Issues',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const GitHubFeedbackReporterPage(),
                ),
              ),
            ),
          ),
          (
            search: 'check for updates release github changelog download upgrade',
            widget: _hudCard(
              tileKey: const Key('settings_check_updates_tile'),
              icon: Icons.system_update_rounded,
              accent: const Color(0xFF10B981),
              title: localeCtrl.resolve('settingsCheckUpdates', l10n?.settingsCheckUpdates ?? 'Check for Updates'),
              subtitle: 'YoMiTsu v3.5.3 • In-app OTA updater & changelog',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const CheckForUpdatesPage(),
                ),
              ),
            ),
          ),
          (
            search: 'about version creator cms 7 tap ota bundle changelog',
            widget: _hudCard(
              tileKey: const Key('settings_about_version_tile'),
              icon: Icons.info_rounded,
              accent: const Color(0xFFFFB300),
              title: 'YoMiTsu (ヨミツ) v3.5.3',
              subtitle: 'OTA v${ota.bundleVersion} • ${ota.sourceCount} sources (${ota.liveCount} live)',
              trailing: IconButton(
                icon: const Icon(Icons.sync_rounded),
                tooltip: 'Refresh OTA Sources Bundle',
                onPressed: () async {
                  final ok = await OtaSourcesService.instance.refreshFromOta();
                  if (context.mounted) {
                    YoMiTsuToast.show(context, ok
                              ? 'OTA sources_bundle updated!'
                              : 'Using bundled sources_bundle.json.');
                  }
                },
              ),
              onTap: _handleAboutTap,
            ),
          ),
          (
            search: 'contact dmca support email yomitsu.app@gmail.com',
            widget: _hudCard(
              tileKey: const Key('settings_contact_dmca_tile'),
              icon: Icons.mail_outline_rounded,
              accent: const Color(0xFF94A3B8),
              title: 'Contact & DMCA / Support',
              subtitle: GitHubConfig.contactEmail,
              trailing: IconButton(
                icon: const Icon(Icons.copy_rounded, size: 18),
                onPressed: () async {
                  await Clipboard.setData(
                    const ClipboardData(text: GitHubConfig.contactEmail),
                  );
                  if (context.mounted) {
                    YoMiTsuToast.show(context, 'Copied ${GitHubConfig.contactEmail}');
                  }
                },
              ),
              onTap: () => launchUrl(
                Uri(
                  scheme: 'mailto',
                  path: GitHubConfig.contactEmail,
                  queryParameters: {'subject': 'YoMiTsu Support / DMCA Inquiry'},
                ),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ),
        ];

        final visible = cards.where((c) => matches(c.search)).toList();

        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            TextField(
              key: const Key('settings_live_search_field'),
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search Tactical Settings...',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(height: 12),
            ...visible.map((c) => c.widget),
          ],
        );
      },
    );
  }
}
