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
              trailing: servers.isEmpty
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

    return InkWell(
      borderRadius: RowGroupItem.radiusOf(context),
      onTap: () => unawaited(
        context.push(
          resourceDetailRoute(AppRoutes.servers, server.id, name: server.name),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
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
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(fontSize: 15),
              ),
            ),
            const Gap(8),
            Row(
              spacing: _columnGap,
              children: [
                _MiniUsage(label: 'CPU', percent: stats?.cpuPercent),
                _MiniUsage(label: 'Memory', percent: stats?.memPercent),
                _MiniUsage(label: 'Disk', percent: stats?.diskPercent),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniUsage extends StatelessWidget {
  const _MiniUsage({required this.label, required this.percent});

  final String label;
  final double? percent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final percent = this.percent;
    final tone = percent == null ? PillTone.neutral : usageTone(percent);
    // Quiet until a value needs attention.
    final notable = tone == PillTone.alert || tone == PillTone.warning;
    return Semantics(
      label:
          '$label ${percent == null ? 'unavailable' : '${percent.round()}%'}',
      excludeSemantics: true,
      child: SizedBox(
        width: _columnWidth(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              percent == null ? '–' : '${percent.round()}%',
              maxLines: 1,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontSize: 13,
                color: percent == null
                    ? scheme.onSurfaceVariant
                    : notable
                    ? pillToneForeground(scheme, tone)
                    : scheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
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
      ),
    );
  }
}
