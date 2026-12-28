import 'package:gap/gap.dart';
import 'package:komodo_go/core/theme/status_colors.dart';
import 'package:material_ui/material_ui.dart';

/// State tone. [info] and [unknown] match the web's "Neutral" (blue) and
/// "Unknown" (purple) intentions; [neutral] is plain gray for non-state facts.
enum PillTone { success, neutral, warning, alert, info, unknown }

/// Text color for [tone].
Color pillToneForeground(ColorScheme scheme, PillTone tone) => switch (tone) {
  PillTone.success => scheme.statusSuccess,
  PillTone.warning => scheme.statusWarning,
  PillTone.alert => scheme.statusCritical,
  PillTone.info => scheme.statusNeutral,
  PillTone.unknown => scheme.statusUnknown,
  PillTone.neutral => scheme.onSurfaceVariant,
};

/// The web's own state color for [tone]: icons, charts and indicators.
Color pillToneAccent(ColorScheme scheme, PillTone tone) => switch (tone) {
  PillTone.success => scheme.stateGood,
  PillTone.warning => scheme.stateWarning,
  PillTone.alert => scheme.stateCritical,
  PillTone.info => scheme.stateNeutral,
  PillTone.unknown => scheme.stateUnknown,
  PillTone.neutral => scheme.onSurfaceVariant,
};

/// Tinted background for pills, banners and detail headers.
Color pillToneContainer(ColorScheme scheme, PillTone tone) =>
    tone == PillTone.neutral
    ? scheme.surfaceContainerHighest
    : scheme.stateContainer(pillToneAccent(scheme, tone));

/// Compact uppercase state label, as in the web's tables ("RUNNING").
class StatePill extends StatelessWidget {
  const StatePill({required this.label, required this.tone, super.key});

  final String label;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: pillToneContainer(scheme, tone),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label.toUpperCase(),
          maxLines: 1,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: pillToneForeground(scheme, tone),
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }
}

class TextPill extends StatelessWidget {
  const TextPill({
    required this.label,
    super.key,
    this.icon,
    this.tone = PillTone.neutral,
  });

  final String label;
  final IconData? icon;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = pillToneContainer(scheme, tone);
    final fg = tone == PillTone.neutral
        ? scheme.onSurface
        : pillToneForeground(scheme, tone);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: icon == null
          ? Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: fg),
                const Gap(6),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({
    required this.label,
    required this.icon,
    required this.tone,
    super.key,
  });

  factory StatusPill.onOff({
    required bool isOn,
    required String onLabel,
    required String offLabel,
    PillTone onTone = PillTone.success,
    PillTone offTone = PillTone.neutral,
    IconData onIcon = Icons.check_circle,
    IconData offIcon = Icons.cancel,
  }) {
    return StatusPill(
      label: isOn ? onLabel : offLabel,
      tone: isOn ? onTone : offTone,
      icon: isOn ? onIcon : offIcon,
    );
  }

  final String label;
  final IconData icon;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = pillToneContainer(scheme, tone);
    final iconColor = pillToneForeground(scheme, tone);
    final fg = tone == PillTone.neutral ? scheme.onSurface : iconColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: iconColor),
          const Gap(6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class ValuePill extends StatelessWidget {
  const ValuePill({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Gap(6),
          Text(
            value,
            style: textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}
