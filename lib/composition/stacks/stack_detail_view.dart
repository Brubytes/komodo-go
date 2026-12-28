import 'dart:async';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resource_manage_actions.dart';
import 'package:komodo_go/composition/stacks/stack_config_editor.dart';
import 'package:komodo_go/composition/stacks/stack_updates_provider.dart';
import 'package:komodo_go/composition/stacks/stack_updates_tab.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/core_info_provider.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/polling_route_aware_state.dart';
import 'package:komodo_go/core/router/resource_routes.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/async/editor_host.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/empty_state_view.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/providers/presentation/providers/docker_registry_provider.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/servers/presentation/widgets/server_card.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/data/repositories/stack_repository.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/stacks/presentation/views/stack_detail/stack_detail_sections.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:komodo_go/features/tags/presentation/providers/tags_provider.dart';
import 'package:komodo_go/shared/logs/server_log_explorer.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_metadata.dart';
import 'package:material_ui/material_ui.dart';

/// View displaying detailed stack information.
class StackDetailView extends ConsumerStatefulWidget {
  const StackDetailView({
    required this.stackId,
    required this.stackName,
    super.key,
  });

  final String stackId;
  final String stackName;

  @override
  ConsumerState<StackDetailView> createState() => _StackDetailViewState();
}

class _StackDetailViewState extends PollingRouteAwareState<StackDetailView>
    with DetailDirtySnackBarMixin<StackDetailView> {
  static const _tabServices = 'services';
  static const _tabConfig = 'config';
  static const _tabUpdates = 'updates';
  static const _tabLogs = 'logs';

  final _tabsKey = GlobalKey<DetailTabScaffoldState>();
  final _configEditorKey = GlobalKey<StackConfigEditorContentState>();
  final _infoEditorKey = GlobalKey<StackInfoTabContentState>();

  String _activeTabId = _tabServices;
  var _autoRefreshLogs = true;
  var _openingProgress = false;
  var _saveInFlight = false;
  var _configDirty = false;
  var _infoDirty = false;

  /// A pull-to-refresh is running; its spinner replaces the thin progress bars.
  var _pulling = false;

  bool get _dirty => _configDirty || _infoDirty;

  KomodoStack? get _currentStack =>
      ref.read(stackDetailProvider(widget.stackId)).value;

  void _onDirtyChanged({bool? config, bool? info}) {
    final before = _dirty;
    if (config != null) _configDirty = config;
    if (info != null) _infoDirty = info;
    syncDirtySnackBar(
      dirty: _dirty,
      onDiscard: _discardAll,
      onSave: _saveAll,
      saveEnabled: !_saveInFlight,
    );
    if (before != _dirty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _retryDetail() => ref.invalidate(stackDetailProvider(widget.stackId));

  /// Pull-to-refresh for every tab: awaits the real data so the indicator
  /// stays until it arrived.
  Future<void> _pullAll() async {
    setState(() => _pulling = true);
    try {
      await Future.wait([
        refreshProviders(ref, [
          stackDetailProvider(widget.stackId).future,
          stackServicesProvider(widget.stackId).future,
          stacksProvider.future,
        ]),
        if (_activeTabId == _tabUpdates)
          ref.read(stackUpdatesProvider(widget.stackId).notifier).refresh(),
      ]);
    } finally {
      if (mounted) setState(() => _pulling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isShellActive = ref.watch(
      mainShellIndexProvider.select((i) => i == 1),
    );
    final logsPolling = shouldPoll(
      isActiveTab: isShellActive && _activeTabId == _tabLogs,
      enabled: _autoRefreshLogs,
    );

    final stackAsync = ref.watch(stackDetailProvider(widget.stackId));
    final coreInfoAsync = ref.watch(coreInfoProvider);
    final servicesAsync = ref.watch(stackServicesProvider(widget.stackId));
    final listItem = ref.watch(
      stacksProvider.select((async) {
        final stacks = async.value;
        if (stacks == null) return null;
        for (final s in stacks) {
          if (s.id == widget.stackId) return s;
        }
        return null;
      }),
    );
    final serversListAsync = ref.watch(serversProvider);
    final reposListAsync = ref.watch(reposProvider);
    final registryAccountsAsync = ref.watch(dockerRegistryAccountsProvider);
    final tagsAsync = ref.watch(tagsProvider);
    final actionsState = ref.watch(stackActionsProvider);

    final stack = stackAsync.value;
    final services = servicesAsync.value;
    final serviceCount = services?.length;
    final updateCount = services?.where((e) => e.updateAvailable).length;

    String? serverNameForId(String serverId) {
      final servers = serversListAsync.value;
      if (servers == null || serverId.isEmpty) return null;
      for (final s in servers) {
        if (s.id == serverId) return s.name;
      }
      return null;
    }

    final servers = serversListAsync.value ?? const [];
    final repos = reposListAsync.value ?? const [];
    final registryAccounts = registryAccountsAsync.value ?? const [];
    final tagNameById = <String, String>{
      if (tagsAsync.value case final tags?)
        for (final tag in tags)
          if (tag.name.trim().isNotEmpty) tag.id: tag.name.trim(),
    };

    final appBarStatus = stackAppBarStatus(
      listItem: listItem,
      updateCount: updateCount,
    );

    return UnsavedChangesGuard(
      dirty: _dirty,
      onDiscarded: hideDirtySnackBar,
      child: Scaffold(
        appBar: MainAppBar(
          title: widget.stackName,
          icon: AppIcons.stacks,
          status: appBarStatus,
        ),
        bottomNavigationBar: stack == null
            ? null
            : StackActionBar(
                state: listItem?.info.state,
                busy: _openingProgress,
                onViewProgress: _openingProgress ? null : _viewProgress,
                canCancelDeploy: ref
                    .watch(komodoApiCapabilitiesProvider)
                    .isAtLeastV24,
                onAction: (action) => _handleAction(
                  action,
                  confirmDeploy:
                      (listItem?.info.state.isRunning ?? false) &&
                      !stackNeedsDeploy(
                        stack: stack,
                        listItem: listItem,
                        updateCount: updateCount,
                      ),
                ),
                manageGroup: buildResourceManageGroup(
                  context: context,
                  ref: ref,
                  metadata: ResourceMetadata(
                    kind: ResourceKind.stacks,
                    id: stack.id,
                    name: stack.name,
                    description: stack.description,
                    template: stack.template,
                    tags: stack.tags,
                  ),
                  onMutated: () {
                    ref
                      ..invalidate(stacksProvider)
                      ..invalidate(stackDetailProvider(widget.stackId));
                  },
                ),
              ),
        body: Stack(
          children: [
            DetailTabScaffold(
              key: _tabsKey,
              initialTabId: _tabServices,
              tone: appBarStatus?.tone,
              onRefresh: _pullAll,
              onTabChanged: (id) => setState(() => _activeTabId = id),
              headerSlivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.sm,
                    ),
                    child: AsyncContent<KomodoStack?>(
                      value: stackAsync,
                      errorTitle: 'Failed to load stack',
                      onRetry: _retryDetail,
                      showProgress: !_pulling,
                      bannerPadding: const EdgeInsets.only(
                        bottom: AppSpacing.sm,
                      ),
                      skeletonBuilder: (_) => const DetailHeaderSkeleton(),
                      builder: (context, stack) => stack != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                StackHeader(
                                  stack: stack,
                                  listItem: listItem,
                                  serviceCount: serviceCount,
                                  serverName: serverNameForId(
                                    stack.config.serverId,
                                  ),
                                  serverTone: serverToneOf(
                                    servers,
                                    stack.config.serverId,
                                  ),
                                  sourceIcon: _sourceIcon(
                                    stack: stack,
                                    listItem: listItem,
                                    repos: repos,
                                  ),
                                  sourceLabel: _sourceLabel(
                                    stack: stack,
                                    listItem: listItem,
                                    repos: repos,
                                  ),
                                  displayTags: _displayTags(
                                    stack.tags,
                                    tagNameById,
                                  ),
                                  onAction: _handleAction,
                                  onServerTap: stack.config.serverId.isEmpty
                                      ? null
                                      : () => context.push(
                                          resourceDetailRoute(
                                            AppRoutes.servers,
                                            stack.config.serverId,
                                            name: serverNameForId(
                                              stack.config.serverId,
                                            ),
                                          ),
                                        ),
                                  onSourceTap:
                                      stack.config.linkedRepo.trim().isEmpty
                                      ? null
                                      : () => context.push(
                                          resourceDetailRoute(
                                            AppRoutes.repos,
                                            stack.config.linkedRepo.trim(),
                                          ),
                                        ),
                                ),
                              ],
                            )
                          : const StackMessageSurface(
                              message: 'Stack not found',
                            ),
                    ),
                  ),
                ),
              ],
              tabs: [
                DetailTabSpec(
                  id: _tabServices,
                  label: 'Services',
                  icon: AppIcons.services,
                  body: DetailTabScrollView.box(
                    scrollKey: PageStorageKey(
                      'stack_${widget.stackId}_services',
                    ),
                    child: AsyncContent<List<StackService>>(
                      value: servicesAsync,
                      errorTitle: 'Failed to load services',
                      onRetry: () => ref.invalidate(
                        stackServicesProvider(widget.stackId),
                      ),
                      showProgress:
                          !_pulling && !stackAsync.isBackgroundRefresh,
                      bannerPadding: const EdgeInsets.only(
                        bottom: AppSpacing.md,
                      ),
                      skeletonBuilder: (_) => const DetailTabSkeleton(count: 2),
                      builder: (context, services) => services.isEmpty
                          ? const EmptyStateView.inline(
                              icon: AppIcons.containers,
                              title: 'No services found',
                              message:
                                  'Services will appear here once '
                                  'the stack is deployed.',
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                RowGroup(
                                  children: [
                                    for (final service in services)
                                      _serviceRow(
                                        service,
                                        serverId:
                                            (stack?.config.serverId ??
                                                    listItem?.info.serverId ??
                                                    '')
                                                .trim(),
                                        deploying:
                                            listItem?.info.state ==
                                            StackState.deploying,
                                      ),
                                  ],
                                ),
                                RecentStackUpdates(
                                  stackId: widget.stackId,
                                  onShowAll: () => _tabsKey.currentState
                                      ?.selectTab(_tabUpdates),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
                DetailTabSpec(
                  id: _tabLogs,
                  collapseHeaderOnSelect: true,
                  label: 'Log',
                  icon: AppIcons.log,
                  body: DetailTabFillBody(
                    child: ServerLogExplorer(
                      title: '${widget.stackName} · Log',
                      services: [
                        for (final service
                            in services ?? const <StackService>[])
                          if (service.service.isNotEmpty) service.service,
                      ],
                      key: ValueKey('stack_log_explorer_${widget.stackId}'),
                      fillHeight: true,
                      autoRefresh: logsPolling,
                      onAutoRefreshChanged: (value) =>
                          setState(() => _autoRefreshLogs = value),
                      loader: (request) async {
                        final repository = ref.read(stackRepositoryProvider);
                        if (repository == null) {
                          throw StateError('No active Komodo connection.');
                        }
                        final result = request.isSearch
                            ? await repository.searchServerLog(
                                services: request.services,
                                stackIdOrName: widget.stackId,
                                terms: request.terms,
                                combinator: request.combinator,
                                invert: request.invert,
                                timestamps: request.timestamps,
                              )
                            : await repository.loadServerLog(
                                services: request.services,
                                stackIdOrName: widget.stackId,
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
                  id: _tabConfig,
                  label: 'Config',
                  icon: AppIcons.config,
                  body: DetailTabScrollView.box(
                    scrollKey: PageStorageKey(
                      'stack_${widget.stackId}_config',
                    ),
                    // The header already shows this provider's progress and
                    // stale-error banner.
                    child: EditorHost<KomodoStack>(
                      value: stackAsync,
                      isDirty: () => _dirty,
                      errorTitle: 'Failed to load stack',
                      onRetry: _retryDetail,
                      showProgress: false,
                      showStaleBanner: false,
                      skeletonBuilder: (_) => const DetailTabSkeleton(),
                      emptyBuilder: (_) => const StackMessageSurface(
                        message: 'Stack not found',
                      ),
                      builder: (context, stack) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StackConfigEditorContent(
                            key: _configEditorKey,
                            stackIdOrName: widget.stackId,
                            initialConfig: stack.config,
                            webhookBaseUrl:
                                coreInfoAsync.value?.webhookBaseUrl ?? '',
                            servers: servers,
                            repos: repos,
                            registryAccounts: registryAccounts,
                            onDirtyChanged: (dirty) =>
                                _onDirtyChanged(config: dirty),
                            showKomodo24Options: ref
                                .watch(komodoApiCapabilitiesProvider)
                                .isAtLeastV24,
                          ),
                          AppExpand(
                            expanded: _shouldShowInfo(stack),
                            child: Column(
                              children: [
                                const Gap(AppSpacing.md),
                                StackInfoTabContent(
                                  key: _infoEditorKey,
                                  info: stack.info,
                                  onSaveFile:
                                      (
                                        path,
                                        contents, {
                                        showSnackBar = true,
                                      }) => _saveStackFile(
                                        stackId: stack.id,
                                        filePath: path,
                                        contents: contents,
                                        showSnackBar: showSnackBar,
                                      ),
                                  onDirtyChanged: (dirty) =>
                                      _onDirtyChanged(info: dirty),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                DetailTabSpec(
                  id: _tabUpdates,
                  label: 'Updates',
                  icon: AppIcons.notifications,
                  body: StackUpdatesTab(
                    stackId: widget.stackId,
                    enablePullRefresh: false,
                  ),
                ),
              ],
            ),
            ActionBusyOverlay(busy: actionsState.isLoading),
          ],
        ),
      ),
    );
  }

  Widget _serviceRow(
    StackService service, {
    required String serverId,
    required bool deploying,
  }) {
    final containerName = service.container?.name.trim() ?? '';
    return StackServiceCard(
      service: service,
      onAction: deploying
          ? null
          : (action) =>
                unawaited(_handleServiceAction(service.service, action)),
      onOpenContainer: serverId.isEmpty || containerName.isEmpty
          ? null
          : () => unawaited(
              context.push(
                '${AppRoutes.containers}/${Uri.encodeComponent(serverId)}/'
                '${Uri.encodeComponent(containerName)}',
              ),
            ),
    );
  }

  /// Remote files / deployed config only exist for repo or on-host stacks.
  bool _shouldShowInfo(KomodoStack? stack) {
    if (stack == null) return false;
    if (stack.config.filesOnHost) return true;
    return stack.config.linkedRepo.trim().isNotEmpty ||
        stack.config.repo.trim().isNotEmpty;
  }

  IconData _sourceIcon({
    required KomodoStack stack,
    required StackListItem? listItem,
    required List<RepoListItem> repos,
  }) {
    if (stack.config.filesOnHost) return AppIcons.server;
    final repoName = _resolveRepoName(
      stack: stack,
      listItem: listItem,
      repos: repos,
    );
    return repoName.isNotEmpty ? AppIcons.repos : AppIcons.notepadText;
  }

  String _sourceLabel({
    required KomodoStack stack,
    required StackListItem? listItem,
    required List<RepoListItem> repos,
  }) {
    if (stack.config.filesOnHost) return 'Files on server';

    final repoName = _resolveRepoName(
      stack: stack,
      listItem: listItem,
      repos: repos,
    );

    if (repoName.isEmpty) return 'UI Defined';

    final branch = stack.config.branch.trim().isNotEmpty
        ? stack.config.branch.trim()
        : (listItem?.info.branch.trim() ?? '');

    return branch.isNotEmpty ? '$repoName · $branch' : repoName;
  }

  String _resolveRepoName({
    required KomodoStack stack,
    required StackListItem? listItem,
    required List<RepoListItem> repos,
  }) {
    // 1) linked_repo id -> RepoListItem.name
    final linkedRepoId = stack.config.linkedRepo.trim();
    if (linkedRepoId.isNotEmpty) {
      for (final repo in repos) {
        if (repo.id == linkedRepoId) {
          return repo.name.trim();
        }
      }
    }

    // 2) Try to map repo path (namespace/repo) -> RepoListItem by info.repo
    final repoPath = (listItem?.info.repo.trim().isNotEmpty ?? false)
        ? listItem!.info.repo.trim()
        : stack.config.repo.trim();

    if (repoPath.isNotEmpty) {
      for (final repo in repos) {
        if (repo.info.repo.trim() == repoPath) {
          return repo.name.trim();
        }
      }
      // Fallback: if we can't resolve to a resource name, at least show the path.
      return repoPath;
    }

    return '';
  }

  List<String> _displayTags(
    List<String> tags,
    Map<String, String> tagNameById,
  ) {
    if (tags.isEmpty) return const [];
    return [for (final tag in tags) tagNameById[tag] ?? tag];
  }

  Future<void> _viewProgress() async {
    final stackId = widget.stackId;
    if (_openingProgress) return;
    setState(() => _openingProgress = true);
    // Keep the auto-disposed lookup alive even before Updates is mounted.
    final provider = stackUpdatesProvider(stackId);
    ref.invalidate(provider);
    final subscription = ref.listenManual(provider.future, (_, _) {});
    String? id;
    try {
      final history = await subscription.read();
      id = activeStackDeployId(stackId, history.items);
    } on Exception {
      // The Updates tab renders the load error and offers a retry.
    } finally {
      subscription.close();
      if (mounted) setState(() => _openingProgress = false);
    }
    if (!mounted) return;
    if (id == null) {
      _tabsKey.currentState?.selectTab(_tabUpdates, collapseHeader: true);
      return;
    }
    await context.push('${AppRoutes.updateDetails}/${Uri.encodeComponent(id)}');
  }

  /// [confirmDeploy] asks before replacing a running stack that has nothing
  /// new to deploy.
  Future<void> _handleAction(
    StackAction action, {
    bool confirmDeploy = false,
  }) async {
    final stackId = widget.stackId;
    final name = widget.stackName;
    final actions = ref.read(stackActionsProvider.notifier);
    if (action == StackAction.checkUpdates) {
      final services = await actions.checkForUpdates(stackId);
      if (!mounted) return;
      ref
        ..invalidate(stackDetailProvider(stackId))
        ..invalidate(stackServicesProvider(stackId))
        ..invalidate(stacksProvider);
      final count = services
          ?.where((service) => service.updateAvailable)
          .length;
      AppSnackBar.show(
        context,
        count == null
            ? 'Image check failed. Please try again.'
            : count == 0
            ? 'All service images are up to date.'
            : '$count service image${count == 1 ? '' : 's'} can be updated.',
        tone: count == null
            ? AppSnackBarTone.error
            : count == 0
            ? AppSnackBarTone.success
            : AppSnackBarTone.warning,
      );
      return;
    }
    if (action == StackAction.refreshCache) {
      final ok = await actions.refreshCache(stackId);
      if (!mounted) return;
      if (ok) {
        ref
          ..invalidate(stackDetailProvider(stackId))
          ..invalidate(stackServicesProvider(stackId))
          ..invalidate(stacksProvider);
      }
      AppSnackBar.show(
        context,
        ok ? 'Stack cache refreshed.' : 'Failed to refresh stack cache.',
        tone: ok ? AppSnackBarTone.success : AppSnackBarTone.error,
      );
      return;
    }
    if (action == StackAction.redeploy && confirmDeploy) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Deploy $name?',
        message:
            'The stack is running and has nothing new to deploy. Containers '
            'may be recreated.',
        confirmLabel: 'Deploy',
        destructive: false,
      );
      if (!confirmed || !mounted) return;
    }
    if (action == StackAction.stop) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Stop $name?',
        message: 'This stops all containers of "$name". Continue?',
        confirmLabel: 'Stop',
      );
      if (!confirmed || !mounted) return;
    }
    if (action == StackAction.cancelDeploy) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Cancel deploy of $name?',
        message:
            'The deploy stops where it is: services it already replaced run '
            'the new version, others keep their old containers or stay '
            'down. Continue?',
        dismissLabel: 'Keep deploying',
        confirmLabel: 'Cancel deploy',
      );
      if (!confirmed || !mounted) return;
    }
    if (action == StackAction.destroy) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Destroy $name?',
        message:
            'This runs docker compose down and removes the containers of '
            '"$name". Continue?',
        confirmLabel: 'Destroy',
      );
      if (!confirmed || !mounted) return;
    }

    final success = await switch (action) {
      StackAction.checkUpdates => Future<bool>.syncValue(false),
      StackAction.refreshCache => Future<bool>.syncValue(false),
      StackAction.deployIfChanged => actions.deployIfChanged(stackId),
      StackAction.redeploy => actions.deploy(stackId),
      StackAction.cancelDeploy => actions.cancelDeploy(stackId),
      StackAction.pullImages => actions.pullImages(stackId),
      StackAction.restart => actions.restart(stackId),
      StackAction.pause => actions.pause(stackId),
      StackAction.unpause => actions.unpause(stackId),
      StackAction.start => actions.start(stackId),
      StackAction.stop => actions.stop(stackId),
      StackAction.destroy => actions.destroy(stackId),
    };
    if (!mounted) return;
    _showStackActionResult(success: success);
  }

  Future<void> _handleServiceAction(
    String serviceName,
    StackServiceAction action,
  ) async {
    final stackId = widget.stackId;
    final actions = ref.read(stackActionsProvider.notifier);

    if (action == StackServiceAction.run) {
      final request = await _showRunServiceDialog(serviceName);
      if (request == null || !mounted) return;
      final success = await actions.runService(
        stackIdOrName: stackId,
        service: serviceName,
        command: request.command,
        noDeps: request.noDeps,
        detach: request.detach,
        pull: request.pull,
      );
      if (!mounted) return;
      _showStackActionResult(success: success);
      return;
    }

    if (action == StackServiceAction.stop) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Stop $serviceName?',
        message: 'This stops the "$serviceName" service container. Continue?',
        confirmLabel: 'Stop',
      );
      if (!confirmed || !mounted) return;
    }
    if (action == StackServiceAction.destroy) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Destroy $serviceName?',
        message:
            'This removes the container for service "$serviceName". Continue?',
        confirmLabel: 'Destroy',
      );
      if (!confirmed || !mounted) return;
    }

    final services = [serviceName];
    final success = await switch (action) {
      StackServiceAction.deploy => actions.deploy(stackId, services: services),
      StackServiceAction.pull => actions.pullImages(
        stackId,
        services: services,
      ),
      StackServiceAction.start => actions.start(stackId, services: services),
      StackServiceAction.restart => actions.restart(
        stackId,
        services: services,
      ),
      StackServiceAction.pause => actions.pause(stackId, services: services),
      StackServiceAction.unpause => actions.unpause(
        stackId,
        services: services,
      ),
      StackServiceAction.stop => actions.stop(stackId, services: services),
      StackServiceAction.destroy => actions.destroy(
        stackId,
        services: services,
      ),
      StackServiceAction.run => Future<bool>.syncValue(false),
    };
    if (!mounted) return;
    _showStackActionResult(success: success);
  }

  void _showStackActionResult({required bool success}) {
    final stackId = widget.stackId;
    final actionError = ref.read(stackActionsProvider).asError?.error;
    final actionErrorMessage = actionError is String
        ? actionError.trim()
        : actionError?.toString().trim();
    final hasActionError =
        actionErrorMessage != null && actionErrorMessage.isNotEmpty;

    if (success) {
      ref
        ..invalidate(stackDetailProvider(stackId))
        ..invalidate(stackServicesProvider(stackId))
        ..invalidate(stacksProvider);
    }

    AppSnackBar.show(
      context,
      success
          ? 'Action submitted. Check updates for the result.'
          : hasActionError
          ? 'Action failed: $actionErrorMessage'
          : 'Action failed. Please try again.',
      tone: success ? AppSnackBarTone.success : AppSnackBarTone.error,
    );
  }

  Future<_RunServiceRequest?> _showRunServiceDialog(String serviceName) {
    return showDialog<_RunServiceRequest>(
      context: context,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (dialogContext) => _RunServiceDialog(serviceName: serviceName),
    );
  }

  void _discardAll() {
    final stack = _currentStack;
    if (stack != null) _configEditorKey.currentState?.resetTo(stack.config);
    _infoEditorKey.currentState?.resetAll();
    hideDirtySnackBar();
  }

  bool _stillDirty() {
    final config =
        _configEditorKey.currentState?.buildPartialConfigParams().isNotEmpty ??
        false;
    final info = _infoEditorKey.currentState?.isDirty ?? false;
    return config || info;
  }

  /// Saves config changes and edited stack files in one go.
  Future<void> _saveAll() async {
    if (_saveInFlight) return;
    final stack = _currentStack;
    if (stack == null) return;

    setState(() => _saveInFlight = true);
    var ok = true;
    if (_configEditorKey.currentState?.buildPartialConfigParams().isNotEmpty ??
        false) {
      ok = await _saveConfig(stack);
    }
    if (ok && (_infoEditorKey.currentState?.isDirty ?? false)) {
      ok = await _saveInfoChanges();
    }
    if (!mounted) return;
    setState(() => _saveInFlight = false);

    if (ok) {
      hideDirtySnackBar();
      AppSnackBar.show(context, 'Stack updated', tone: AppSnackBarTone.success);
      return;
    }

    reShowDirtySnackBarIfStillDirty(
      isStillDirty: _stillDirty,
      onDiscard: _discardAll,
      onSave: _saveAll,
    );
  }

  Future<bool> _saveConfig(KomodoStack stack) async {
    final draft = _configEditorKey.currentState;
    if (draft == null) {
      AppSnackBar.show(
        context,
        'Editor not ready. Please try again.',
        tone: AppSnackBarTone.error,
      );
      return false;
    }

    final partialConfig = draft.buildPartialConfigParams();
    if (partialConfig.isEmpty) return true;

    final actions = ref.read(stackActionsProvider.notifier);
    final updated = await actions.updateStackConfig(
      stackId: stack.id,
      partialConfig: partialConfig,
    );
    if (!mounted) return false;

    if (updated != null) {
      ref
        ..invalidate(stackDetailProvider(stack.id))
        ..invalidate(stacksProvider);
      _configEditorKey.currentState?.resetTo(updated.config);
      return true;
    }

    final err = ref.read(stackActionsProvider).asError?.error;
    AppSnackBar.show(
      context,
      err != null ? 'Failed: $err' : 'Failed to update stack',
      tone: AppSnackBarTone.error,
    );
    return false;
  }

  Future<bool> _saveInfoChanges() async {
    final editor = _infoEditorKey.currentState;
    if (editor == null) return true;
    final success = await editor.saveAll();
    if (!mounted) return false;
    if (!success) {
      AppSnackBar.show(
        context,
        'Failed to update files',
        tone: AppSnackBarTone.error,
      );
    }
    return success;
  }

  Future<bool> _saveStackFile({
    required String stackId,
    required String filePath,
    required String contents,
    bool showSnackBar = true,
  }) async {
    final trimmedPath = filePath.trim();
    if (trimmedPath.isEmpty) {
      if (showSnackBar) {
        AppSnackBar.show(
          context,
          'File path is required.',
          tone: AppSnackBarTone.error,
        );
      }
      return false;
    }

    final actions = ref.read(stackActionsProvider.notifier);
    final success = await actions.writeStackFileContents(
      stackIdOrName: stackId,
      filePath: trimmedPath,
      contents: contents,
    );

    if (!mounted) return success;

    if (success) {
      ref.invalidate(stackDetailProvider(stackId));
      if (showSnackBar) {
        AppSnackBar.show(
          context,
          'File updated',
          tone: AppSnackBarTone.success,
        );
      }
      return true;
    }

    final err = ref.read(stackActionsProvider).asError?.error;
    if (showSnackBar) {
      AppSnackBar.show(
        context,
        err != null ? 'Failed: $err' : 'Failed to update file',
        tone: AppSnackBarTone.error,
      );
    }
    return false;
  }
}

class _RunServiceRequest {
  const _RunServiceRequest({
    this.command,
    this.noDeps = true,
    this.detach = false,
    this.pull = false,
  });

  final List<String>? command;
  final bool noDeps;
  final bool detach;
  final bool pull;
}

class _RunServiceDialog extends StatefulWidget {
  const _RunServiceDialog({required this.serviceName});

  final String serviceName;

  @override
  State<_RunServiceDialog> createState() => _RunServiceDialogState();
}

class _RunServiceDialogState extends State<_RunServiceDialog> {
  final _commandController = TextEditingController();
  var _noDeps = true;
  var _detach = false;
  var _pull = false;

  @override
  void dispose() {
    _commandController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Run ${widget.serviceName}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('stack_run_service_command'),
              controller: _commandController,
              decoration: const InputDecoration(
                labelText: 'Command (optional)',
                hintText: 'e.g. sh -c "echo hello"',
              ),
              textInputAction: TextInputAction.done,
            ),
            const Gap(AppSpacing.sm),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('No dependencies (--no-deps)'),
              value: _noDeps,
              onChanged: (value) => setState(() => _noDeps = value),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Pull image first'),
              value: _pull,
              onChanged: (value) => setState(() => _pull = value),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Run detached'),
              value: _detach,
              onChanged: (value) => setState(() => _detach = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = _splitCommandArgs(_commandController.text);
            Navigator.of(context).pop(
              _RunServiceRequest(
                command: parsed.isEmpty ? null : parsed,
                noDeps: _noDeps,
                detach: _detach,
                pull: _pull,
              ),
            );
          },
          child: const Text('Run'),
        ),
      ],
    );
  }
}

/// Splits a shell-like command string into arguments, preserving quoted spans.
List<String> _splitCommandArgs(String input) {
  final args = <String>[];
  final current = StringBuffer();
  String? quote;
  var escaping = false;

  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    if (escaping) {
      current.write(ch);
      escaping = false;
      continue;
    }
    if (ch == r'\' && quote != "'") {
      escaping = true;
      continue;
    }
    if (quote != null) {
      if (ch == quote) {
        quote = null;
      } else {
        current.write(ch);
      }
      continue;
    }
    if (ch == '"' || ch == "'") {
      quote = ch;
      continue;
    }
    if (ch.trim().isEmpty) {
      if (current.isNotEmpty) {
        args.add(current.toString());
        current.clear();
      }
      continue;
    }
    current.write(ch);
  }
  if (current.isNotEmpty) {
    args.add(current.toString());
  }
  return args;
}
