import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/services/catalogs/source_registry.dart';
import '../home_hub/ota_sources_service.dart';
import '../yomitsu_tracker/yomitsu_tracker_models.dart';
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

/// Full-screen horizontal 7-card **Illustrated RPG Character Portal Carousel**
/// powered by `assets/images/portals/portal_*.png` with pointer parallax,
/// dark bottom gradient vignette, glowing world-colored rim borders, live
/// count badges, and spring-physics swipe transitions.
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
  double _pagePosition = 0.0;
  Offset _pointerParallax = Offset.zero;

  @override
  void initState() {
    super.initState();
    _activeIndex = widget.activeWorld == null
        ? 0
        : MediaWorldKind.values.indexOf(widget.activeWorld!);
    _pagePosition = _activeIndex.toDouble();
    _pageController = PageController(
      initialPage: _activeIndex,
      viewportFraction: 0.78,
    )..addListener(() {
        if (!mounted) return;
        setState(() {
          _pagePosition = _pageController.page ?? _activeIndex.toDouble();
        });
      });
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    )..repeat(reverse: true);
    OtaSourcesService.instance.ensureLoaded();
    YoMiTsuTrackerStore.instance.ensureLoaded();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _ambientCtrl.dispose();
    super.dispose();
  }

  String _badgeForWorld(MediaWorldKind w) {
    if (w == MediaWorldKind.yomitsuTracker) {
      final n = YoMiTsuTrackerStore.instance.entries.length;
      return '$n Tracked • 7 Sync';
    }
    if (w == MediaWorldKind.yomitsuOneNovel) {
      return 'Originals • CMS';
    }
    final srcCount = kBuiltInSources
        .where((s) => w.acceptsSource(s, hideAdult: true))
        .length;
    return '$srcCount+ Sources';
  }

  @override
  Widget build(BuildContext context) {
    final active = MediaWorldKind.values[_activeIndex];
    final size = MediaQuery.sizeOf(context);
    return Scaffold(
      body: MouseRegion(
        onHover: (e) {
          if (size.width <= 0 || size.height <= 0) return;
          final dx = (e.position.dx / size.width - 0.5) * 2.0;
          final dy = (e.position.dy / size.height - 0.5) * 2.0;
          setState(() => _pointerParallax = Offset(dx, dy));
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                active.ambientStart,
                active.ambientEnd,
                Color.lerp(active.ambientEnd, active.accent, 0.18)!,
              ],
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                // Orbital ring backdrop reacting subtly to pointer parallax.
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _ambientCtrl,
                    builder: (_, _) => CustomPaint(
                      painter: _PortalAmbientPainter(
                        color: active.accent,
                        phase: _ambientCtrl.value,
                        parallax: _pointerParallax,
                      ),
                    ),
                  ),
                ),
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close_rounded),
                            tooltip: 'Close Portal',
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                const Text(
                                  'Choose Your World',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                Text(
                                  '${MediaWorldKind.values.length} Isolated Realms',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: active.accent.withValues(alpha: 0.9),
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 48),
                        ],
                      ),
                    ),
                    if (widget.activeWorld != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: FilledButton.tonalIcon(
                          key: const Key('portal_return_home_pill'),
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.onReturnHome();
                          },
                          icon: const Icon(Icons.home_rounded, size: 18),
                          label: const Text('YoMiTsu Home'),
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.14),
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
                        physics: const BouncingScrollPhysics(),
                        itemCount: MediaWorldKind.values.length,
                        onPageChanged: (idx) =>
                            setState(() => _activeIndex = idx),
                        itemBuilder: (context, idx) {
                          final world = MediaWorldKind.values[idx];
                          final delta = (idx - _pagePosition).clamp(-1.5, 1.5);
                          final scale = (1.0 - delta.abs() * 0.11).clamp(0.84, 1.0);
                          final rotateY = delta * 0.10;
                          return Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.0012)
                              ..rotateY(rotateY)
                              ..scaleByDouble(scale, scale, 1.0, 1.0),
                            child: _PortalWorldCard(
                              world: world,
                              badgeText: _badgeForWorld(world),
                              isActive: idx == _activeIndex,
                              isCurrentPanel: widget.activeWorld == world,
                              parallax: idx == _activeIndex
                                  ? _pointerParallax
                                  : Offset.zero,
                              onEnter: () {
                                Navigator.of(context).pop();
                                widget.onSelectWorld(world);
                              },
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    // World dot indicators
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children:
                          List.generate(MediaWorldKind.values.length, (i) {
                        final selected = i == _activeIndex;
                        final world = MediaWorldKind.values[i];
                        return GestureDetector(
                          onTap: () => _pageController.animateToPage(
                            i,
                            duration: const Duration(milliseconds: 380),
                            curve: Curves.easeOutBack,
                          ),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 260),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: selected ? 28 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: selected
                                  ? world.accent
                                  : Colors.white.withValues(alpha: 0.28),
                              boxShadow: selected
                                  ? [
                                      BoxShadow(
                                        color:
                                            world.accent.withValues(alpha: 0.5),
                                        blurRadius: 10,
                                      ),
                                    ]
                                  : null,
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PortalWorldCard extends StatelessWidget {
  const _PortalWorldCard({
    required this.world,
    required this.badgeText,
    required this.isActive,
    required this.isCurrentPanel,
    required this.parallax,
    required this.onEnter,
  });

  final MediaWorldKind world;
  final String badgeText;
  final bool isActive;
  final bool isCurrentPanel;
  final Offset parallax;
  final VoidCallback onEnter;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('portal_card_${world.id}'),
      onTap: onEnter,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: world.accent.withValues(alpha: isActive ? 0.92 : 0.35),
            width: isActive ? 2.4 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: world.accent.withValues(alpha: isActive ? 0.38 : 0.12),
              blurRadius: isActive ? 32 : 12,
              spreadRadius: isActive ? 2 : 0,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Full-bleed RPG character artwork with subtle parallax shift.
              AnimatedSlide(
                duration: const Duration(milliseconds: 120),
                offset: Offset(parallax.dx * -0.02, parallax.dy * -0.02),
                child: Transform.scale(
                  scale: 1.06,
                  child: Image.asset(
                    world.portalAssetPath,
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -0.55),
                    errorBuilder: (_, _, _) => Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            world.accent.withValues(alpha: 0.35),
                            const Color(0xFF0E1320),
                          ],
                        ),
                      ),
                      child: Center(
                        child: Icon(world.icon, size: 78, color: world.accent),
                      ),
                    ),
                  ),
                ),
              ),
              // Dark vignette gradient so title, description & CTA stay razor-sharp.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, 0.38, 0.70, 1.0],
                    colors: [
                      Color(0x55080B12),
                      Colors.transparent,
                      Color(0xBB070A12),
                      Color(0xF506080F),
                    ],
                  ),
                ),
              ),
              // Top badges (live count + active indicator).
              Positioned(
                top: 14,
                left: 14,
                right: 14,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xCC0A0D16),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: world.accent.withValues(alpha: 0.65),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(world.icon, size: 13, color: world.accent),
                          const SizedBox(width: 5),
                          Text(
                            badgeText,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (isCurrentPanel)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: world.accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'ACTIVE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0A0D14),
                            letterSpacing: 0.9,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Bottom title, description, and glowing CTA button.
              Positioned(
                left: 18,
                right: 18,
                bottom: 18,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      world.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        shadows: [
                          Shadow(blurRadius: 12, color: Colors.black),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      world.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: Colors.white.withValues(alpha: 0.88),
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: onEnter,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                        label: Text('Enter ${world.shortLabel}'),
                        style: FilledButton.styleFrom(
                          backgroundColor: world.accent,
                          foregroundColor: const Color(0xFF090C14),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PortalAmbientPainter extends CustomPainter {
  _PortalAmbientPainter({
    required this.color,
    required this.phase,
    required this.parallax,
  });

  final Color color;
  final double phase;
  final Offset parallax;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(
      size.width * 0.5 + parallax.dx * 16,
      size.height * 0.45 + parallax.dy * 16,
    );
    final baseRadius = math.min(size.width, size.height) * 0.34;
    for (var i = 0; i < 3; i++) {
      final r = baseRadius + i * 56 + phase * 18;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color.withValues(alpha: (0.16 - i * 0.04).clamp(0.02, 0.22));
      canvas.drawCircle(center, r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PortalAmbientPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.phase != phase ||
      oldDelegate.parallax != parallax;
}
