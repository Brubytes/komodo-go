import 'package:gap/gap.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/detail/detail_usage_row.dart';
import 'package:komodo_go/features/containers/data/models/container.dart';
import 'package:material_ui/material_ui.dart';

/// Display form of an image reference: registry-less `owner/name:tag`.
///
/// - Strips the registry host (anything with a `.`/`:` or `localhost` before
///   the first `/`) and a leading `library/`.
/// - The name is never empty; falls back to the raw reference.
/// - Long hash/digest tags are shortened: `sha256:<12>` digests keep their
///   `@sha256:` form, other tags longer than 20 chars keep 12 chars + `…`.
String formatContainerImage(String image) {
  final raw = image.trim();
  var ref = raw;
  String? digest;
  final at = ref.indexOf('@');
  if (at >= 0) {
    digest = ref.substring(at + 1);
    ref = ref.substring(0, at);
  }
  String? tag;
  final slash = ref.lastIndexOf('/');
  final colon = ref.indexOf(':', slash + 1);
  if (colon >= 0) {
    tag = ref.substring(colon + 1);
    ref = ref.substring(0, colon);
  }
  // `name:sha256:abc` is really a digest.
  if (digest == null && tag != null && tag.startsWith('sha256:')) {
    digest = tag;
    tag = null;
  }

  final parts = ref.split('/').where((p) => p.isNotEmpty).toList();
  if (parts.length > 1) {
    final first = parts.first;
    if (first.contains('.') || first.contains(':') || first == 'localhost') {
      parts.removeAt(0);
    }
  }
  if (parts.length > 1 && parts.first == 'library') parts.removeAt(0);
  var name = parts.join('/');
  if (name.isEmpty) name = raw;

  if (digest != null && digest.isNotEmpty) {
    final colonAt = digest.indexOf(':');
    final algo = colonAt >= 0 ? digest.substring(0, colonAt + 1) : '';
    final hash = colonAt >= 0 ? digest.substring(colonAt + 1) : digest;
    final short = hash.length > 12 ? hash.substring(0, 12) : hash;
    return '$name@$algo$short';
  }
  if (tag == null || tag.isEmpty) return name;
  final shortTag = tag.length > 20 ? '${tag.substring(0, 12)}…' : tag;
  return '$name:$shortTag';
}

/// Short label for a port: `3086→80/tcp`, or `80/tcp` when not published.
String formatContainerPort(ContainerPort port) {
  final type = port.type == PortType.unknown ? '' : '/${port.type.name}';
  final public = port.publicPort;
  return public == null
      ? '${port.privatePort}$type'
      : '$public→${port.privatePort}$type';
}

/// Compact 2x2 grid: CPU / Memory meters and Net / Block I/O values.
class ContainerMetricsGrid extends StatelessWidget {
  const ContainerMetricsGrid({
    required this.stats,
    required this.showIo,
    super.key,
  });

  final bool showIo;

  final ContainerStats stats;

  /// Whether [stats] has anything worth showing.
  static bool hasData(ContainerStats s) =>
      s.cpuPercentValue != null ||
      s.memPercentValue != null ||
      s.memUsage.trim().isNotEmpty ||
      s.netIo.trim().isNotEmpty ||
      s.blockIo.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final cpu = stats.cpuPercentValue;
    final mem = stats.memPercentValue;
    final memText = stats.memUsage.replaceAll(' / ', '/').trim();
    final memValue = [
      if (memText.isNotEmpty) memText,
      if (mem != null) '${mem.toStringAsFixed(0)}%',
    ].join(' · ');

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Meter(
                label: 'CPU',
                value: cpu == null ? '-' : '${cpu.toStringAsFixed(1)}%',
                percent: cpu,
              ),
            ),
            const Gap(AppSpacing.lg),
            Expanded(
              child: _Meter(
                label: 'MEM',
                value: memValue.isEmpty ? '-' : memValue,
                percent: mem,
              ),
            ),
          ],
        ),
        if (showIo &&
            (stats.netIo.trim().isNotEmpty ||
                stats.blockIo.trim().isNotEmpty)) ...[
          const Gap(AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _IoStat(
                  icon: AppIcons.network,
                  first: '↓',
                  second: '↑',
                  raw: stats.netIo,
                ),
              ),
              const Gap(AppSpacing.lg),
              Expanded(
                child: _IoStat(
                  icon: AppIcons.logs,
                  first: 'R',
                  second: 'W',
                  raw: stats.blockIo,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Meter extends StatelessWidget {
  const _Meter({required this.label, required this.value, this.percent});

  final String label;
  final String value;
  final double? percent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final p = percent;
    // Gray until the value needs attention, like the web's usage bars.
    final tone = p == null ? PillTone.success : usageTone(p);
    final color = tone == PillTone.success
        ? scheme.onSurfaceVariant
        : pillToneAccent(scheme, tone);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
            ),
            const Gap(6),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const Gap(4),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: p == null ? 0 : (p / 100).clamp(0.0, 1.0),
            minHeight: 4,
            color: color,
            backgroundColor: scheme.surfaceContainerHighest,
          ),
        ),
      ],
    );
  }
}

class _IoStat extends StatelessWidget {
  const _IoStat({
    required this.icon,
    required this.first,
    required this.second,
    required this.raw,
  });

  final IconData icon;
  final String first;
  final String second;
  final String raw;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );
    final parts = raw.split('/').map((s) => s.trim()).toList();
    final a = parts.isNotEmpty && parts[0].isNotEmpty ? parts[0] : '-';
    final b = parts.length > 1 && parts[1].isNotEmpty ? parts[1] : '-';
    return Row(
      children: [
        Icon(icon, size: 14, color: scheme.onSurfaceVariant),
        const Gap(6),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('$first $a  $second $b', maxLines: 1, style: style),
            ),
          ),
        ),
      ],
    );
  }
}
