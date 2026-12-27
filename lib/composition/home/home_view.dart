import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/home/home_ops_pulse.dart';
import 'package:komodo_go/composition/home/home_server_overview_provider.dart';
import 'package:komodo_go/composition/home/widgets/home_attention_card.dart';
import 'package:komodo_go/composition/home/widgets/home_dashboard_layout.dart';
import 'package:komodo_go/composition/home/widgets/home_dashboard_tiles.dart';
import 'package:komodo_go/composition/home/widgets/home_sections.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:komodo_go/core/theme/status_colors.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/connection_scope.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/actions/data/models/action.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_provider.dart';
import 'package:komodo_go/features/notifications/data/models/alert.dart';
import 'package:komodo_go/features/notifications/presentation/providers/alerts_provider.dart';
import 'package:komodo_go/features/notifications/presentation/providers/updates_provider.dart';
import 'package:komodo_go/features/notifications/presentation/utils/alerts_error_utils.dart';
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/procedures/presentation/providers/procedures_provider.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';
import 'package:komodo_go/features/syncs/presentation/providers/syncs_provider.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/providers/resource_view_prefs_provider.dart';
import 'package:komodo_go/shared/resources/providers/resources_target_provider.dart';
import 'package:material_ui/material_ui.dart';

void _goToResources(
  BuildContext context,
  WidgetRef ref,
  ResourceType resourceType, {
  bool problemsOnly = false,
}) {
  if (problemsOnly) {
    final kind = ResourceKind.values.byName(resourceType.name);
    ref.read(resourceProblemsOnlyProvider(kind.name).notifier).enabled = true;
  }
  final route = switch (resourceType) {
    ResourceType.servers => AppRoutes.servers,
    ResourceType.swarms => AppRoutes.swarms,
    ResourceType.deployments => AppRoutes.deployments,
    ResourceType.stacks => AppRoutes.stacks,
    ResourceType.repos => AppRoutes.repos,
    ResourceType.syncs => AppRoutes.syncs,
    ResourceType.builds => AppRoutes.builds,
    ResourceType.procedures => AppRoutes.procedures,
    ResourceType.actions => AppRoutes.actions,
    ResourceType.schedules => AppRoutes.schedules,
  };
  context.go(route);
}

/// Home dashboard view.
///
/// The page itself watches nothing: every section is its own
/// [ConsumerWidget] and only rebuilds when the data it shows changes.
class HomeView extends ConsumerStatefulWidget {
  const HomeView({super.key});

  @override
  ConsumerState<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends ConsumerState<HomeView> {
  // Plays the staggered section intro once per screen lifetime.
  late final _intro = AppListIntro();

  /// True while a pull-to-refresh runs (its spinner replaces the thin bar).
  final _pulling = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _pulling.dispose();
    super.dispose();
  }

  Future<void> _refreshAll() {
    final servers = ref.read(serversProvider).value ?? const <Server>[];
    return refreshProviders(ref, [
      serversProvider.future,
      for (final server in servers) serverStatsProvider(server.id).future,
      deploymentsProvider.future,
      stacksProvider.future,
      reposProvider.future,
      syncsProvider.future,
      buildsProvider.future,
      proceduresProvider.future,
      actionsProvider.future,
      alertsProvider.future,
      updatesProvider.future,
    ]);
  }

