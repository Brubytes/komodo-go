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
  bool _searchVisible = false;

  void _toggleSearch() {
    setState(() {
      _searchVisible = !_searchVisible;
      if (!_searchVisible) {
        _search.clear();
        _query = '';
      }
    });
  }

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
      appBar: MainAppBar(
        title: 'Resources',
        icon: AppIcons.resources,
        actions: [
          IconButton(
            tooltip: _searchVisible ? 'Close search' : 'Search resources',
            icon: Icon(_searchVisible ? Icons.close : Icons.search),
            onPressed: _toggleSearch,
          ),
        ],
      ),
      body: ShellTabScrollToTop(
        branchIndex: 1,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Local width: the content area is narrower than the window beside a
            // navigation rail or inside a split pane.
            final width = constraints.maxWidth;
            final isTablet = width >= 700;
            final scaler = MediaQuery.textScalerOf(context);
            final gridSpacing = isTablet ? 12.0 : 8.0;
            final bottomInset = MediaQuery.paddingOf(context).bottom;
            final listPadding = isTablet
                ? EdgeInsets.fromLTRB(24, 24, 24, 28 + bottomInset)
                : EdgeInsets.fromLTRB(12, 12, 12, 20 + bottomInset);
            final maxGridWidth = width >= 1200 ? 1180.0 : double.infinity;

            // Reserve room for the longest heading and a two-digit total.
            final minTileWidth =
                24 +
                TextPainter.computeWidth(
                  text: TextSpan(
                    text: ResourceType.deployments.label,
                    style: _titleStyle(context),
                    children: [
                      TextSpan(text: '88', style: _totalStyle(context)),
                    ],
                  ),
                  textDirection: Directionality.of(context),
                  textScaler: scaler,
                );
            final available =
                width.clamp(0.0, maxGridWidth) - listPadding.horizontal;
            final quickStatsColumns =
                ((available + gridSpacing) / (minTileWidth + gridSpacing))
                    .floor()
                    .clamp(1, width >= 1000 ? 4 : 3);

            // One heading and three status rows, scaled together for accessibility.
            final tileHeight =
                48 + scaler.scale(22) * 1.25 + scaler.scale(13) * 4.65;
            var animIndex = 0;
            List<Widget> rows(List<Widget> tiles) => [
              for (var i = 0; i < tiles.length; i += quickStatsColumns) ...[
                if (i > 0) Gap(gridSpacing),
                SizedBox(
                  height: tileHeight,
                  child: Row(
                    spacing: gridSpacing,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final tile in tiles.skip(i).take(quickStatsColumns))
                        Expanded(
                          child: _intro.wrap(animIndex++, tile, id: tile.key),
                        ),
                    ],
                  ),
                ),
              ],
            ];

            final content = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeader(title: 'Run'),
                ...rows(runTiles),
                const Gap(20),
                const _SectionHeader(title: 'Build & Automate'),
                ...rows(buildTiles),
              ],
            );

            return Column(
              children: [
                if (_searchVisible)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxGridWidth),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        listPadding.left,
                        12,
                        listPadding.right,
                        0,
                      ),
                      child: TextField(
                        key: const ValueKey('resources_search'),
                        controller: _search,
                        autofocus: true,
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
                    ),
                  ),
                Expanded(
                  child: RefreshIndicator(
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
                      key: ValueKey(_query.isEmpty),
                      itemCount: _query.isEmpty || matches.isEmpty
                          ? 1
                          : matches.length,
                      itemBuilder: (context, index) {
                        final Widget child;
                        if (_query.isEmpty) {
                          child = content;
                        } else if (matches.isEmpty) {
                          child = const Center(
                            child: Text('No matching resources'),
                          );
                        } else {
                          final result = matches[index];
                          final label = result.type.singular;
                          child = ListTile(
                            leading: Icon(
                              result.type.icon,
                              color: result.type.color,
                            ),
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
                  ),
                ),
              ],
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
TextStyle _titleStyle(BuildContext context) =>
    Theme.of(context).textTheme.titleMedium!.copyWith(
      fontSize: 17,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
    );

TextStyle _totalStyle(BuildContext context) =>
    Theme.of(context).textTheme.titleLarge!.copyWith(
      fontSize: 19,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.5,
    );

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

  // Keep the most actionable state visible even when the API returns
  // healthy resources first.
  int _priority(String state) => switch (state) {
    'Not ok' || 'Dead' || 'Unhealthy' || 'Failed' || 'Error' || 'Down' => 0,
    'Deploying' || 'Building' || 'Restarting' || 'Pending' => 1,
    'Running' || 'Ok' || 'Healthy' => 3,
    _ => 2,
  };

  String _label(String state) => switch ((type, state)) {
    (ResourceType.servers, 'Ok') => 'Online',
    (ResourceType.servers, 'Not ok') => 'Unreachable',
    (_, 'Ok') => 'OK',
    _ => state,
  };

  Color _tone(ColorScheme scheme, String state) => switch (_priority(state)) {
    0 => scheme.error,
    1 => scheme.statusWarning,
    3 => scheme.statusSuccess,
    _ => scheme.outline,
  };

  Widget _heading(BuildContext context, int total) {
    final label = total == 1 ? type.singular : type.label;
    final style = _titleStyle(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Give the full name priority over the decorative icon.
        final titleWidth = TextPainter.computeWidth(
          text: TextSpan(text: label, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        );
        return Row(
          children: [
            if (titleWidth + 25 <= constraints.maxWidth) ...[
              Icon(icon, color: color, size: 19),
              const Gap(6),
            ],
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _breakdown(BuildContext context, Map<String, int> counts) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final states = counts.keys.toList()
      ..sort((a, b) {
        final order = _priority(a).compareTo(_priority(b));
        return order == 0 ? a.compareTo(b) : order;
      });
    if (states.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'None yet',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }

    Widget line(String state) => Row(
      children: [
        Icon(Icons.circle, size: 7, color: _tone(scheme, state)),
        const Gap(7),
        Expanded(
          child: Text(
            _label(state),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const Gap(4),
        Text(
          '${counts[state]}',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: 4,
            child: Row(
              children: [
                for (final state in states)
                  Expanded(
                    flex: counts[state]!,
                    child: ColoredBox(
                      color: _tone(scheme, state),
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const Gap(5),
        for (final state in states.take(states.length > 3 ? 2 : 3))
          Expanded(
            child: Semantics(
              onLongPressHint: 'Filter by ${_label(state)}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: () => onStatus(state),
                child: line(state),
              ),
            ),
          ),
        if (states.length > 3)
          Expanded(
            child: PopupMenuButton<String>(
              tooltip: 'All ${type.label.toLowerCase()} statuses',
              onSelected: onStatus,
              itemBuilder: (_) => [
                for (final state in states)
                  PopupMenuItem(
                    value: state,
                    child: Text('${counts[state]} ${_label(state)}'),
                  ),
              ],
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '+${states.length - 2} more',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  Icon(Icons.expand_more, size: 16, color: scheme.primary),
                ],
              ),
            ),
          )
        else if (states.length < 3)
          Spacer(flex: 3 - states.length),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppTokens.radiusLg);
    final counts = <String, int>{};
    var total = 0;
    for (final item in asyncValue.value ?? <T>[]) {
      final state = statusOf(item);
      if (state == null) continue;
      counts[state] = (counts[state] ?? 0) + 1;
      total++;
    }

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
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: _heading(context, total)),
                      const Gap(4),
                      if (asyncValue.hasValue)
                        AppAnimatedValue.text(
                          total.toString(),
                          style: _totalStyle(context),
                        ),
                    ],
                  ),
                  const Gap(7),
                  Expanded(
                    child: asyncValue.whenStale(
                      data: (_) => _breakdown(context, counts),
                      loading: () =>
                          const Center(child: AppInlineSkeleton(size: 20)),
                      error: (_, _) =>
                          const Center(child: Icon(AppIcons.formError)),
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
