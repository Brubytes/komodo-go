import 'dart:async';

import 'package:gap/gap.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/utils/byte_format.dart';
import 'package:komodo_go/core/utils/relative_time.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/data/models/system_stats.dart';
import 'package:material_ui/material_ui.dart';

/// Current CPU, memory, disk and network usage, colored by the thresholds
/// configured for the server, and the age of the sample.
class ServerUsageCard extends StatelessWidget {
  const ServerUsageCard({
    required this.stats,
    required this.config,
    required this.ingressBytesPerSecond,
    required this.egressBytesPerSecond,
    super.key,
  });

  final SystemStats stats;
  final ServerConfig? config;
  final double? ingressBytesPerSecond;
  final double? egressBytesPerSecond;

  @override
  Widget build(BuildContext context) {
    final config = this.config;
    final load = stats.loadAverage?.one;
    final ingress = ingressBytesPerSecond;
    final egress = egressBytesPerSecond;

    final usage = RowGroup(
      children: [
        DetailUsageRow(
          icon: AppIcons.cpu,
          title: 'CPU Usage',
          value: '${stats.cpuPercent.round()}%',
          percent: stats.cpuPercent,
          detail: load == null ? '' : 'load ${load.toStringAsFixed(2)}',
          tone: usageTone(
            stats.cpuPercent,
            warning: config?.cpuWarning,
            critical: config?.cpuCritical,
          ),
        ),
        DetailUsageRow(
          icon: AppIcons.memory,
          title: 'Memory Usage',
          value: '${stats.memPercent.round()}%',
          percent: stats.memPercent,
          detail: _ofTotal(stats.memUsedGb, stats.memTotalGb),
          tone: usageTone(
            stats.memPercent,
            warning: config?.memWarning,
            critical: config?.memCritical,
          ),
        ),
        DetailUsageRow(
          icon: AppIcons.hardDrive,
          title: 'Disk Usage',
          value: '${stats.diskPercent.round()}%',
          percent: stats.diskPercent,
          detail: _ofTotal(stats.diskUsedGb, stats.diskTotalGb),
          tone: usageTone(
            stats.diskPercent,
            warning: config?.diskWarning,
            critical: config?.diskCritical,
          ),
        ),
        if (ingress != null && egress != null)
          DetailUsageRow(
            icon: AppIcons.network,
            title: 'Network',
            value:
                '↓ ${formatBytesPerSecond(ingress)}  '
                '↑ ${formatBytesPerSecond(egress)}',
          ),
      ],
    );
    if (stats.refreshTs <= 0) return usage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        usage,
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: _SampleAge(refreshTs: stats.refreshTs),
        ),
      ],
    );
  }
}

/// "Updated 5m ago". Counts on by itself: when a server stops reporting, no
/// new sample arrives to rebuild the card.
class _SampleAge extends StatefulWidget {
  const _SampleAge({required this.refreshTs});

  final int refreshTs;

  @override
  State<_SampleAge> createState() => _SampleAgeState();
}