  Future<void> _pullRefresh() async {
    _pulling.value = true;
    try {
      await _refreshAll();
    } finally {
      _pulling.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    var sectionIndex = 0;

    Widget staggeredSection(Widget child) {
      final index = sectionIndex++;
      return _intro.wrap(index, child, id: index);
    }

    return Scaffold(
      appBar: MainAppBar(
        title: 'Dashboard',
        icon: AppIcons.home,
        actions: [
          if (ConnectionScope.nameOf(context) case final name?)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .4,
                ),
                child: TextButton.icon(
                  onPressed: () => context.push(AppRoutes.connections),
                  icon: const Icon(AppIcons.server, size: 16),
                  label: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: ShellTabScrollToTop(
        branchIndex: 0,
        child: Column(
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: _pulling,
              builder: (context, pulling, _) => Consumer(
                builder: (context, ref, _) => HomeRefreshStatus(
                  pulling: pulling,
                  onRetry: () => unawaited(_refreshAll()),
                  sources: [
                    ref.watch(serversProvider),
                    ref.watch(deploymentsProvider),
                    ref.watch(stacksProvider),
                    ref.watch(reposProvider),
                    ref.watch(syncsProvider),
                    ref.watch(buildsProvider),
                    ref.watch(proceduresProvider),
                    ref.watch(actionsProvider),
                    ref.watch(alertsProvider),
                    ref.watch(updatesProvider),
                  ],
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _pullRefresh,
                child: HomeDashboardLayout(
                  attention: staggeredSection(
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        HomeAttentionCard(),
                        Gap(20),
                      ],
                    ),
                  ),
                  serverOverview: staggeredSection(
                    const HomeServerOverviewSection(),
                  ),
                  alerts: staggeredSection(const HomeAlertsSection()),
                  opsPulse: staggeredSection(const HomeOpsPulseSection()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Metric grid + horizontal per-server stat tiles.
class HomeServerOverviewSection extends ConsumerWidget {
  const HomeServerOverviewSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: HomeSectionHeader(title: 'Server overview')),
            if (ref.watch(homeServerOverviewProvider).value case final summary?)
              Text(
                '${summary.sampleCount}/${summary.serverCount} reporting',
                style: Theme.of(context).textTheme.labelMedium,
              ),
          ],
        ),
        const Gap(8),
        HomeAsyncSection<HomeServerOverview?>(
          value: ref.watch(homeServerOverviewProvider),
          skeletonHeight: 280,
          data: (overview) {
            if (overview == null) {
              return const HomeEmptyListTile(
                icon: AppIcons.server,
                message: 'No servers yet',
              );
            }
            return Column(
              children: [
                _ServerMetricGrid(
                  overview: overview,
                  onServersTap: () =>
                      _goToResources(context, ref, ResourceType.servers),
                ),
                const Gap(16),
                HomeSectionHeader(
                  title: 'Server stats',
                  onSeeAll: () =>
                      _goToResources(context, ref, ResourceType.servers),
                ),
                const Gap(8),
                const _ServerStatTiles(),
              ],
            );
          },
          error: (e) => HomeErrorTile(message: e.toString()),
        ),
        const Gap(20),
      ],
    );
  }
}

class _ServerMetricGrid extends StatelessWidget {
  const _ServerMetricGrid({
    required this.overview,
    required this.onServersTap,
  });

  final HomeServerOverview overview;
  final VoidCallback onServersTap;

  static const double _spacing = 8;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        // Four tiles: one row of 4 when each stays roomy, else 2 + 2, never
        // a 3 + 1 orphan row.
        final columns = (width - _spacing * 3) / 4 >= 165 ? 4 : 2;
        final aspectRatio = columns == 4 ? 1.85 : 1.4;
        final cellWidth = (width - _spacing * (columns - 1)) / columns;
        final cellHeight = cellWidth / aspectRatio;

        // The aspect ratio is only a minimum: each row grows to its tallest
        // card so large text or two-line values never overflow.
        Widget cell(Widget child) => SizedBox(
          width: cellWidth,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: cellHeight),
            child: child,
          ),
        );

        final cards = [
          cell(
            HomeMetricCard(
              title: 'CPU Avg',
              value: overview.cpuValue,
              subtitle: overview.cpuSubtitle,
              icon: AppIcons.cpu,
            ),
          ),
          cell(
            HomeMetricCard(
              title: 'Memory Avg',
              value: overview.memValue,
              subtitle: overview.memSubtitle,
              icon: AppIcons.memory,
            ),
          ),
          cell(
            HomeMetricCard(
              title: 'Disk Avg',
              value: overview.diskValue,
              subtitle: overview.diskSubtitle,
              icon: AppIcons.hardDrive,
            ),
          ),
          cell(
            HomeMetricCard(
              title: 'Servers',
              value: overview.serverCount,
              subtitle: overview.serverSubtitle,
              icon: AppIcons.server,
              onTap: onServersTap,
            ),
          ),
        ];

        // Fixed non-scrolling layout: no nested scrollable/shrink-wrap pass.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var start = 0; start < cards.length; start += columns) ...[
              if (start > 0) const Gap(_spacing),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (
                      var i = start;
                      i < math.min(start + columns, cards.length);
                      i++
                    ) ...[
                      if (i > start) const Gap(_spacing),
                      cards[i],
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ServerStatTiles extends ConsumerWidget {
  const _ServerStatTiles();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servers = ref.watch(
      serversProvider.select((value) => value.value ?? const <Server>[]),
    );
    return SizedBox(
      height: 130,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: servers.length,
        separatorBuilder: (_, _) => const Gap(8),
        itemBuilder: (context, index) {
          final server = servers[index];
          // Each tile watches only its own server's stats.
          return Consumer(
            key: ValueKey(server.id),
            builder: (context, ref, _) => HomeServerStatTile(
              server: server,
              stats: ref.watch(serverStatsProvider(server.id)),
            ),
          );
        },
      ),
    );
  }
}

@immutable
class _AlertsSummary {
  const _AlertsSummary({
    required this.unresolvedCount,
    required this.critical,
    required this.warning,
    required this.unknown,
    required this.preview,
  });

  factory _AlertsSummary.from(List<Alert> items) {
    final unresolved = items.where((alert) => !alert.resolved).toList();
    int count(SeverityLevel level) =>
        unresolved.where((alert) => alert.level == level).length;
    return _AlertsSummary(
      unresolvedCount: unresolved.length,
      critical: count(SeverityLevel.critical),
      warning: count(SeverityLevel.warning),
      unknown: count(SeverityLevel.unknown),
      preview: unresolved.take(3).toList(),
    );
  }

  final int unresolvedCount;
  final int critical;
  final int warning;
  final int unknown;
  final List<Alert> preview;

  @override
  bool operator ==(Object other) =>
      other is _AlertsSummary &&
      other.unresolvedCount == unresolvedCount &&
      other.critical == critical &&
      other.warning == warning &&
      other.unknown == unknown &&
      listEquals(other.preview, preview);

  @override
  int get hashCode =>
      Object.hash(unresolvedCount, critical, warning, unknown, preview.length);
}

/// Maps the alerts state to its summary, keeping the previous summary during
/// reloads and after failed refreshes (`whenData` would drop it).
AsyncValue<_AlertsSummary> _summarize(AsyncValue<AlertsState> value) {
  final state = value.value;
  if (state == null) {
    if (value.hasError) {
      return AsyncError<_AlertsSummary>(
        value.error!,
        value.stackTrace ?? StackTrace.empty,
      );
    }
    return const AsyncLoading<_AlertsSummary>();
  }
  final data = AsyncData(_AlertsSummary.from(state.items));
  if (value.isLoading) {
    return asyncWithPrevious<_AlertsSummary>(
      const AsyncLoading(),
      data,
      isRefresh: value.isRefreshing,
    );
  }
  if (value.hasError) {
    return asyncWithPrevious<_AlertsSummary>(
      AsyncError(value.error!, value.stackTrace ?? StackTrace.empty),
      data,
    );
  }
  return data;
}

/// Unresolved-alert summary; rebuilds only when the summary itself changes.
class HomeAlertsSection extends ConsumerWidget {
  const HomeAlertsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alertsAsync = ref.watch(alertsProvider.select(_summarize));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HomeSectionHeader(
          title: 'Alerts',
          onSeeAll: () => context.go(AppRoutes.notifications),
        ),
        const Gap(8),
        HomeAsyncSection<_AlertsSummary>(
          value: alertsAsync,
          skeletonHeight: 100,
          data: (summary) {
            if (summary.unresolvedCount == 0) {
              return const HomeEmptyListTile(
                icon: AppIcons.warning,
                message: 'No unresolved alerts',
              );
            }
            final summaryParts = <String>[
              if (summary.critical > 0) '${summary.critical} critical',
              if (summary.warning > 0) '${summary.warning} warning',
              if (summary.unknown > 0) '${summary.unknown} unknown',
            ];
            final summaryText = summaryParts.isEmpty
                ? 'No severity data'
                : summaryParts.join(' · ');
            final scheme = Theme.of(context).colorScheme;
            final summaryColor = summary.critical > 0
                ? scheme.error
                : summary.warning > 0
                ? scheme.statusWarning
                : scheme.onSurfaceVariant;

            return Column(
              children: [
                HomeAlertSummaryCard(
                  count: summary.unresolvedCount,
                  summary: summaryText,
                  color: summaryColor,
                  onTap: () => context.go(AppRoutes.notifications),
                ),
                const Gap(8),
                for (final alert in summary.preview)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: HomeAlertPreviewTile(alert: alert),
                  ),
              ],
            );
          },
          error: (e) {
            if (isAlertsPermissionError(e)) {
              return const HomeEmptyListTile(
                icon: AppIcons.notifications,
                message: 'Alerts unavailable for this account. Check Updates instead.',
              );
            }
            return HomeErrorTile(message: e.toString());
          },
        ),
        const Gap(20),
      ],
    );
  }
}

