import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'media_world_kind.dart';

/// Center animated circular portal button embedded in both YoMiTsu Home
/// and every isolated Media World bottom navigation bar.
class PortalCenterButton extends StatefulWidget {
  const PortalCenterButton({
    super.key,
    required this.onTap,
    this.accentColor = const Color(0xFF00E5FF),
    this.size = 52,
  });

  final VoidCallback onTap;
  final Color accentColor;
  final double size;

  @override
  State<PortalCenterButton> createState() => _PortalCenterButtonState();
}

class _PortalCenterButtonState extends State<PortalCenterButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('portal_center_button'),
      onTap: widget.onTap,
      child: Tooltip(
        message: 'Open Media Worlds Portal',
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, child) {
            final pulse = 0.5 + 0.5 * math.sin(_ctrl.value * math.pi * 2);
            return Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(
                  transform: GradientRotation(_ctrl.value * math.pi * 2),
                  colors: [
                    widget.accentColor,
                    const Color(0xFFFFB300),
                    const Color(0xFFF43F5E),
                    widget.accentColor,
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: widget.accentColor
                        .withValues(alpha: 0.25 + 0.30 * pulse),
                    blurRadius: 12 + 8 * pulse,
                    spreadRadius: 1,
                  ),
                ],
              ),
              padding: const EdgeInsets.all(2.5),
              child: Container(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF0E1220),
                ),
                child: child,
              ),
            );
          },
          child: Center(
            child: ClipOval(
              child: Image.asset(
                'assets/yomitsu_mascot.png',
                width: widget.size * 0.68,
                height: widget.size * 0.68,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Icon(
                  Icons.explore_rounded,
                  color: widget.accentColor,
                  size: widget.size * 0.52,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-screen horizontal 6-card Animated Portal Carousel with ambient
/// background morphing and a `YoMiTsu Home` return pill when inside a panel.
class AnimatedPortalCarouselPage extends StatefulWidget {
  const AnimatedPortalCarouselPage({
    super.key,
    required this.onSelectWorld,
    required this.onReturnHome,
    this.activeWorld,
  });

  final MediaWorldKind? activeWorld;
  final ValueChanged<MediaWorldKind> onSelectWorld;
  final VoidCallback onReturnHome;

  @override
  State<AnimatedPortalCarouselPage> createState() =>
      _AnimatedPortalCarouselPageState();
}

class _AnimatedPortalCarouselPageState extends State<AnimatedPortalCarouselPage>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;
  late final AnimationController _ambientCtrl;
  int _activeIndex = 0;

  @override
  void initState() {
    super.initState();
    _activeIndex = widget.activeWorld == null
        ? 0
        : MediaWorldKind.values.indexOf(widget.activeWorld!);
    _pageController = PageController(
      initialPage: _activeIndex,
      viewportFraction: 0.78,
    );
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _ambientCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = MediaWorldKind.values[_activeIndex];
    return Scaffold(
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              active.ambientStart,
              active.ambientEnd,
              Color.lerp(active.ambientEnd, active.accent, 0.14)!,
            ],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              // Animated subtle orbital ring backdrop.
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _ambientCtrl,
                  builder: (_, _) => CustomPaint(
                    painter: _PortalAmbientPainter(
                      color: active.accent,
                      phase: _ambientCtrl.value,
                    ),
                  ),
                ),
              ),
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                          tooltip: 'Close Portal',
                        ),
                        const Expanded(
                          child: Text(
                            'Choose Your World',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  if (widget.activeWorld != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: FilledButton.tonalIcon(
                        key: const Key('portal_return_home_pill'),
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onReturnHome();
                        },
                        icon: const Icon(Icons.home_rounded, size: 18),
                        label: const Text('YoMiTsu Home'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.12),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: MediaWorldKind.values.length,
                      onPageChanged: (idx) =>
                          setState(() => _activeIndex = idx),
                      itemBuilder: (context, idx) {
                        final world = MediaWorldKind.values[idx];
                        final isCurrent = idx == _activeIndex;
                        return AnimatedScale(
                          scale: isCurrent ? 1.0 : 0.90,
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                          child: _PortalWorldCard(
                            world: world,
                            isActive: isCurrent,
                            isCurrentPanel: widget.activeWorld == world,
                            onEnter: () {
                              Navigator.of(context).pop();
                              widget.onSelectWorld(world);
                            },
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Dot indicators
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(MediaWorldKind.values.length, (i) {
                      final selected = i == _activeIndex;
                      final world = MediaWorldKind.values[i];
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: selected ? 26 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: selected
                              ? world.accent
                              : Colors.white.withValues(alpha: 0.25),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PortalWorldCard extends StatelessWidget {
  const _PortalWorldCard({
    required this.world,
    required this.isActive,
    required this.isCurrentPanel,
    required this.onEnter,
  });

  final MediaWorldKind world;
  final bool isActive;
  final bool isCurrentPanel;
  final VoidCallback onEnter;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('portal_card_${world.id}'),
      onTap: onEnter,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 20),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              world.accent.withValues(alpha: isActive ? 0.30 : 0.14),
              const Color(0xFF101524),
            ],
          ),
          border: Border.all(
            color: world.accent.withValues(alpha: isActive ? 0.85 : 0.28),
            width: isActive ? 2.0 : 1.0,
          ),
          boxShadow: [
            if (isActive)
              BoxShadow(
                color: world.accent.withValues(alpha: 0.32),
                blurRadius: 34,
                offset: const Offset(0, 14),
              ),
          ],
        ),
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: world.accent.withValues(alpha: 0.18),
                border: Border.all(color: world.accent.withValues(alpha: 0.65)),
              ),
              child: Icon(world.icon, size: 42, color: world.accent),
            ),
            const SizedBox(height: 22),
            if (isCurrentPanel)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: world.accent.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'ACTIVE WORLD',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: world.accent,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            Text(
              world.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              world.description,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: Colors.white.withValues(alpha: 0.80),
              ),
            ),
            const SizedBox(height: 26),
            FilledButton.icon(
              onPressed: onEnter,
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text('Enter ${world.shortLabel}'),
              style: FilledButton.styleFrom(
                backgroundColor: world.accent,
                foregroundColor: const Color(0xFF0A0D14),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                textStyle: const TextStyle(fontWeight: FontWeight.w800),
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

class _PortalAmbientPainter extends CustomPainter {
  _PortalAmbientPainter({required this.color, required this.phase});

  final Color color;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.45);
    final baseRadius = math.min(size.width, size.height) * 0.34;
    for (var i = 0; i < 3; i++) {
      final r = baseRadius + i * 56 + phase * 18;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = color.withValues(alpha: (0.14 - i * 0.035).clamp(0.02, 0.2));
      canvas.drawCircle(center, r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PortalAmbientPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.phase != phase;
}
