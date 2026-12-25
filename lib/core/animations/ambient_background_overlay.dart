import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 18 curated next-gen atmospheric ambient background presets inspired by
/// `tsParticles`, `particles_flutter`, `animated_background`, and `SpriteWidget`.
enum AmbientAnimationPreset {
  off('off', 'Off (Disabled)', Icons.block_rounded, Color(0xFF64748B)),
  fallingSnow('falling_snow', 'Falling Snow', Icons.ac_unit_rounded, Color(0xFFBAE6FD)),
  sakuraBlossoms('sakura_blossoms', 'Sakura Cherry Blossoms', Icons.local_florist_rounded, Color(0xFFF9A8D4)),
  cosmicNebulaStardust('cosmic_stardust', 'Cosmic Nebula & Stardust', Icons.auto_awesome_rounded, Color(0xFFC084FC)),
  spiritQiOrbs('spirit_qi_orbs', 'Spirit Qi Cultivation Orbs', Icons.blur_circular_rounded, Color(0xFF34D399)),
  goldenFireflies('golden_fireflies', 'Golden Forest Fireflies', Icons.flare_rounded, Color(0xFFFBBF24)),
  cyberpunkNeonRain('cyberpunk_neon_rain', 'Cyberpunk Neon Rain & Bokeh', Icons.grain_rounded, Color(0xFF22D3EE)),
  autumnMapleLeaves('autumn_maple_leaves', 'Autumn Maple Leaves', Icons.eco_rounded, Color(0xFFFB923C)),
  phoenixEmberSparks('phoenix_ember_sparks', 'Phoenix Ember Sparks', Icons.local_fire_department_rounded, Color(0xFFF97316)),
  auroraBorealisRibbons('aurora_borealis_waves', 'Aurora Borealis Ribbons', Icons.waves_rounded, Color(0xFF2DD4BF)),
  floatingSkyLanterns('floating_sky_lanterns', 'Floating Sky Lanterns', Icons.light_mode_rounded, Color(0xFFF59E0B)),
  arcaneCultivationRunes('arcane_void_runes', 'Arcane Cultivation Runes', Icons.auto_fix_high_rounded, Color(0xFFE8C068)),
  bioluminescentDeepSea('deep_sea_bubbles', 'Bioluminescent Deep Sea', Icons.bubble_chart_rounded, Color(0xFF38BDF8)),
  matrixDigitalCascade('matrix_digital_rain', 'Matrix Digital Cascade', Icons.code_rounded, Color(0xFF22C55E)),
  dandelionSunsetWisps('dandelion_wisps', 'Dandelion Sunset Wisps', Icons.air_rounded, Color(0xFFFDE68A)),
  lightningStormRain('lightning_storm_rain', 'Lightning Storm & Rain', Icons.thunderstorm_rounded, Color(0xFF93C5FD)),
  constellationNetwork('constellation_network', 'Constellation Network', Icons.hub_rounded, Color(0xFF67E8F9)),
  petalGoldBanquet('petal_gold_banquet', 'Petal & Gold Leaf Banquet', Icons.workspace_premium_rounded, Color(0xFFE8C068));

  const AmbientAnimationPreset(this.dbValue, this.label, this.icon, this.accent);
  final String dbValue;
  final String label;
  final IconData icon;
  final Color accent;

  static AmbientAnimationPreset fromDb(String? raw) => values.firstWhere(
        (p) => p.dbValue == raw,
        orElse: () => AmbientAnimationPreset.fallingSnow,
      );
}

enum AmbientDensity {
  low('low', 'Low', 22),
  medium('medium', 'Medium', 42),
  high('high', 'High', 66);

  const AmbientDensity(this.dbValue, this.label, this.particleCount);
  final String dbValue;
  final String label;
  final int particleCount;

  static AmbientDensity fromDb(String? raw) => values.firstWhere(
        (d) => d.dbValue == raw,
        orElse: () => AmbientDensity.medium,
      );
}