/// Derived ops pulse state so [HomeOpsPulseSection] only rebuilds when the
/// aggregated snapshot, error, or first-load state actually changes.
final Provider<AsyncValue<HomeOpsSnapshot>> _homeOpsPulseProvider =
    Provider.autoDispose<AsyncValue<HomeOpsSnapshot>>(
      (ref) {
        final deploymentsAsync = ref.watch(deploymentsProvider);
        final stacksAsync = ref.watch(stacksProvider);
        final reposAsync = ref.watch(reposProvider);
        final syncsAsync = ref.watch(syncsProvider);
        final buildsAsync = ref.watch(buildsProvider);
        final proceduresAsync = ref.watch(proceduresProvider);
        final actionsAsync = ref.watch(actionsProvider);

        final asyncValues = <AsyncValue<dynamic>>[
          deploymentsAsync,
          stacksAsync,
          reposAsync,
          syncsAsync,
          buildsAsync,
          proceduresAsync,
          actionsAsync,
        ];

        final hasAnyValue = asyncValues.any((value) => value.hasValue);
        if (!hasAnyValue) {
          final errorValue = asyncValues
              .where((value) => value.hasError)
              .firstOrNull;
          if (errorValue != null) {
            return AsyncValue.error(
              errorValue.error!,
              errorValue.stackTrace ?? StackTrace.empty,
            );
          }
          return const AsyncValue.loading();
        }

        return AsyncValue.data(
          buildHomeOpsSnapshot(
            deployments: deploymentsAsync.value ?? const <Deployment>[],
            stacks: stacksAsync.value ?? const <StackListItem>[],
            builds: buildsAsync.value ?? const <BuildListItem>[],
            repos: reposAsync.value ?? const <RepoListItem>[],
            procedures: proceduresAsync.value ?? const <ProcedureListItem>[],
            actions: actionsAsync.value ?? const <ActionListItem>[],
            syncs: syncsAsync.value ?? const <ResourceSyncListItem>[],
          ),
        );
      },
    );

