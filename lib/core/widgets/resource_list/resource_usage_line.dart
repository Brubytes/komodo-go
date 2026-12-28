import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:material_ui/material_ui.dart';

/// Whether the text size asks for stacked lines instead of a compact row.
bool usesLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 14;

/// Second line of a container or service row: a fact on the left, CPU and
/// memory usage aligned on the right.
class ResourceUsageLine extends StatelessWidget {
  const ResourceUsageLine({
    this.leading,
    this.cpu = '',
    this.memory = '',
    super.key,
  });

  final Widget? leading;

  /// CPU usage as reported by Docker, e.g. `3.8%`.
  final String cpu;

  /// Memory usage as reported by Docker, e.g. `512MiB / 32GiB`.
  final String memory;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: 13,
      color: scheme.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final used = formatDockerUsedMemory(memory);

    Widget metric(IconData icon, String label, String value) => Semantics(
      label: '$label $value',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: scheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(value, maxLines: 1, style: style),
        ],
      ),
    );

    if (usesLargeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ?leading,
          Wrap(
            spacing: 14,
            children: [
              if (cpu.trim().isNotEmpty)
                metric(AppIcons.cpu, 'CPU', cpu.trim()),
              if (used.isNotEmpty) metric(AppIcons.memory, 'Memory', used),
            ],
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: leading ?? const SizedBox.shrink()),
        if (cpu.trim().isNotEmpty) ...[
          const SizedBox(width: 10),
          metric(AppIcons.cpu, 'CPU', cpu.trim()),
        ],
        if (used.isNotEmpty) ...[
          const SizedBox(width: 10),
          metric(AppIcons.memory, 'Memory', used),
        ],
      ],
    );
  }
}

/// `512MiB / 32GiB` → `512 MiB`.
String formatDockerUsedMemory(String memUsage) => memUsage
    .split('/')
    .first
    .trim()
    .replaceFirstMapped(
      RegExp(r'^([\d.]+)\s*([A-Za-z]+)$'),
      (match) => '${match[1]} ${match[2]}',
    );

/// Icon and name of an image for [ResourceUsageLine].
class ResourceImageLabel extends StatelessWidget {
  const ResourceImageLabel({required this.image, super.key});

  final String image;

  @override
  Widget build(BuildContext context) =>
      ResourceIconLabel(icon: AppIcons.image, label: image);
}
