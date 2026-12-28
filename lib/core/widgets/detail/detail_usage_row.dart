import 'package:gap/gap.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_usage_line.dart';
import 'package:material_ui/material_ui.dart';

/// Tone of a usage percentage. Falls back to default thresholds unless both
/// are configured; Komodo reports 0 for "not configured".
PillTone usageTone(double percent, {double? warning, double? critical}) {
  final configured = (warning ?? 0) > 0 && (critical ?? 0) > 0;
  return percent >= (configured ? critical! : 90)
      ? PillTone.alert
      : percent >= (configured ? warning! : 75)
      ? PillTone.warning
      : PillTone.success;
}

/// Row of a usage card: name, colored percentage, neutral bar and the
/// absolute numbers next to it. Belongs in a `RowGroup`.
class DetailUsageRow extends StatelessWidget {
  const DetailUsageRow({
    required this.icon,
    required this.title,
    required this.value,
    this.percent,
    this.detail = '',
    this.tone = PillTone.success,
    this.child,
    super.key,
  });

  final IconData icon;
  final String title;

  /// Shown on the right, usually the percentage.
  final String value;

  /// 0 to 100. The bar is left out when unknown.
  final double? percent;

  /// Absolute numbers, e.g. `11.8 of 32 GB`.
  final String detail;
  final PillTone tone;

  /// Extra content below the bar, e.g. a chart.
  final Widget? child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _build(context, constraints.maxWidth),
  );

  static double _textWidth(BuildContext context, Text text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text.data,
        style: DefaultTextStyle.of(context).style.merge(text.style),
      ),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  Widget _build(BuildContext context, double maxWidth) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final percent = this.percent;
    final child = this.child;
    final large = usesLargeText(context);

    final titleText = Text(
      title,
      maxLines: large ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: textTheme.titleSmall?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
    );
    final valueText = Text(
      value,
      style: textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: percent == null
            ? scheme.onSurface
            : pillToneForeground(scheme, tone),
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final detailText = detail.isEmpty
        ? null
        : Text(
            detail,
            style: textTheme.bodySmall?.copyWith(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          );

    // Icon, gaps and padding of the title line take 77. The title must stay
    // readable, so a detail that would squeeze it goes below the bar.
    final detailBelow =
        detailText != null &&
        [
              titleText,
              detailText,
              valueText,
            ].fold<double>(80, (sum, t) => sum + _textWidth(context, t)) >
            maxWidth;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: scheme.onSurfaceVariant),
              const Gap(10),
              // Free-form values such as network rates can be as wide as the
              // row, so they move to their own line when they don't fit.
              if (large || percent == null)
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    children: [titleText, valueText],
                  ),
                )
              else ...[
                Expanded(child: titleText),
                // Beside the title, not the bar, so all bars of a group have
                // the same length and can be compared.
                if (detailText != null && !detailBelow) ...[
                  const Gap(10),
                  detailText,
                ],
                const Gap(10),
                valueText,
              ],
            ],
          ),
          if (percent != null) ...[
            const Gap(8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (percent / 100).clamp(0.0, 1.0),
                minHeight: 7,
                color: scheme.onSurface.withValues(alpha: 0.85),
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
            if (detailText != null && (large || detailBelow)) ...[
              const Gap(6),
              detailText,
            ],
          ],
          if (child != null) ...[const Gap(10), child],
        ],
      ),
    );
  }
}

/// Muted label on the left, value on the right. Belongs in a `RowGroup`.
class DetailValueRow extends StatelessWidget {
  const DetailValueRow({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodyMedium;
    final large = usesLargeText(context);
    final labelText = Text(
      label,
      style: style?.copyWith(color: scheme.onSurfaceVariant),
    );
    final valueText = SelectableText(
      value,
      textAlign: large ? TextAlign.start : TextAlign.end,
      style: style?.copyWith(fontWeight: FontWeight.w500),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: large
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [labelText, valueText],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labelText,
                const Gap(16),
                Expanded(child: valueText),
              ],
            ),
    );
  }
}
