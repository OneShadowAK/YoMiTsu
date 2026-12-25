import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 15 selectable hardware-accelerated ambient background animation presets.
enum AmbientAnimationPreset {
  off('off', 'Off (Disabled)', Icons.block_rounded),
  fallingSnow('falling_snow', 'Falling Snow', Icons.ac_unit_rounded),
  sakuraBlossoms('sakura_blossoms', 'Sakura Cherry Blossoms', Icons.local_florist_rounded),
  cosmicStardust('cosmic_stardust', 'Cosmic Stardust', Icons.auto_awesome_rounded),
  spiritQiOrbs('spirit_qi_orbs', 'Spirit Qi Orbs', Icons.blur_circular_rounded),
  goldenFireflies('golden_fireflies', 'Golden Fireflies', Icons.flare_rounded),
  cyberpunkNeonRain('cyberpunk_neon_rain', 'Cyberpunk Neon Rain', Icons.grain_rounded),
  autumnMapleLeaves('autumn_maple_leaves', 'Autumn Maple Leaves', Icons.eco_rounded),
  phoenixEmberSparks('phoenix_ember_sparks', 'Phoenix Ember Sparks', Icons.local_fire_department_rounded),
  auroraBorealisWaves('aurora_borealis_waves', 'Aurora Borealis Waves', Icons.waves_rounded),
  floatingSkyLanterns('floating_sky_lanterns', 'Floating Sky Lanterns', Icons.light_mode_rounded),
  arcaneVoidRunes('arcane_void_runes', 'Arcane Void Runes', Icons.auto_fix_high_rounded),
  deepSeaBubbles('deep_sea_bubbles', 'Deep Sea Bubbles', Icons.bubble_chart_rounded),
  matrixDigitalRain('matrix_digital_rain', 'Matrix Digital Rain', Icons.code_rounded),
  dandelionWisps('dandelion_wisps', 'Dandelion Wisps', Icons.air_rounded);

  const AmbientAnimationPreset(this.dbValue, this.label, this.icon);
  final String dbValue;
  final String label;
  final IconData icon;

  static AmbientAnimationPreset fromDb(String? raw) => values.firstWhere(
        (p) => p.dbValue == raw,
        orElse: () => AmbientAnimationPreset.fallingSnow,
      );
}

enum AmbientDensity {
  low('low', 'Low', 24),
  medium('medium', 'Medium', 44),
  high('high', 'High', 68);

  const AmbientDensity(this.dbValue, this.label, this.particleCount);
  final String dbValue;
  final String label;
  final int particleCount;

  static AmbientDensity fromDb(String? raw) => values.firstWhere(
        (d) => d.dbValue == raw,
        orElse: () => AmbientDensity.medium,
      );
}

/// Persisted global controller for ambient background particles.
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