/// Persisted global controller for the 3-layer 60fps ambient animation engine.
class AmbientAnimationController extends ChangeNotifier {
  AmbientAnimationController._();
  static final AmbientAnimationController instance = AmbientAnimationController._();

  static const _kEnabled = 'ambient_anim_enabled_v1';
  static const _kPreset = 'ambient_anim_preset_v1';
  static const _kDensity = 'ambient_anim_density_v1';
  static const _kAutoPause = 'ambient_anim_autopause_v1';

  bool _enabled = false;
  AmbientAnimationPreset _preset = AmbientAnimationPreset.fallingSnow;
  AmbientDensity _density = AmbientDensity.medium;
  bool _autoPauseDuringMedia = true;
  bool _mediaPaused = false;
  bool _loaded = false;

  bool get enabled => _enabled;
  AmbientAnimationPreset get preset => _preset;
  AmbientDensity get density => _density;
  bool get autoPauseDuringMedia => _autoPauseDuringMedia;
  bool get isActivelyAnimating =>
      _enabled &&
      _preset != AmbientAnimationPreset.off &&
      !(_autoPauseDuringMedia && _mediaPaused);

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_kEnabled) ?? false;
      _preset = AmbientAnimationPreset.fromDb(prefs.getString(_kPreset));
      _density = AmbientDensity.fromDb(prefs.getString(_kDensity));
      _autoPauseDuringMedia = prefs.getBool(_kAutoPause) ?? true;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kEnabled, value);
    } catch (_) {}
  }

  Future<void> setPreset(AmbientAnimationPreset preset) async {
    _preset = preset;
    if (preset == AmbientAnimationPreset.off) {
      _enabled = false;
    } else if (!_enabled) {
      _enabled = true;
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kPreset, preset.dbValue);
      await prefs.setBool(_kEnabled, _enabled);
    } catch (_) {}
  }

  Future<void> setDensity(AmbientDensity density) async {
    _density = density;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kDensity, density.dbValue);
    } catch (_) {}
  }

  Future<void> setAutoPauseDuringMedia(bool value) async {
    _autoPauseDuringMedia = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kAutoPause, value);
    } catch (_) {}
  }

  void setMediaPlaybackActive(bool active) {
    if (_mediaPaused == active) return;
    _mediaPaused = active;
    notifyListeners();
  }
}

/// Interactive live visual preview card rendered inside Settings.
class AmbientAnimationPreviewCard extends StatelessWidget {
  const AmbientAnimationPreviewCard({
    super.key,
    required this.preset,
    required this.density,
  });

