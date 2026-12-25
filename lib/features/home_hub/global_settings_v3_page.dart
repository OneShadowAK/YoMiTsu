import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/animations/ambient_background_overlay.dart';
import '../../core/bridge/yomitsu_bridge.dart';
import '../../core/config/github_config.dart';
import '../../core/security/security_gatekeeper.dart';
import '../../core/theme/yomitsu_themes.dart';
import '../creator_cms/creator_cms_dashboard.dart';
import '../home_hub/ota_sources_service.dart';
import '../trackers/trackers_sync_page.dart';
import '../video_player/shields_panel.dart';

/// Unified Global Settings screen with live Search bar and 7-tap hidden Admin unlock.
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

  @override
  void initState() {
    super.initState();
    OtaSourcesService.instance.ensureLoaded();
    SecurityGatekeeper.instance.ensureLoaded();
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

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    bool matches(String text) => q.isEmpty || text.toLowerCase().contains(q);

    return ListenableBuilder(
      listenable: SecurityGatekeeper.instance,
      builder: (context, _) {
        final gate = SecurityGatekeeper.instance;
        final ota = OtaSourcesService.instance;

        final entries = <({String search, Widget tile})>[
          // 1. Universal 18+ & Auto-Incognito
          (
            search: 'hide 18+ content adult nsfw master history search',
            tile: SwitchListTile(
              key: const Key('settings_hide_18_toggle'),
              secondary: const Icon(Icons.visibility_off_rounded),
              title: const Text('Hide 18+ Content'),
              subtitle: const Text(
                'Hides 18+ sources, search results & existing 18+ History entries',
              ),
              value: gate.hide18Content,
              onChanged: gate.setHide18Content,
            ),
          ),
          (
            search: 'auto incognito 18+ privacy history feed stats discord',
            tile: SwitchListTile(
              key: const Key('settings_auto_incognito_toggle'),
              secondary: const Icon(Icons.policy_rounded),
              title: const Text('Auto-Incognito for 18+'),
              subtitle: const Text(
                'Default ON — opens 18+ items without writing History, Stats or Discord RPC',
              ),
              value: gate.autoIncognitoFor18Plus,
              onChanged: gate.setAutoIncognitoFor18Plus,
            ),
          ),
          // 2. Appearance & Themes (25 curated palettes + 15 ambient animations)
          (
            search: 'appearance theme palette totoro dynamic expressive miku crimson fox mihon catppuccin dracula nord tokyo gruvbox solarized rose pine cyberpunk sakura jade xianxia abyssal amoled akatsuki lavender oceanic monokai sepia parchment',
            tile: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Appearance & Themes (${YoMiTsuPalette.values.length})',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: YoMiTsuPalette.values
                        .map(
                          (p) => ChoiceChip(
                            avatar: CircleAvatar(
                              radius: 8,
                              backgroundColor: p.primary,
                              child: Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: p.tint,
                                ),
                              ),
                            ),
                            label: Text(p.label, style: const TextStyle(fontSize: 11.5)),
                            selected: p == widget.activePalette,
                            selectedColor: p.primary.withValues(alpha: 0.28),
                            onSelected: (_) => widget.onPaletteChanged(p),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            ),
          ),
          (
            search: 'ambient background animation snow sakura stardust qi orbs fireflies rain maple ember aurora lantern runes bubbles matrix dandelion',
            tile: ListenableBuilder(
              listenable: AmbientAnimationController.instance,
              builder: (_, _) {
                final anim = AmbientAnimationController.instance;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        key: const Key('settings_ambient_master_toggle'),
                        contentPadding: EdgeInsets.zero,
                        secondary: const Icon(Icons.auto_awesome_rounded),
                        title: const Text('Ambient Background Animations'),
                        subtitle: Text('Active: ${anim.preset.label} • ${AmbientAnimationPreset.values.length} presets'),
                        value: anim.enabled,
                        onChanged: anim.setEnabled,
                      ),
                      AmbientAnimationPreviewCard(
                        preset: anim.preset,
                        density: anim.density,
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: AmbientAnimationPreset.values
                            .map(
                              (preset) => ChoiceChip(
                                avatar: Icon(preset.icon, size: 15),
                                label: Text(preset.label, style: const TextStyle(fontSize: 11)),
                                selected: anim.preset == preset,
                                onSelected: (_) => anim.setPreset(preset),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Text('Density: ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                          const SizedBox(width: 8),
                          SegmentedButton<AmbientDensity>(
                            segments: AmbientDensity.values
                                .map((d) => ButtonSegment(value: d, label: Text(d.label, style: const TextStyle(fontSize: 11))))
                                .toList(),
                            selected: {anim.density},
                            onSelectionChanged: (s) => anim.setDensity(s.first),
                          ),
                        ],
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Auto-Pause During Video Playback / Reading'),
                        value: anim.autoPauseDuringMedia,
                        onChanged: anim.setAutoPauseDuringMedia,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          (
            search: 'amoled pure black dark theme',
            tile: SwitchListTile(
              secondary: const Icon(Icons.contrast_rounded),
              title: const Text('AMOLED Pure Black'),
              value: widget.amoledEnabled,
              onChanged: widget.onAmoledChanged,
            ),
          ),
          // 3. Accounts, Trackers & Sync
          (
            search: 'accounts trackers sync anilist kitsu mal shikimori comick mangabaka hardcover discord rpc device key',
            tile: ListTile(
              leading: const Icon(Icons.sync_lock_rounded),
              title: const Text('Accounts, 7 Trackers & Device Sync'),
              subtitle: const Text(
                'AniList, Kitsu, MAL, Shikimori, ComicK, MangaBaka, Hardcover + Discord RPC',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const TrackersSyncPage()),
              ),
            ),
          ),
          // 4. Network, Proxy & Ad Blocker
          (
            search: 'shields ad blocker easylist proxy doh dns tls ssl filter lists',
            tile: ListTile(
              leading: const Icon(Icons.shield_rounded),
              title: const Text('Brave / Floorp Shields & Network'),
              subtitle: Text('Backend: ${YoMiTsuBridge.instance.backendLabel}'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const ShieldsSettingsPage()),
              ),
            ),
          ),
          // 5. Downloads & Storage Bar
          (
            search: 'downloads storage usage opds cache backup periodic restore',
            tile: const Card(
              margin: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Storage Usage & Backups',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: 8),
                    LinearProgressIndicator(value: 0.24),
                    SizedBox(height: 6),
                    Text(
                      'Comics • Novels • Videos • Ephemeral Pages Cache • OPDS • Periodic Backups',
                      style: TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // 6. Privacy & Security
          (
            search: 'protect app biometric pin lock flag_secure screenshot',
            tile: SwitchListTile(
              secondary: const Icon(Icons.screenshot_outlined),
              title: const Text('Screenshot Policy (FLAG_SECURE)'),
              value: gate.flagSecureEnabled,
              onChanged: gate.setFlagSecure,
            ),
          ),
          // 7. About & 7-Tap Hidden Admin Unlock
          (
            search: 'about version ota sources_bundle changelog manual',
            tile: ListTile(
              key: const Key('settings_about_version_tile'),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset(
                  'assets/app_icon.png',
                  width: 38,
                  height: 38,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(Icons.info_rounded),
                ),
              ),
              title: const Text('YoMiTsu (ヨミツ) v3.0.0'),
              subtitle: Text(
                'OTA Bundle v${ota.bundleVersion} • ${ota.sourceCount} sources '
                '(${ota.liveCount} live, ${ota.challengeCount} verify)',
              ),
              trailing: IconButton(
                icon: const Icon(Icons.sync_rounded),
                tooltip: 'Refresh OTA Sources Bundle',
                onPressed: () async {
                  final ok = await OtaSourcesService.instance.refreshFromOta();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'OTA sources_bundle updated!'
                              : 'Using bundled sources_bundle.json (offline or unreachable).',
                        ),
                      ),
                    );
                  }
                },
              ),
              onTap: _handleAboutTap,
            ),
          ),
          (
            search: 'contact dmca support email copyright takedown help yomitsu.app@gmail.com',
            tile: ListTile(
              key: const Key('settings_contact_dmca_tile'),
              leading: const Icon(Icons.mail_outline_rounded),
              title: const Text('Contact & DMCA / Support'),
              subtitle: const Text(GitHubConfig.contactEmail),
              trailing: IconButton(
                icon: const Icon(Icons.copy_rounded, size: 18),
                tooltip: 'Copy email address',
                onPressed: () async {
                  await Clipboard.setData(
                    const ClipboardData(text: GitHubConfig.contactEmail),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Copied ${GitHubConfig.contactEmail}'),
                      ),
                    );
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

        final filtered = entries.where((e) => matches(e.search)).toList();

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              child: TextField(
                key: const Key('settings_live_search_field'),
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search all settings...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (_, idx) => filtered[idx].tile,
              ),
            ),
          ],
        );
      },
    );
  }
}
