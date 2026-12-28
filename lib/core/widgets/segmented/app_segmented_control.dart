import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:material_ui/material_ui.dart';

const double _kTrackHeight = 40;
const double _kTrackPadding = 3;
const double _kTrackRadius = AppTokens.radiusLg;
const double _kThumbRadius = AppTokens.radiusMd - 1;
const double _kSegmentHeight = _kTrackHeight - _kTrackPadding * 2;

Color _trackColor(ColorScheme scheme) => scheme.surfaceContainerHigh;

BoxDecoration _thumbDecoration(ColorScheme scheme) {
  final isLight = scheme.brightness == Brightness.light;
  return BoxDecoration(
    color: isLight
        ? scheme.surfaceContainerLow
        : scheme.surfaceContainerHighest,
    borderRadius: BorderRadius.circular(_kThumbRadius),
    boxShadow: isLight
        ? [
            BoxShadow(
              color: scheme.shadow.withValues(alpha: 0.08),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ]
        : null,
  );
}

TextStyle? _labelStyle(
  BuildContext context, {
  required bool selected,
}) {
  final scheme = Theme.of(context).colorScheme;
  return Theme.of(context).textTheme.labelLarge?.copyWith(
    color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
  );
}

/// One segment of an [AppUnderlineTabBar].
class AppSegment {
  const AppSegment({
    required this.label,
    this.badgeCount,
    this.badgeSuffix,
    this.badgeTone = PillTone.neutral,
    this.icon,
    this.key,
  });

  final String label;

  /// Trailing count badge; hidden when null or 0.
  final int? badgeCount;
  final String? badgeSuffix;
  final PillTone badgeTone;
  final IconData? icon;

  /// Key applied to the segment's tab.
  final Key? key;
}

/// One option of an [AppSegmentedControl].
class AppSegmentOption<T> {
  const AppSegmentOption({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// Small stadium count badge shown inside a segment.
class _SegmentBadge extends StatelessWidget {
  const _SegmentBadge({required this.count, required this.tone, this.suffix});

  final int count;
  final String? suffix;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = pillToneContainer(scheme, tone);
    final fg = pillToneForeground(scheme, tone);
    return Container(
      height: 20,
      constraints: const BoxConstraints(minWidth: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: AppAnimatedValue.text(
        suffix == null ? '$count' : '$count $suffix',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SegmentContent extends StatelessWidget {
  const _SegmentContent({
    required this.label,
    this.icon,
    this.badgeCount,
    this.badgeSuffix,
    this.badgeTone = PillTone.neutral,
  });

  final String label;
  final IconData? icon;
  final int? badgeCount;
  final String? badgeSuffix;
  final PillTone badgeTone;

  @override
  Widget build(BuildContext context) {
    // Inherits color/weight from the surrounding DefaultTextStyle/TabBar.
    final color = DefaultTextStyle.of(context).style.color;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1),
          ),
        ),
        if (badgeCount != null && badgeCount! > 0) ...[
          const SizedBox(width: 6),
          _SegmentBadge(
            count: badgeCount!,
            tone: badgeTone,
            suffix: badgeSuffix,
          ),
        ],
      ],
    );
  }
}

/// Underlined tabs across the full width, driven by a [TabController]. Place
/// it in an app bar's `bottom`.
class AppUnderlineTabBar extends StatelessWidget
    implements PreferredSizeWidget {
  const AppUnderlineTabBar({
    required this.controller,
    required this.segments,
    super.key,
  });

  final TabController controller;
  final List<AppSegment> segments;

  static const double _height = 46;

  @override
  Size get preferredSize => const Size.fromHeight(_height);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tabBar = TabBar(
      controller: controller,
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(width: 3, color: scheme.primary),
      ),
      indicatorSize: TabBarIndicatorSize.tab,
      dividerHeight: 0,
      labelPadding: const EdgeInsets.symmetric(horizontal: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      labelColor: scheme.onSurface,
      unselectedLabelColor: scheme.onSurfaceVariant,
      labelStyle: _labelStyle(context, selected: true),
      unselectedLabelStyle: _labelStyle(context, selected: false),
      tabs: [
        for (final s in segments)
          Tab(
            key: s.key,
            // TabBar adds its indicator weight.
            height: _height - 2,
            child: _SegmentContent(
              label: s.label,
              icon: s.icon,
              badgeCount: s.badgeCount,
              badgeSuffix: s.badgeSuffix,
              badgeTone: s.badgeTone,
            ),
          ),
      ],
    );
    // The height is fixed, like that of the app bar above.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: tabBar,
    );
  }
}

/// Value-based segmented pill control with a sliding thumb.
class AppSegmentedControl<T> extends StatelessWidget {
  const AppSegmentedControl({
    required this.value,
    required this.segments,
    required this.onChanged,
    this.expand = true,
    super.key,
  }) : assert(segments.length > 0, 'segments must not be empty');

  final T value;
  final List<AppSegmentOption<T>> segments;

  /// Null disables the control.
  final ValueChanged<T>? onChanged;

  /// Fill the available width (default) or size to the widest segment.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = segments.length;
    final index = segments.indexWhere((s) => s.value == value);
    final alignX = n == 1 || index < 0 ? 0.0 : -1 + 2 * index / (n - 1);
    final enabled = onChanged != null;

    Widget track = Container(
      height: _kTrackHeight,
      padding: const EdgeInsets.all(_kTrackPadding),
      decoration: BoxDecoration(
        color: _trackColor(scheme),
        borderRadius: BorderRadius.circular(_kTrackRadius),
      ),
      child: Stack(
        children: [
          if (index >= 0)
            Positioned.fill(
              child: AnimatedAlign(
                duration: AppMotion.durationOf(context, AppMotion.base),
                curve: AppMotion.standard,
                alignment: Alignment(alignX, 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / n,
                  heightFactor: 1,
                  child: DecoratedBox(decoration: _thumbDecoration(scheme)),
                ),
              ),
            ),
          Row(
            children: [
              for (final s in segments)
                Expanded(
                  child: _Segment(
                    label: s.label,
                    icon: s.icon,
                    selected: s.value == value,
                    onTap: enabled ? () => onChanged!(s.value) : null,
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    if (!expand) {
      track = IntrinsicWidth(child: track);
    }
    return Opacity(opacity: enabled ? 1 : 0.5, child: track);
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.onSurface : scheme.onSurfaceVariant;
    final style = _labelStyle(context, selected: selected)?.copyWith(
      color: color,
    );
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: _kSegmentHeight,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: AnimatedDefaultTextStyle(
                style: style ?? const TextStyle(),
                duration: AppMotion.durationOf(context, AppMotion.fast),
                curve: AppMotion.standard,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 16, color: color),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