class _SampleAgeState extends State<_SampleAge> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
    'Updated ${formatTimeAgo(widget.refreshTs)}',
    style: Theme.of(context).textTheme.bodySmall?.copyWith(
      fontSize: 13,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

String _ofTotal(double used, double total) =>
    total <= 0 ? '' : '${formatGbNumber(used)} of ${formatGigabytes(total)}';

/// Charts of the recorded samples plus the usage of every disk.
class StatsHistoryContent extends StatelessWidget {
  const StatsHistoryContent({
    required this.history,
    required this.latestStats,
    required this.granularity,
    required this.useFixedPercentScale,
    required this.onGranularityChanged,
    required this.onScaleChanged,
    this.config,
    super.key,
  });

  /// Source of the thresholds that color the disks.
  final ServerConfig? config;

  final List<HistoricalSystemStats> history;
  final SystemStats? latestStats;
  final ServerStatsGranularity granularity;
  final bool useFixedPercentScale;
  final ValueChanged<ServerStatsGranularity> onGranularityChanged;
  final ValueChanged<bool> onScaleChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final samples = [...history]
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final network = _networkRates(samples);
    final line = pillToneAccent(scheme, PillTone.info);
    final range = samples.length < 2
        ? null
        : (samples.first.timestamp, samples.last.timestamp);

    Widget percentChart(
      IconData icon,
      String title,
      double Function(HistoricalSystemStats) read,
    ) => _ChartCard(
      icon: icon,
      title: title,
      range: range,
      axis: useFixedPercentScale ? const ['100%', '50%', '0%'] : const [],
      child: SparklineChart(
        values: samples.map(read).toList(growable: false),
        color: line,
        capMinY: useFixedPercentScale ? 0 : null,
        capMaxY: useFixedPercentScale ? 100 : null,
      ),
    );

    final disks = latestStats?.disks ?? const <SingleDiskUsage>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupHeader(
          icon: AppIcons.stats,
          title: 'Historical',
          padding: const EdgeInsets.fromLTRB(4, 0, 0, 8),
          trailing: _HistoryMenu(
            granularity: granularity,
            useFixedPercentScale: useFixedPercentScale,
            onGranularityChanged: onGranularityChanged,
            onScaleChanged: onScaleChanged,
          ),
        ),
        if (samples.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'No historical samples yet. Enable stats monitoring on this '
              'server and Komodo will keep samples here.',
              style: textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          )
        else ...[
          percentChart(AppIcons.cpu, 'CPU', (s) => s.cpuPercent),
          const Gap(12),
          percentChart(AppIcons.memory, 'Memory', (s) => s.memPercent),
          const Gap(12),
          percentChart(AppIcons.hardDrive, 'Disk', (s) => s.diskPercent),
          const Gap(12),
          _ChartCard(
            icon: AppIcons.network,
            title: 'Network',
            range: range,
            trailing:
                '↓ ${formatBytesPerSecond(network.ingress.last)}  '
                '↑ ${formatBytesPerSecond(network.egress.last)}',
            child: DualSparklineChart(
              aValues: network.ingress,
              bValues: network.egress,
              aColor: line,
              bColor: pillToneAccent(scheme, PillTone.unknown),
            ),
          ),
        ],
        if (disks.isNotEmpty) ...[
          const Gap(20),
          const GroupHeader(icon: AppIcons.hardDrive, title: 'Disks'),
          RowGroup(
            children: [
              for (final disk in disks)
                _DiskRow(disk: disk, history: samples, config: config),
            ],
          ),
        ],
      ],
    );
  }

  ({List<double> ingress, List<double> egress}) _networkRates(
    List<HistoricalSystemStats> history,
  ) {
    if (history.isEmpty) return (ingress: const [], egress: const []);
    final ingress = <double>[0];
    final egress = <double>[0];
    for (var index = 1; index < history.length; index++) {
      final previous = history[index - 1];
      final current = history[index];
      final seconds =
          current.timestamp.difference(previous.timestamp).inMilliseconds /
          1000;
      if (seconds <= 0) {
        ingress.add(0);
        egress.add(0);
        continue;
      }
      final ingressDelta =
          current.networkIngressBytes - previous.networkIngressBytes;
      final egressDelta =
          current.networkEgressBytes - previous.networkEgressBytes;
      ingress.add(ingressDelta >= 0 ? ingressDelta / seconds : 0);
      egress.add(egressDelta >= 0 ? egressDelta / seconds : 0);
    }
    return (ingress: ingress, egress: egress);
  }
}

/// Sample interval and chart scale behind one button.
class _HistoryMenu extends StatelessWidget {
  const _HistoryMenu({
    required this.granularity,
    required this.useFixedPercentScale,
    required this.onGranularityChanged,
    required this.onScaleChanged,
  });

