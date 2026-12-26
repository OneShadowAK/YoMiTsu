import 'dart:async';

import 'package:material_ui/material_ui.dart';

enum YoMiTsuToastKind {
  info,
  success,
  favorite,
  tracker,
  warning,
  error,
}

/// Unified floating dark glassmorphic toast card overlay replacing all plain
/// white SnackBars and MaterialBanners across YoMiTsu.
class YoMiTsuToast {
  YoMiTsuToast._();

  static OverlayEntry? _activeEntry;
  static Timer? _dismissTimer;

  static void show(
    BuildContext context,
    String title, {
    String? subtitle,
    YoMiTsuToastKind? kind,
    Duration duration = const Duration(seconds: 3),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final resolvedKind = kind ?? _inferKind(title);
    final overlay = Overlay.maybeOf(context, rootOverlay: true);

    if (overlay == null) {
      // Headless/fallback path (e.g. narrow test trees without an Overlay).
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger != null) {
        final accent = _accentFor(resolvedKind);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: const Color(0xFF161923),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: accent.withValues(alpha: 0.45)),
            ),
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 18),
            duration: duration,
            content: _ToastCardContent(
              title: title,
              subtitle: subtitle,
              kind: resolvedKind,
              actionLabel: actionLabel,
              onAction: onAction,
            ),
          ),
        );
      }
      return;
    }

    dismiss();

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final entry = OverlayEntry(
      builder: (_) => _YoMiTsuToastOverlay(
        title: title,
        subtitle: subtitle,
        kind: resolvedKind,
        bottomOffset: bottomInset + bottomPad + 84,
        actionLabel: actionLabel,
        onAction: onAction,
        onDismiss: dismiss,
      ),
    );
    _activeEntry = entry;
    overlay.insert(entry);
    _dismissTimer = Timer(duration, dismiss);
  }

  /// Convenience alias mirroring `ScaffoldMessenger.showSnackBar(SnackBar(...))`
  /// semantics with automatic kind inference.
  static void showText(
    BuildContext context,
    String message, {
    YoMiTsuToastKind? kind,
    String? subtitle,
    Duration duration = const Duration(seconds: 3),
  }) {
    show(context, message, subtitle: subtitle, kind: kind, duration: duration);
  }

  static void dismiss() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    try {
      _activeEntry?.remove();
    } catch (_) {}
    _activeEntry = null;
  }

  static YoMiTsuToastKind _inferKind(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('fail') ||
        lower.contains('error') ||
        lower.contains('could not') ||
        lower.contains('unable') ||
        lower.contains('blocked') ||
        lower.contains('invalid')) {
      return YoMiTsuToastKind.error;
    }
    if (lower.contains('warn') ||
        lower.contains('timeout') ||
        lower.contains('missing') ||
        lower.contains('required')) {
      return YoMiTsuToastKind.warning;
    }
    if (lower.contains('favourit') ||
        lower.contains('favorit') ||
        lower.contains('bookmark') ||
        lower.contains('saved to global')) {
      return YoMiTsuToastKind.favorite;
    }
    if (lower.contains('tracker') ||
        lower.contains('alert') ||
        lower.contains('sync') ||
        lower.contains('release') ||
        lower.contains('notification') ||
        lower.contains('replied')) {
      return YoMiTsuToastKind.tracker;
    }
    if (lower.contains('added') ||
        lower.contains('copied') ||
        lower.contains('saved') ||
        lower.contains('done') ||
        lower.contains('exported') ||
        lower.contains('imported') ||
        lower.contains('updated') ||
        lower.contains('published') ||
        lower.contains('signed in') ||
        lower.contains('linked')) {
      return YoMiTsuToastKind.success;
    }
    return YoMiTsuToastKind.info;
  }

  static Color _accentFor(YoMiTsuToastKind kind) => switch (kind) {
        YoMiTsuToastKind.favorite => const Color(0xFFF472B6),
        YoMiTsuToastKind.tracker => const Color(0xFF10B981),
        YoMiTsuToastKind.success => const Color(0xFF22C55E),
        YoMiTsuToastKind.info => const Color(0xFF00E5FF),
        YoMiTsuToastKind.warning => const Color(0xFFF59E0B),
        YoMiTsuToastKind.error => const Color(0xFFF43F5E),
      };

  static IconData _iconFor(YoMiTsuToastKind kind) => switch (kind) {
        YoMiTsuToastKind.favorite => Icons.favorite_rounded,
        YoMiTsuToastKind.tracker => Icons.notifications_active_rounded,
        YoMiTsuToastKind.success => Icons.check_circle_rounded,
        YoMiTsuToastKind.info => Icons.info_rounded,
        YoMiTsuToastKind.warning => Icons.warning_amber_rounded,
        YoMiTsuToastKind.error => Icons.error_outline_rounded,
      };
}

class _YoMiTsuToastOverlay extends StatefulWidget {
  const _YoMiTsuToastOverlay({
    required this.title,
    this.subtitle,
    required this.kind,
    required this.bottomOffset,
    this.actionLabel,
    this.onAction,
    required this.onDismiss,
  });

  final String title;
  final String? subtitle;
  final YoMiTsuToastKind kind;
  final double bottomOffset;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDismiss;

  @override
  State<_YoMiTsuToastOverlay> createState() => _YoMiTsuToastOverlayState();
}

class _YoMiTsuToastOverlayState extends State<_YoMiTsuToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  )..forward();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = YoMiTsuToast._accentFor(widget.kind);
    final curve = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    return Positioned(
      left: 16,
      right: 16,
      bottom: widget.bottomOffset,
      child: IgnorePointer(
        ignoring: false,
        child: Material(
          color: Colors.transparent,
          child: FadeTransition(
            opacity: curve,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.35),
                end: Offset.zero,
              ).animate(curve),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: GestureDetector(
                    onTap: widget.onDismiss,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xF2161923),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.42),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.55),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                          BoxShadow(
                            color: accent.withValues(alpha: 0.14),
                            blurRadius: 14,
                          ),
                        ],
                      ),
                      child: _ToastCardContent(
                        title: widget.title,
                        subtitle: widget.subtitle,
                        kind: widget.kind,
                        actionLabel: widget.actionLabel,
                        onAction: widget.onAction == null
                            ? null
                            : () {
                                widget.onDismiss();
                                widget.onAction!();
                              },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToastCardContent extends StatelessWidget {
  const _ToastCardContent({
    required this.title,
    this.subtitle,
    required this.kind,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final YoMiTsuToastKind kind;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final accent = YoMiTsuToast._accentFor(kind);
    final icon = YoMiTsuToast._iconFor(kind);
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: accent.withValues(alpha: 0.18),
            border: Border.all(color: accent.withValues(alpha: 0.45)),
          ),
          alignment: Alignment.center,
          child: Icon(icon, color: accent, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFF8FAFC),
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 11.5,
                    height: 1.25,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(width: 8),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: accent,
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
            onPressed: onAction,
            child: Text(actionLabel!),
          ),
        ],
      ],
    );
  }
}
