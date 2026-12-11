import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/builds/build_updates_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/utils/relative_time.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/empty_state_view.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:material_ui/material_ui.dart';

/// Shows historical versions (`ListBuildVersions`) and 30-day build activity
/// (`GetBuildMonthlyStats`).
class BuildObservabilityCard extends ConsumerWidget {
  const BuildObservabilityCard({required this.buildId, super.key});

  final String buildId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final versionsAsync = ref.watch(buildVersionsProvider(buildId));
    final statsAsync = ref.watch(buildMonthlyStatsProvider);
    final versions = versionsAsync.value ?? const <BuildVersionEntry>[];
    final stats = statsAsync.value;

    final summaryParts = <String>[
      if (versions.isNotEmpty)
        '${versions.length} ${versions.length == 1 ? 'version' : 'versions'}',
      if (stats != null && stats.totalCount > 0)
        '${stats.totalCount.round()} builds / 30d',
    ];

    return DetailSubCard(
      key: const ValueKey('build_observability_card'),
      title: 'Versions & Monthly Stats',
      icon: AppIcons.history,
      collapsible: true,
      summary: summaryParts.isEmpty
          ? 'No history yet'
          : summaryParts.join(' · '),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (versions.isNotEmpty) ...[
            Text(
              'Built versions',
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const Gap(8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in versions.take(12))
                  ValuePill(
                    label: 'v${entry.version.label}',
                    value: entry.ts > 0 ? formatTimeAgo(entry.ts) : 'built',
                  ),
              ],
            ),
          ] else
            Text(
              versionsAsync.isLoading
                  ? 'Loading build versions…'
                  : 'No published versions yet.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          if (stats != null) ...[
            const Gap(14),
            Text(
              '30-day build activity (Core)',
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const Gap(8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ValuePill(
                  label: 'Builds',
                  value: stats.totalCount.round().toString(),
                ),
                ValuePill(
                  label: 'Total time',
                  value: _formatSeconds(stats.totalTime),
                ),
              ],
            ),
            if (stats.days.length >= 2) ...[
              const Gap(10),
              DetailHistoryRow(
                label: 'Daily builds',
                value: '${stats.totalCount.round()} total',
                child: SparklineChart(
                  values: [for (final d in stats.days) d.count],
                  color: AppTokens.resourceBuilds,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  String _formatSeconds(double seconds) {
    final total = seconds.round();
    if (total < 60) return '${total}s';
    final mins = total ~/ 60;
    final rem = total % 60;
    if (mins < 60) return rem == 0 ? '${mins}m' : '${mins}m ${rem}s';
    final hours = mins ~/ 60;
    final remMins = mins % 60;
    return remMins == 0 ? '${hours}h' : '${hours}h ${remMins}m';
  }
}

/// Recent build execution updates (`ListUpdates` / `GetUpdate`) with inline
/// stage log output for the latest run.
class BuildExecutionLogsSection extends ConsumerWidget {
  const BuildExecutionLogsSection({required this.buildId, super.key});

  final String buildId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updatesAsync = ref.watch(buildUpdatesProvider(buildId));
    final updates = updatesAsync.value ?? const <UpdateListItem>[];
    final latestRun = updates.isNotEmpty ? updates.first : null;
    final latestDetailAsync = latestRun == null
        ? null
        : ref.watch(buildUpdateDetailProvider(latestRun.id));
    final latestDetail = latestDetailAsync?.value;

    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return DetailSubCard(
      key: const ValueKey('build_execution_logs_card'),
      title: 'Build Execution Logs',
      icon: AppIcons.logs,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (updatesAsync.isLoading && updates.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (updates.isEmpty)
            const EmptyStateView.inline(
              icon: AppIcons.logs,
              title: 'No build runs recorded yet',
              message: 'Run this build to inspect execution logs here.',
            )
          else ...[
            for (var i = 0; i < updates.take(5).length; i++) ...[
              if (i > 0) const Divider(height: 1),
              _BuildUpdateRow(update: updates[i]),
            ],
            if (latestDetail != null && latestDetail.logs.isNotEmpty) ...[
              const Gap(12),
              Text(
                'Latest run output',
                style: textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Gap(8),
              for (final log in latestDetail.logs) ...[
                if (log.stage.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            log.stage,
                            style: textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        StatusPill.onOff(
                          isOn: log.success,
                          onLabel: 'Ok',
                          offLabel: 'Failed',
                        ),
                      ],
                    ),
                  ),
                if (log.stdout.trim().isNotEmpty) ...[
                  DetailCodeBlock(
                    code: log.stdout.trim(),
                    maxHeight: 240,
                    tabletMaxHeight: 360,
                  ),
                  const Gap(8),
                ],
                if (log.stderr.trim().isNotEmpty) ...[
                  DetailCodeBlock(
                    code: log.stderr.trim(),
                    maxHeight: 200,
                    tabletMaxHeight: 320,
                  ),
                  const Gap(8),
                ],
              ],
            ],
          ],
        ],
      ),
    );
  }
}

class _BuildUpdateRow extends StatelessWidget {
  const _BuildUpdateRow({required this.update});

  final UpdateListItem update;

  @override
  Widget build(BuildContext context) {
    final tone = switch (update.status) {
      UpdateStatus.running || UpdateStatus.queued => PillTone.warning,
      UpdateStatus.success => PillTone.success,
      UpdateStatus.failed => PillTone.alert,
      UpdateStatus.canceled || UpdateStatus.unknown => PillTone.neutral,
    };
    final label = switch (update.status) {
      UpdateStatus.running => 'Running',
      UpdateStatus.queued => 'Queued',
      UpdateStatus.success => 'Success',
      UpdateStatus.failed => 'Failed',
      UpdateStatus.canceled => 'Canceled',
      UpdateStatus.unknown => 'Unknown',
    };

    return InkWell(
      onTap: () => context.push('${AppRoutes.updateDetails}/${update.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    update.operation,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Gap(2),
                  Text(
                    [
                      if (update.startTs > 0) formatTimeAgo(update.startTs),
                      if (update.username.trim().isNotEmpty) update.username,
                    ].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            TextPill(label: label, tone: tone),
            const Gap(6),
            Icon(
              AppIcons.chevron,
              size: 16,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