  final AmbientAnimationPreset preset;
  final AmbientDensity density;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 112,
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF070A14),
            Color.lerp(const Color(0xFF0A0F1F), preset.accent, 0.16)!,
          ],
        ),
        border: Border.all(color: preset.accent.withValues(alpha: 0.45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: AmbientBackgroundOverlay(
        overridePreset: preset,
        overrideDensity: density,
        fixedPhase: 0.35,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.42),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: preset.accent.withValues(alpha: 0.5)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(preset.icon, size: 16, color: preset.accent),
                const SizedBox(width: 6),
                Text(
                  'Live Preview • ${preset.label}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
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

/// Non-intrusive 3-layer parallax 60fps ambient particle overlay with optional
/// gentle pointer ripple/wind-gust deflection and zero input interception.
class AmbientBackgroundOverlay extends StatefulWidget {
  const AmbientBackgroundOverlay({
    super.key,
    required this.child,
    this.overridePreset,
    this.overrideDensity,
    this.fixedPhase,
  });

  final Widget child;
  final AmbientAnimationPreset? overridePreset;
  final AmbientDensity? overrideDensity;
  final double? fixedPhase;

  @override
  State<AmbientBackgroundOverlay> createState() =>
      _AmbientBackgroundOverlayState();
}

class _AmbientBackgroundOverlayState extends State<AmbientBackgroundOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Offset? _pointerPos;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 24),
    );
    if (widget.fixedPhase == null) {
      _ctrl.repeat();
    }
    AmbientAnimationController.instance.ensureLoaded();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AmbientAnimationController.instance,
      builder: (context, _) {
        final c = AmbientAnimationController.instance;
        final preset = widget.overridePreset ??
            (c.isActivelyAnimating ? c.preset : AmbientAnimationPreset.off);
        final density = widget.overrideDensity ?? c.density;

        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (e) => _pointerPos = e.localPosition,
          onPointerHover: (e) => _pointerPos = e.localPosition,
          onPointerMove: (e) => _pointerPos = e.localPosition,
          child: Stack(
            children: [
              widget.child,
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 450),
                    child: preset == AmbientAnimationPreset.off
                        ? const SizedBox.shrink(key: ValueKey('ambient_off'))
                        : RepaintBoundary(
                            key: ValueKey(preset.dbValue),
                            child: AnimatedBuilder(
                              animation: _ctrl,
                              builder: (_, _) => CustomPaint(
                                size: Size.infinite,
                                painter: _AtmosphericPainter(
                                  preset: preset,
                                  count: density.particleCount,
                                  phase: widget.fixedPhase ?? _ctrl.value,
                                  pointer: _pointerPos,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AtmosphericPainter extends CustomPainter {
  _AtmosphericPainter({
    required this.preset,
    required this.count,
    required this.phase,
    this.pointer,
  });

  final AmbientAnimationPreset preset;
  final int count;
  final double phase;
  final Offset? pointer;

  static const _runes = ['道', '天', '灵', '剑', '星', '神', '玄', '元'];
  static const _matrixGlyphs = ['ヨ', 'ミ', 'ツ', '0', '1', 'A', 'F', '7', '9', 'カ'];

  static double _hash(int seed) {
    final s = math.sin(seed * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  Offset _applyPointerGust(Offset pos) {
    final p = pointer;
    if (p == null) return pos;
    final dx = pos.dx - p.dx;
    final dy = pos.dy - p.dy;
    final d2 = dx * dx + dy * dy;
    if (d2 > 14400 || d2 < 1) return pos;
    final dist = math.sqrt(d2);
    final force = (1.0 - dist / 120.0) * 18.0;
    return Offset(pos.dx + (dx / dist) * force, pos.dy + (dy / dist) * force);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    // 1. Atmospheric backdrop layers (nebula wisps, aurora ribbons, sunset glow, lightning flash)
    if (preset == AmbientAnimationPreset.auroraBorealisRibbons) {
      _paintAurora(canvas, size);
      return;
    }
    if (preset == AmbientAnimationPreset.cosmicNebulaStardust) {
      _paintNebulaBackdrop(canvas, size);
    } else if (preset == AmbientAnimationPreset.dandelionSunsetWisps) {
      _paintSunsetGlow(canvas, size);
    } else if (preset == AmbientAnimationPreset.lightningStormRain) {
      final flash = math.sin(phase * math.pi * 16);
      if (flash > 0.94) {
        canvas.drawRect(
          Offset.zero & size,
          Paint()..color = const Color(0x28DBEAFE),
        );
      }
    } else if (preset == AmbientAnimationPreset.cyberpunkNeonRain) {
      _paintBokehLights(canvas, size, const [Color(0x2222D3EE), Color(0x1CF43F5E), Color(0x1AA855F7)]);
    } else if (preset == AmbientAnimationPreset.arcaneCultivationRunes) {
      _paintArcaneRings(canvas, size);
    }

    // 2. Constellation dynamic nodes + connecting lines
    if (preset == AmbientAnimationPreset.constellationNetwork) {
      _paintConstellation(canvas, size);
      return;
    }

    // 3. Matrix digital cascade columns
    if (preset == AmbientAnimationPreset.matrixDigitalCascade) {
      _paintMatrixCascade(canvas, size);
      return;
    }

    // 4. 3-Layer Depth Parallax Particles (far=0, mid=1, near=2)
    final paint = Paint()..isAntiAlias = true;
    final glowPaint = Paint()
      ..isAntiAlias = true
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);

    for (var i = 0; i < count; i++) {
      final layer = i % 3; // 0=far, 1=mid, 2=near
      final depthScale = layer == 0 ? 0.55 : (layer == 1 ? 0.88 : 1.28);
      final depthSpeed = layer == 0 ? 0.45 : (layer == 1 ? 0.82 : 1.25);
      final depthAlpha = layer == 0 ? 0.34 : (layer == 1 ? 0.62 : 0.88);

      final rx = _hash(i * 5 + 1);
      final ry = _hash(i * 5 + 2);
      final rs = _hash(i * 5 + 3);
      final rotSeed = _hash(i * 5 + 4) * math.pi * 2;
      final speed = (0.55 + rs * 1.15) * depthSpeed;
      final t = (ry + phase * speed) % 1.0;

      final double rawX;
      final double rawY;
      switch (preset) {
        case AmbientAnimationPreset.spiritQiOrbs:
        case AmbientAnimationPreset.phoenixEmberSparks:
        case AmbientAnimationPreset.floatingSkyLanterns:
        case AmbientAnimationPreset.bioluminescentDeepSea:
          rawX = (rx + math.sin(phase * 6.28 * speed + i) * 0.032) * size.width;
          rawY = (1.0 - t) * size.height;
        case AmbientAnimationPreset.cyberpunkNeonRain:
        case AmbientAnimationPreset.lightningStormRain:
          rawX = ((rx + phase * speed * 0.22) % 1.0) * size.width;
          rawY = t * size.height;
        case AmbientAnimationPreset.goldenFireflies:
          rawX = (rx + math.sin(phase * 9.0 + i * 1.3) * 0.06) * size.width;
          rawY = (ry + math.cos(phase * 7.5 + i * 0.9) * 0.06) * size.height;
        default:
          rawX = (rx + math.sin(phase * 6.28 + i * 0.7) * 0.035) * size.width;
          rawY = t * size.height;
      }

      final pos = _applyPointerGust(Offset(rawX, rawY));
      final r = (2.0 + rs * 3.8) * depthScale;

      switch (preset) {
        case AmbientAnimationPreset.fallingSnow:
          if (layer == 2) {
            glowPaint.color = const Color(0x55E0F2FE);
            canvas.drawCircle(pos, r * 1.4, glowPaint);
          }
          paint.color = Colors.white.withValues(alpha: depthAlpha * (0.65 + rs * 0.35));
          canvas.drawCircle(pos, r, paint);
          if (layer == 2 && i % 2 == 0) {
            final sp = Paint()
              ..color = Colors.white.withValues(alpha: depthAlpha * 0.85)
              ..strokeWidth = 1.0;
            canvas.drawLine(Offset(pos.dx - r * 1.4, pos.dy), Offset(pos.dx + r * 1.4, pos.dy), sp);
            canvas.drawLine(Offset(pos.dx, pos.dy - r * 1.4), Offset(pos.dx, pos.dy + r * 1.4), sp);
          }
        case AmbientAnimationPreset.sakuraBlossoms:
          canvas.save();
          canvas.translate(pos.dx, pos.dy);
          final skew = math.sin(phase * 10 + rotSeed) * 0.45;
          canvas.rotate(phase * 5.0 + rotSeed);
          canvas.transform(Matrix4.skewX(skew).storage);
          paint.color = (i.isEven ? const Color(0xFFFBCFE8) : const Color(0xFFF472B6))
              .withValues(alpha: depthAlpha * 0.9);
          final petal = Path()
            ..moveTo(0, -r * 1.6)
            ..quadraticBezierTo(r * 1.8, -r * 0.4, 0, r * 1.8)
            ..quadraticBezierTo(-r * 1.8, -r * 0.4, 0, -r * 1.6);
          canvas.drawPath(petal, paint);
          canvas.restore();
        case AmbientAnimationPreset.cosmicNebulaStardust:
          final tw = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(phase * 22 + i * 1.7));
          final c = i % 3 == 0
              ? const Color(0xFFFFE29A)
              : (i.isEven ? const Color(0xFF9CE8FF) : const Color(0xFFD8B4FE));
          glowPaint.color = c.withValues(alpha: tw * depthAlpha * 0.5);
          canvas.drawCircle(pos, r * 1.6, glowPaint);
          paint.color = c.withValues(alpha: tw * depthAlpha);
          canvas.drawCircle(pos, r * 0.75, paint);
        case AmbientAnimationPreset.spiritQiOrbs:
          final c = i.isEven ? const Color(0xFF34D399) : const Color(0xFF22D3EE);
          glowPaint.color = c.withValues(alpha: depthAlpha * 0.55);
          canvas.drawCircle(pos, r * 2.1, glowPaint);
          paint.color = c.withValues(alpha: depthAlpha * 0.8);
          canvas.drawCircle(pos, r * 0.95, paint);
          // Rising aura tail
          paint.color = c.withValues(alpha: depthAlpha * 0.28);
          canvas.drawRect(Rect.fromLTWH(pos.dx - r * 0.35, pos.dy, r * 0.7, r * 4.5), paint);
        case AmbientAnimationPreset.goldenFireflies:
          final pulse = 0.28 + 0.72 * (0.5 + 0.5 * math.sin(phase * 18 + i * 1.2));
          glowPaint.color = const Color(0xFFFBBF24).withValues(alpha: pulse * depthAlpha * 0.65);
          canvas.drawCircle(pos, r * 2.4, glowPaint);
          paint.color = const Color(0xFFFEF08A).withValues(alpha: pulse * depthAlpha);
          canvas.drawCircle(pos, r * 0.85, paint);
        case AmbientAnimationPreset.cyberpunkNeonRain:
        case AmbientAnimationPreset.lightningStormRain:
          final isCyber = preset == AmbientAnimationPreset.cyberpunkNeonRain;
          final c = isCyber
              ? (i.isEven ? const Color(0xFF22D3EE) : const Color(0xFFF43F5E))
              : const Color(0xFFBFDBFE);
          final len = (14 + rs * 22) * depthScale;
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0 + layer * 0.45
            ..color = c.withValues(alpha: depthAlpha * 0.65);
          canvas.drawLine(pos, Offset(pos.dx + 4 * depthScale, pos.dy + len), paint);
          paint.style = PaintingStyle.fill;
        case AmbientAnimationPreset.autumnMapleLeaves:
          canvas.save();
          canvas.translate(pos.dx, pos.dy);
          canvas.rotate(phase * 4.5 + rotSeed);
          canvas.transform(Matrix4.skewY(math.sin(phase * 8 + i) * 0.35).storage);
          paint.color = const [Color(0xFFEA580C), Color(0xFFDC2626), Color(0xFFF59E0B)][i % 3]
              .withValues(alpha: depthAlpha * 0.9);
          final leaf = Path()
            ..moveTo(0, -r * 1.9)
            ..lineTo(r * 1.6, -r * 0.3)
            ..lineTo(r * 0.6, r * 1.5)
            ..lineTo(0, r * 0.8)
            ..lineTo(-r * 0.6, r * 1.5)
            ..lineTo(-r * 1.6, -r * 0.3)
            ..close();
          canvas.drawPath(leaf, paint);
          canvas.restore();
        case AmbientAnimationPreset.phoenixEmberSparks:
          final c = i.isEven ? const Color(0xFFFB923C) : const Color(0xFFFDE047);
          glowPaint.color = c.withValues(alpha: depthAlpha * 0.55);
          canvas.drawCircle(pos, r * 1.7, glowPaint);
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.65
            ..color = c.withValues(alpha: depthAlpha * 0.9);
          canvas.drawLine(pos, Offset(pos.dx - 2, pos.dy + r * 3.8), paint);
          paint.style = PaintingStyle.fill;
        case AmbientAnimationPreset.floatingSkyLanterns:
          final flicker = 0.72 + 0.28 * math.sin(phase * 20 + i);
          glowPaint.color = const Color(0xFFF59E0B).withValues(alpha: 0.35 * flicker * depthAlpha);
          canvas.drawCircle(pos, r * 2.6, glowPaint);
          paint.color = const Color(0xFFFBBF24).withValues(alpha: depthAlpha * flicker);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: pos, width: r * 2.0, height: r * 2.6),
              const Radius.circular(3),
            ),
            paint,
          );
        case AmbientAnimationPreset.arcaneCultivationRunes:
          final glyph = _runes[i % _runes.length];
          final tp = TextPainter(
            text: TextSpan(
              text: glyph,
              style: TextStyle(
                color: const Color(0xFFE8C068).withValues(alpha: depthAlpha * 0.65),
                fontSize: (10 + rs * 10) * depthScale,
                fontWeight: FontWeight.w700,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, pos);
        case AmbientAnimationPreset.bioluminescentDeepSea:
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0xFF67E8F9).withValues(alpha: depthAlpha * 0.75);
          canvas.drawCircle(pos, r * 1.5, paint);
          paint.style = PaintingStyle.fill;
          paint.color = Colors.white.withValues(alpha: depthAlpha * 0.45);
          canvas.drawCircle(Offset(pos.dx - r * 0.4, pos.dy - r * 0.4), r * 0.32, paint);
        case AmbientAnimationPreset.dandelionSunsetWisps:
          paint.color = const Color(0xFFFFFBEB).withValues(alpha: depthAlpha * 0.85);
          canvas.drawCircle(pos, r * 0.65, paint);
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = const Color(0xFFFDE68A).withValues(alpha: depthAlpha * 0.55);
          for (var sp = 0; sp < 4; sp++) {
            final ang = sp * 0.78 + rotSeed;
            canvas.drawLine(pos, Offset(pos.dx + math.cos(ang) * r * 2.0, pos.dy + math.sin(ang) * r * 2.0), paint);
          }
          paint.style = PaintingStyle.fill;
        case AmbientAnimationPreset.petalGoldBanquet:
          canvas.save();
          canvas.translate(pos.dx, pos.dy);
          canvas.rotate(phase * 6.0 + rotSeed);
          canvas.transform(Matrix4.skewX(math.sin(phase * 9 + i) * 0.45).storage);
          final isGold = i % 3 != 0;
          paint.color = (isGold ? const Color(0xFFE8C068) : const Color(0xFFBE123C))
              .withValues(alpha: depthAlpha * 0.88);
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: r * 2.1, height: r * 1.25), paint);
          canvas.restore();
        default:
          break;
      }
    }

    // Shooting star streak for Cosmic Nebula preset
    if (preset == AmbientAnimationPreset.cosmicNebulaStardust) {
      final st = (phase * 3.0) % 1.0;
      if (st < 0.25) {
        final sx = size.width * (0.15 + st * 2.4);
        final sy = size.height * (0.08 + st * 1.1);
        canvas.drawLine(
          Offset(sx - 68, sy - 30),
          Offset(sx, sy),
          Paint()
            ..strokeWidth = 2.0
            ..shader = const LinearGradient(
              colors: [Colors.transparent, Color(0xEEFFFFFF)],
            ).createShader(Rect.fromPoints(Offset(sx - 68, sy - 30), Offset(sx, sy))),
        );
      }
    }
  }

  void _paintAurora(Canvas canvas, Size size) {
    final colors = [
      const Color(0x3810B981),
      const Color(0x3022D3EE),
      const Color(0x288B5CF6),
    ];
    for (var band = 0; band < 3; band++) {
      final path = Path();
      final baseY = size.height * (0.16 + band * 0.11);
      path.moveTo(0, baseY);
      for (double x = 0; x <= size.width; x += 36) {
        final y = baseY +
            math.sin((x / size.width) * math.pi * 2.4 + phase * math.pi * 2 + band * 1.1) * 32;
        path.lineTo(x, y);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 38
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18)
          ..color = colors[band],
      );
    }
  }

  void _paintNebulaBackdrop(Canvas canvas, Size size) {
    final centers = [
      (Offset(size.width * 0.25, size.height * 0.30), const Color(0x1E8B5CF6)),
      (Offset(size.width * 0.78, size.height * 0.62), const Color(0x1A22D3EE)),
    ];
    for (final (center, color) in centers) {
      canvas.drawCircle(
        center,
        math.min(size.width, size.height) * 0.38,
        Paint()
          ..color = color
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 42),
      );
    }
  }

  void _paintSunsetGlow(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0x1FF59E0B), Color(0x26FB7185)],
        ).createShader(Offset.zero & size),
    );
  }

  void _paintBokehLights(Canvas canvas, Size size, List<Color> palette) {
    final p = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
    for (var i = 0; i < 8; i++) {
      final bx = _hash(i * 11 + 3) * size.width;
      final by = _hash(i * 11 + 7) * size.height;
      p.color = palette[i % palette.length];
      canvas.drawCircle(Offset(bx, by), 22 + _hash(i * 11 + 9) * 32, p);
    }
  }

  void _paintArcaneRings(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final base = math.min(size.width, size.height) * 0.32;
    for (var i = 0; i < 2; i++) {
      canvas.drawCircle(
        center,
        base + i * 44,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0x22E8C068),
      );
    }
  }

  void _paintConstellation(Canvas canvas, Size size) {
    final nodeCount = (count * 0.65).round().clamp(14, 38);
    final pts = <Offset>[];
    for (var i = 0; i < nodeCount; i++) {
      final rx = _hash(i * 7 + 1);
      final ry = _hash(i * 7 + 2);
      final x = (rx + math.sin(phase * 6.28 + i * 0.9) * 0.045) * size.width;
      final y = (ry + math.cos(phase * 6.28 + i * 1.1) * 0.045) * size.height;
      pts.add(_applyPointerGust(Offset(x, y)));
    }
    const maxDist = 115.0;
    final linePaint = Paint()..strokeWidth = 1.0;
    for (var i = 0; i < pts.length; i++) {
      for (var j = i + 1; j < pts.length; j++) {
        final d = (pts[i] - pts[j]).distance;
        if (d < maxDist) {
          final alpha = (1.0 - d / maxDist) * 0.36;
          linePaint.color = const Color(0xFF67E8F9).withValues(alpha: alpha);
          canvas.drawLine(pts[i], pts[j], linePaint);
        }
      }
    }
    final dotPaint = Paint()..color = const Color(0xFFBAE6FD);
    final glow = Paint()
      ..color = const Color(0x6622D3EE)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    for (final pt in pts) {
      canvas.drawCircle(pt, 5.2, glow);
      canvas.drawCircle(pt, 2.3, dotPaint);
    }
  }

  void _paintMatrixCascade(Canvas canvas, Size size) {
    final cols = (count * 0.55).round().clamp(12, 34);
    final colW = size.width / cols;
    for (var c = 0; c < cols; c++) {
      final speed = 0.6 + _hash(c * 13) * 1.4;
      final headY = ((_hash(c * 17) + phase * speed) % 1.0) * size.height;
      for (var step = 0; step < 6; step++) {
        final y = headY - step * 15;
        if (y < -20 || y > size.height + 20) continue;
        final glyph = _matrixGlyphs[(c + step + (phase * 12).round()) % _matrixGlyphs.length];
        final isHead = step == 0;
        final tp = TextPainter(
          text: TextSpan(
            text: glyph,
            style: TextStyle(
              color: isHead
                  ? const Color(0xFFD1FAE5)
                  : const Color(0xFF22C55E).withValues(alpha: (0.72 - step * 0.11).clamp(0.1, 0.72)),
              fontSize: 12,
              fontFamily: 'monospace',
              fontWeight: isHead ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(c * colW + 4, y));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AtmosphericPainter oldDelegate) =>
      oldDelegate.preset != preset ||
      oldDelegate.count != count ||
      oldDelegate.phase != phase ||
      oldDelegate.pointer != pointer;
}