/// Operational resource overview across all resource kinds.
class HomeOpsPulseSection extends ConsumerWidget {
  const HomeOpsPulseSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final opsAsync = ref.watch(_homeOpsPulseProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const HomeSectionHeader(title: 'Ops pulse'),
        const Gap(8),
        AppSwitcher(
          child: opsAsync.when(
            data: (snapshot) => _buildOpsPulseData(
              context: context,
              snapshot: snapshot,
              onNavigate: (row) => _goToResources(
                context,
                ref,
                row.type,
                problemsOnly: row.statuses.any(
                  (s) => s.tone == HomeOpsTone.failed && s.count > 0,
                ),
              ),
            ),
            loading: () => const HomeLoadingTile(
              key: ValueKey('home_loading'),
              minHeight: 260,
            ),
            error: (error, _) => HomeErrorTile(
              key: const ValueKey('home_error'),
              message: error.toString(),
            ),
          ),
        ),
        const Gap(20),
      ],
    );
  }
}

Widget _buildOpsPulseData({
  required BuildContext context,
  required HomeOpsSnapshot snapshot,
  required void Function(HomeOpsRowData row) onNavigate,
}) {
  if (snapshot.totalResources == 0) {
    return const HomeEmptyListTile(
      icon: AppIcons.activity,
      message: 'No operational resources yet',
    );
  }

  final summary = <HomeOpsStatusCount>[
    HomeOpsStatusCount(
      label: 'healthy',
      count: snapshot.count(HomeOpsTone.healthy),
      tone: HomeOpsTone.healthy,
    ),
    HomeOpsStatusCount(
      label: 'in progress',
      count: snapshot.count(HomeOpsTone.active),
      tone: HomeOpsTone.active,
    ),
    HomeOpsStatusCount(
      label: 'attention',
      count: snapshot.count(HomeOpsTone.attention),
      tone: HomeOpsTone.attention,
    ),
    HomeOpsStatusCount(
      label: 'failed',
      count: snapshot.count(HomeOpsTone.failed),
      tone: HomeOpsTone.failed,
    ),
    HomeOpsStatusCount(
      label: 'unknown',
      count: snapshot.count(HomeOpsTone.unknown),
      tone: HomeOpsTone.unknown,
    ),
  ];

  return AppCardSurface(
    padding: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final status in summary)
                if (status.count > 0)
                  _OpsSummaryChip(
                    label: '${status.count} ${status.label}',
                    color: _opsToneColor(context, status.tone),
                  ),
            ],
          ),
          const Gap(12),
          ...snapshot.rows.map(
            (row) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: HomeOpsStatusRow(
                title: row.title,
                statuses: row.statuses,
                onTap: () => onNavigate(row),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Color _opsToneColor(BuildContext context, HomeOpsTone tone) {
  final scheme = Theme.of(context).colorScheme;
  return switch (tone) {
    HomeOpsTone.healthy => scheme.statusSuccess,
    HomeOpsTone.active => scheme.primary,
    HomeOpsTone.attention => scheme.statusWarning,
    HomeOpsTone.failed => scheme.error,
    HomeOpsTone.unknown => scheme.onSurfaceVariant,
  };
}

class _OpsSummaryChip extends StatelessWidget {
  const _OpsSummaryChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
