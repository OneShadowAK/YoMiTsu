import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 60fps hardware-accelerated YoMiTsu (ヨミツ) launch entry animation (~2.3s total,
/// or ~0.9s when [fastMode] is enabled) faithfully matching the 6-step storyboard:
/// 1. (0.0–0.5s) Tracking Pulse — concentric amber (#FFB300) & cyan (#00E5FF) radar rings.
/// 2. (0.5–1.0s) Book Unfolds & Peek — open pages fan outward with golden sparkles & fox ears peeking.
/// 3. (1.0–1.5s) Play Visor Ignites — full `assets/yomitsu_mascot.png` springs in with cyan neon glow.
/// 4. (1.5–2.0s) Logo Reveal — bold white `YoMiTsu` (with orange-red dot on `i`), `ヨミツ`, tagline.
/// 5. (2.0–2.3s) Dashboard Transition — cross-fade & upward slide into the 5-tab dashboard.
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
      duration: Duration(milliseconds: widget.fastMode ? 900 : 2300),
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
        // 0.0s–0.5s: 0.00 -> 0.22
        final radarP = _seg(t, 0.0, 0.30, Curves.easeOut);
        // 0.5s–1.0s: 0.22 -> 0.43
        final bookP = _seg(t, 0.20, 0.46, Curves.easeOutBack);
        final earPeekP = _seg(t, 0.28, 0.48, Curves.easeOutCubic);
        // 1.0s–1.5s: 0.43 -> 0.65
        final mascotSpring = _seg(t, 0.42, 0.68, Curves.elasticOut);
        final mascotOpacity = _seg(t, 0.40, 0.54, Curves.easeOut);
        final visorGlow = _seg(t, 0.46, 0.66, Curves.easeInOut);
        // 1.5s–2.0s: 0.65 -> 0.87
        final logoP = _seg(t, 0.64, 0.86, Curves.easeOutCubic);
        // 2.0s–2.3s: 0.87 -> 1.00
        final exitP = _seg(t, 0.86, 1.0, Curves.easeInOutCubic);

        final splashLayer = Opacity(
          opacity: (1.0 - exitP).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, -exitP * 38.0),
            child: ColoredBox(
              color: const Color(0xFF0F111A),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 280,
                      height: 240,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Steps 1 & 2: Radar rings + unfolding book + fox ears peeking
                          CustomPaint(
                            size: const Size(280, 240),
                            painter: _YoMiTsuStoryboardPainter(
                              radarProgress: radarP,
                              bookProgress: bookP,
                              earPeekProgress: earPeekP * (1.0 - mascotOpacity),
                              sparklePulse: visorGlow,
                            ),
                          ),
                          // Step 3: Full mascot springs in with additive cyan visor & antenna glow
                          Opacity(
                            opacity: mascotOpacity,
                            child: Transform.translate(
                              offset: Offset(0, (1.0 - mascotSpring.clamp(0.0, 1.15)) * 28),
                              child: Transform.scale(
                                scale: 0.72 + mascotSpring * 0.28,
                                child: SizedBox(
                                  width: 178,
                                  height: 178,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      // Additive cyan glow over play-button visor eyes
                                      Positioned(
                                        top: 66,
                                        child: Container(
                                          width: 96,
                                          height: 36,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            boxShadow: [
                                              BoxShadow(
                                                color: const Color(0xFF00E5FF)
                                                    .withValues(alpha: 0.55 * visorGlow),
                                                blurRadius: 28,
                                                spreadRadius: 8,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      // Additive amber/cyan glow pulse at top radar antenna
                                      Positioned(
                                        top: 10,
                                        child: Container(
                                          width: 34,
                                          height: 34,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            boxShadow: [
                                              BoxShadow(
                                                color: const Color(0xFFFFB300)
                                                    .withValues(alpha: 0.50 * visorGlow),
                                                blurRadius: 20,
                                                spreadRadius: 4,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Image.asset(
                                        'assets/yomitsu_mascot.png',
                                        width: 174,
                                        height: 174,
                                        fit: BoxFit.contain,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Step 4: Wordmark with signature orange-red dot on the `i`, ヨミツ & tagline
                    Opacity(
                      opacity: logoP,
                      child: Transform.translate(
                        offset: Offset(0, (1.0 - logoP) * 24),
                        child: Column(
                          children: [
                            const _YoMiTsuWordmark(),
                            const SizedBox(height: 4),
                            const Text(
                              'ヨミツ',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 4.0,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Text(
                                  'READ',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 2.2,
                                  ),
                                ),
                                Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 8),
                                  child: CircleAvatar(
                                    radius: 2.6,
                                    backgroundColor: Color(0xFFFF5722),
                                  ),
                                ),
                                Text(
                                  'WATCH',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 2.2,
                                  ),
                                ),
                                Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 8),
                                  child: CircleAvatar(
                                    radius: 2.6,
                                    backgroundColor: Color(0xFF00E5FF),
                                  ),
                                ),
                                Text(
                                  'TRACK',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 2.2,
                                  ),
                                ),
                              ],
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

        // Step 5: Seamless cross-fade and subtle upward slide into main 5-tab dashboard
        return Stack(
          fit: StackFit.expand,
          children: [
            if (exitP > 0.01)
              Opacity(
                opacity: exitP.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, (1.0 - exitP) * 28.0),
                  child: widget.nextChild,
                ),
              ),
            IgnorePointer(ignoring: exitP > 0.85, child: splashLayer),
          ],
        );
      },
    );
  }
}

/// Renders bold white `YoMiTsu` with the signature orange-red dot on the `i`.
class _YoMiTsuWordmark extends StatelessWidget {
  const _YoMiTsuWordmark();

  @override
  Widget build(BuildContext context) {
    const baseStyle = TextStyle(
      color: Colors.white,
      fontSize: 38,
      fontWeight: FontWeight.w900,
      letterSpacing: 1.0,
      height: 1.05,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        const Text('YoM', style: baseStyle),
        Stack(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          children: const [
            // Dotless `ı` paired with an orange-red glowing circle
            Text('ı', style: baseStyle),
            Positioned(
              top: 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xFFFF5722),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: Color(0xFFFF5722), blurRadius: 8),
                  ],
                ),
                child: SizedBox(width: 8, height: 8),
              ),
            ),
          ],
        ),
        const Text('Tsu', style: baseStyle),
      ],
    );
  }
}

