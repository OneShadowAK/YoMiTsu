import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 60fps hardware-accelerated YoMiTsu (ヨミツ) launch entry animation (~2.2s total,
/// or ~0.85s when [fastMode] is enabled) following the 5-phase storyboard:
/// 1. (0.0–0.5s) Concentric cyan (#00E5FF) & amber (#FFB300) radar rings pulse.
/// 2. (0.4–1.0s) Stylized open book unfolds with golden motion sparkles.
/// 3. (0.9–1.5s) YoMiTsu fox mascot rises with spring bounce, visor glow & antenna pulse.
/// 4. (1.4–1.9s) `YoMiTsu`, `ヨミツ`, and `READ • WATCH • TRACK` fade/slide in.
/// 5. (1.9–2.2s) Smooth fade-and-scale transition into [nextChild] (or pops in replay mode).
class YoMiTsuLaunchScreen extends StatefulWidget {
  const YoMiTsuLaunchScreen({
    super.key,
    required this.nextChild,
    this.fastMode = false,
    this.isReplay = false,
  });

  final Widget nextChild;
  final bool fastMode;
  final bool isReplay;

  @override
  State<YoMiTsuLaunchScreen> createState() => _YoMiTsuLaunchScreenState();
}

class _YoMiTsuLaunchScreenState extends State<YoMiTsuLaunchScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.fastMode ? 850 : 2200),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          if (widget.isReplay) {
            Navigator.of(context).pop();
          } else {
            setState(() => _completed = true);
          }
        }
      });
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  double _seg(double t, double start, double end, [Curve curve = Curves.easeOutCubic]) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return curve.transform((t - start) / (end - start));
  }

  @override
  Widget build(BuildContext context) {
    if (_completed && !widget.isReplay) {
      return widget.nextChild;
    }

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        // Phase 1 (0.0s–0.5s): 0.00 -> 0.23
        final radarP = _seg(t, 0.0, 0.35, Curves.easeOut);
        // Phase 2 (0.4s–1.0s): 0.18 -> 0.45
        final bookP = _seg(t, 0.18, 0.45, Curves.easeOutBack);
        // Phase 3 (0.9s–1.5s): 0.40 -> 0.68
        final mascotP = _seg(t, 0.40, 0.70, Curves.elasticOut);
        final mascotOpacity = _seg(t, 0.38, 0.56, Curves.easeOut);
        final visorGlow = _seg(t, 0.50, 0.74, Curves.easeInOut);
        // Phase 4 (1.4s–1.9s): 0.64 -> 0.86
        final titleP = _seg(t, 0.62, 0.86, Curves.easeOutCubic);
        // Phase 5 (1.9s–2.2s): 0.86 -> 1.00
        final exitP = _seg(t, 0.86, 1.0, Curves.easeInCubic);

        final splashLayer = Opacity(
          opacity: (1.0 - exitP).clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 1.0 + exitP * 0.08,
            child: ColoredBox(
              color: const Color(0xFF0F111A),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 260,
                      height: 240,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Phase 1: Concentric cyan & amber radar rings
                          CustomPaint(
                            size: const Size(260, 240),
                            painter: _RadarAndBookPainter(
                              radarProgress: radarP,
                              bookProgress: bookP,
                              antennaPulse: visorGlow,
                            ),
                          ),
                          // Phase 3: YoMiTsu fox mascot rising with gentle bounce
                          Opacity(
                            opacity: mascotOpacity,
                            child: Transform.translate(
                              offset: Offset(0, (1.0 - mascotP.clamp(0.0, 1.2)) * 34),
                              child: Transform.scale(
                                scale: 0.72 + mascotP * 0.28,
                                child: Container(
                                  width: 148,
                                  height: 148,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(32),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF00E5FF)
                                            .withValues(alpha: 0.45 * visorGlow),
                                        blurRadius: 34,
                                        spreadRadius: 4,
                                      ),
                                      BoxShadow(
                                        color: const Color(0xFFFFB300)
                                            .withValues(alpha: 0.30 * visorGlow),
                                        blurRadius: 24,
                                      ),
                                    ],
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(32),
                                    child: Image.asset(
                                      'assets/app_icon.png',
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    // Phase 4: Title, Japanese Katakana badge & tagline
                    Opacity(
                      opacity: titleP,
                      child: Transform.translate(
                        offset: Offset(0, (1.0 - titleP) * 20),
                        child: Column(
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Text(
                                  'YoMiTsu',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 36,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.4,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF00E5FF).withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFF00E5FF).withValues(alpha: 0.55),
                                    ),
                                  ),
                                  child: const Text(
                                    'ヨミツ',
                                    style: TextStyle(
                                      color: Color(0xFF00E5FF),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'READ  •  WATCH  •  TRACK',
                              style: TextStyle(
                                color: const Color(0xFFFFB300).withValues(alpha: 0.92),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 3.0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        if (widget.isReplay) {
          return Scaffold(
            backgroundColor: const Color(0xFF0F111A),
            body: Stack(
              children: [
                splashLayer,
                SafeArea(
                  child: Align(
                    alignment: Alignment.topRight,
                    child: IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, color: Colors.white70),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        // Cross-reveal main dashboard underneath during Phase 5
        return Stack(
          fit: StackFit.expand,
          children: [
            if (exitP > 0.01) widget.nextChild,
            IgnorePointer(ignoring: exitP > 0.8, child: splashLayer),
          ],
        );
      },
    );
  }
}

class _RadarAndBookPainter extends CustomPainter {
  _RadarAndBookPainter({
    required this.radarProgress,
    required this.bookProgress,
    required this.antennaPulse,
  });

  final double radarProgress;
  final double bookProgress;
  final double antennaPulse;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Phase 1: Concentric cyan (#00E5FF) and amber (#FFB300) radar rings
    for (var i = 0; i < 3; i++) {
      final localP = (radarProgress - i * 0.14).clamp(0.0, 1.0);
      if (localP <= 0) continue;
      final radius = 48.0 + localP * (76.0 + i * 24.0);
      final color = (i.isEven ? const Color(0xFF00E5FF) : const Color(0xFFFFB300))
          .withValues(alpha: (1.0 - localP * 0.65).clamp(0.0, 0.72));
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6 - i * 0.5;
      canvas.drawCircle(center, radius, paint);
    }

    // Phase 2: Open book arc unfolding & golden motion sparkles
    if (bookProgress > 0.02) {
      final p = bookProgress.clamp(0.0, 1.0);
      final wingW = 66.0 * p;
      final bookY = center.dy + 54.0;
      final leftPath = Path()
        ..moveTo(center.dx, bookY)
        ..quadraticBezierTo(center.dx - wingW * 0.6, bookY - 18 * p, center.dx - wingW, bookY - 6 * p);
      final rightPath = Path()
        ..moveTo(center.dx, bookY)
        ..quadraticBezierTo(center.dx + wingW * 0.6, bookY - 18 * p, center.dx + wingW, bookY - 6 * p);
      final bookPaint = Paint()
        ..color = const Color(0xFF00E5FF).withValues(alpha: 0.75 * p)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(leftPath, bookPaint);
      canvas.drawPath(rightPath, bookPaint);

      final sparklePaint = Paint()
        ..color = const Color(0xFFFFB300).withValues(alpha: (0.85 * p) * (0.65 + 0.35 * antennaPulse));
      for (var s = 0; s < 6; s++) {
        final angle = -math.pi * 0.85 + s * (math.pi * 0.7 / 5);
        final dist = 84.0 + (s.isEven ? 14.0 : 4.0) * p;
        final pt = Offset(
          center.dx + math.cos(angle) * dist,
          center.dy + math.sin(angle) * dist,
        );
        canvas.drawCircle(pt, s.isEven ? 3.2 : 2.1, sparklePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RadarAndBookPainter oldDelegate) {
    return oldDelegate.radarProgress != radarProgress ||
        oldDelegate.bookProgress != bookProgress ||
        oldDelegate.antennaPulse != antennaPulse;
  }
}
