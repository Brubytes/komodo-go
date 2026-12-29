import 'dart:async';
import 'dart:convert';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/containers/containers_provider.dart';
import 'package:komodo_go/composition/resources/resource_name_resolver_provider.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/polling_route_aware_state.dart';
import 'package:komodo_go/core/router/resource_routes.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:komodo_go/core/router/shell_tab.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/ui/app_switcher.dart';
import 'package:komodo_go/core/utils/relative_time.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/async/refresh_progress_bar.dart';
import 'package:komodo_go/core/widgets/async/stale_data_banner.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/empty_error_state.dart';
import 'package:komodo_go/core/widgets/empty_state_view.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_usage_line.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/containers/data/models/container.dart';
import 'package:komodo_go/features/containers/data/repositories/container_repository.dart';
import 'package:komodo_go/features/containers/presentation/providers/container_inspection_provider.dart';
import 'package:komodo_go/features/containers/presentation/widgets/container_card.dart';
import 'package:komodo_go/features/containers/presentation/widgets/container_card_parts.dart';
import 'package:komodo_go/shared/logs/server_log_explorer.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_ref.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart' show FutureProviderFamily;

class ContainerDetailView extends ConsumerStatefulWidget {
  const ContainerDetailView({
    required this.serverId,
    required this.containerIdOrName,
    required this.initialItem,
    super.key,
  });

  final String serverId;
  final String containerIdOrName;
  final ContainerOverviewItem? initialItem;

  @override
  ConsumerState<ContainerDetailView> createState() =>
      _ContainerDetailViewState();
}