class _YoMiTsuStoryboardPainter extends CustomPainter {
  _YoMiTsuStoryboardPainter({
    required this.radarProgress,
    required this.bookProgress,
    required this.earPeekProgress,
    required this.sparklePulse,
  });

  final double radarProgress;
  final double bookProgress;
  final double earPeekProgress;
  final double sparklePulse;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Step 1: Concentric amber (#FFB300) and cyan (#00E5FF) radar rings
    for (var i = 0; i < 4; i++) {
      final localP = (radarProgress - i * 0.12).clamp(0.0, 1.0);
      if (localP <= 0) continue;
      final radius = 28.0 + localP * (64.0 + i * 24.0);
      final isAmber = i.isEven;
      final paint = Paint()
        ..color = (isAmber ? const Color(0xFFFFB300) : const Color(0xFF00E5FF))
            .withValues(alpha: (1.0 - localP * 0.72).clamp(0.0, 0.78))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0 - i * 0.4;
      canvas.drawCircle(center, radius, paint);
    }

    // Step 2: Fox ears peeking behind fanning book pages before full mascot springs in
    if (earPeekProgress > 0.02) {
      final ep = earPeekProgress.clamp(0.0, 1.0);
      final earBaseY = center.dy + 22.0 - ep * 32.0;
      final earPaint = Paint()..color = const Color(0xFFFF6B2C).withValues(alpha: ep);
      final innerPaint = Paint()..color = const Color(0xFFFFD8C2).withValues(alpha: ep);

      for (final side in [-1.0, 1.0]) {
        final earPath = Path()
          ..moveTo(center.dx + side * 12, earBaseY)
          ..lineTo(center.dx + side * 34, earBaseY - 34)
          ..lineTo(center.dx + side * 46, earBaseY + 4)
          ..close();
        canvas.drawPath(earPath, earPaint);

        final innerPath = Path()
          ..moveTo(center.dx + side * 20, earBaseY - 2)
          ..lineTo(center.dx + side * 33, earBaseY - 22)
          ..lineTo(center.dx + side * 39, earBaseY)
          ..close();
        canvas.drawPath(innerPath, innerPaint);
      }
    }

    // Step 2: Stylized open book unfolding with golden motion sparkles
    if (bookProgress > 0.02 && earPeekProgress > 0.02) {
      final bp = bookProgress.clamp(0.0, 1.0);
      final fadeOut = earPeekProgress.clamp(0.0, 1.0);
      final spine = Offset(center.dx, center.dy + 58);
      final pageW = 68.0 * bp;
      final pageH = 38.0 * bp;

      final leftPage = Path()
        ..moveTo(spine.dx, spine.dy)
        ..quadraticBezierTo(spine.dx - pageW * 0.5, spine.dy - 14 * bp, spine.dx - pageW, spine.dy - 8 * bp)
        ..lineTo(spine.dx - pageW * 0.9, spine.dy - pageH)
        ..quadraticBezierTo(spine.dx - pageW * 0.45, spine.dy - pageH - 10 * bp, spine.dx, spine.dy - pageH + 8 * bp)
        ..close();

      final rightPage = Path()
        ..moveTo(spine.dx, spine.dy)
        ..quadraticBezierTo(spine.dx + pageW * 0.5, spine.dy - 14 * bp, spine.dx + pageW, spine.dy - 8 * bp)
        ..lineTo(spine.dx + pageW * 0.9, spine.dy - pageH)
        ..quadraticBezierTo(spine.dx + pageW * 0.45, spine.dy - pageH - 10 * bp, spine.dx, spine.dy - pageH + 8 * bp)
        ..close();

      final pageFill = Paint()..color = const Color(0xFFFFF5DC).withValues(alpha: 0.95 * fadeOut);
      final edgeStroke = Paint()
        ..color = const Color(0xFFFF6B2C).withValues(alpha: fadeOut)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0;
      canvas.drawPath(leftPage, pageFill);
      canvas.drawPath(rightPage, pageFill);
      canvas.drawPath(leftPage, edgeStroke);
      canvas.drawPath(rightPage, edgeStroke);
    }

    // Golden motion sparkles during unfold & visor ignite
    final sparkAlpha = (bookProgress * (0.85 - 0.35 * sparklePulse)).clamp(0.0, 0.9);
    if (sparkAlpha > 0.05) {
      final sparkPaint = Paint()..color = const Color(0xFFFFB300).withValues(alpha: sparkAlpha);
      for (var i = 0; i < 8; i++) {
        final angle = -math.pi + i * (math.pi * 2 / 8);
        final dist = 86.0 + (i.isEven ? 20.0 : 6.0) * bookProgress;
        canvas.drawCircle(
          Offset(center.dx + math.cos(angle) * dist, center.dy + math.sin(angle) * dist),
          i.isEven ? 3.2 : 2.0,
          sparkPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _YoMiTsuStoryboardPainter oldDelegate) {
    return oldDelegate.radarProgress != radarProgress ||
        oldDelegate.bookProgress != bookProgress ||
        oldDelegate.earPeekProgress != earPeekProgress ||
        oldDelegate.sparklePulse != sparklePulse;
  }
}