/// Non-intrusive 60fps `IgnorePointer` ambient particle overlay wrapping the app shell.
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

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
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
        final preset = widget.overridePreset ?? (c.isActivelyAnimating ? c.preset : AmbientAnimationPreset.off);
        final density = widget.overrideDensity ?? c.density;

        return Stack(
          children: [
            widget.child,
            if (preset != AmbientAnimationPreset.off)
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _ctrl,
                      builder: (_, _) => CustomPaint(
                        painter: _AmbientParticlePainter(
                          preset: preset,
                          count: density.particleCount,
                          phase: widget.fixedPhase ?? _ctrl.value,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AmbientParticlePainter extends CustomPainter {
  _AmbientParticlePainter({
    required this.preset,
    required this.count,
    required this.phase,
  });

  final AmbientAnimationPreset preset;
  final int count;
  final double phase;

  static double _hash(int seed) {
    final s = math.sin(seed * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = true;

    if (preset == AmbientAnimationPreset.auroraBorealisWaves) {
      for (var band = 0; band < 3; band++) {
        final path = Path();
        final baseY = size.height * (0.14 + band * 0.08);
        path.moveTo(0, baseY);
        for (double x = 0; x <= size.width; x += 40) {
          final y = baseY +
              math.sin((x / size.width) * math.pi * 2 + phase * math.pi * 2 + band) * 24;
          path.lineTo(x, y);
        }
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 28
          ..color = [
            const Color(0x2810B981),
            const Color(0x2422D3EE),
            const Color(0x208B5CF6),
          ][band];
        canvas.drawPath(path, paint);
      }
      return;
    }

    paint.style = PaintingStyle.fill;
    for (var i = 0; i < count; i++) {
      final rx = _hash(i * 3 + 1);
      final ry = _hash(i * 3 + 2);
      final rs = _hash(i * 3 + 3);
      final speed = 0.6 + rs * 1.4;
      final t = (ry + phase * speed) % 1.0;

      final double x;
      final double y;
      switch (preset) {
        case AmbientAnimationPreset.phoenixEmberSparks:
        case AmbientAnimationPreset.floatingSkyLanterns:
        case AmbientAnimationPreset.deepSeaBubbles:
        case AmbientAnimationPreset.spiritQiOrbs:
          x = (rx + math.sin(phase * 6.28 + i) * 0.025) * size.width;
          y = (1.0 - t) * size.height;
        case AmbientAnimationPreset.cyberpunkNeonRain:
          x = ((rx + phase * speed * 0.15) % 1.0) * size.width;
          y = t * size.height;
        default:
          x = (rx + math.sin(phase * 6.28 + i * 0.7) * 0.03) * size.width;
          y = t * size.height;
      }

      final pos = Offset(x, y);
      final r = 1.8 + rs * 3.8;

      switch (preset) {
        case AmbientAnimationPreset.fallingSnow:
          paint.color = Colors.white.withValues(alpha: 0.45 + rs * 0.40);
          canvas.drawCircle(pos, r, paint);
        case AmbientAnimationPreset.sakuraBlossoms:
          canvas.save();
          canvas.translate(pos.dx, pos.dy);
          canvas.rotate(phase * 6.28 + i);
          paint.color = const Color(0xFFF9A8D4).withValues(alpha: 0.55 + rs * 0.35);
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: r * 2.4, height: r * 1.3), paint);
          canvas.restore();
        case AmbientAnimationPreset.cosmicStardust:
          final tw = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(phase * 18 + i));
          paint.color = (i.isEven ? const Color(0xFFFFE29A) : const Color(0xFF9CE8FF))
              .withValues(alpha: tw * 0.75);
          canvas.drawCircle(pos, r * 0.75, paint);
        case AmbientAnimationPreset.spiritQiOrbs:
          paint.color = (i.isEven ? const Color(0xFF34D399) : const Color(0xFF22D3EE))
              .withValues(alpha: 0.28 + rs * 0.35);
          canvas.drawCircle(pos, r * 1.5, paint);
        case AmbientAnimationPreset.goldenFireflies:
          final glow = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(phase * 14 + i));
          paint.color = const Color(0xFFFBBF24).withValues(alpha: glow * 0.75);
          canvas.drawCircle(pos, r * 1.1, paint);
        case AmbientAnimationPreset.cyberpunkNeonRain:
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = (i.isEven ? const Color(0xFF22D3EE) : const Color(0xFFF43F5E))
                .withValues(alpha: 0.45);
          canvas.drawLine(pos, Offset(pos.dx + 4, pos.dy + 16), paint);
          paint.style = PaintingStyle.fill;
        case AmbientAnimationPreset.autumnMapleLeaves:
          canvas.save();
          canvas.translate(pos.dx, pos.dy);
          canvas.rotate(phase * 5 + i);
          paint.color = (i.isEven ? const Color(0xFFEA580C) : const Color(0xFFDC2626))
              .withValues(alpha: 0.60);
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: r * 2.2, height: r * 1.4), paint);
          canvas.restore();
        case AmbientAnimationPreset.phoenixEmberSparks:
          paint.color = (i.isEven ? const Color(0xFFFB923C) : const Color(0xFFFDE047))
              .withValues(alpha: 0.65);
          canvas.drawCircle(pos, r * 0.85, paint);
        case AmbientAnimationPreset.floatingSkyLanterns:
          paint.color = const Color(0xFFF59E0B).withValues(alpha: 0.48);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: pos, width: r * 2.4, height: r * 3.0),
              const Radius.circular(3),
            ),
            paint,
          );
        case AmbientAnimationPreset.arcaneVoidRunes:
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0xFFA78BFA).withValues(alpha: 0.38);
          canvas.drawRect(Rect.fromCenter(center: pos, width: r * 2.4, height: r * 2.4), paint);
          paint.style = PaintingStyle.fill;
        case AmbientAnimationPreset.deepSeaBubbles:
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1
            ..color = const Color(0xFF67E8F9).withValues(alpha: 0.42);
          canvas.drawCircle(pos, r * 1.6, paint);
          paint.style = PaintingStyle.fill;
        case AmbientAnimationPreset.matrixDigitalRain:
          paint.color = const Color(0xFF22C55E).withValues(alpha: 0.38 + rs * 0.3);
          canvas.drawRect(Rect.fromLTWH(pos.dx, pos.dy, 2.2, 10 + rs * 10), paint);
        case AmbientAnimationPreset.dandelionWisps:
          paint.color = Colors.white.withValues(alpha: 0.35 + rs * 0.35);
          canvas.drawCircle(pos, r * 0.65, paint);
        default:
          break;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AmbientParticlePainter oldDelegate) =>
      oldDelegate.preset != preset ||
      oldDelegate.count != count ||
      oldDelegate.phase != phase;
}
