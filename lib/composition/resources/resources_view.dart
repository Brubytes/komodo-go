import 'dart:async';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/actions/data/models/action.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_provider.dart';
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/procedures/presentation/providers/procedures_provider.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/schedules/data/models/schedule.dart';
import 'package:komodo_go/features/schedules/presentation/providers/schedules_provider.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/swarms/data/models/swarm.dart';
import 'package:komodo_go/features/swarms/presentation/providers/swarms_provider.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';
import 'package:komodo_go/features/syncs/presentation/providers/syncs_provider.dart';
import 'package:komodo_go/shared/resources/providers/resources_target_provider.dart';
import 'package:material_ui/material_ui.dart';

class ResourcesView extends ConsumerStatefulWidget {
  const ResourcesView({super.key});

  @override
  ConsumerState<ResourcesView> createState() => _ResourcesViewState();
}

class _ResourcesViewState extends ConsumerState<ResourcesView> {
  // Tile intro plays once per screen lifetime.
  late final _intro = AppListIntro();

  @override
  Widget build(BuildContext context) {
    ref.listen<ResourceType?>(resourcesTargetProvider, (previous, next) {
      if (next == null) return;
      ref.read(resourcesTargetProvider.notifier).clear();
      unawaited(context.push(_routeFor(next)));
    });

    final serversAsync = ref.watch(serversProvider);
    final swarmsAsync = ref.watch(swarmsProvider);
    final deploymentsAsync = ref.watch(deploymentsProvider);
    final stacksAsync = ref.watch(stacksProvider);
    final reposAsync = ref.watch(reposProvider);
    final syncsAsync = ref.watch(syncsProvider);
    final buildsAsync = ref.watch(buildsProvider);
    final proceduresAsync = ref.watch(proceduresProvider);
    final actionsAsync = ref.watch(actionsProvider);
    final schedulesAsync = ref.watch(schedulesProvider);

    _ResourceTile<T> tile<T>({
      required String keyName,
      required String title,
      required IconData icon,
      required Color color,
      required AsyncValue<List<T>> async,
      required bool Function(T item) isFailing,
      required ResourceType type,
      String failingLabel = 'failing',
    }) {
      return _ResourceTile<T>(
        key: ValueKey('resources_stat_$keyName'),
        title: title,
        icon: icon,
        color: color,
        asyncValue: async,
        isFailing: isFailing,
        failingLabel: failingLabel,
        onTap: () => context.push(_routeFor(type)),
      );
    }

    final runTiles = <Widget>[
      tile<Server>(
        keyName: 'servers',
        title: 'Servers',
        icon: AppIcons.server,
        color: AppTokens.resourceServers,
        async: serversAsync,
        isFailing: (s) => s.state == ServerState.notOk,
        failingLabel: 'unreachable',
        type: ResourceType.servers,
      ),
      tile<StackListItem>(
        keyName: 'stacks',
        title: 'Stacks',
        icon: AppIcons.stacks,
        color: AppTokens.resourceStacks,
        async: stacksAsync,
        isFailing: (s) =>
            s.info.state == StackState.unhealthy ||
            s.info.state == StackState.dead,
        failingLabel: 'unhealthy',
        type: ResourceType.stacks,
      ),
      tile<Deployment>(
        keyName: 'deployments',
        title: 'Deployments',
        icon: AppIcons.deployments,
        color: AppTokens.resourceDeployments,
        async: deploymentsAsync,
        isFailing: (d) => d.info?.state == DeploymentState.dead,
        failingLabel: 'unhealthy',
        type: ResourceType.deployments,
      ),
      tile<SwarmListItem>(
        keyName: 'swarms',
        title: 'Swarms',
        icon: AppIcons.swarms,
        color: AppTokens.resourceSwarms,
        async: swarmsAsync,
        isFailing: (s) =>
            s.state == SwarmState.unhealthy || s.state == SwarmState.down,
        failingLabel: 'unhealthy',
        type: ResourceType.swarms,
      ),
    ];
    final buildTiles = <Widget>[
      tile<BuildListItem>(
        keyName: 'builds',
        title: 'Builds',
        icon: AppIcons.builds,
        color: AppTokens.resourceBuilds,
        async: buildsAsync,
        isFailing: (b) => b.info.state == BuildState.failed,
        failingLabel: 'failed',
        type: ResourceType.builds,
      ),
      tile<RepoListItem>(
        keyName: 'repos',
        title: 'Repos',
        icon: AppIcons.repos,
        color: AppTokens.resourceRepos,
        async: reposAsync,
        isFailing: (r) => r.info.state == RepoState.failed,
        failingLabel: 'failed',
        type: ResourceType.repos,
      ),
      tile<ResourceSyncListItem>(
        keyName: 'syncs',
        title: 'Syncs',
        icon: AppIcons.syncs,
        color: AppTokens.resourceSyncs,
        async: syncsAsync,
        isFailing: (s) => s.info.state == ResourceSyncState.failed,
        failingLabel: 'failed',
        type: ResourceType.syncs,
      ),
      tile<ProcedureListItem>(
        keyName: 'procedures',
        title: 'Procedures',
        icon: AppIcons.procedures,
        color: AppTokens.resourceProcedures,
        async: proceduresAsync,
        isFailing: (p) => p.info.state == ProcedureState.failed,
        failingLabel: 'failed',
        type: ResourceType.procedures,
      ),
      tile<ActionListItem>(
        keyName: 'actions',
        title: 'Actions',
        icon: AppIcons.actions,
        color: AppTokens.resourceActions,
        async: actionsAsync,
        isFailing: (a) => a.info.state == ActionState.failed,
        failingLabel: 'failed',
        type: ResourceType.actions,
      ),
      tile<ScheduleItem>(
        keyName: 'schedules',
        title: 'Schedules',
        icon: AppIcons.clock,
        color: AppTokens.resourceSchedules,
        async: schedulesAsync,
        isFailing: (s) => s.hasError,
        failingLabel: 'error',
        type: ResourceType.schedules,
      ),
    ];

    return Scaffold(
      appBar: const MainAppBar(title: 'Resources', icon: AppIcons.resources),
      body: ShellTabScrollToTop(
        branchIndex: 1,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Local width: the content area is narrower than the window beside a
            // navigation rail or inside a split pane.
            final width = constraints.maxWidth;
            final isTablet = width >= 700;
            final quickStatsColumns = switch (width) {
              >= 1000 => 4,
              >= 520 => 3,
              _ => 2,
            };
            final quickStatsAspectRatio = switch (width) {
              >= 700 => 1.2,
              >= 520 => 1.55,
              _ => 1.35,
            };
            final gridSpacing = isTablet ? 12.0 : 8.0;
            final bottomInset = MediaQuery.paddingOf(context).bottom;
            final listPadding = isTablet
                ? EdgeInsets.fromLTRB(24, 24, 24, 28 + bottomInset)
                : EdgeInsets.fromLTRB(12, 12, 12, 20 + bottomInset);
            final maxGridWidth = width >= 1200 ? 1180.0 : double.infinity;

            var animIndex = 0;
            // Rows of [quickStatsColumns] tiles; a short last row stretches its tiles
            // to the full width so odd counts leave no empty slot.
            Widget grid(List<Widget> tiles) => LayoutBuilder(
              builder: (context, constraints) {
                final tileWidth =
                    (constraints.maxWidth -
                        gridSpacing * (quickStatsColumns - 1)) /
                    quickStatsColumns;
                // Phones keep the ratio; wide tiles get a modest fixed minimum so
                // they stay dense instead of stretching with the column width.
                final tileHeight = isTablet
                    ? 132.0
                    : tileWidth / quickStatsAspectRatio;
                final children = [
                  for (final t in tiles)
                    _intro.wrap(animIndex++, t, id: t.key ?? animIndex),
                ];
                return Column(
                  children: [
                    for (
                      var i = 0;
                      i < children.length;
                      i += quickStatsColumns
                    ) ...[
                      if (i > 0) SizedBox(height: gridSpacing),
                      // The height is only a minimum: a row grows to its
                      // tallest tile so in-between widths and large text never
                      // overflow.
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (
                              var j = i;
                              j < i + quickStatsColumns && j < children.length;
                              j++
                            ) ...[
                              if (j > i) SizedBox(width: gridSpacing),
                              Expanded(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: tileHeight,
                                  ),
                                  child: children[j],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            );

            final content = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeader(title: 'Run'),
                grid(runTiles),
                const Gap(20),
                const _SectionHeader(title: 'Build & Automate'),
                grid(buildTiles),
              ],
            );

            return RefreshIndicator(
              onRefresh: () => refreshProviders(ref, [
                serversProvider.future,
                swarmsProvider.future,
                deploymentsProvider.future,
                stacksProvider.future,
                reposProvider.future,
                syncsProvider.future,
                buildsProvider.future,
                proceduresProvider.future,
                actionsProvider.future,
                schedulesProvider.future,
              ]),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: listPadding,
                children: [
                  if (maxGridWidth.isFinite)
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxGridWidth),
                        child: content,
                      ),
                    )
                  else
                    content,
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}

/// Resource tile: count, title and a "N failing" / "All healthy" subtitle.
class _ResourceTile<T> extends StatelessWidget {
  const _ResourceTile({
    required this.title,
    required this.icon,
    required this.color,
    required this.asyncValue,
    required this.isFailing,
    required this.failingLabel,
    required this.onTap,
    super.key,
  });

  final String title;
  final IconData icon;
  final Color color;
  final AsyncValue<List<T>> asyncValue;
  final bool Function(T item) isFailing;
  final String failingLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(AppTokens.radiusLg);

    return AppPressable(
      child: AppCardSurface(
        padding: EdgeInsets.zero,
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(icon, color: color, size: 22),
                      ),
                      const Spacer(),
                      Icon(
                        AppIcons.chevron,
                        size: 20,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.55),
                      ),
                    ],
                  ),
                  asyncValue.whenStale(
                    data: (items) {
                      final failing = items.where(isFailing).length;
                      final String subtitle;
                      if (failing > 0) {
                        subtitle = '$failing $failingLabel';
                      } else if (items.isEmpty) {
                        subtitle = 'None yet';
                      } else {
                        subtitle = 'All healthy';
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              AppAnimatedValue.text(
                                items.length.toString(),
                                style: textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const Gap(8),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 3),
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: scheme.onSurfaceVariant,
                                      letterSpacing: -0.1,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Gap(2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelLarge?.copyWith(
                              color: failing > 0
                                  ? scheme.error
                                  : scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      );
                    },
                    loading: () => const SizedBox(
                      height: 48,
                      child: Center(child: AppInlineSkeleton(size: 20)),
                    ),
                    error: (_, _) => const SizedBox(
                      height: 48,
                      child: Center(child: Icon(AppIcons.formError)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _routeFor(ResourceType resource) => switch (resource) {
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
