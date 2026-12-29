import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resource_status_tile.dart';
import 'package:komodo_go/core/router/auto_refresh_state.dart';
import 'package:komodo_go/core/router/resource_routes.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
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

class _ResourcesViewState extends AutoRefreshState<ResourcesView> {
  final _search = TextEditingController();
  String _query = '';
  bool _searchVisible = false;

  @override
  int get shellTabIndex => 1;

  @override
  Future<void> autoRefresh() => Future.wait([
    ref.read(serversProvider.notifier).quietRefresh(),
    ref.read(swarmsProvider.notifier).quietRefresh(),
    ref.read(deploymentsProvider.notifier).quietRefresh(),
    ref.read(stacksProvider.notifier).quietRefresh(),
    ref.read(reposProvider.notifier).quietRefresh(),
    ref.read(syncsProvider.notifier).quietRefresh(),
    ref.read(buildsProvider.notifier).quietRefresh(),
    ref.read(proceduresProvider.notifier).quietRefresh(),
    ref.read(actionsProvider.notifier).quietRefresh(),
    ref.read(schedulesProvider.notifier).quietRefresh(),
  ]);

  Future<void> _refresh() => refreshProviders(ref, [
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
  ]);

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
    setResourceListFilter(ref, type, state);
    unawaited(context.push(resourceListRoute(type)));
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
              ? resourceListRoute(type)
              : resourceDetailRoute(
                  resourceListRoute(target ?? type),
                  id,
                  name: name,
                ),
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
            icon: Icon(_searchVisible ? AppIcons.close : AppIcons.search),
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
            final bottomInset = MediaQuery.paddingOf(context).bottom;
            final listPadding = isTablet
                ? EdgeInsets.fromLTRB(24, 24, 24, 28 + bottomInset)
                : EdgeInsets.fromLTRB(16, 16, 16, 20 + bottomInset);
            final maxGridWidth = width >= 1200 ? 1180.0 : double.infinity;

            final content = ResourceStatusGrid(
              types: ResourceType.values,
              intro: _intro,
              spacing: isTablet ? 12 : 10,
              maxColumns: width >= 1000 ? 4 : 3,
              onOpen: _openList,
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
                          prefixIcon: const Icon(AppIcons.search),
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
                    onRefresh: _refresh,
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
