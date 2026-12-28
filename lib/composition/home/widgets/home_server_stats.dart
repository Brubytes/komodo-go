import 'dart:async';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/home/widgets/home_sections.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/resource_routes.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/detail/detail_usage_row.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/servers/presentation/widgets/server_card.dart';
import 'package:material_ui/material_ui.dart';

const double _columnGap = 10;

double _columnWidth(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(38).clamp(38, 60);

/// Whether the text is too large for a name and three columns on one line.
bool _stacked(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 12;

/// CPU, memory and disk usage of every server, like the table on the web
/// dashboard.
class HomeServerStats extends ConsumerWidget {
  const HomeServerStats({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final label = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return HomeAsyncSection<List<Server>>(
      value: ref.watch(serversProvider),
      skeletonHeight: 200,
      error: (e) => HomeErrorTile(message: e.toString()),
      data: (all) {
        final servers = [
          for (final server in all)
            if (!server.template) server,
        ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GroupHeader(
              icon: AppIcons.stats,
              title: 'Server Stats',
              padding: const EdgeInsets.fromLTRB(4, 0, 14, 10),
              trailing: servers.isEmpty || _stacked(context)
                  ? null
                  : Row(
                      spacing: _columnGap,
                      children: [
                        for (final name in const ['CPU', 'Mem', 'Disk'])
                          SizedBox(
                            width: _columnWidth(context),
                            child: Text(
                              name,
                              textAlign: TextAlign.end,
                              style: label,
                            ),
                          ),
                      ],
                    ),
            ),
            if (servers.isEmpty)
              const HomeEmptyListTile(
                icon: AppIcons.server,
                message: 'No servers yet',
              )
            else
              RowGroup(
                children: [
                  for (final server in servers)
                    _ServerStatsRow(key: ValueKey(server.id), server: server),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// Watches only its own server's stats.
class _ServerStatsRow extends ConsumerWidget {
  const _ServerStatsRow({required this.server, super.key});

  final Server server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final online = server.state == ServerState.ok;
    final statsAsync = ref.watch(serverStatsProvider(server.id));
    final stats = online && !statsAsync.hasError ? statsAsync.value : null;
    // The list has no thresholds; the detail colors usage by them as well.
    final config = online
        ? ref.watch(serverDetailProvider(server.id)).value?.config
        : null;
    final stacked = _stacked(context);

    final usage = [
      _MiniUsage(
        label: 'CPU',
        semanticLabel: 'CPU',
        percent: stats?.cpuPercent,
        warning: config?.cpuWarning,
        critical: config?.cpuCritical,
      ),
      _MiniUsage(
        label: 'Mem',
        semanticLabel: 'Memory',
        percent: stats?.memPercent,
        warning: config?.memWarning,
        critical: config?.memCritical,
      ),
      _MiniUsage(
        label: 'Disk',
        semanticLabel: 'Disk',
        percent: stats?.diskPercent,
        warning: config?.diskWarning,
        critical: config?.diskCritical,
      ),
    ];
    final name = Row(
      children: [
        Icon(
          AppIcons.server,
          size: 19,
          color: pillToneAccent(scheme, serverStateTone(server.state)),
          semanticLabel: serverStatusSpec(server.state).label,
        ),
        const Gap(12),
        Expanded(
          child: Text(
            server.name,
            maxLines: stacked ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(fontSize: 15),
          ),
        ),
      ],
    );

    return InkWell(
      borderRadius: RowGroupItem.radiusOf(context),
      onTap: () => unawaited(
        context.push(
          resourceDetailRoute(AppRoutes.servers, server.id, name: server.name),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  name,
                  Row(
                    spacing: _columnGap,
                    children: [for (final item in usage) Expanded(child: item)],
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: name),
                  const Gap(8),
                  Row(
                    spacing: _columnGap,
                    children: [
                      for (final item in usage)
                        SizedBox(width: _columnWidth(context), child: item),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class _MiniUsage extends StatelessWidget {
  const _MiniUsage({
    required this.label,
    required this.semanticLabel,
    required this.percent,
    required this.warning,
    required this.critical,
  });

  /// Shown only when the table has no column headings.
  final String label;
  final String semanticLabel;
  final double? percent;
  final double? warning;
  final double? critical;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final percent = this.percent;
    final tone = percent == null
        ? PillTone.neutral
        : usageTone(percent, warning: warning, critical: critical);
    final stacked = _stacked(context);
    final textTheme = Theme.of(context).textTheme;
    // Quiet until a value needs attention.
    final notable = tone == PillTone.alert || tone == PillTone.warning;
    return Semantics(
      label:
          '$semanticLabel ${percent == null ? 'unavailable' : '${percent.round()}%'}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: stacked
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          if (stacked)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              percent == null ? '–' : '${percent.round()}%',
              maxLines: 1,
              style: textTheme.bodyMedium?.copyWith(
                fontSize: 13,
                color: percent == null
                    ? scheme.onSurfaceVariant
                    : notable
                    ? pillToneForeground(scheme, tone)
                    : scheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const Gap(4),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: ((percent ?? 0) / 100).clamp(0.0, 1.0),
              minHeight: 4,
              color: notable
                  ? pillToneAccent(scheme, tone)
                  : scheme.onSurfaceVariant,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}
