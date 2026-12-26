import 'package:material_ui/material_ui.dart';

/// Glowing illustrated pill badge modeled on the AnimeXin catalog aesthetic:
/// tailored category icon + translucent tinted glass fill + crisp glowing border.
class IllustratedPill extends StatelessWidget {
  const IllustratedPill({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.accentColor,
    this.icon,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Color? accentColor;
  final IconData? icon;
  final bool compact;

  static IconData iconForLabel(String raw) {
    final l = raw.toLowerCase();
    if (l == 'all' || l.startsWith('all ')) return Icons.auto_awesome_rounded;
    if (l.contains('action') || l.contains('shoun') || l.contains('battle')) {
      return Icons.flash_on_rounded;
    }
    if (l.contains('advent') || l.contains('isekai') || l.contains('explore')) {
      return Icons.explore_rounded;
    }
    if (l.contains('fantasy') || l.contains('magic') || l.contains('supernat')) {
      return Icons.auto_fix_high_rounded;
    }
    if (l.contains('xianxia') ||
        l.contains('xuanhuan') ||
        l.contains('cultiv') ||
        l.contains('wuxia')) {
      return Icons.spa_rounded;
    }
    if (l.contains('martial') || l.contains('murim')) {
      return Icons.sports_martial_arts_rounded;
    }
    if (l.contains('roman') || l.contains('harem') || l.contains('shoujo')) {
      return Icons.favorite_rounded;
    }
    if (l.contains('chinese') || l.contains('donghua')) {
      return Icons.temple_buddhist_rounded;
    }
    if (l.contains('anime') || l.contains('video')) {
      return Icons.play_circle_outline_rounded;
    }
    if (l.contains('comic') || l.contains('manga') || l.contains('manhwa') || l.contains('manhua')) {
      return Icons.collections_bookmark_rounded;
    }
    if (l.contains('novel')) return Icons.menu_book_rounded;
    if (l.contains('drama') || l.contains('slice')) return Icons.theater_comedy_rounded;
    if (l.contains('sci') || l.contains('mecha') || l.contains('cyber')) {
      return Icons.rocket_launch_rounded;
    }
    if (l.contains('horror') || l.contains('psych') || l.contains('thrill')) {
      return Icons.visibility_rounded;
    }
    if (l.contains('comedy')) return Icons.mood_rounded;
    if (l.contains('mystery') || l.contains('detective')) return Icons.search_rounded;
    if (l.contains('pending') || l.contains('unread')) return Icons.schedule_rounded;
    if (l.contains('done') || l.contains('complete')) return Icons.check_circle_outline_rounded;
    return Icons.label_outline_rounded;
  }

  static Color accentForLabel(String raw) {
    final l = raw.toLowerCase();
    if (l == 'all' || l.startsWith('all ')) return const Color(0xFF38BDF8);
    if (l.contains('action') ||
        l.contains('advent') ||
        l.contains('martial') ||
        l.contains('murim')) {
      return const Color(0xFFEAB308);
    }
    if (l.contains('chinese') || l.contains('donghua') || l.contains('sci')) {
      return const Color(0xFF00E5FF);
    }
    if (l.contains('xianxia') || l.contains('xuanhuan') || l.contains('done') || l.contains('complete')) {
      return const Color(0xFF10B981);
    }
    if (l.contains('fantasy') || l.contains('magic') || l.contains('comic')) {
      return const Color(0xFFA78BFA);
    }
    if (l.contains('roman') || l.contains('drama') || l.contains('horror')) {
      return const Color(0xFFF43F5E);
    }
    const palette = [
      Color(0xFF38BDF8),
      Color(0xFFEAB308),
      Color(0xFF10B981),
      Color(0xFFA78BFA),
      Color(0xFF00E5FF),
      Color(0xFFF43F5E),
    ];
    return palette[l.hashCode.abs() % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final accent = accentColor ?? accentForLabel(label);
    final effectiveIcon = icon ?? iconForLabel(label);
    final padH = compact ? 10.0 : 12.0;
    final padV = compact ? 5.0 : 6.5;

    final inner = Container(
      padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          colors: selected
              ? [accent.withValues(alpha: 0.42), const Color(0xFF172238)]
              : [accent.withValues(alpha: 0.16), const Color(0xFF111622)],
        ),
        border: Border.all(
          color: selected ? accent : accent.withValues(alpha: 0.42),
          width: selected ? 1.5 : 1.0,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.28),
                  blurRadius: 10,
                  spreadRadius: 0,
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            effectiveIcon,
            size: compact ? 12.5 : 14,
            color: selected ? Colors.white : accent,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 11.5 : 12.5,
                fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                color: selected ? Colors.white : Colors.white.withValues(alpha: 0.9),
              ),
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return inner;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: inner,
      ),
    );
  }
}

class IllustratedSortOption<T> {
  const IllustratedSortOption({
    required this.value,
    required this.label,
  });

  final T value;
  final String label;
}

/// Segmented sort pill bar (`Popular | ✓ Latest | Oldest`) matching AnimeXin.
class IllustratedSortBar<T> extends StatelessWidget {
  const IllustratedSortBar({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<IllustratedSortOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF101522),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.24),
          width: 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                height: 28,
                color: Colors.white.withValues(alpha: 0.16),
              ),
            _buildSegment(options[i], scheme),
          ],
        ],
      ),
    );
  }

  Widget _buildSegment(IllustratedSortOption<T> opt, ColorScheme scheme) {
    final active = opt.value == selected;
    return Material(
      color: active ? scheme.primary.withValues(alpha: 0.24) : Colors.transparent,
      child: InkWell(
        onTap: () => onChanged(opt.value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (active) ...[
                Icon(Icons.check_rounded, size: 15, color: scheme.primary),
                const SizedBox(width: 4),
              ],
              Text(
                opt.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  color: active ? Colors.white : Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
