import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'media_world_kind.dart';
import 'startup_preferences.dart';

/// Fantasy-RPG themed first-install onboarding screen matching the cosmic
/// gold-framed 6-world tarot portal mockup (`yomitsu_onboarding_banner.jpg`).
class FirstInstallOnboardingScreen extends StatefulWidget {
  const FirstInstallOnboardingScreen({
    super.key,
    required this.onComplete,
  });

  /// Called once setup finishes. `selectedWorld` is null when defaulting to YoMiTsu Home.
  final ValueChanged<MediaWorldKind?> onComplete;

  @override
  State<FirstInstallOnboardingScreen> createState() =>
      _FirstInstallOnboardingScreenState();
}

class _FirstInstallOnboardingScreenState
    extends State<FirstInstallOnboardingScreen>
    with TickerProviderStateMixin {
  static const Color _gold = Color(0xFFE8C068);
  static const Color _goldBright = Color(0xFFFFE29A);
  static const Color _goldDeep = Color(0xFF9C7228);
  static const Color _violet = Color(0xFF9353FF);
  static const Color _cosmosBg = Color(0xFF0A0B14);

  final _nicknameCtrl = TextEditingController(text: 'Shadow');
  late final AnimationController _cosmosCtrl;
  late final AnimationController _pulseCtrl;
  MediaWorldKind? _selectedWorld;
  bool _enableShields = true;
  bool _autoIncognito18 = true;
  bool _enableLiveTranslate = true;
  bool _enteringPortal = false;

  static const Map<MediaWorldKind, ({String subtitle, Color tint, double tilt})>
      _cardMeta = {
    MediaWorldKind.yomitsuOneNovel: (
      subtitle: 'Creator & Translated Originals',
      tint: Color(0xFFD99B26),
      tilt: -0.055,
    ),
    MediaWorldKind.novel: (
      subtitle: 'Web Novels & Live Translation',
      tint: Color(0xFFB58A4A),
      tilt: -0.032,
    ),
    MediaWorldKind.comic: (
      subtitle: 'Manga, Manhwa, Manhua',
      tint: Color(0xFF6B8DD6),
      tilt: -0.012,
    ),
    MediaWorldKind.anime: (
      subtitle: 'Japanese Animation',
      tint: Color(0xFF8B5CF6),
      tilt: 0.012,
    ),
    MediaWorldKind.donghua: (
      subtitle: 'Chinese Animation',
      tint: Color(0xFF10B981),
      tilt: 0.032,
    ),
    MediaWorldKind.drama: (
      subtitle: 'Asian Live-Action',
      tint: Color(0xFFC24150),
      tilt: 0.055,
    ),
    MediaWorldKind.yomitsuTracker: (
      subtitle: '7-Platform Sync & RPG Analytics',
      tint: Color(0xFF10B981),
      tilt: 0.0,
    ),
  };

  @override
  void initState() {
    super.initState();
    _cosmosCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _nicknameCtrl.dispose();
    _cosmosCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _enterPortal() async {
    if (_enteringPortal) return;
    setState(() => _enteringPortal = true);
    await StartupPreferences.completeFirstInstall(
      nickname: _nicknameCtrl.text,
      enableBraveShields: _enableShields,
      autoIncognito18Plus: _autoIncognito18,
      enableLiveTranslation: _enableLiveTranslate,
      startingWorldId: _selectedWorld?.id,
    );
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (mounted) {
      widget.onComplete(_selectedWorld);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _cosmosBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Subtle atmospheric cosmic backdrop blended from the official banner art.
          Opacity(
            opacity: 0.28,
            child: Image.asset(
              'assets/images/yomitsu_onboarding_banner.jpg',
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          // Dark cosmic vignette overlay for sharp foreground contrast.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 1.05,
                colors: [
                  _violet.withValues(alpha: 0.20),
                  const Color(0xCC0A0B14),
                  const Color(0xFA06070D),
                ],
              ),
            ),
          ),
          // Animated stardust & portal rings.
          AnimatedBuilder(
            animation: _cosmosCtrl,
            builder: (_, _) => CustomPaint(
              painter: _CosmicPortalPainter(phase: _cosmosCtrl.value),
            ),
          ),
          // Ornate gold outer border with corner diamonds.
          SafeArea(
            child: Container(
              margin: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: _gold.withValues(alpha: 0.55),
                  width: 1.6,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _gold.withValues(alpha: 0.08),
                    blurRadius: 24,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 820;
                  return SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: wide ? 28 : 14,
                      vertical: wide ? 20 : 14,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - 40).clamp(0, 9999),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildHeader(),
                          const SizedBox(height: 18),
                          _buildWorldSelector(wide, constraints.maxWidth),
                          const SizedBox(height: 18),
                          _buildSetupSection(wide),
                          const SizedBox(height: 18),
                          _buildEnterButton(),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_goldBright, _gold, _goldDeep],
          ).createShader(bounds),
          child: const Text(
            'WELCOME TO YOMITSU v3.5.1',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.4,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF14111E).withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _gold.withValues(alpha: 0.5)),
          ),
          child: const Text(
            'THE PORTAL IS OPEN • START YOUR ADVENTURE',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _goldBright,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.6,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWorldSelector(bool wide, double maxWidth) {
    final cards = MediaWorldKind.values
        .where((w) => w != MediaWorldKind.yomitsuTracker)
        .map((world) {
      final meta = _cardMeta[world]!;
      final selected = _selectedWorld == world;
      return _StartingWorldTarotCard(
        world: world,
        subtitle: meta.subtitle,
        tint: meta.tint,
        tiltAngle: wide ? meta.tilt : 0.0,
        selected: selected,
        onTap: () => setState(() {
          _selectedWorld = selected ? null : world;
        }),
      );
    }).toList();

    if (wide) {
      return SizedBox(
        height: 215,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: cards
              .map(
                (c) => Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: c,
                  ),
                ),
              )
              .toList(),
        ),
      );
    }

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: maxWidth >= 520 ? 3 : 2,
      childAspectRatio: maxWidth >= 520 ? 0.85 : 0.95,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      children: cards,
    );
  }

  Widget _buildSetupSection(bool wide) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Container(
                height: 1,
                color: _gold.withValues(alpha: 0.45),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'CHOOSE YOUR STARTING WORLD',
                style: TextStyle(
                  color: _goldBright,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            Flexible(
              child: Container(
                height: 1,
                color: _gold.withValues(alpha: 0.45),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF141724).withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _gold.withValues(alpha: 0.65)),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0xFF2B2418),
                  child: Icon(Icons.person_rounded, size: 17, color: _gold),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Enter Nickname:',
                  style: TextStyle(
                    color: _goldBright,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('onboarding_nickname_field'),
                    controller: _nicknameCtrl,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Shadow',
                      hintStyle: TextStyle(color: Colors.white38),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            _GlowingTogglePill(
              key: const Key('onboarding_toggle_shields'),
              label: 'Enable Brave Shields (Adblock)',
              value: _enableShields,
              onChanged: (v) => setState(() => _enableShields = v),
            ),
            _GlowingTogglePill(
              key: const Key('onboarding_toggle_incognito'),
              label: 'Auto-Incognito for 18+',
              value: _autoIncognito18,
              onChanged: (v) => setState(() => _autoIncognito18 = v),
            ),
            _GlowingTogglePill(
              key: const Key('onboarding_toggle_translate'),
              label: 'Live Translation Engine',
              value: _enableLiveTranslate,
              onChanged: (v) => setState(() => _enableLiveTranslate = v),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEnterButton() {
    return AnimatedBuilder(
      animation: _pulseCtrl,
      builder: (_, child) {
        final glow = 0.25 + 0.35 * _pulseCtrl.value;
        return AnimatedScale(
          scale: _enteringPortal ? 1.08 : 1.0,
          duration: const Duration(milliseconds: 220),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: _gold.withValues(alpha: glow),
                  blurRadius: 22,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: child,
          ),
        );
      },
      child: InkWell(
        key: const Key('onboarding_enter_portal_button'),
        borderRadius: BorderRadius.circular(14),
        onTap: _enterPortal,
        child: Container(
          constraints: const BoxConstraints(minWidth: 260, maxWidth: 340),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFF3C669), Color(0xFFB57C22)],
            ),
            border: Border.all(color: _goldBright, width: 1.8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _enteringPortal ? 'OPENING PORTAL...' : 'ENTER THE PORTAL',
                style: const TextStyle(
                  color: Color(0xFF1A1205),
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
              Text(
                _selectedWorld == null
                    ? 'Start First-Time Setup • YoMiTsu Home'
                    : 'Start in ${_selectedWorld!.shortLabel}',
                style: const TextStyle(
                  color: Color(0xFF33230A),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StartingWorldTarotCard extends StatelessWidget {
  const _StartingWorldTarotCard({
    required this.world,
    required this.subtitle,
    required this.tint,
    required this.tiltAngle,
    required this.selected,
    required this.onTap,
  });

  final MediaWorldKind world;
  final String subtitle;
  final Color tint;
  final double tiltAngle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = selected ? const Color(0xFFFFE29A) : tint.withValues(alpha: 0.72);
    return Transform.rotate(
      angle: selected ? 0.0 : tiltAngle,
      child: AnimatedScale(
        scale: selected ? 1.05 : 1.0,
        duration: const Duration(milliseconds: 220),
        child: InkWell(
          key: Key('onboarding_world_${world.id}'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  tint.withValues(alpha: selected ? 0.42 : 0.25),
                  const Color(0xFF101321),
                ],
              ),
              border: Border.all(
                color: borderColor,
                width: selected ? 2.4 : 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: (selected ? const Color(0xFFFFE29A) : tint)
                      .withValues(alpha: selected ? 0.40 : 0.16),
                  blurRadius: selected ? 18 : 10,
                ),
              ],
            ),
            child: Stack(
              children: [
                if (selected)
                  const Positioned(
                    top: 0,
                    right: 0,
                    child: Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF4ADE80),
                      size: 18,
                    ),
                  ),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tint.withValues(alpha: 0.22),
                          border: Border.all(color: borderColor),
                        ),
                        child: Icon(world.icon, color: const Color(0xFFFFE29A), size: 24),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        world == MediaWorldKind.yomitsuOneNovel
                            ? 'YoMiTsu\nOne Novel'
                            : world.shortLabel,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 10,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GlowingTogglePill extends StatelessWidget {
  const _GlowingTogglePill({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = value;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: active
              ? const Color(0xFF12261C).withValues(alpha: 0.92)
              : const Color(0xFF171A26).withValues(alpha: 0.9),
          border: Border.all(
            color: active
                ? const Color(0xFF4ADE80).withValues(alpha: 0.85)
                : Colors.white24,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              active ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
              size: 16,
              color: active ? const Color(0xFF4ADE80) : Colors.white54,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : Colors.white60,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CosmicPortalPainter extends CustomPainter {
  _CosmicPortalPainter({required this.phase});
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.44);
    final base = math.min(size.width, size.height) * 0.30;
    for (var i = 0; i < 3; i++) {
      final r = base + i * 38;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = (i.isEven ? const Color(0xFFE8C068) : const Color(0xFF9353FF))
            .withValues(alpha: 0.16 - i * 0.03);
      canvas.drawCircle(center, r, paint);
    }

    // Subtle twinkling stardust dots.
    final starPaint = Paint();
    for (var i = 0; i < 24; i++) {
      final ang = (i * 0.91) + phase * math.pi * 2 * (i.isEven ? 0.08 : -0.06);
      final dist = base * (0.5 + (i % 5) * 0.32);
      final pos = Offset(
        center.dx + math.cos(ang) * dist,
        center.dy + math.sin(ang) * dist * 0.68,
      );
      final alpha = 0.25 + 0.55 * (0.5 + 0.5 * math.sin(phase * 12 + i));
      starPaint.color = (i % 3 == 0
              ? const Color(0xFFFFE29A)
              : const Color(0xFF9CE8FF))
          .withValues(alpha: alpha);
      canvas.drawCircle(pos, (i % 3 == 0) ? 2.2 : 1.4, starPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CosmicPortalPainter oldDelegate) =>
      oldDelegate.phase != phase;
}
