import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/builds/build_updates_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/utils/relative_time.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/empty_state_view.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/notifications/data/models/resource_target.dart';
import 'package:komodo_go/features/notifications/data/models/update_detail.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/notifications/presentation/views/notifications/notifications_sections.dart';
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
                  color: pillToneAccent(
                    Theme.of(context).colorScheme,
                    PillTone.info,
                  ),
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

/// Recent runs of a build (`ListUpdates`). A failed latest run comes first
/// with the error taken from its log (`GetUpdate`).
class BuildExecutionLogsSection extends ConsumerWidget {
  const BuildExecutionLogsSection({
    required this.buildId,
    this.failed = false,
    super.key,
  });

  final bool failed;

  final String buildId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updatesAsync = ref.watch(buildUpdatesProvider(buildId));
    final updates = [
      for (final item in updatesAsync.value ?? const <UpdateListItem>[])
        if (item.target?.type == ResourceTargetType.build &&
            item.target?.id == buildId &&
            item.operation == 'RunBuild' &&
            item.id.trim().isNotEmpty)
          item,
    ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final latestRun = updates.firstOrNull;
    // Never present an older failure as the current one when state and
    // history disagree, or timestamps cannot distinguish the runs.
    final identified =
        latestRun != null &&
        (!failed ||
            (latestRun.status == UpdateStatus.failed &&
                (updates.length == 1 ||
                    (updates.last.startTs > 0 &&
                        latestRun.timestamp != updates[1].timestamp))));
    final latestDetailAsync = !identified || !failed
        ? null
        : ref.watch(buildUpdateDetailProvider(latestRun.id));
    final detail = latestDetailAsync?.value;
    final failure =
        detail != null &&
            detail.id == latestRun?.id &&
            detail.target?.type == ResourceTargetType.build &&
            detail.target?.id == buildId &&
            detail.operation == latestRun?.operation &&
            detail.status == UpdateStatus.failed
        ? detail
        : null;

    if (updates.isEmpty) {
      return switch (updatesAsync) {
        AsyncValue(isLoading: true) => const DetailTabSkeleton(count: 1),
        AsyncValue(hasError: true) => TextButton(
          onPressed: () => ref.invalidate(buildUpdatesProvider(buildId)),
          child: const Text('Could not load build history. Retry'),
        ),
        _ => EmptyStateView.inline(
          icon: AppIcons.logs,
          title: 'No build runs recorded yet',
          message: failed
              ? 'No execution was found for this failure.'
              : 'Run this build to see its log here.',
        ),
      };
    }

    final Widget? notice;
    if (latestDetailAsync?.isLoading ?? false) {
      notice = const LinearProgressIndicator();
    } else if (latestDetailAsync?.hasError ?? false) {
      notice = TextButton(
        onPressed: () =>
            ref.invalidate(buildUpdateDetailProvider(latestRun!.id)),
        child: const Text('Could not load the build log. Retry'),
      );
    } else if (failed && failure == null) {
      notice = const Text(
        'Could not identify the failed run. Select a run below.',
      );
    } else {
      notice = null;
    }
    final others = updates.where((u) => u.id != failure?.id).take(10);

    return Column(
      key: const ValueKey('build_execution_logs_card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (failure != null) _FailureCard(detail: failure),
        if (notice != null) ...[notice, const Gap(12)],
        if (others.isNotEmpty) ...[
          if (failure != null) ...[
            const Gap(20),
            const GroupHeader(icon: AppIcons.history, title: 'Earlier updates'),
          ],
          RowGroup(
            children: [
              for (final update in others) UpdateSummaryRow(update: update),
            ],
          ),
        ],
      ],
    );
  }
}

class _FailureCard extends StatelessWidget {
  const _FailureCard({required this.detail});

  final UpdateDetail detail;

  @override
  Widget build(BuildContext context) {
    final failures = detail.logs.reversed.where((log) => !log.success);
    final step = failures.isEmpty
        ? null
        : failures.firstWhere(
            (log) =>
                log.stderr.trim().isNotEmpty || log.stdout.trim().isNotEmpty,
            orElse: () => failures.first,
          );
    final stage = step?.stage.trim() ?? '';
    final output = step == null
        ? ''
        : step.stderr.trim().isEmpty
        ? step.stdout
        : step.stderr;
    final lines = output
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty);
    final errorPattern = RegExp(
      'error|failed|fatal|denied|not found',
      caseSensitive: false,
    );
    final error =
        lines.where(errorPattern.hasMatch).lastOrNull ?? lines.lastOrNull;
    final duration = detail.duration;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final accent = pillToneAccent(scheme, PillTone.alert);
    final summary = [
      if (stage.isEmpty) 'Build failed' else 'Failed at $stage',
      if (duration != null &&
          detail.startTs > 0 &&
          detail.endTs! >= detail.startTs)
        if (duration.inMinutes > 0)
          '${duration.inMinutes}m ${duration.inSeconds.remainder(60)}s'
        else
          '${duration.inSeconds}s',
      if (detail.startTs > 0) formatTimeAgo(detail.startTs),
    ].join(' · ');

    return AppCardSurface(
      borderColor: accent.withValues(alpha: 0.6),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(AppIcons.close, size: 20, color: accent),
                const Gap(12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Run Build',
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        summary,
                        style: textTheme.bodyMedium?.copyWith(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: pillToneContainer(scheme, PillTone.alert),
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            ),
            child: SelectableText(
              error ?? 'No error output recorded.',
              style: textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                fontSize: 13,
                height: 1.45,
                color: pillToneForeground(scheme, PillTone.alert),
              ),
            ),
          ),
          InkWell(
            onTap: () =>
                context.push('${AppRoutes.updateDetails}/${detail.id}'),
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(AppTokens.radiusLg),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(AppIcons.logs, size: 18, color: scheme.primary),
                  const Gap(10),
                  Expanded(
                    child: Text(
                      'View full log',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  Icon(AppIcons.chevron, size: 18, color: scheme.primary),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
