import 'dart:async';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/resource_routes.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/theme/status_colors.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_view_controls.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/actions/data/models/action.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/builders/data/models/builder_list_item.dart';
import 'package:komodo_go/features/builders/presentation/providers/builders_provider.dart';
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
import 'package:komodo_go/features/schedules/presentation/views/schedules_view.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/swarms/data/models/swarm.dart';
import 'package:komodo_go/features/swarms/presentation/providers/swarms_provider.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';
import 'package:komodo_go/features/syncs/presentation/providers/syncs_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_view_prefs_provider.dart';
import 'package:komodo_go/shared/resources/providers/resources_target_provider.dart';
import 'package:komodo_go/shared/resources/resource_sorting.dart';
import 'package:material_ui/material_ui.dart';

class ResourcesView extends ConsumerStatefulWidget {
  const ResourcesView({super.key});

  @override
  ConsumerState<ResourcesView> createState() => _ResourcesViewState();
}

class _ResourcesViewState extends ConsumerState<ResourcesView> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openList(ResourceType type, [String? state]) {
    clearResourceViewFilters(ref, type.name);
    if (state != null) {
      ref.read(resourceStateFilterProvider(type.name).notifier).selected = {
        state,
      };
    }
    unawaited(context.push(_routeFor(type)));
  }

  // Tile intro plays once per screen lifetime.
  late final _intro = AppListIntro();

  @override
  Widget build(BuildContext context) {
    ref.listen<ResourceType?>(resourcesTargetProvider, (previous, next) {
      if (next == null) return;
      ref.read(resourcesTargetProvider.notifier).clear();
      _openList(next);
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

    Widget tile<T>(
      ResourceType type,
      AsyncValue<List<T>> items,
      String? Function(T) statusOf,
    ) => _ResourceTile<T>(
      key: ValueKey('resources_stat_${type.name}'),
      type: type,
      icon: type.icon,
      color: type.color,
      asyncValue: items,
      statusOf: statusOf,
      onTap: () => _openList(type),
      onStatus: (state) => _openList(type, state),
    );

    // Like Ops pulse, count live resources only. Keep the exact list labels
    // so transitional states can be opened individually.
    final runTiles = [
      tile(
        ResourceType.servers,
        serversAsync,
        (s) => s.template ? null : resourceStateLabel(s.state),
      ),
      tile(
        ResourceType.stacks,
        stacksAsync,
        (s) => s.template ? null : resourceStateLabel(s.info.state),
      ),
      tile(
        ResourceType.deployments,
        deploymentsAsync,
        (d) => d.template
            ? null
            : resourceStateLabel(d.info?.state ?? DeploymentState.unknown),
      ),
      tile(
        ResourceType.swarms,
        swarmsAsync,
        (s) => s.template ? null : s.state.label,
      ),
    ];
    final buildTiles = [
      tile(
        ResourceType.builds,
        buildsAsync,
        (b) => b.template ? null : resourceStateLabel(b.info.state),
      ),
      tile(
        ResourceType.repos,
        reposAsync,
        (r) => r.template ? null : resourceStateLabel(r.info.state),
      ),
      tile(
        ResourceType.syncs,
        syncsAsync,
        (s) => s.template ? null : resourceStateLabel(s.info.state),
      ),
      tile(
        ResourceType.procedures,
        proceduresAsync,
        (p) => p.template ? null : resourceStateLabel(p.info.state),
      ),
      tile(
        ResourceType.actions,
        actionsAsync,
        (a) => a.template ? null : resourceStateLabel(a.info.state),
      ),
      tile(
        ResourceType.schedules,
        schedulesAsync,
        (s) => s.statusLabel,
      ),
    ];

    final matches =
        <({ResourceType type, String name, String parent, String route})>[];
    if (_query.isNotEmpty) {
      final servers = {
        for (final s in serversAsync.value ?? const <Server>[]) s.id: s.name,
      };
      final swarms = {
        for (final s in swarmsAsync.value ?? const <SwarmListItem>[])
          s.id: s.name,
      };
      final builders = {
        for (final b
            in ref.watch(buildersProvider).value ?? const <BuilderListItem>[])
          b.id: b.name,
      };
      String host(
        String serverId,
        String serverName,
        String swarmId,
        String swarmName,
      ) {
        if (swarmId.isNotEmpty || swarmName.isNotEmpty) {
          return swarms[swarmId] ?? (swarmName.isEmpty ? swarmId : swarmName);
        }
        return servers[serverId] ??
            (serverName.isEmpty ? serverId : serverName);
      }

      void add(
        ResourceType type,
        String id,
        String name, [
        String parent = '',
        ResourceType? target,
      ]) {
        if (!name.toLowerCase().contains(_query) &&
            !parent.toLowerCase().contains(_query)) {
          return;
        }
        matches.add((
          type: type,
          name: name,
          parent: parent.isEmpty ? 'Komodo Core' : parent,
          route: id.isEmpty
              ? _routeFor(type)
              : resourceDetailRoute(_routeFor(target ?? type), id, name: name),
        ));
      }

      for (final s in servers.entries) {
        add(ResourceType.servers, s.key, s.value);
      }
      for (final s in stacksAsync.value ?? const <StackListItem>[]) {
        final i = s.info;
        add(
          ResourceType.stacks,
          s.id,
          s.name,
          host(i.serverId, i.serverName, i.swarmId, i.swarmName),
        );
      }
      for (final d in deploymentsAsync.value ?? const <Deployment>[]) {
        final i = d.info;
        add(
          ResourceType.deployments,
          d.id,
          d.name,
          i == null
              ? ''
              : host(i.serverId, i.serverName, i.swarmId, i.swarmName),
        );
      }
      for (final s in swarmsAsync.value ?? const <SwarmListItem>[]) {
        add(
          ResourceType.swarms,
          s.id,
          s.name,
          s.serverIds.map((id) => servers[id] ?? id).join(', '),
        );
      }
      for (final b in buildsAsync.value ?? const <BuildListItem>[]) {
        add(
          ResourceType.builds,
          b.id,
          b.name,
          builders[b.info.builderId] ?? b.info.builderId,
        );
      }
      for (final r in reposAsync.value ?? const <RepoListItem>[]) {
        add(
          ResourceType.repos,
          r.id,
          r.name,
          servers[r.info.serverId] ??
              builders[r.info.builderId] ??
              r.info.serverId,
        );
      }
      for (final s in syncsAsync.value ?? const <ResourceSyncListItem>[]) {
        add(ResourceType.syncs, s.id, s.name);
      }
      for (final p in proceduresAsync.value ?? const <ProcedureListItem>[]) {
        add(ResourceType.procedures, p.id, p.name);
      }
      for (final a in actionsAsync.value ?? const <ActionListItem>[]) {
        add(ResourceType.actions, a.id, a.name);
      }
      for (final s in schedulesAsync.value ?? const <ScheduleItem>[]) {
        final target = switch (s.targetType) {
          ScheduleTargetType.procedure => ResourceType.procedures,
          ScheduleTargetType.action => ResourceType.actions,
          ScheduleTargetType.unknown => null,
        };
        add(
          ResourceType.schedules,
          target == null ? '' : s.targetId,
          s.name,
          s.targetType.label,
          target,
        );
      }
    }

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
              child: ListView.builder(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: listPadding,
                itemCount: _query.isEmpty || matches.isEmpty
                    ? 2
                    : matches.length + 1,
                itemBuilder: (context, index) {
                  final Widget child;
                  if (index == 0) {
                    child = Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: TextField(
                        key: const ValueKey('resources_search'),
                        controller: _search,
                        onChanged: (value) =>
                            setState(() => _query = value.trim().toLowerCase()),
                        decoration: InputDecoration(
                          hintText: 'Search resources or servers',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search',
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    _search.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                        ),
                      ),
                    );
                  } else if (_query.isEmpty) {
                    child = content;
                  } else if (matches.isEmpty) {
                    child = const Center(child: Text('No matching resources'));
                  } else {
                    final result = matches[index - 1];
                    final label = result.type.singular;
                    child = ListTile(
                      leading: Icon(result.type.icon, color: result.type.color),
                      title: Text(result.name),
                      subtitle: Text('$label · ${result.parent}'),
                      trailing: const Icon(AppIcons.chevron),
                      onTap: () => context.push(result.route),
                    );
                  }
                  return Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxGridWidth),
                      child: child,
                    ),
                  );
                },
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

