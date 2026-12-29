import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/containers/containers_provider.dart';
import 'package:komodo_go/core/providers/shared_preferences_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/polling_route_aware_state.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/pull_refresh_mixin.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/async/refresh_status_header.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/empty_error_state.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/menus/komodo_select_menu_field.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_view_controls.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/containers/data/models/container.dart';
import 'package:komodo_go/features/containers/presentation/providers/containers_filters_provider.dart';
import 'package:komodo_go/features/containers/presentation/widgets/container_card.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/servers/presentation/widgets/server_card.dart';
import 'package:komodo_go/shared/docker/container_health.dart';
import 'package:komodo_go/shared/resources/providers/resource_view_prefs_provider.dart';
import 'package:komodo_go/shared/resources/resource_sorting.dart';
import 'package:material_ui/material_ui.dart';

class ContainersView extends ConsumerStatefulWidget {
  const ContainersView({this.selectedId, super.key});

  /// `serverId/container` of the container open in the detail pane.
  final String? selectedId;

  @override
  ConsumerState<ContainersView> createState() => _ContainersViewState();
}

class _ContainersViewState extends PollingRouteAwareState<ContainersView>
    with PullRefreshMixin<ContainersView> {
  static const _pollInterval = Duration(seconds: 10);
  Timer? _refreshTimer;
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  late final ScrollController _scrollController;
  ProviderSubscription<String>? _searchQuerySubscription;
  ProviderSubscription<bool>? _activeTabSubscription;
  static const _detailedKey = 'containers.detailed';
  bool? _detailedOverride;
  bool _isSearchVisible = false;
  late final _intro = AppListIntro();
  _ContainersDerived? _derived;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(containersSearchQueryProvider),
    );
    _searchFocusNode = FocusNode();
    _scrollController = ListScrollMemory.controllerFor('containers');
    _searchQuerySubscription = ref.listenManual<String>(
      containersSearchQueryProvider,
      (previous, next) {
        if (_searchController.text == next) return;
        final selection = _searchController.selection;
        _searchController.text = next;
        _searchController.selection = selection.copyWith(
          baseOffset: _searchController.text.length,
          extentOffset: _searchController.text.length,
        );
      },
    );
    _activeTabSubscription = ref.listenManual<bool>(
      mainShellIndexProvider.select((i) => i == 2),
      (_, isActive) {
        if (!mounted) return;
        _syncRefreshTimer(isActiveTab: isActive);
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncRefreshTimer(isActiveTab: ref.read(mainShellIndexProvider) == 2);
    });
  }

  @override
  void dispose() {
    _stopRefreshTimer();
    _activeTabSubscription?.close();
    _activeTabSubscription = null;
    _searchQuerySubscription?.close();
    _searchQuerySubscription = null;
    _searchFocusNode.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  _ContainersDerived _derive(
    List<ContainerOverviewItem> items, {
    required String? serverId,
    required String query,
    required ContainersSortState sort,
    required bool problemsOnly,
    required Set<String> states,
  }) {
    final previous = _derived;
    if (previous != null &&
        previous.serverId == serverId &&
        previous.query == query &&
        previous.sort == sort &&
        previous.problemsOnly == problemsOnly &&
        setEquals(previous.states, states) &&
        (identical(previous.items, items) ||
            listEquals(previous.items, items))) {
      return previous;
    }

    final stateOptions = collectDistinct<ContainerOverviewItem>(
      items,
      (item) => resourceStateLabel(item.container.state),
    );
    final filtered = _applyFilters(
      items,
      serverId: serverId,
      query: query,
      sort: sort,
      problemsOnly: problemsOnly,
      states: states,
    );

    return _derived = _ContainersDerived(
      items: items,
      serverId: serverId,
      query: query,
      sort: sort,
      problemsOnly: problemsOnly,
      states: Set<String>.of(states),
      stateOptions: stateOptions,
      filtered: filtered,
    );
  }

  @override
  void onVisibilityChanged() {
    if (!mounted) return;
    _syncRefreshTimer(isActiveTab: ref.read(mainShellIndexProvider) == 2);
    super.onVisibilityChanged();
  }

  void _startRefreshTimer() {
    if (_refreshTimer != null) return;
    _refreshTimer = Timer.periodic(_pollInterval, (_) {
      if (!shouldRunPollTick()) return;
      unawaited(ref.read(containersProvider.notifier).pollRefresh());
    });
    unawaited(ref.read(containersProvider.notifier).pollRefresh());
  }

  @override
  Future<void> refreshData() =>
      refreshProviders(ref, [containersProvider.future]);

  void _stopRefreshTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  void _syncRefreshTimer({required bool isActiveTab}) {
    if (shouldPoll(isActiveTab: isActiveTab)) {
      _startRefreshTimer();
    } else {
      _stopRefreshTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(sharedPreferencesProvider).value;
    final detailed =
        _detailedOverride ?? storage?.getBool(_detailedKey) ?? false;
    final containersAsync = ref.watch(containersProvider);
    final actionBusy = ref.watch(
      containerActionsProvider.select((state) => state.isLoading),
    );
    final servers = ref.watch(
      serversProvider.select((value) => value.value ?? const <Server>[]),
    );
    final selectedServerId = ref.watch(containersServerFilterProvider);
    final searchQuery = ref.watch(containersSearchQueryProvider);
    final sortState = ref.watch(containersSortProvider);
    const listId = 'containers';
    final prefs = watchResourceViewPrefs(ref, listId);
    // The server is a scope, not a filter "Clear filters" would drop.
    final narrowingCount =
        (searchQuery.trim().isEmpty ? 0 : 1) + prefs.activeCount;
    final activeFilterCount =
        narrowingCount + (selectedServerId == null ? 0 : 1);
    final selectedServerName =
        servers.where((s) => s.id == selectedServerId).firstOrNull?.name ??
        'Server';
    final derived = _derive(
      containersAsync.value?.items ?? const <ContainerOverviewItem>[],
      serverId: selectedServerId,
      query: searchQuery,
      sort: sortState,
      problemsOnly: prefs.problemsOnly,
      states: prefs.states,
    );
    final stateOptions = derived.stateOptions;
    void clearAllFilters() {
      _searchController.clear();
      ref.read(containersSearchQueryProvider.notifier).query = '';
      _searchFocusNode.unfocus();
      clearResourceViewFilters(ref, listId);
    }

    // By name the servers structure the list; a metric ranks across them.
    final grouped =
        sortState.field == ContainersSortField.name && selectedServerId == null;
    final bottomPadding = 16 + MediaQuery.paddingOf(context).bottom;
    final data = containersAsync.value;
    final List<Widget> contentSlivers;
    if (data != null) {
      final filtered = derived.filtered;
      final errors = data.errors
          .where(
            (e) => selectedServerId == null || e.serverId == selectedServerId,
          )
          .toList();
      final unavailable = {for (final error in errors) error.serverId};
      final failed =
          errors.isNotEmpty &&
          (selectedServerId != null ||
              (data.items.isEmpty &&
                  servers.every((server) => unavailable.contains(server.id))));
      final unavailableMessage =
          'Unavailable servers: ${errors.map((e) => e.serverName).join(', ')}';
      contentSlivers = [
        if (failed)
          SliverToBoxAdapter(
            child: ErrorStateView(
              title: 'Failed to load containers',
              message: unavailableMessage,
              onRetry: () => ref.invalidate(containersProvider),
            ),
          )
        else ...[
          if (errors.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              sliver: SliverToBoxAdapter(
                child: _PartialErrorBanner(message: unavailableMessage),
              ),
            ),
          if (filtered.isEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPadding),
              sliver: SliverToBoxAdapter(
                child: _EmptyState(
                  key: const ValueKey('containers_empty'),
                  onClear: narrowingCount > 0 ? clearAllFilters : null,
                  hasServers: servers.isNotEmpty,
                  partial: errors.isNotEmpty,
                ),
              ),
            )
          else
            SliverPadding(
              key: const ValueKey('containers_data'),
              padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPadding + 12),
              sliver: _ContainerSlivers(
                groups: grouped
                    ? _groupByServer(filtered)
                    : [(server: null, items: filtered)],
                servers: servers,
                itemBuilder: (context, item, i) {
                  final containerKey = item.container.id ?? item.container.name;
                  final fullId = '${item.serverId}/$containerKey';
                  return _intro.wrap(
                    i,
                    id: fullId,
                    SelectionHighlight(
                      selected: widget.selectedId == fullId,
                      child: ContainerCard(
                        key: ValueKey(fullId),
                        detailed: detailed,
                        showServer: !grouped && selectedServerId == null,
                        item: item,
                        onTap: () => context.openDetail(
                          '${AppRoutes.containers}/${item.serverId}/${Uri.encodeComponent(containerKey)}',
                          extra: item,
                        ),
                        onAction: (action) => unawaited(
                          _handleAction(context, ref, item, action),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ];
    } else if (containersAsync.hasError) {
      contentSlivers = [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPadding),
          sliver: SliverToBoxAdapter(
            child: ErrorStateView.fromError(
              key: const ValueKey('containers_error'),
              title: 'Failed to load containers',
              error: containersAsync.error!,
              onRetry: () => ref.invalidate(containersProvider),
            ),
          ),
        ),
      ];
    } else {
      contentSlivers = [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, bottomPadding),
          sliver: const SliverToBoxAdapter(
            child: _ContainersSkeletonBlock(
              key: ValueKey('containers_loading'),
            ),
          ),
        ),
      ];
    }

    return PrimaryScrollController(
      controller: _scrollController,
      child: Scaffold(
        appBar: MainAppBar(
          tabRoot: true,
          title: 'Containers',
          icon: AppIcons.containers,
          actions: [
            BadgeTheme(
              data: BadgeThemeData(
                backgroundColor: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest,
                textColor: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              child: ResourceFilterToggleButton(
                visible: _isSearchVisible,
                activeCount: activeFilterCount,
                onPressed: () {
                  setState(() => _isSearchVisible = !_isSearchVisible);
                  if (_isSearchVisible) {
                    if (_scrollController.hasClients &&
                        _scrollController.offset > 0) {
                      unawaited(
                        AppMotion.animateOrJump(_scrollController, 0, context),
                      );
                    }
                    Future<void>.delayed(const Duration(milliseconds: 50), () {
                      if (context.mounted) _searchFocusNode.requestFocus();
                    });
                  } else {
                    FocusManager.instance.primaryFocus?.unfocus();
                  }
                },
              ),
            ),
            _ViewMenu(
              detailed: detailed,
              onDetailedChanged: (value) => unawaited(_setDetailed(value)),
              sortState: sortState,
              onFieldChanged: (value) =>
                  ref
                          .read(
                            containersSortProvider.notifier,
                          )
                          .field =
                      value,
              onToggleDirection: () =>
                  ref.read(containersSortProvider.notifier).toggleDirection(),
            ),
          ],
        ),
        body: ShellTabScrollToTop(
          branchIndex: 2,
          controller: _scrollController,
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    RefreshIndicator(
                      onRefresh: pullRefresh,
                      child: CustomScrollView(
                        controller: _scrollController,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                            sliver: SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  AppSwitcher(
                                    child: _isSearchVisible
                                        ? Padding(
                                            padding: const EdgeInsets.only(
                                              top: 12,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                _SearchField(
                                                  focusNode: _searchFocusNode,
                                                  controller: _searchController,
                                                  onChanged: (value) =>
                                                      ref
                                                              .read(
                                                                containersSearchQueryProvider
                                                                    .notifier,
                                                              )
                                                              .query =
                                                          value,
                                                  onClear: () {
                                                    _searchController.clear();
                                                    ref
                                                            .read(
                                                              containersSearchQueryProvider
                                                                  .notifier,
                                                            )
                                                            .query =
                                                        '';
                                                  },
                                                ),
                                                const Gap(12),
                                                _FiltersRow(
                                                  servers: servers,
                                                  selectedServerId:
                                                      selectedServerId,
                                                  onServerChanged: (value) =>
                                                      ref
                                                              .read(
                                                                containersServerFilterProvider
                                                                    .notifier,
                                                              )
                                                              .serverId =
                                                          value,
                                                  stateOptions: stateOptions,
                                                  problemsOnly:
                                                      prefs.problemsOnly,
                                                  selectedStates: prefs.states,
                                                  onFilterChanged: (value) =>
                                                      _setQuickFilter(
                                                        value,
                                                        listId,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                  if (!_isSearchVisible &&
                                      activeFilterCount > 0) ...[
                                    const Gap(8),
                                    ResourceActiveFilterChips(
                                      listId: listId,
                                      includeQuickFilters: false,
                                      onClearAll: clearAllFilters,
                                      extraChips: [
                                        if (selectedServerId != null)
                                          ActiveFilterChip(
                                            label: selectedServerName,
                                            onRemove: () =>
                                                ref
                                                        .read(
                                                          containersServerFilterProvider
                                                              .notifier,
                                                        )
                                                        .serverId =
                                                    null,
                                          ),
                                        if (prefs.problemsOnly)
                                          ActiveFilterChip(
                                            label: 'Problems',
                                            onRemove: () => _setQuickFilter(
                                              _filterAll,
                                              listId,
                                            ),
                                          ),
                                        for (final state in prefs.states)
                                          ActiveFilterChip(
                                            label: state,
                                            onRemove: () => _setQuickFilter(
                                              _filterAll,
                                              listId,
                                            ),
                                          ),
                                        if (searchQuery.trim().isNotEmpty)
                                          ActiveFilterChip(
                                            label:
                                                'Search: ${searchQuery.trim()}',
                                            onRemove: () {
                                              _searchController.clear();
                                              ref
                                                      .read(
                                                        containersSearchQueryProvider
                                                            .notifier,
                                                      )
                                                      .query =
                                                  '';
                                            },
                                          ),
                                      ],
                                    ),
                                  ],
                                  const Gap(12),
                                  RefreshStatusHeader(
                                    async: containersAsync,
                                    pulling: isPulling,
                                    onRetry: refreshData,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          ...contentSlivers,
                        ],
                      ),
                    ),
                    ActionBusyOverlay(busy: actionBusy),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _setDetailed(bool value) async {
    setState(() => _detailedOverride = value);
    final prefs = await ref.read(sharedPreferencesProvider.future);
    await prefs.setBool(_detailedKey, value);
  }

  void _setQuickFilter(String value, String listId) {
    final problems = ref.read(resourceProblemsOnlyProvider(listId).notifier);
    final states = ref.read(resourceStateFilterProvider(listId).notifier);
    problems.enabled = value == _filterProblems;
    states.selected = value == _filterAll || value == _filterProblems
        ? <String>{}
        : {value};
  }

  Future<void> _handleAction(
    BuildContext context,
    WidgetRef ref,
    ContainerOverviewItem item,
    ContainerAction action,
  ) async {
    final containerIdOrName = (item.container.id?.trim().isNotEmpty ?? false)
        ? item.container.id!.trim()
        : item.container.name.trim();

    if (containerIdOrName.isEmpty) {
      AppSnackBar.show(
        context,
        'Missing container identifier.',
        tone: AppSnackBarTone.error,
      );
      return;
    }

    final actions = ref.read(containerActionsProvider.notifier);
    if (action == ContainerAction.restart) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Restart ${item.container.name}?',
        message: 'This restarts the container. It is briefly unavailable.',
        confirmLabel: 'Restart',
        destructive: false,
      );
      if (!confirmed || !context.mounted) return;
    }
    if (action == ContainerAction.remove || action == ContainerAction.stop) {
      final remove = action == ContainerAction.remove;
      final confirmed = await confirmDestructive(
        context,
        title: remove
            ? 'Remove ${item.container.name}?'
            : 'Stop ${item.container.name}?',
        message: remove
            ? 'This permanently removes "${item.container.name}". '
                  'A managed Stack or Deployment may recreate it.'
            : 'This will stop "${item.container.name}".',
        confirmLabel: remove ? 'Remove' : 'Stop',
      );
      if (!confirmed || !context.mounted) return;
    }
    final success = await switch (action) {
      ContainerAction.start => actions.start(
        serverIdOrName: item.serverId,
        containerIdOrName: containerIdOrName,
      ),
      ContainerAction.restart => actions.restart(
        serverIdOrName: item.serverId,
        containerIdOrName: containerIdOrName,
      ),
      ContainerAction.stop => actions.stop(
        serverIdOrName: item.serverId,
        containerIdOrName: containerIdOrName,
      ),
      ContainerAction.pause => actions.pause(
        serverIdOrName: item.serverId,
        containerIdOrName: containerIdOrName,
      ),
      ContainerAction.unpause => actions.unpause(
        serverIdOrName: item.serverId,
        containerIdOrName: containerIdOrName,
      ),
      ContainerAction.remove => actions.remove(
        serverIdOrName: item.serverId,
        containerIdOrName: containerIdOrName,
      ),
    };

    if (context.mounted) {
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
    }
  }
}

const _filterAll = '__all__';
const _filterProblems = '__problems__';

/// Server scope stays independent of the mutually exclusive quick filters.
class _FiltersRow extends StatelessWidget {
  const _FiltersRow({
    required this.servers,
    required this.selectedServerId,
    required this.onServerChanged,
    required this.stateOptions,
    required this.problemsOnly,
    required this.selectedStates,
    required this.onFilterChanged,
  });

  final List<Server> servers;
  final String? selectedServerId;
  final ValueChanged<String?> onServerChanged;
  final List<String> stateOptions;
  final bool problemsOnly;
  final Set<String> selectedStates;
  final ValueChanged<String> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    final states = {...stateOptions, ...selectedStates}.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return Row(
      children: [
        Expanded(
          child: KomodoSelectMenuField<String?>(
            key: const ValueKey('containers_server_filter'),
            value: selectedServerId,
            decoration: const InputDecoration(
              labelText: 'Server',
              isDense: true,
            ),
            items: [
              const KomodoSelectMenuItem(value: null, label: 'All servers'),
              for (final server in servers)
                KomodoSelectMenuItem(value: server.id, label: server.name),
            ],
            onChanged: onServerChanged,
          ),
        ),
        const Gap(AppSpacing.sm),
        FilterChip(
          label: const Text('Problems'),
          selected: problemsOnly,
          showCheckmark: false,
          onSelected: (enabled) =>
              onFilterChanged(enabled ? _filterProblems : _filterAll),
        ),
        PopupMenuButton<String>(
          key: const ValueKey('containers_state_filter'),
          tooltip: 'Filter by state',
          icon: Icon(
            Icons.filter_list_rounded,
            color: selectedStates.isEmpty
                ? null
                : Theme.of(context).colorScheme.primary,
          ),
          onSelected: onFilterChanged,
          itemBuilder: (_) => [
            for (final state in [_filterAll, ...states])
              CheckedPopupMenuItem(
                value: state,
                checked: state == _filterAll
                    ? selectedStates.isEmpty
                    : selectedStates.contains(state),
                child: Text(state == _filterAll ? 'All states' : state),
              ),
          ],
        ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.focusNode,
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final FocusNode focusNode;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const ValueKey('containers_search'),
      focusNode: focusNode,
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        labelText: 'Search',
        prefixIcon: const Icon(AppIcons.search),
        suffixIcon: controller.text.trim().isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear',
                icon: const Icon(Icons.close),
                onPressed: onClear,
              ),
      ),
    );
  }
}

/// Layout and order of the list behind one button.
class _ViewMenu extends StatelessWidget {
  const _ViewMenu({
    required this.detailed,
    required this.onDetailedChanged,
    required this.sortState,
    required this.onFieldChanged,
    required this.onToggleDirection,
  });

  final bool detailed;
  final ValueChanged<bool> onDetailedChanged;
  final ContainersSortState sortState;
  final ValueChanged<ContainersSortField> onFieldChanged;
  final VoidCallback onToggleDirection;

  @override
  Widget build(BuildContext context) {
    const labels = {
      ContainersSortField.name: 'Name',
      ContainersSortField.cpu: 'CPU',
      ContainersSortField.memory: 'Memory',
      ContainersSortField.network: 'Network I/O',
      ContainersSortField.blockIo: 'Drive I/O',
      ContainersSortField.pids: 'PIDs',
    };
    final scheme = Theme.of(context).colorScheme;

    PopupMenuEntry<VoidCallback> heading(String text) => PopupMenuItem(
      enabled: false,
      height: 32,
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    );

    return PopupMenuButton<VoidCallback>(
      key: const ValueKey('containers_view_menu'),
      tooltip: 'View and sort',
      icon: const Icon(AppIcons.filters),
      onSelected: (apply) => apply(),
      itemBuilder: (_) => [
        heading('View'),
        CheckedPopupMenuItem(
          value: () => onDetailedChanged(false),
          checked: !detailed,
          child: const Text('Compact'),
        ),
        CheckedPopupMenuItem(
          value: () => onDetailedChanged(true),
          checked: detailed,
          child: const Text('Detailed'),
        ),
        const PopupMenuDivider(),
        heading('Sort by'),
        for (final entry in labels.entries)
          CheckedPopupMenuItem(
            value: () => onFieldChanged(entry.key),
            checked: entry.key == sortState.field,
            child: Text(entry.value),
          ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(
          key: const ValueKey('containers_sort_direction'),
          value: onToggleDirection,
          checked: sortState.descending,
          child: const Text('Descending'),
        ),
      ],
    );
  }
}

typedef _ContainerGroup = ({
  ({String id, String name})? server,
  List<ContainerOverviewItem> items,
});

/// Splits [items] by server, servers by name, keeping the order within.
List<_ContainerGroup> _groupByServer(List<ContainerOverviewItem> items) {
  final groups = <String, _ContainerGroup>{};
  for (final item in items) {
    groups
        .putIfAbsent(
          item.serverId,
          () => (
            server: (id: item.serverId, name: item.serverName),
            items: <ContainerOverviewItem>[],
          ),
        )
        .items
        .add(item);
  }
  return groups.values.toList()..sort(
    (a, b) => a.server!.name.toLowerCase().compareTo(
      b.server!.name.toLowerCase(),
    ),
  );
}

class _ContainerSlivers extends StatelessWidget {
  const _ContainerSlivers({
    required this.groups,
    required this.servers,
    required this.itemBuilder,
  });

  final List<_ContainerGroup> groups;
  final List<Server> servers;
  final Widget Function(BuildContext, ContainerOverviewItem, int index)
  itemBuilder;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SliverMainAxisGroup(
      slivers: [
        for (final (g, group) in groups.indexed) ...[
          if (group.server case final server?)
            SliverToBoxAdapter(
              key: ValueKey('containers_group_${server.id}'),
              child: GroupHeader(
                title: server.name,
                icon: AppIcons.server,
                iconColor: switch (serverToneOf(servers, server.id)) {
                  final tone? => pillToneAccent(scheme, tone),
                  null => null,
                },
                padding: EdgeInsets.fromLTRB(4, g == 0 ? 0 : 20, 0, 10),
              ),
            ),
          SliverRowGroup(
            itemCount: group.items.length,
            itemBuilder: (context, i) =>
                itemBuilder(context, group.items[i], i),
          ),
        ],
      ],
    );
  }
}

class _ContainersDerived {
  const _ContainersDerived({
    required this.items,
    required this.serverId,
    required this.query,
    required this.sort,
    required this.problemsOnly,
    required this.states,
    required this.stateOptions,
    required this.filtered,
  });

  final List<ContainerOverviewItem> items;
  final String? serverId;
  final String query;
  final ContainersSortState sort;
  final bool problemsOnly;
  final Set<String> states;
  final List<String> stateOptions;
  final List<ContainerOverviewItem> filtered;
}

class _ContainerSortEntry {
  const _ContainerSortEntry(this.item, this.nameLower, this.metric);

  final ContainerOverviewItem item;
  final String nameLower;
  final double? metric;
}

List<ContainerOverviewItem> _applyFilters(
  List<ContainerOverviewItem> items, {
  required String? serverId,
  required String query,
  required ContainersSortState sort,
  bool problemsOnly = false,
  Set<String> states = const {},
}) {
  final normalizedQuery = query.trim().toLowerCase();

  // Decorate-sort-undecorate: parse metrics and lowercase names once per item
  // instead of O(N log N) times inside List.sort.
  final entries = <_ContainerSortEntry>[];
  for (final item in items) {
    if (serverId != null && item.serverId != serverId) continue;
    if (problemsOnly &&
        containerSeverity(item.container) > ResourceSeverity.maxProblem) {
      continue;
    }
    if (states.isNotEmpty &&
        !states.contains(resourceStateLabel(item.container.state))) {
      continue;
    }
    final nameLower = item.container.name.toLowerCase();
    if (normalizedQuery.isNotEmpty) {
      final image = (item.container.image ?? '').toLowerCase();
      final serverName = item.serverName.toLowerCase();
      if (!nameLower.contains(normalizedQuery) &&
          !image.contains(normalizedQuery) &&
          !serverName.contains(normalizedQuery)) {
        continue;
      }
    }
    entries.add(
      _ContainerSortEntry(
        item,
        nameLower,
        _metricValue(item.container.stats, sort.field),
      ),
    );
  }

  entries.sort((a, b) {
    final result = sort.field == ContainersSortField.name
        ? (sort.descending
              ? -a.nameLower.compareTo(b.nameLower)
              : a.nameLower.compareTo(b.nameLower))
        : _compareMetric(a.metric, b.metric, sort.descending);
    return result != 0 ? result : a.nameLower.compareTo(b.nameLower);
  });

  return [for (final e in entries) e.item];
}

double? _metricValue(ContainerStats? stats, ContainersSortField field) {
  if (stats == null) return null;
  return switch (field) {
    ContainersSortField.name => null,
    ContainersSortField.cpu => stats.cpuPercentValue,
    ContainersSortField.memory => stats.memPercentValue,
    ContainersSortField.network => stats.netIoTotalBytes,
    ContainersSortField.blockIo => stats.blockIoTotalBytes,
    ContainersSortField.pids => stats.pidsValue?.toDouble(),
  };
}

class _PartialErrorBanner extends StatelessWidget {
  const _PartialErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer.withValues(alpha: 0.55),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(AppIcons.warning, color: scheme.onErrorContainer),
            const Gap(10),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

int _compareMetric(double? a, double? b, bool descending) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  final cmp = a.compareTo(b);
  return descending ? -cmp : cmp;
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.hasServers,
    required this.partial,
    required this.onClear,
    super.key,
  });

  final bool hasServers;
  final bool partial;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 72),
      child: Center(
        child: Column(
          children: [
            Icon(
              AppIcons.containers,
              size: 64,
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.5),
            ),
            const Gap(16),
            Text(
              onClear != null
                  ? 'No matching containers on responding servers'
                  : partial
                  ? 'No containers on responding servers'
                  : 'No containers found',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Gap(8),
            if (onClear != null)
              FilledButton.tonal(
                onPressed: onClear,
                child: const Text('Clear filters'),
              )
            else if (!partial)
              Text(
                hasServers
                    ? 'Deploy a container to see it here.'
                    : 'Add a server to see its containers.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
          ],
        ),
      ),
    );
  }
}

class _ContainersSkeletonBlock extends StatelessWidget {
  const _ContainersSkeletonBlock({super.key});

  @override
  Widget build(BuildContext context) {
    return const ResourceCardSkeletonList(
      title: 'Container name',
      subtitle: 'Server',
      metaLeft: 'CPU 0.5%',
      metaRight: 'Mem 128MiB',
      count: 5,
      padding: EdgeInsets.zero,
    );
  }
}

/// Severity bucket of a container, see [ResourceSeverity].
///
/// An exited container with a non-zero exit code needs attention.
int containerSeverity(ContainerListItem container) {
  return switch (container.state) {
    ContainerState.dead => ResourceSeverity.attention,
    ContainerState.exited =>
      _exitedWithError(container.status)
          ? ResourceSeverity.attention
          : ResourceSeverity.inactive,
    ContainerState.restarting ||
    ContainerState.removing => ResourceSeverity.warning,
    ContainerState.running => switch (container.health) {
      ContainerHealth.unhealthy => ResourceSeverity.attention,
      ContainerHealth.starting => ResourceSeverity.warning,
      _ => ResourceSeverity.healthy,
    },
    ContainerState.created ||
    ContainerState.paused ||
    ContainerState.unknown => ResourceSeverity.inactive,
  };
}

final _exitedCodePattern = RegExp(r'Exited \((\d+)\)');

bool _exitedWithError(String? status) {
  if (status == null || status.isEmpty) return false;
  final match = _exitedCodePattern.firstMatch(status);
  return match != null && match.group(1) != '0';
}
