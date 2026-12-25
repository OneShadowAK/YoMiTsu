import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'media_world_kind.dart';
import 'startup_preferences.dart';

/// Game-HUD inspired "What's New in v3.0.0" release update showcase dialog
/// modeled on `yomitsu_v3_banner.jpg`.
class WhatsNewUpdateDialog extends StatefulWidget {
  const WhatsNewUpdateDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (_) => const WhatsNewUpdateDialog(),
    );
  }

  @override
  State<WhatsNewUpdateDialog> createState() => _WhatsNewUpdateDialogState();
}

class _WhatsNewUpdateDialogState extends State<WhatsNewUpdateDialog>
    with SingleTickerProviderStateMixin {
  static const Color _gold = Color(0xFFE8C068);
  static const Color _goldBright = Color(0xFFFFE29A);
  static const Color _cyan = Color(0xFF22D3EE);
  static const Color _violet = Color(0xFF8B5CF6);

  late final AnimationController _vortexCtrl;
  bool _dontShowAgain = false;

  static const List<({IconData icon, String title, String desc, Color color})>
      _features = [
    (
      icon: Icons.bolt_rounded,
      title: '100% RUST CORE ENGINE',
      desc: 'Native Speed • TLS Anti-Bot • Multi-threaded parsing',
      color: Color(0xFF38BDF8),
    ),
    (
      icon: Icons.shield_rounded,
      title: 'BRAVE SHIELDS',
      desc: 'Adblock Rust • Pop-up Demolisher • Tracker Block',
      color: Color(0xFFF97316),
    ),
    (
      icon: Icons.translate_rounded,
      title: 'LIVE TRANSLATOR',
      desc: 'Google Translate • Koharu/MangaTranslator Comic OCR',
      color: Color(0xFF22D3EE),
    ),
    (
      icon: Icons.hub_rounded,
      title: '7 ISOLATED WORLDS',
      desc: '6 Media Worlds + YoMiTsu Tracker • 25 Themes • 18 Ambient FX',
      color: Color(0xFFA78BFA),
    ),
    (
      icon: Icons.draw_rounded,
      title: 'CREATOR CMS',
      desc: 'Publish Novels, Comics, Episodes directly',
      color: Color(0xFFE8C068),
    ),
    (
      icon: Icons.sync_rounded,
      title: '7 TRACKERS SYNC',
      desc: 'AniList • MAL • Kitsu • Shikimori • ComicK • MangaBaka • Hardcover',
      color: Color(0xFF34D399),
    ),
    (
      icon: Icons.forum_rounded,
      title: 'COMMUNITY HUB',
      desc: 'Chatting Guild • Custom Profiles & Groups',
      color: Color(0xFF818CF8),
    ),
    (
      icon: Icons.menu_book_rounded,
      title: 'WIKI ARCHIVE',
      desc: 'Fandom & MediaWiki browser inside app',
      color: Color(0xFFFBBF24),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _vortexCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();
  }

  @override
  void dispose() {
    _vortexCtrl.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    await StartupPreferences.markWhatsNewSeen(
      suppressMinorSeries: _dontShowAgain,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: const Key('whats_new_v3_dialog'),
      insetPadding: const EdgeInsets.all(14),
      backgroundColor: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 960, maxHeight: 740),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: const Color(0xFF0A0D18),
          border: Border.all(color: _gold.withValues(alpha: 0.72), width: 1.8),
          boxShadow: [
            BoxShadow(
              color: _cyan.withValues(alpha: 0.22),
              blurRadius: 30,
              spreadRadius: 1,
            ),
            BoxShadow(
              color: _violet.withValues(alpha: 0.20),
              blurRadius: 42,
              spreadRadius: 2,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            children: [
              Positioned.fill(
                child: Opacity(
                  opacity: 0.20,
                  child: Image.asset(
                    'assets/images/yomitsu_v3_banner.jpg',
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        const Color(0xD9070A13),
                        const Color(0xCC0A0D1A),
                        const Color(0xF0070912),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    _buildHudHeader(),
                    const SizedBox(height: 12),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            _buildVortexWithEmblems(),
                            const SizedBox(height: 14),
                            _buildFeatureGrid(),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildFooter(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHudHeader() {
    return Column(
      children: [
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            colors: [_goldBright, _gold, Color(0xFFC58A2B)],
          ).createShader(bounds),
          child: const Text(
            'YoMiTsu v3.0.0',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
            ),
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'THE ULTIMATE UNIFIED MEDIA ADVENTURE',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _goldBright,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '7 WORLDS • YOMITSU TRACKER • 25 THEMES • 18 AMBIENT ANIMATIONS',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _cyan.withValues(alpha: 0.90),
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _buildVortexWithEmblems() {
    final left = MediaWorldKind.values.sublist(0, 3);
    final right = MediaWorldKind.values.sublist(3, 6);
    Widget badge(MediaWorldKind w) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: w.accent.withValues(alpha: 0.18),
                border: Border.all(color: w.accent.withValues(alpha: 0.7)),
              ),
              child: Icon(w.icon, size: 17, color: w.accent),
            ),
            const SizedBox(height: 2),
            Text(
              w.shortLabel,
              style: const TextStyle(color: Colors.white70, fontSize: 9),
            ),
          ],
        );

    return SizedBox(
      height: 112,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Wrap(
            spacing: 10,
            children: left.map(badge).toList(),
          ),
          const SizedBox(width: 16),
          AnimatedBuilder(
            animation: _vortexCtrl,
            builder: (_, _) => CustomPaint(
              size: const Size(96, 96),
              painter: _VortexPortalPainter(phase: _vortexCtrl.value),
            ),
          ),
          const SizedBox(width: 16),
          Wrap(
            spacing: 10,
            children: right.map(badge).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 680 ? 4 : 2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _features.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            childAspectRatio: cols == 4 ? 1.48 : 1.55,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemBuilder: (_, idx) {
            final f = _features[idx];
            return Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: const Color(0xE0111626),
                border: Border.all(
                  color: f.color.withValues(alpha: 0.55),
                  width: 1.2,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(f.icon, color: f.color, size: 22),
                  const SizedBox(height: 5),
                  Text(
                    f.title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    f.desc,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 9.5,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildFooter() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: const Color(0xFF141B2E),
            border: Border.all(color: _gold.withValues(alpha: 0.45)),
          ),
          child: const Text(
            'NOW LIVE ON ALL PLATFORMS: ANDROID • LINUX • WINDOWS • MACOS • IOS',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _goldBright,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 8,
          children: [
            InkWell(
              onTap: () => setState(() => _dontShowAgain = !_dontShowAgain),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    value: _dontShowAgain,
                    onChanged: (v) => setState(() => _dontShowAgain = v ?? false),
                    visualDensity: VisualDensity.compact,
                  ),
                  const Text(
                    "Don't show again for v3.0.x",
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            AnimatedBuilder(
              animation: _vortexCtrl,
              builder: (_, child) => DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Color.lerp(
                        _cyan,
                        _gold,
                        0.5 + 0.5 * math.sin(_vortexCtrl.value * math.pi * 2),
                      )!
                          .withValues(alpha: 0.42),
                      blurRadius: 16,
                    ),
                  ],
                ),
                child: child,
              ),
              child: FilledButton.icon(
                key: const Key('whats_new_continue_button'),
                onPressed: _continue,
                icon: const Icon(Icons.explore_rounded, size: 18),
                label: const Text('CONTINUE TO PORTAL'),
                style: FilledButton.styleFrom(
                  backgroundColor: _gold,
                  foregroundColor: const Color(0xFF1A1205),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 12,
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _VortexPortalPainter extends CustomPainter {
  _VortexPortalPainter({required this.phase});
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) / 2;

    canvas.drawCircle(
      center,
      r * 0.92,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF0A0620), Color(0xFF4C1D95), Color(0xFF22D3EE)],
          stops: [0.25, 0.72, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: r * 0.92)),
    );

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..shader = SweepGradient(
        transform: GradientRotation(phase * math.pi * 2),
        colors: const [
          Color(0xFF22D3EE),
          Color(0xFFE8C068),
          Color(0xFF8B5CF6),
          Color(0xFF22D3EE),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: r * 0.96));
    canvas.drawCircle(center, r * 0.96, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _VortexPortalPainter oldDelegate) =>
      oldDelegate.phase != phase;
}