extension on ResourceType {
  String get singular => switch (this) {
    ResourceType.servers => 'Server',
    ResourceType.swarms => 'Swarm',
    ResourceType.stacks => 'Stack',
    ResourceType.deployments => 'Deployment',
    ResourceType.repos => 'Repo',
    ResourceType.builds => 'Build',
    ResourceType.procedures => 'Procedure',
    ResourceType.actions => 'Action',
    ResourceType.syncs => 'Sync',
    ResourceType.schedules => 'Schedule',
  };
}

/// The tile opens the collection, each status opens its own subset.
class _ResourceTile<T> extends StatelessWidget {
  const _ResourceTile({
    required this.type,
    required this.icon,
    required this.color,
    required this.asyncValue,
    required this.statusOf,
    required this.onStatus,
    required this.onTap,
    super.key,
  });

  final ResourceType type;
  final IconData icon;
  final Color color;
  final AsyncValue<List<T>> asyncValue;
  final String? Function(T item) statusOf;
  final ValueChanged<String> onStatus;
  final VoidCallback onTap;

  Widget _statusChip(
    ColorScheme scheme,
    TextTheme textTheme,
    String state,
    int count,
  ) {
    final (background, foreground) = switch (state) {
      'Not ok' ||
      'Dead' ||
      'Unhealthy' ||
      'Failed' ||
      'Error' ||
      'Down' => (scheme.errorContainer, scheme.onErrorContainer),
      'Running' ||
      'Ok' ||
      'Healthy' => (scheme.statusSuccessContainer, scheme.statusSuccess),
      'Deploying' ||
      'Building' ||
      'Restarting' ||
      'Pending' => (scheme.statusWarningContainer, scheme.statusWarning),
      _ => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
    };
    final label = switch ((type, state)) {
      (ResourceType.servers, 'Ok') => 'online',
      (ResourceType.servers, 'Not ok') => 'unreachable',
      (_, 'Ok') => 'OK',
      _ => state.toLowerCase(),
    };
    return ActionChip(
      backgroundColor: background,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelPadding: const EdgeInsets.symmetric(horizontal: 3),
      label: Text(
        '$count $label',
        style: textTheme.labelMedium?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: () => onStatus(state),
    );
  }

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
                  const Gap(8),
                  asyncValue.whenStale(
                    data: (items) {
                      final counts = <String, int>{};
                      var total = 0;
                      for (final item in items) {
                        final state = statusOf(item);
                        if (state == null) continue;
                        counts[state] = (counts[state] ?? 0) + 1;
                        total++;
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              AppAnimatedValue.text(
                                total.toString(),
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
                                    total == 1 ? type.singular : type.label,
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
                          if (counts.isEmpty)
                            const Text('None yet')
                          else
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final entry in counts.entries)
                                  _statusChip(
                                    scheme,
                                    textTheme,
                                    entry.key,
                                    entry.value,
                                  ),
                              ],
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