class _ContainerDetailViewState
    extends PollingRouteAwareState<ContainerDetailView> {
  static const _tabLogs = 'logs';
  static const _tabStats = 'stats';
  static const _tabInspect = 'inspect';

  final _tabsKey = GlobalKey<DetailTabScaffoldState>();
  late final int _shellTab = hostShellTab(context, fallback: 2);
  String _activeTabId = _tabLogs;
  var _autoRefreshLogs = true;
  var _pulling = false;
  Timer? _refreshTimer;

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  /// Keeps state, uptime and usage current, as often as the container list.
  void _syncRefreshTimer({required bool isActiveTab}) {
    if (!shouldPoll(isActiveTab: isActiveTab)) {
      _refreshTimer?.cancel();
      _refreshTimer = null;
      return;
    }
    _refreshTimer ??= Timer.periodic(const Duration(seconds: 10), (_) {
      if (!shouldRunPollTick()) return;
      unawaited(ref.read(containersProvider.notifier).pollRefresh());
    });
  }

  String get _container => Uri.decodeComponent(widget.containerIdOrName);

  @override
  Widget build(BuildContext context) {
    final serverId = widget.serverId;
    final container = _container;
    final containerSlice = ref.watch(
      containersProvider.select((async) {
        final value = async.value;
        return (
          hasValue: value != null,
          item: value == null ? null : _findItem(value.items),
          isBackgroundRefresh: async.isBackgroundRefresh,
          hasStaleError: async.hasStaleError,
          hasError: async.hasError,
          error: async.error,
        );
      }),
    );
    final inspectionAsync = ref.watch(
      containerInspectionProvider(
        serverIdOrName: serverId,
        containerIdOrName: container,
      ),
    );
    final resourceAsync = ref.watch(
      containerAssociatedResourceProvider(
        serverIdOrName: serverId,
        containerIdOrName: container,
      ),
    );
    // Keep the autoDispose actions notifier alive while this screen is shown
    // without rebuilding on unrelated action transitions.
    ref.watch(containerActionsProvider.select((state) => state.isLoading));
    final isShellActive = ref.watch(
      mainShellIndexProvider.select((i) => i == _shellTab),
    );
    _syncRefreshTimer(isActiveTab: isShellActive);
    final logsPolling = shouldPoll(
      isActiveTab: isShellActive && _activeTabId == _tabLogs,
      enabled: _autoRefreshLogs,
    );

    // The navigation-time item is only a placeholder until the list has
    // loaded once. After that the live list is the truth, and it keeps its
    // previous value while refreshing, so the header never reverts to a
    // stale snapshot.
    final ContainerOverviewItem? item;
    if (!containerSlice.hasValue) {
      item = widget.initialItem;
    } else {
      item = containerSlice.item;
    }
    final notFound = containerSlice.hasValue && item == null;

    final Widget headerContent;
    if (item != null) {
      headerContent = Column(
        key: const ValueKey('container_header_content'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RefreshProgressBar(
            active: containerSlice.isBackgroundRefresh && !_pulling,
          ),
          StaleDataBanner(
            visible: containerSlice.hasStaleError,
            error: containerSlice.error,
            onRetry: () => ref.invalidate(containersProvider),
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
          ),
          _buildHeader(context, item, resourceAsync.value),
        ],
      );
    } else if (containerSlice.hasError) {
      headerContent = ErrorStateView.fromError(
        key: const ValueKey('container_header_error'),
        title: 'Failed to load container',
        error: containerSlice.error!,
        onRetry: () => ref.invalidate(containersProvider),
      );
    } else if (notFound) {
      headerContent = const _NotFound(key: ValueKey('container_header_empty'));
    } else {
      headerContent = const AppSkeletonCard(
        key: ValueKey('container_header_skeleton'),
      );
    }

    final status = item == null ? null : _appBarStatus(item.container);

    return Scaffold(
      appBar: MainAppBar(
        title: item?.container.name ?? container,
        icon: AppIcons.containers,
        status: status,
      ),
      bottomNavigationBar: item == null ? null : _buildActionBar(item),
      body: DetailTabScaffold(
        key: _tabsKey,
        initialTabId: _tabLogs,
        tone: status?.tone,
        onTabChanged: (id) => setState(() => _activeTabId = id),
        onRefresh: () async {
          setState(() => _pulling = true);
          try {
            await refreshProviders(ref, [
              containersProvider.future,
              containerInspectionProvider(
                serverIdOrName: serverId,
                containerIdOrName: container,
              ).future,
              containerAssociatedResourceProvider(
                serverIdOrName: serverId,
                containerIdOrName: container,
              ).future,
            ]);
          } finally {
            if (mounted) setState(() => _pulling = false);
          }
        },
        headerSlivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: AppSwitcher(child: headerContent),
            ),
          ),
        ],
        tabs: [
          DetailTabSpec(
            id: _tabLogs,
            collapseHeaderOnSelect: true,
            label: 'Log',
            icon: AppIcons.log,
            body: DetailTabFillBody(
              child: ServerLogExplorer(
                title: '${item?.container.name ?? container} · Log',
                key: ValueKey('container_log_explorer_$container'),
                fillHeight: true,
                autoRefresh: logsPolling,
                onAutoRefreshChanged: (value) =>
                    setState(() => _autoRefreshLogs = value),
                loader: (request) async {
                  final repository = ref.read(containerRepositoryProvider);
                  if (repository == null) {
                    throw StateError('No active Komodo connection.');
                  }
                  final result = request.isSearch
                      ? await repository.searchServerLog(
                          serverIdOrName: serverId,
                          containerIdOrName: container,
                          terms: request.terms,
                          combinator: request.combinator,
                          invert: request.invert,
                          timestamps: request.timestamps,
                        )
                      : await repository.loadServerLog(
                          serverIdOrName: serverId,
                          containerIdOrName: container,
                          tail: request.tail,
                          timestamps: request.timestamps,
                        );
                  return result.fold(
                    (failure) => throw StateError(failure.displayMessage),
                    (log) => log,
                  );
                },
              ),
            ),
          ),
          DetailTabSpec(
            id: _tabStats,
            label: 'Stats',
            icon: AppIcons.stats,
            body: DetailTabScrollView.box(
              scrollKey: PageStorageKey('container_${container}_stats'),
              child: item == null
                  ? const _NotFound()
                  : _ContainerStatsPanel(container: item.container),
            ),
          ),
          DetailTabSpec(
            id: _tabInspect,
            label: 'Inspect',
            icon: AppIcons.search,
            body: DetailTabScrollView.box(
              scrollKey: PageStorageKey('container_${container}_inspect'),
              child: _ContainerInspectionPanel(
                inspectionAsync: inspectionAsync,
                showProgress: !_pulling,
                onRetry: () => ref.invalidate(
                  containerInspectionProvider(
                    serverIdOrName: serverId,
                    containerIdOrName: container,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  ContainerOverviewItem? _findItem(List<ContainerOverviewItem> items) {
    final normalized = _container;
    for (final item in items) {
      if (item.serverId != widget.serverId) continue;
      final id = item.container.id;
      if (id != null && id == normalized) return item;
      if (item.container.name == normalized) return item;
    }
    return null;
  }

  MainAppBarStatus _appBarStatus(ContainerListItem container) {
    final spec = containerStatusSpec(container);
    // Docker repeats the state in its status text, e.g. "Up 3 days (healthy)".
    final detail = container.status?.trim() ?? '';
    return MainAppBarStatus(
      label: spec.label,
      detail: detail.isEmpty ? null : detail,
      tone: spec.tone,
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ContainerOverviewItem item,
    ContainerAssociatedResource? resource,
  ) {
    final info = item.container;
    final image = info.image ?? '';
    final stats = info.stats;
    DetailFact? linkedFact;
    if (resource != null) {
      final isStack = resource.type == ContainerResourceType.stack;
      final name = ref
          .watch(_linkedResourceNameProvider((resource.type, resource.id)))
          .value;
      linkedFact = DetailFact(
        icon: isStack ? AppIcons.stacks : AppIcons.deployments,
        label: isStack ? 'Stack' : 'Deployment',
        value: (name ?? '').isNotEmpty ? name! : resource.id,
        onTap: () => context.push(
          resourceDetailRoute(
            isStack ? AppRoutes.stacks : AppRoutes.deployments,
            resource.id,
            name: name,
          ),
        ),
      );
    }

    return DetailResourceHeader(
      facts: [
        if (item.serverName.isNotEmpty)
          DetailFact(
            icon: AppIcons.server,
            label: 'Server',
            value: item.serverName,
            onTap: () => context.push(
              resourceDetailRoute(
                AppRoutes.servers,
                item.serverId,
                name: item.serverName,
              ),
            ),
          ),
        ?linkedFact,
        if (stats != null && stats.cpuPerc.trim().isNotEmpty)
          DetailFact(
            icon: AppIcons.cpu,
            label: 'CPU',
            value: stats.cpuPerc.trim(),
          ),
        if (stats != null && stats.memUsage.trim().isNotEmpty)
          DetailFact(
            icon: AppIcons.memory,
            label: 'Memory',
            value: formatDockerUsedMemory(stats.memUsage),
          ),
        if (image.isNotEmpty)
          DetailFact(
            icon: AppIcons.image,
            label: 'Image',
            value: image,
            fullValue: image,
          ),
      ],
    );
  }

  void _openShell(ContainerOverviewItem item) => unawaited(
    context.push(
      AppRoutes.containerTerminal(widget.serverId, item.container.name),
    ),
  );

  Widget _buildActionBar(ContainerOverviewItem item) {
    final state = item.container.state;
    final running = state == ContainerState.running;
    final paused = state == ContainerState.paused;
    final restarting = state == ContainerState.restarting;
    final stopped =
        state == ContainerState.exited ||
        state == ContainerState.created ||
        state == ContainerState.dead;

    VoidCallback call(ContainerAction action) =>
        () => _handleAction(item, action);

    final restart = DetailActionButton(
      label: 'Restart',
      icon: AppIcons.restart,
      onPressed: call(ContainerAction.restart),
    );

    return DetailActionBar(
      primary: paused
          ? DetailActionButton(
              label: 'Resume',
              icon: AppIcons.play,
              onPressed: call(ContainerAction.unpause),
            )
          : running || restarting
          ? restart
          : DetailActionButton(
              label: 'Start',
              icon: AppIcons.play,
              onPressed: stopped ? call(ContainerAction.start) : null,
            ),
      secondary: [
        if (running)
          DetailActionButton(
            label: 'Exec',
            icon: AppIcons.terminal,
            onPressed: () => _openShell(item),
          ),
        if (running || paused || restarting)
          DetailActionButton(
            label: 'Stop',
            icon: AppIcons.stop,
            onPressed: call(ContainerAction.stop),
          ),
      ],
      moreGroups: resourceMenuGroups(
        lifecycle: [
          if (paused ||
              state == ContainerState.exited ||
              state == ContainerState.created)
            ResourceMenuItems.restart(call(ContainerAction.restart)),
          if (running) ResourceMenuItems.pause(call(ContainerAction.pause)),
        ],
        danger: [
          if (state != ContainerState.removing)
            ResourceMenuItems.destroy(
              call(ContainerAction.remove),
              label: 'Remove',
            ),
        ],
      ),
    );
  }

  Future<void> _handleAction(
    ContainerOverviewItem item,
    ContainerAction action,
  ) async {
    final container = _container;
    final name = item.container.name.isEmpty ? container : item.container.name;

    if (action == ContainerAction.restart) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Restart $name?',
        message: 'This restarts the container. It is briefly unavailable.',
        confirmLabel: 'Restart',
        destructive: false,
      );
      if (!confirmed || !mounted) return;
    }
    if (action == ContainerAction.stop) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Stop $name?',
        message:
            'This stops the container $name. A managed Stack or Deployment '
            'may start it again.',
        confirmLabel: 'Stop',
      );
      if (!confirmed || !mounted) return;
    }
    if (action == ContainerAction.remove) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Remove container?',
        message:
            'This permanently removes $name. '
            'A managed Stack or Deployment may recreate it.',
        confirmLabel: 'Remove',
      );
      if (!confirmed || !mounted) return;
    }

    final serverId = widget.serverId;
    final actions = ref.read(containerActionsProvider.notifier);
    final success = await switch (action) {
      ContainerAction.start => actions.start(
        serverIdOrName: serverId,
        containerIdOrName: container,
      ),
      ContainerAction.restart => actions.restart(
        serverIdOrName: serverId,
        containerIdOrName: container,
      ),
      ContainerAction.pause => actions.pause(
        serverIdOrName: serverId,
        containerIdOrName: container,
      ),
      ContainerAction.unpause => actions.unpause(
        serverIdOrName: serverId,
        containerIdOrName: container,
      ),
      ContainerAction.stop => actions.stop(
        serverIdOrName: serverId,
        containerIdOrName: container,
      ),
      ContainerAction.remove => actions.remove(
        serverIdOrName: serverId,
        containerIdOrName: container,
      ),
    };
    if (!mounted) return;
    final error = ref.read(containerActionsProvider).asError?.error;
    AppSnackBar.show(
      context,
      success
          ? 'Action submitted. Check updates for the result.'
          : error != null
          ? 'Action failed: $error'
          : 'Action failed. Please try again.',
      tone: success ? AppSnackBarTone.success : AppSnackBarTone.error,
    );
    if (success) {
      ref
        ..invalidate(
          containerInspectionProvider(
            serverIdOrName: serverId,
            containerIdOrName: container,
          ),
        )
        ..invalidate(
          containerAssociatedResourceProvider(
            serverIdOrName: serverId,
            containerIdOrName: container,
          ),
        );
    }
  }
}

final FutureProviderFamily<String?, (ContainerResourceType, String)>
_linkedResourceNameProvider = FutureProvider.autoDispose
    .family<String?, (ContainerResourceType, String)>((ref, args) async {
      try {
        final resolver = ref.watch(composedResourceNameResolverProvider);
        return await resolver(
          ResourceRef(
            kind: args.$1 == ContainerResourceType.stack
                ? ResourceKind.stacks
                : ResourceKind.deployments,
            id: args.$2,
          ),
        );
      } on Object {
        return null;
      }
    });

/// Current usage and I/O as Docker reports them, plus networks and ports.
class _ContainerStatsPanel extends StatelessWidget {
  const _ContainerStatsPanel({required this.container});

  final ContainerListItem container;

  @override
  Widget build(BuildContext context) {
    final stats = container.stats;
    final cpu = stats?.cpuPercentValue;
    final memory = stats?.memPercentValue;
    final ports = container.ports.map(formatContainerPort).toSet().toList();
    final facts = [
      ('Network in / out', stats?.netIo ?? ''),
      ('Disk read / write', stats?.blockIo ?? ''),
      ('Processes', stats?.pids ?? ''),
      ('Networks', container.networks.join(', ')),
      ('Ports', ports.join('\n')),
    ].where((fact) => fact.$2.trim().isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (cpu == null && memory == null)
          EmptyStateView.inline(
            icon: AppIcons.activity,
            title: 'No current stats',
            message: container.state == ContainerState.running
                ? 'Usage appears after the next server check. Pull to refresh.'
                : 'Docker reports usage for running containers only.',
          )
        else
          RowGroup(
            children: [
              if (cpu != null)
                DetailUsageRow(
                  icon: AppIcons.cpu,
                  title: 'CPU Usage',
                  value: stats!.cpuPerc.trim(),
                  percent: cpu,
                  tone: usageTone(cpu),
                ),
              if (memory != null)
                DetailUsageRow(
                  icon: AppIcons.memory,
                  title: 'Memory Usage',
                  value: '${memory.toStringAsFixed(1)}%',
                  percent: memory,
                  detail: stats!.memUsage.trim(),
                  tone: usageTone(memory),
                ),
            ],
          ),
        if (facts.isNotEmpty) ...[
          const Gap(AppSpacing.md),
          RowGroup(
            children: [
              for (final (label, value) in facts)
                DetailValueRow(label: label, value: value.trim()),
            ],
          ),
        ],
      ],
    );
  }
}