  final ServerStatsGranularity granularity;
  final bool useFixedPercentScale;
  final ValueChanged<ServerStatsGranularity> onGranularityChanged;
  final ValueChanged<bool> onScaleChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Interval and scale',
      onSelected: (apply) => apply(),
      itemBuilder: (_) => [
        for (final value in ServerStatsGranularity.values)
          CheckedPopupMenuItem(
            value: () => onGranularityChanged(value),
            checked: value == granularity,
            child: Text(value.label),
          ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(
          value: () => onScaleChanged(!useFixedPercentScale),
          checked: useFixedPercentScale,
          child: const Text('Scale 0 to 100%'),
        ),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              granularity.label,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const Gap(6),
            Icon(Icons.expand_more, size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.icon,
    required this.title,
    required this.child,
    this.range,
    this.axis = const [],
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget child;
  final (DateTime, DateTime)? range;

  /// Labels from top to bottom; empty for an automatic scale.
  final List<String> axis;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final label = textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final range = this.range;
    // The chart keeps its height, so its axis labels grow only up to a point.
    final axisScaler = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: 2);
    final localizations = MaterialLocalizations.of(context);

    String stamp(DateTime time) {
      final local = time.toLocal();
      final clock = localizations.formatTimeOfDay(
        TimeOfDay.fromDateTime(local),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );
      final sameDay =
          range != null && range.$2.difference(range.$1).inHours < 24;
      return sameDay
          ? clock
          : '${localizations.formatShortMonthDay(local)}, $clock';
    }

    return AppCardSurface(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: scheme.onSurfaceVariant),
              const Gap(10),
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  children: [
                    Text(
                      title,
                      style: textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (trailing case final text?)
                      Text(
                        text,
                        style: textTheme.bodySmall?.copyWith(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const Gap(8),
          SizedBox(
            height: 110,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (axis.isNotEmpty) ...[
                  Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final text in axis)
                        Text(text, style: label, textScaler: axisScaler),
                    ],
                  ),
                  const Gap(4),
                ],
                Expanded(child: child),
              ],
            ),
          ),
          if (range != null)
            Padding(
              padding: EdgeInsets.only(
                left: axis.isEmpty ? 6 : axisScaler.scale(34) + 4,
                top: 2,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: Text(stamp(range.$1), style: label)),
                  const Gap(8),
                  Flexible(
                    child: Text(
                      stamp(range.$2),
                      textAlign: TextAlign.end,
                      style: label,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DiskRow extends StatelessWidget {
  const _DiskRow({
    required this.disk,
    required this.history,
    required this.config,
  });

  final SingleDiskUsage disk;
  final List<HistoricalSystemStats> history;
  final ServerConfig? config;

  @override
  Widget build(BuildContext context) {
    final percent = disk.totalGb > 0 ? disk.usedGb / disk.totalGb * 100 : 0.0;
    final values = <double>[];
    for (final sample in history) {
      for (final past in sample.disks) {
        if (past.mount == disk.mount && past.totalGb > 0) {
          values.add(past.usedGb / past.totalGb * 100);
          break;
        }
      }
    }
    return DetailUsageRow(
      icon: AppIcons.hardDrive,
      title: [
        if (disk.mount.isEmpty) 'Unknown mount' else disk.mount,
        if (disk.fileSystem.isNotEmpty) disk.fileSystem,
      ].join(' · '),
      value: '${percent.round()}%',
      percent: percent,
      detail: _ofTotal(disk.usedGb, disk.totalGb),
      tone: usageTone(
        percent,
        warning: config?.diskWarning,
        critical: config?.diskCritical,
      ),
      child: values.length < 2
          ? null
          : SizedBox(
              height: 44,
              width: double.infinity,
              child: SparklineChart(
                values: values,
                color: pillToneAccent(
                  Theme.of(context).colorScheme,
                  PillTone.info,
                ),
                capMinY: 0,
                capMaxY: 100,
              ),
            ),
    );
  }
}
