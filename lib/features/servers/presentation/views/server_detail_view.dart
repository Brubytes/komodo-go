import 'dart:async';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/polling_route_aware_state.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/async/editor_host.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/data/models/server_docker.dart';
import 'package:komodo_go/features/servers/data/models/system_information.dart';
import 'package:komodo_go/features/servers/data/models/system_stats.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/servers/presentation/views/server_detail/server_detail_sections.dart';
import 'package:material_ui/material_ui.dart';

/// View displaying detailed server information.
class ServerDetailView extends ConsumerStatefulWidget {
  const ServerDetailView({
    required this.serverId,
    required this.serverName,
    this.manageGroups = const <DetailActionGroup>[],
    super.key,
  });

  final String serverId;
  final String serverName;

  /// Extra "Manage" groups appended to the More menu (metadata, copy, ...).
  final List<DetailActionGroup> manageGroups;

  @override
  ConsumerState<ServerDetailView> createState() => _ServerDetailViewState();
}

class _ServerDetailViewState extends PollingRouteAwareState<ServerDetailView>
    with DetailDirtySnackBarMixin<ServerDetailView> {
  static const _tabStats = 'stats';
  static const _tabDocker = 'docker';
  static const _tabConfig = 'config';
  static const _tabSystem = 'system';

  String _currentTabId = _tabStats;
  var _dirty = false;

  void _setDirty(bool dirty) {
    if (_dirty == dirty) return;
    _dirty = dirty;
    // Lets the config EditorHost adopt data it held back while dirty.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  var _pulling = false;
  Timer? _statsRefreshTimer;
  ProviderSubscription<bool>? _activeTabSubscription;
  final _configEditorKey = GlobalKey<ServerConfigEditorContentState>();
  var _configSaveInFlight = false;
  ServerStatsGranularity _historyGranularity = ServerStatsGranularity.oneMinute;
  final _lastHistory = LastAsyncValue<HistoricalSystemStatsPage?>();
  bool _useFixedPercentScale = true;

  SystemStats? _lastRecordedStats;
  DateTime? _previousSampleTs;
  double? _previousIngressBytes;
  double? _previousEgressBytes;
  double? _ingressBytesPerSecond;
  double? _egressBytesPerSecond;

  @override
  void initState() {
    super.initState();

    _activeTabSubscription = ref.listenManual<bool>(
      mainShellIndexProvider.select((i) => i == 1),
      (_, isActive) {
        if (!mounted) return;
        _syncStatsTimer(isShellTabActive: isActive);
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncStatsTimer(isShellTabActive: ref.read(mainShellIndexProvider) == 1);
    });
  }

  @override
  void didUpdateWidget(ServerDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The remembered history belongs to one server; never bridge to another.
    if (oldWidget.serverId != widget.serverId) {
      _lastHistory.clear();
      _lastRecordedStats = null;
      _previousSampleTs = null;
      _previousIngressBytes = null;
      _previousEgressBytes = null;
      _ingressBytesPerSecond = null;
      _egressBytesPerSecond = null;
    }
  }

  @override
  void dispose() {
    _statsRefreshTimer?.cancel();
    _statsRefreshTimer = null;
    _activeTabSubscription?.close();
    _activeTabSubscription = null;
    super.dispose();
  }

  @override
  void onVisibilityChanged() {
    if (!mounted) return;
    _syncStatsTimer(isShellTabActive: ref.read(mainShellIndexProvider) == 1);
    super.onVisibilityChanged();
  }

  void _onTabChanged(String id) {
    if (!mounted) return;
    _currentTabId = id;
    _syncStatsTimer(isShellTabActive: ref.read(mainShellIndexProvider) == 1);
  }

  void _startStatsTimer() {
    if (_statsRefreshTimer != null) return;
    _statsRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!shouldRunPollTick()) return;
      unawaited(
        ref.read(serverStatsProvider(widget.serverId).notifier).pollRefresh(),
      );
    });
    unawaited(
      ref.read(serverStatsProvider(widget.serverId).notifier).pollRefresh(),
    );
  }

  void _stopStatsTimer() {
    _statsRefreshTimer?.cancel();
    _statsRefreshTimer = null;
  }

  void _syncStatsTimer({required bool isShellTabActive}) {
    final isStatsTabActive = _currentTabId == _tabStats;
    final isActiveTab = isShellTabActive && isStatsTabActive;
    if (shouldPoll(isActiveTab: isActiveTab)) {
      _startStatsTimer();
    } else {
      _stopStatsTimer();
    }
  }

  void _recordSample(SystemStats stats) {
    if (identical(stats, _lastRecordedStats) || stats == _lastRecordedStats) {
      return;
    }
    _lastRecordedStats = stats;

    final now = DateTime.now();
    final previousSampleTs = _previousSampleTs;
    final previousIngressBytes = _previousIngressBytes;
    final previousEgressBytes = _previousEgressBytes;

    _previousSampleTs = now;
    _previousIngressBytes = stats.networkIngressBytes;
    _previousEgressBytes = stats.networkEgressBytes;

    double ingressBps = 0;
    double egressBps = 0;
    if (previousSampleTs != null &&
        previousIngressBytes != null &&
        previousEgressBytes != null) {
      final dtSeconds =
          now.difference(previousSampleTs).inMilliseconds.toDouble() / 1000.0;

      if (dtSeconds > 0) {
        final ingressDelta = stats.networkIngressBytes - previousIngressBytes;
        final egressDelta = stats.networkEgressBytes - previousEgressBytes;

        if (ingressDelta >= 0 && egressDelta >= 0) {
          ingressBps = ingressDelta / dtSeconds;
          egressBps = egressDelta / dtSeconds;
        }
      }
    }

    _ingressBytesPerSecond = ingressBps;
    _egressBytesPerSecond = egressBps;
  }

  @override
  Widget build(BuildContext context) {
    final serverAsync = ref.watch(serverDetailProvider(widget.serverId));
    final statsAsync = ref.watch(serverStatsProvider(widget.serverId));
    // Switching granularity creates a new provider instance with no value;
    // keep showing the previous chart (as a refresh) while it loads.
    final historyAsync = _lastHistory.resolve(
      ref.watch(
        serverStatsHistoryProvider(widget.serverId, _historyGranularity),
      ),
    );
    final processesAsync = ref.watch(serverProcessesProvider(widget.serverId));
    final systemInfoAsync = ref.watch(
      serverSystemInformationProvider(widget.serverId),
    );
    final listServer = ref.watch(
      serversProvider.select((async) {
        final servers = async.value;
        if (servers == null) return null;
        for (final s in servers) {
          if (s.id == widget.serverId) return s;
        }
        return null;
      }),
    );
    final actionBusy = ref.watch(
      serverActionsProvider.select((state) => state.isLoading),
    );

    final server = serverAsync.value;
    final state = (listServer ?? server)?.state;
    final offline = state == ServerState.notOk || state == ServerState.disabled;
    final stats = offline || statsAsync.hasError ? null : statsAsync.value;
    if (stats != null) {
      _recordSample(stats);
    }
    final systemInformation = systemInfoAsync.value;

    return UnsavedChangesGuard(
      dirty: _dirty,
      onDiscarded: hideDirtySnackBar,
      child: Scaffold(
        appBar: MainAppBar(
          title: widget.serverName,
          icon: AppIcons.server,
          markColor: AppTokens.resourceServers,
          markUseGradient: true,
          centerTitle: true,
          status: serverAppBarStatus(
            server: server,
            listServer: listServer,
          ),
          actions: [
            if (listServer?.info?.terminalsDisabled != true)
              IconButton(
                tooltip: 'Open terminal',
                icon: const Icon(AppIcons.terminal),
                onPressed: () => unawaited(
                  context.push(
                    AppRoutes.serverTerminal(
                      widget.serverId,
                      name: widget.serverName,
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: DetailTabScaffold(
          initialTabId: _tabStats,
          onTabChanged: _onTabChanged,
          onRefresh: _refreshAll,
          headerSlivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ServerHeader(
                      server: server ?? listServer,
                      listServer: listServer,
                      stats: stats,
                      systemInformation: systemInformation,
                      ingressBytesPerSecond: stats == null
                          ? null
                          : _ingressBytesPerSecond,
                      egressBytesPerSecond: stats == null
                          ? null
                          : _egressBytesPerSecond,
                    ),
                    const Gap(AppSpacing.md),
                    DetailActionBar(
                      primary: DetailActionButton(
                        label: 'Refresh',
                        icon: AppIcons.refresh,
                        loading: _pulling,
                        onPressed: _pulling
                            ? null
                            : () => unawaited(_refreshAll()),
                      ),
                      secondary: offline
                          ? DetailActionButton(
                              label: 'Connection',
                              icon: AppIcons.info,
                              onPressed: () => unawaited(
                                _showConnection(server ?? listServer),
                              ),
                            )
                          : DetailActionButton(
                              label: 'Prune…',
                              icon: AppIcons.maintenance,
                              loading: actionBusy,
                              onPressed: actionBusy
                                  ? null
                                  : () => unawaited(_openPruneSheet()),
                            ),
                      moreGroups: [
                        DetailActionGroup(
                          label: 'Containers',
                          items: [
                            DetailActionItem(
                              label: ServerContainerBulkAction.startAll.label,
                              icon: AppIcons.play,
                              enabled: !actionBusy,
                              onSelected: () => unawaited(
                                _runBulkContainerAction(
                                  ServerContainerBulkAction.startAll,
                                ),
                              ),
                            ),
                            DetailActionItem(
                              label: ServerContainerBulkAction.restartAll.label,
                              icon: AppIcons.refresh,
                              enabled: !actionBusy,
                              onSelected: () => unawaited(
                                _runBulkContainerAction(
                                  ServerContainerBulkAction.restartAll,
                                ),
                              ),
                            ),
                            DetailActionItem(
                              label: ServerContainerBulkAction.unpauseAll.label,
                              icon: AppIcons.play,
                              enabled: !actionBusy,
                              onSelected: () => unawaited(
                                _runBulkContainerAction(
                                  ServerContainerBulkAction.unpauseAll,
                                ),
                              ),
                            ),
                            DetailActionItem(
                              label: ServerContainerBulkAction.pauseAll.label,
                              icon: AppIcons.pause,
                              destructive: true,
                              enabled: !actionBusy,
                              onSelected: () => unawaited(
                                _runBulkContainerAction(
                                  ServerContainerBulkAction.pauseAll,
                                ),
                              ),
                            ),
                            DetailActionItem(
                              label: ServerContainerBulkAction.stopAll.label,
                              icon: AppIcons.stop,
                              destructive: true,
                              enabled: !actionBusy,
                              onSelected: () => unawaited(
                                _runBulkContainerAction(
                                  ServerContainerBulkAction.stopAll,
                                ),
                              ),
                            ),
                          ],
                        ),
                        DetailActionGroup(
                          label: 'Docker',
                          items: [
                            if (offline)
                              DetailActionItem(
                                label: 'Prune…',
                                icon: AppIcons.maintenance,
                                enabled: !actionBusy,
                                onSelected: () => unawaited(_openPruneSheet()),
                              ),
                            DetailActionItem(
                              label: 'Create network',
                              icon: AppIcons.add,
                              enabled: !actionBusy,
                              onSelected: () => unawaited(_createNetwork()),
                            ),
                          ],
                        ),
                        ...widget.manageGroups,
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          tabs: [
            DetailTabSpec(
              id: _tabStats,
              label: 'Stats',
              icon: AppIcons.activity,
              body: DetailTabScrollView.box(
                scrollKey: PageStorageKey('server_${widget.serverId}_stats'),
                child: AsyncContent<HistoricalSystemStatsPage?>(
                  value: historyAsync,
                  errorTitle: 'Historical stats unavailable',
                  onRetry: () => ref.invalidate(
                    serverStatsHistoryProvider(
                      widget.serverId,
                      _historyGranularity,
                    ),
                  ),
                  showProgress: !_pulling,
                  skeletonBuilder: (_) => const DetailTabSkeleton(count: 1),
                  builder: (context, history) => DetailSurface(
                    child: StatsHistoryContent(
                      history: history?.stats ?? const [],
                      latestStats: stats,
                      granularity: _historyGranularity,
                      useFixedPercentScale: _useFixedPercentScale,
                      onGranularityChanged: (value) {
                        setState(() => _historyGranularity = value);
                      },
                      onScaleChanged: (value) {
                        setState(() => _useFixedPercentScale = value);
                      },
                    ),
                  ),
                ),
              ),
            ),
            DetailTabSpec(
              id: _tabDocker,
              label: 'Docker',
              icon: AppIcons.containers,
              body: DetailTabScrollView.box(
                scrollKey: PageStorageKey('server_${widget.serverId}_docker'),
                child: ServerDockerTab(
                  serverId: widget.serverId,
                  serverName: widget.serverName,
                  showProgress: !_pulling,
                  onPrune: _confirmAndPrune,
                  onCreateNetwork: _createNetwork,
                  onDeleteImage: _deleteImage,
                  onDeleteVolume: _deleteVolume,
                  onDeleteNetwork: _deleteNetwork,
                ),
              ),
            ),
            DetailTabSpec(
              id: _tabConfig,
              label: 'Config',
              icon: AppIcons.bolt,
              body: DetailTabScrollView.box(
                scrollKey: PageStorageKey('server_${widget.serverId}_config'),
                child: EditorHost<Server>(
                  value: serverAsync,
                  isDirty: () => _dirty,
                  errorTitle: 'Could not load config',
                  onRetry: () =>
                      ref.invalidate(serverDetailProvider(widget.serverId)),
                  skeletonBuilder: (_) => const AppSkeletonCard(),
                  showProgress: !_pulling,
                  emptyBuilder: (_) => const ServerMessageCard(
                    message: 'No config available',
                  ),
                  builder: (context, server) => server.config != null
                      ? ServerConfigEditorContent(
                          key: _configEditorKey,
                          initialConfig: server.config!,
                          onDirtyChanged: (dirty) {
                            _setDirty(dirty);
                            syncDirtySnackBar(
                              dirty: dirty,
                              onDiscard: () => _discardConfig(server),
                              onSave: () => _saveConfig(server: server),
                              saveEnabled: !_configSaveInFlight,
                              saving: _configSaveInFlight,
                            );
                          },
                        )
                      : const ServerMessageCard(
                          message: 'No config available',
                        ),
                ),
              ),
            ),
            DetailTabSpec(
              id: _tabSystem,
              label: 'System',
              icon: AppIcons.cpu,
              body: DetailTabScrollView.box(
                scrollKey: PageStorageKey('server_${widget.serverId}_system'),
                child: AsyncContent<SystemInformation?>(
                  value: systemInfoAsync,
                  errorTitle: 'System info unavailable',
                  onRetry: () => ref.invalidate(
                    serverSystemInformationProvider(widget.serverId),
                  ),
                  showProgress: !_pulling,
                  skeletonBuilder: (_) => const DetailTabSkeleton(count: 1),
                  builder: (context, info) => info != null
                      ? DetailSurface(
                          child: Column(
                            children: [
                              ServerSystemInfoContent(
                                info: info,
                                terminalsDisabled:
                                    listServer?.info?.terminalsDisabled,
                                containerTerminalsDisabled:
                                    listServer?.info?.containerExecDisabled,
                              ),
                              const Gap(AppSpacing.md),
                              AsyncContent<List<SystemProcess>>(
                                value: processesAsync,
                                errorTitle: 'Processes unavailable',
                                showProgress: false,
                                onRetry: () => ref.invalidate(
                                  serverProcessesProvider(widget.serverId),
                                ),
                                skeletonBuilder: (_) => const AppSkeletonCard(),
                                builder: (context, processes) =>
                                    SystemProcessesContent(
                                      processes: processes,
                                    ),
                              ),
                            ],
                          ),
                        )
                      : const ServerMessageCard(
                          message: 'System info unavailable',
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showConnection(Server? server) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(widget.serverName),
      scrollable: true,
      content: Text(
        [
          if (server != null && server.address.isNotEmpty) server.address,
          'Check that the server is enabled, Periphery is running, and Core can reach this address. Review the address in Config, then refresh.',
        ].join('\n\n'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  Future<void> _refreshAll() async {
    if (_pulling) return;
    setState(() => _pulling = true);
    try {
      await refreshProviders(ref, [
        serversProvider.future,
        serverDetailProvider(widget.serverId).future,
        serverSystemInformationProvider(widget.serverId).future,
        serverStatsProvider(widget.serverId).future,
        serverStatsHistoryProvider(widget.serverId, _historyGranularity).future,
        serverProcessesProvider(widget.serverId).future,
        serverImagesProvider(widget.serverId).future,
        serverVolumesProvider(widget.serverId).future,
        serverNetworksProvider(widget.serverId).future,
      ]);
      if (!mounted) return;
      final servers = ref.read(serversProvider);
      final current = servers.value
          ?.where((s) => s.id == widget.serverId)
          .firstOrNull;
      final sample = ref.read(serverStatsProvider(widget.serverId));
      final result = switch (servers.hasError ? null : current?.state) {
        ServerState.notOk => 'Server still unreachable',
        ServerState.disabled => 'Server disabled',
        ServerState.ok when !sample.hasError && sample.value != null =>
          'Server online',
        ServerState.ok => 'Server online · stats unavailable',
        _ => 'Could not verify server status',
      };
      AppSnackBar.show(
        context,
        '$result · Checked at ${TimeOfDay.now().format(context)}',
      );
    } finally {
      if (mounted) setState(() => _pulling = false);
    }
  }

  Future<void> _openPruneSheet() async {
    final kind = await showServerPruneSheet(
      context,
      serverName: widget.serverName,
    );
    if (kind == null || !mounted) return;
    await _confirmAndPrune(kind);
  }

  Future<void> _confirmAndPrune(ServerPruneKind kind) async {
    final confirmed = await confirmDestructive(
      context,
      title: '${kind.label}?',
      message: '${kind.description}\n\nTarget: ${widget.serverName}',
      confirmLabel: kind.label,
      destructive: kind.destructive,
    );
    if (!confirmed || !mounted) return;

    final outcome = await ref
        .read(serverActionsProvider.notifier)
        .prune(serverId: widget.serverId, kind: kind);
    if (!mounted) return;
    _showActionFeedback(
      outcome: outcome,
      successMessage: kind.successMessage,
      startedMessage: '${kind.label} started',
      fallbackError: 'Failed to ${kind.label.toLowerCase()}',
    );
  }

  Future<void> _runBulkContainerAction(ServerContainerBulkAction action) async {
    final confirmed = await confirmDestructive(
      context,
      title: '${action.label}?',
      message: '${action.confirmMessage}\n\nTarget: ${widget.serverName}',
      confirmLabel: action.confirmLabel,
      destructive: action.destructive,
    );
    if (!confirmed || !mounted) return;

    final outcome = await ref
        .read(serverActionsProvider.notifier)
        .bulkContainerAction(serverId: widget.serverId, action: action);
    if (!mounted) return;
    _showActionFeedback(
      outcome: outcome,
      successMessage: action.successMessage,
      startedMessage: '${action.label} started',
      fallbackError: 'Failed to ${action.label.toLowerCase()}',
    );
  }

  Future<void> _createNetwork() async {
    final name = await showCreateNetworkDialog(
      context,
      serverName: widget.serverName,
    );
    if (name == null || !mounted) return;

    final outcome = await ref
        .read(serverActionsProvider.notifier)
        .createNetwork(serverId: widget.serverId, name: name);
    if (!mounted) return;
    _showActionFeedback(
      outcome: outcome,
      successMessage: 'Created network "$name"',
      startedMessage: 'Creating network "$name"',
      fallbackError: 'Failed to create network',
    );
  }

  Future<void> _deleteImage(DockerImageListItem image) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete image?',
      message: image.inUse
          ? '"${image.displayName}" is currently in use by a container. Deleting it may fail unless containers using it are removed first.'
          : 'Remove Docker image "${image.displayName}" from ${widget.serverName}?',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;

    final outcome = await ref
        .read(serverActionsProvider.notifier)
        .deleteImage(serverId: widget.serverId, name: image.deleteIdentifier);
    if (!mounted) return;
    _showActionFeedback(
      outcome: outcome,
      successMessage: 'Deleted image "${image.displayName}"',
      startedMessage: 'Deleting image "${image.displayName}"',
      fallbackError: 'Failed to delete image',
    );
  }

  Future<void> _deleteVolume(DockerVolumeListItem volume) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete volume?',
      message:
          'Permanently delete Docker volume "${volume.name}" on ${widget.serverName}? Data stored in this volume cannot be recovered.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;

    final outcome = await ref
        .read(serverActionsProvider.notifier)
        .deleteVolume(serverId: widget.serverId, name: volume.name);
    if (!mounted) return;
    _showActionFeedback(
      outcome: outcome,
      successMessage: 'Deleted volume "${volume.name}"',
      startedMessage: 'Deleting volume "${volume.name}"',
      fallbackError: 'Failed to delete volume',
    );
  }

  Future<void> _deleteNetwork(DockerNetworkListItem network) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete network?',
      message:
          'Remove Docker network "${network.name}" from ${widget.serverName}?',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;

    final outcome = await ref
        .read(serverActionsProvider.notifier)
        .deleteNetwork(serverId: widget.serverId, name: network.name);
    if (!mounted) return;
    _showActionFeedback(
      outcome: outcome,
      successMessage: 'Deleted network "${network.name}"',
      startedMessage: 'Deleting network "${network.name}"',
      fallbackError: 'Failed to delete network',
    );
  }

  void _showActionFeedback({
    required UpdateOutcome? outcome,
    required String successMessage,
    required String startedMessage,
    required String fallbackError,
  }) {
    switch (outcome) {
      case UpdateOutcome.completed:
        AppSnackBar.show(
          context,
          successMessage,
          tone: AppSnackBarTone.success,
        );
        return;
      case UpdateOutcome.started:
        AppSnackBar.show(
          context,
          '$startedMessage. Still running on the server.',
        );
        return;
      case null:
        break;
    }
    final err = ref.read(serverActionsProvider).asError?.error;
    AppSnackBar.show(
      context,
      err != null ? 'Failed: $err' : fallbackError,
      tone: AppSnackBarTone.error,
    );
  }

  void _discardConfig(Server server) {
    final latest =
        ref.read(serverDetailProvider(widget.serverId)).value ?? server;
    final config = latest.config ?? server.config;
    if (config == null) return;
    _configEditorKey.currentState?.resetTo(config);
    hideDirtySnackBar();
  }

  Future<void> _saveConfig({required Server server}) async {
    if (_configSaveInFlight) return;

    final draft = _configEditorKey.currentState;
    if (draft == null) {
      AppSnackBar.show(
        context,
        'Editor not ready. Please try again.',
        tone: AppSnackBarTone.error,
      );
      return;
    }

    final partialConfig = draft.buildPartialConfigParams();
    if (partialConfig.isEmpty) {
      hideDirtySnackBar();
      return;
    }

    final actions = ref.read(serverActionsProvider.notifier);
    setState(() => _configSaveInFlight = true);
    syncDirtySnackBar(
      dirty: true,
      onDiscard: () => _discardConfig(server),
      onSave: () => _saveConfig(server: server),
      saving: true,
      saveEnabled: false,
    );
    final updated = await actions.updateServerConfig(
      serverId: server.id,
      partialConfig: partialConfig,
    );
    if (!mounted) return;
    setState(() => _configSaveInFlight = false);

    if (updated != null) {
      ref
        ..invalidate(serverDetailProvider(server.id))
        ..invalidate(serversProvider);

      _configEditorKey.currentState?.resetTo(updated.config!);
      _setDirty(false);
      hideDirtySnackBar();
      AppSnackBar.show(
        context,
        'Server updated',
        tone: AppSnackBarTone.success,
      );
      return;
    }

    final err = ref.read(serverActionsProvider).asError?.error;
    AppSnackBar.show(
      context,
      err != null ? 'Failed: $err' : 'Failed to update server',
      tone: AppSnackBarTone.error,
    );

    reShowDirtySnackBarIfStillDirty(
      isStillDirty: () {
        return _configEditorKey.currentState
                ?.buildPartialConfigParams()
                .isNotEmpty ??
            false;
      },
      onDiscard: () => _discardConfig(server),
      onSave: () => _saveConfig(server: server),
      saveEnabled: !_configSaveInFlight,
    );
  }
}