class _ContainerInspectionPanel extends StatelessWidget {
  const _ContainerInspectionPanel({
    required this.inspectionAsync,
    required this.onRetry,
    required this.showProgress,
  });

  final bool showProgress;

  final AsyncValue<ContainerInspection?> inspectionAsync;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AsyncContent<ContainerInspection?>(
      value: inspectionAsync,
      errorTitle: 'Inspection unavailable',
      onRetry: onRetry,
      showProgress: showProgress,
      skeletonBuilder: (_) => const DetailTabSkeleton(count: 1),
      builder: (context, inspection) {
        if (inspection == null) return const _NotFound();
        return DetailSection(
          title: 'Inspect',
          icon: AppIcons.eye,
          child: Column(
            children: [
              DetailKeyValueRow(label: 'ID', value: inspection.id ?? '—'),
              DetailKeyValueRow(
                label: 'Created',
                value: switch (DateTime.tryParse(inspection.created ?? '')) {
                  final created? => formatDateTime(created),
                  null => inspection.created ?? '—',
                },
              ),
              DetailKeyValueRow(
                label: 'Platform / driver',
                value:
                    '${inspection.platform ?? '—'} / ${inspection.driver ?? '—'}',
              ),
              DetailKeyValueRow(
                label: 'Command',
                value: [inspection.path, ...inspection.args]
                    .whereType<String>()
                    .where((value) => value.isNotEmpty)
                    .join(' '),
              ),
              DetailKeyValueRow(
                label: 'Restart count',
                value: inspection.restartCount?.toString() ?? '—',
              ),
              if (inspection.mounts.isNotEmpty) ...[
                const Gap(8),
                DetailSubCard(
                  title: 'Mounts (${inspection.mounts.length})',
                  icon: AppIcons.hardDrive,
                  child: Column(
                    children: [
                      for (final mount in inspection.mounts)
                        DetailKeyValueRow(
                          label: mount['destination'] as String? ?? 'Mount',
                          value:
                              mount['source'] as String? ??
                              mount['name'] as String? ??
                              '—',
                        ),
                    ],
                  ),
                ),
              ],
              const Gap(12),
              IsolatedExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Raw Docker inspection'),
                children: [
                  DetailCodeBlock(
                    code: const JsonEncoder.withIndent('  ').convert(
                      inspection.raw,
                    ),
                    tabletMaxHeight: 520,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound({super.key});

  @override
  Widget build(BuildContext context) {
    return const AppCardSurface(
      child: Text('Container not found.'),
    );
  }
}
