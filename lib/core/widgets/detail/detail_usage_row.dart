import 'package:gap/gap.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:material_ui/material_ui.dart';

/// Tone of a usage percentage. Thresholds of 0 mean "not configured".
PillTone usageTone(
  double percent, {
  double warning = 75,
  double critical = 90,
}) => critical > 0 && percent >= critical
    ? PillTone.alert
    : warning > 0 && percent >= warning
    ? PillTone.warning
    : PillTone.success;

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
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final percent = this.percent;
    final child = this.child;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: scheme.onSurfaceVariant),
              const Gap(10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Gap(10),
              Text(
                value,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: percent == null
                      ? scheme.onSurface
                      : pillToneForeground(scheme, tone),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (percent != null) ...[
            const Gap(8),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: (percent / 100).clamp(0.0, 1.0),
                      minHeight: 7,
                      color: scheme.onSurface.withValues(alpha: 0.85),
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                ),
                if (detail.isNotEmpty) ...[
                  const Gap(10),
                  Text(
                    detail,
                    style: textTheme.bodySmall?.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: style?.copyWith(color: scheme.onSurfaceVariant)),
          const Gap(16),
          Expanded(
            child: SelectableText(
              value,
              textAlign: TextAlign.end,
              style: style?.copyWith(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
