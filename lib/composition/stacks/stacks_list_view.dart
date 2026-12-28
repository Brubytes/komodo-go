import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resource_tag_options_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/theme/status_colors.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/filters/app_filter_chip.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_list_view.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_view_controls.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/servers/presentation/widgets/server_card.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stack_bulk_redeploy_provider.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_filters_provider.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_bulk_redeploy_sheet.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:komodo_go/shared/resources/models/resource_batch.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_list_config.dart';
import 'package:komodo_go/shared/resources/providers/resource_filters_provider.dart';
import 'package:komodo_go/shared/resources/resource_sorting.dart';
import 'package:material_ui/material_ui.dart';

/// View displaying the list of all stacks.
class StacksListView extends ConsumerStatefulWidget {
  const StacksListView({this.selectedId, super.key});

  /// Id of the item open in the detail pane, highlighted in the list.
  final String? selectedId;

  @override
  ConsumerState<StacksListView> createState() => _StacksListViewState();
}

class _StacksListViewState extends ConsumerState<StacksListView> {
  var _selectionMode = false;
  final Set<String> _selectedIds = <String>{};

  bool _isDeploying(StackListItem stack) =>
      stack.info.state == StackState.deploying;

  List<StackListItem> _updatableStacks(List<StackListItem> stacks) => [
    for (final stack in stacks)
      if (stack.hasPendingUpdate) stack,
  ];

  List<StackListItem> _eligibleStacks(List<StackListItem> stacks) => [
    for (final stack in stacks)
      if (!_isDeploying(stack)) stack,
  ];

  List<StackListItem> _eligibleUpdatableStacks(List<StackListItem> stacks) => [
    for (final stack in stacks)
      if (stack.hasPendingUpdate && !_isDeploying(stack)) stack,
  ];

  bool _hasActiveFilters(WidgetRef ref) {
    final searchQuery = ref.watch(
      resourceSearchQueryProvider(ResourceKind.stacks),
    );
    final selectedTags = ref.watch(
      resourceTagFilterProvider(ResourceKind.stacks),
    );
    final templateFilter = ref.watch(
      resourceTemplateFilterStateProvider(ResourceKind.stacks),
    );
    final pendingUpdatesOnly = ref.watch(stacksPendingUpdateFilterProvider);
    final prefs = watchResourceViewPrefs(ref, ResourceKind.stacks.name);
    return countActiveResourceFilters(
          extra: pendingUpdatesOnly ? 1 : 0,
          query: searchQuery,
          selectedTags: selectedTags,
          templateFilter: templateFilter,
          problemsOnly: prefs.problemsOnly,
          selectedStates: prefs.states,
          selectedServers: prefs.servers,
        ) >
        0;
  }

  List<StackListItem> _selectedStacksInOrder(
    List<StackListItem> loadedItems,
    List<StackListItem> filteredItems,
  ) {
    final result = <StackListItem>[];
    final seen = <String>{};
    for (final stack in filteredItems) {
      if (_selectedIds.contains(stack.id) &&
          !_isDeploying(stack) &&
          seen.add(stack.id)) {
        result.add(stack);
      }
    }
    for (final stack in loadedItems) {
      if (_selectedIds.contains(stack.id) &&
          !_isDeploying(stack) &&
          seen.add(stack.id)) {
        result.add(stack);
      }
    }
    return result;
  }

  int _selectedDeployingCount(List<StackListItem> loadedItems) => loadedItems
      .where((s) => _selectedIds.contains(s.id) && _isDeploying(s))
      .length;

  void _enterSelectionMode({Iterable<String> initialIds = const []}) {
    setState(() {
      _selectionMode = true;
      _selectedIds
        ..clear()
        ..addAll(initialIds);
    });
  }

  void _exitSelectionMode() {
    if (!_selectionMode && _selectedIds.isEmpty) return;
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  void _toggleSelection(String stackId, {required bool selected}) {
    setState(() {
      if (selected) {
        _selectedIds.add(stackId);
      } else {
        _selectedIds.remove(stackId);
      }
    });
  }

  void _selectAllWithUpdates(
    List<StackListItem> scopedStacks, {
    bool additive = false,
  }) {
    final eligible = _eligibleUpdatableStacks(scopedStacks);
    if (eligible.isEmpty) {
      final hasDeployingUpdate = scopedStacks.any(
        (stack) => stack.hasPendingUpdate && _isDeploying(stack),
      );
      AppSnackBar.show(
        context,
        hasDeployingUpdate
            ? 'All stacks with available updates are already deploying.'
            : 'No stacks have available updates.',
        tone: AppSnackBarTone.warning,
      );
      return;
    }
    if (additive) {
      setState(() {
        _selectionMode = true;
        _selectedIds.addAll(eligible.map((stack) => stack.id));
      });
      return;
    }
    _enterSelectionMode(initialIds: eligible.map((stack) => stack.id));
  }

  void _addFilteredStacksToSelection(List<StackListItem> filteredItems) {
    final eligible = _eligibleStacks(filteredItems);
    if (eligible.isEmpty) {
      final hasDeploying = filteredItems.any(_isDeploying);
      AppSnackBar.show(
        context,
        hasDeploying
            ? 'All matching stacks are already deploying.'
            : 'No matching stacks to add.',
        tone: AppSnackBarTone.warning,
      );
      return;
    }
    setState(() {
      _selectionMode = true;
      _selectedIds.addAll(eligible.map((stack) => stack.id));
    });
  }

  Future<void> _redeploySelected(
    BuildContext context, {
    required List<StackListItem> loadedItems,
    required List<StackListItem> filteredItems,
    required Map<String, String> serverNames,
  }) async {
    final selected = _selectedStacksInOrder(loadedItems, filteredItems);
    final skippedDeploying = _selectedDeployingCount(loadedItems);
    if (selected.isEmpty) {
      AppSnackBar.show(
        context,
        skippedDeploying > 0
            ? 'Selected stacks are already deploying.'
            : 'Select at least one stack to redeploy.',
        tone: AppSnackBarTone.warning,
      );
      return;
    }
    final confirmed = await showStackBulkRedeployConfirmation(
      context,
      stacks: selected,
      serverNames: serverNames,
      skippedDeployingCount: skippedDeploying,
    );
    if (!confirmed || !context.mounted) return;

    final started = await startStackBulkRedeploy(
      context,
      ref,
      stacks: selected,
      serverNames: serverNames,
    );
    if (started && mounted) _exitSelectionMode();
  }

  @override
  Widget build(BuildContext context) {
    // The server-name lookup feeds search, the server filter and the cards.
    final servers = ref.watch(serversProvider).value;
    final serverNames = _serverNames(servers);
    return PopScope(
      canPop: !_selectionMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectionMode) {
          _exitSelectionMode();
        }
      },
      child: ResourceListView<StackListItem>(
        config: _stacksListConfig(serverNames, servers),
        selectedId: _selectionMode ? null : widget.selectedId,
      ),
    );
  }

  ResourceListConfig<StackListItem> _stacksListConfig(
    Map<String, String> serverNames,
    List<Server>? servers,
  ) {
    return ResourceListConfig<StackListItem>(
      kind: ResourceKind.stacks,
      title: 'Stacks',
      resourceName: 'stacks',
      icon: AppIcons.stacks,
      searchFieldKey: const ValueKey('stacks_search'),
      skeletonTitle: 'Stack name',
      skeletonSubtitle: 'owner/repository · main',
      skeletonChipLeft: 'Server',
      skeletonChipRight: '3 services',
      derivationKey: servers,
      watchList: (ref) => ref.watch(stacksProvider),
      watchTagOptions: (ref) => ref.watch(resourceTagOptionsProvider),
      refreshList: (ref) => refreshProviders(ref, [stacksProvider.future]),
      invalidateList: (ref) => ref.invalidate(stacksProvider),
      watchActionsState: (ref) => ref.watch(stackActionsProvider),
      isTemplate: (item) => item.template,
      tagsOf: (item) => item.tags,
      searchFieldsOf: (item) => [
        item.name,
        item.info.repo,
        item.info.branch,
        item.info.linkedRepo,
        serverNames[item.info.serverId] ?? '',
      ],
      nameOf: (item) => item.name,
      idOf: (item) => item.id,
      severityOf: _severityOf,
      stateLabelOf: _stateLabel,
      serverNameOf: (item) => _serverNameOf(item, serverNames),
      batchItemOf: (item) => ResourceBatchItem(id: item.id, name: item.name),
      onCreate: (context) => context.openDetail('${AppRoutes.stacks}/new'),
      extraFilters: [
        ResourceToggleFilter<StackListItem>(
          label: 'Update available',
          activeLabel: 'Update available',
          icon: AppIcons.updateAvailable,
          showCount: true,
          watchEnabled: (ref) => ref.watch(stacksPendingUpdateFilterProvider),
          setEnabled: (ref, {required enabled}) =>
              ref.read(stacksPendingUpdateFilterProvider.notifier).enabled =
                  enabled,
          matches: (item) => item.hasPendingUpdate,
        ),
      ],
      extraMenuActions: (context, ref, loadedItems, filteredItems) {
        final eligibleUpdatable = _eligibleUpdatableStacks(filteredItems);
        final hasFilters = _hasActiveFilters(ref);
        final eligibleFiltered = _eligibleStacks(filteredItems);
        return [
          ResourceListMenuAction(
            key: const ValueKey('stacks_menu_select_updates'),
            label: eligibleUpdatable.isEmpty
                ? 'Select all with updates'
                : 'Select all with updates (${eligibleUpdatable.length})',
            icon: AppIcons.updateAvailable,
            enabled: eligibleUpdatable.isNotEmpty,
            onSelected: () => _selectAllWithUpdates(filteredItems),
          ),
          if (hasFilters)
            ResourceListMenuAction(
              key: const ValueKey('stacks_menu_select_matching'),
              label: eligibleFiltered.isEmpty
                  ? 'Select matching stacks'
                  : 'Select matching (${eligibleFiltered.length})',
              icon: Icons.select_all,
              enabled: eligibleFiltered.isNotEmpty,
              onSelected: () => _addFilteredStacksToSelection(filteredItems),
            ),
          ResourceListMenuAction(
            key: const ValueKey('stacks_menu_select_stacks'),
            label: 'Select stacks',
            icon: Icons.checklist,
            enabled: loadedItems.isNotEmpty,
            onSelected: _enterSelectionMode,
          ),
        ];
      },
      appBarBuilder:
          (context, ref, loadedItems, filteredItems, filterToggleButton) {
            if (!_selectionMode) return null;
            final selectedCount = _selectedStacksInOrder(
              loadedItems,
              filteredItems,
            ).length;
            final scheme = Theme.of(context).colorScheme;
            final textTheme = Theme.of(context).textTheme;
            return AppBar(
              key: const ValueKey('stacks_selection_app_bar'),
              automaticallyImplyLeading: false,
              toolbarHeight: 68,
              backgroundColor: scheme.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              shape: Border(
                bottom: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              leading: IconButton(
                key: const ValueKey('stacks_selection_close'),
                tooltip: 'Exit selection',
                icon: const Icon(Icons.close),
                onPressed: _exitSelectionMode,
              ),
              title: Text(
                selectedCount == 0
                    ? 'Select stacks'
                    : '$selectedCount selected',
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              actions: [filterToggleButton],
            );
          },
      listHeaderBuilder: (context, ref, loadedItems, filteredItems) {
        final pendingUpdatesOnly = ref.watch(stacksPendingUpdateFilterProvider);
        final updatable = _updatableStacks(filteredItems);
        final eligibleUpdatable = _eligibleUpdatableStacks(filteredItems);
        final deployingUpdatableCount =
            updatable.length - eligibleUpdatable.length;

        if (_selectionMode) {
          final hasFilters = _hasActiveFilters(ref);
          final selected = _selectedStacksInOrder(loadedItems, filteredItems);
          final selectedIdSet = {for (final s in selected) s.id};
          final eligibleFiltered = _eligibleStacks(filteredItems);
          final unselectedMatchingCount = eligibleFiltered
              .where((s) => !selectedIdSet.contains(s.id))
              .length;
          final unselectedUpdatableCount = eligibleUpdatable
              .where((s) => !selectedIdSet.contains(s.id))
              .length;
          return _StacksSelectionHeader(
            updatableCount: updatable.length,
            eligibleUpdatableCount: eligibleUpdatable.length,
            unselectedUpdatableCount: unselectedUpdatableCount,
            hasActiveFilters: hasFilters,
            eligibleMatchingCount: eligibleFiltered.length,
            unselectedMatchingCount: unselectedMatchingCount,
            pendingUpdatesOnly: pendingUpdatesOnly,
            selectedCount: selected.length,
            onToggleUpdatesFilter: (value) =>
                ref.read(stacksPendingUpdateFilterProvider.notifier).enabled =
                    value,
            onSelectAllWithUpdates: () =>
                _selectAllWithUpdates(filteredItems, additive: true),
            onAddMatching: () => _addFilteredStacksToSelection(filteredItems),
            onClearSelection: () => setState(_selectedIds.clear),
          );
        }

        final hasBulkRedeploy = ref.watch(
          stackBulkRedeployProvider.select((run) => run != null),
        );
        // Keep an active filter accessible even if its last stack just started.
        final updatesBanner =
            updatable.isEmpty ||
                (eligibleUpdatable.isEmpty && !pendingUpdatesOnly)
            ? null
            : _StacksUpdatesBanner(
                updatableCount: updatable.length,
                eligibleUpdatableCount: eligibleUpdatable.length,
                deployingUpdatableCount: deployingUpdatableCount,
                pendingUpdatesOnly: pendingUpdatesOnly,
                onToggleUpdatesFilter: (value) =>
                    ref
                            .read(stacksPendingUpdateFilterProvider.notifier)
                            .enabled =
                        value,
                onSelectAllWithUpdates: () =>
                    _selectAllWithUpdates(filteredItems),
              );

        if (!hasBulkRedeploy) return updatesBanner;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const StackBulkRedeployBanner(),
            if (updatesBanner != null) ...[const Gap(10), updatesBanner],
          ],
        );
      },
      bottomBarBuilder: (context, ref, loadedItems, filteredItems) {
        if (!_selectionMode) return null;
        final selected = _selectedStacksInOrder(loadedItems, filteredItems);
        final filteredIds = {for (final s in filteredItems) s.id};
        final hiddenSelectedCount = selected
            .where((stack) => !filteredIds.contains(stack.id))
            .length;
        final selectedWithUpdates = selected
            .where((stack) => stack.hasPendingUpdate)
            .length;
        return _StacksSelectionBottomBar(
          selectedCount: selected.length,
          selectedWithUpdatesCount: selectedWithUpdates,
          hiddenSelectedCount: hiddenSelectedCount,
          onRedeploy: selected.isEmpty
              ? null
              : () => _redeploySelected(
                  context,
                  loadedItems: loadedItems,
                  filteredItems: filteredItems,
                  serverNames: serverNames,
                ),
        );
      },
      cardBuilder: (context, ref, item, displayTags) {
        final deploying = _isDeploying(item);
        return StackCard(
          stack: item,
          serverName: serverNames[item.info.serverId],
          serverTone: serverToneOf(
            servers ?? const [],
            item.info.serverId,
          ),
          displayTags: displayTags,
          selectionMode: _selectionMode,
          selected: !deploying && _selectedIds.contains(item.id),
          selectionEnabled: !deploying,
          onSelectionChanged: (selected) =>
              _toggleSelection(item.id, selected: selected),
          onDisabledTap: () => AppSnackBar.show(
            context,
            '${item.name} is already deploying.',
            tone: AppSnackBarTone.warning,
          ),
          onTap: () => context.openDetail(
            '${AppRoutes.stacks}/${item.id}?name=${Uri.encodeComponent(item.name)}',
          ),
          onAction: (action) =>
              _handleStackAction(context, ref, item.id, item.name, action),
        );
      },
    );
  }
}

class _StacksUpdatesBanner extends StatelessWidget {
  const _StacksUpdatesBanner({
    required this.updatableCount,
    required this.eligibleUpdatableCount,
    required this.deployingUpdatableCount,
    required this.pendingUpdatesOnly,
    required this.onToggleUpdatesFilter,
    required this.onSelectAllWithUpdates,
  });

  final int updatableCount;
  final int eligibleUpdatableCount;
  final int deployingUpdatableCount;
  final bool pendingUpdatesOnly;
  final ValueChanged<bool> onToggleUpdatesFilter;
  final VoidCallback onSelectAllWithUpdates;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final title = updatableCount == 1
        ? '1 stack with an update available'
        : '$updatableCount stacks with updates available';

    return AppCardSurface(
      key: const ValueKey('stacks_updates_banner'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: scheme.statusWarningContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(
                  AppIcons.updateAvailable,
                  size: 18,
                  color: scheme.statusWarning,
                ),
              ),
              const Gap(10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (deployingUpdatableCount > 0)
                      Text(
                        '$deployingUpdatableCount already deploying',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.statusWarning,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const Gap(10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppFilterChip(
                key: const ValueKey('stacks_update_available_chip'),
                icon: AppIcons.updateAvailable,
                label: 'Update available',
                count: updatableCount,
                selected: pendingUpdatesOnly,
                onSelected: onToggleUpdatesFilter,
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('stacks_select_all_with_updates'),
                onPressed: eligibleUpdatableCount == 0
                    ? null
                    : onSelectAllWithUpdates,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  minimumSize: const Size(0, kAppFilterChipHeight),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.done_all, size: 16),
                label: const Text('Select all with updates'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StacksSelectionHeader extends StatelessWidget {
  const _StacksSelectionHeader({
    required this.updatableCount,
    required this.eligibleUpdatableCount,
    required this.unselectedUpdatableCount,
    required this.hasActiveFilters,
    required this.eligibleMatchingCount,
    required this.unselectedMatchingCount,
    required this.pendingUpdatesOnly,
    required this.selectedCount,
    required this.onToggleUpdatesFilter,
    required this.onSelectAllWithUpdates,
    required this.onAddMatching,
    required this.onClearSelection,
  });

  final int updatableCount;
  final int eligibleUpdatableCount;
  final int unselectedUpdatableCount;
  final bool hasActiveFilters;
  final int eligibleMatchingCount;
  final int unselectedMatchingCount;
  final bool pendingUpdatesOnly;
  final int selectedCount;
  final ValueChanged<bool> onToggleUpdatesFilter;
  final VoidCallback onSelectAllWithUpdates;
  final VoidCallback onAddMatching;
  final VoidCallback onClearSelection;

  @override
  Widget build(BuildContext context) {
    final updatesLabel = selectedCount > 0 && unselectedUpdatableCount > 0
        ? 'Add $unselectedUpdatableCount with updates'
        : 'Select all with updates';
    final matchingLabel = unselectedMatchingCount == 0
        ? 'All matching selected'
        : selectedCount == 0
        ? 'Select $eligibleMatchingCount matching'
        : 'Add $unselectedMatchingCount matching';

    return AppCardSurface(
      key: const ValueKey('stacks_selection_header'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AppFilterChip(
            key: const ValueKey('stacks_selection_update_filter'),
            icon: AppIcons.updateAvailable,
            label: 'Update available',
            count: updatableCount,
            selected: pendingUpdatesOnly,
            onSelected: onToggleUpdatesFilter,
          ),
          FilledButton.tonalIcon(
            key: const ValueKey('stacks_select_all_with_updates'),
            onPressed:
                eligibleUpdatableCount == 0 || unselectedUpdatableCount == 0
                ? null
                : onSelectAllWithUpdates,
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              minimumSize: const Size(0, kAppFilterChipHeight),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Icons.done_all, size: 16),
            label: Text(updatesLabel),
          ),
          if (hasActiveFilters && eligibleMatchingCount > 0)
            FilledButton.tonalIcon(
              key: const ValueKey('stacks_add_matching'),
              onPressed: unselectedMatchingCount == 0 ? null : onAddMatching,
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                minimumSize: const Size(0, kAppFilterChipHeight),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.select_all, size: 16),
              label: Text(matchingLabel),
            ),
          TextButton(
            key: const ValueKey('stacks_selection_clear'),
            onPressed: selectedCount == 0 ? null : onClearSelection,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              minimumSize: const Size(0, kAppFilterChipHeight),
            ),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }
}

class _StacksSelectionBottomBar extends StatelessWidget {
  const _StacksSelectionBottomBar({
    required this.selectedCount,
    required this.selectedWithUpdatesCount,
    required this.hiddenSelectedCount,
    required this.onRedeploy,
  });

  final int selectedCount;
  final int selectedWithUpdatesCount;
  final int hiddenSelectedCount;
  final VoidCallback? onRedeploy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final upToDateCount = selectedCount - selectedWithUpdatesCount;

    final String baseSummary;
    if (selectedCount == 0) {
      baseSummary = 'Tap stacks to select for redeploy';
    } else if (upToDateCount == 0) {
      baseSummary =
          '$selectedCount stack${selectedCount == 1 ? '' : 's'} with '
          'updates selected';
    } else if (selectedWithUpdatesCount == 0) {
      baseSummary =
          '$selectedCount stack${selectedCount == 1 ? '' : 's'} selected';
    } else {
      baseSummary =
          '$selectedWithUpdatesCount with updates · '
          '$upToDateCount up to date';
    }
    final summary = hiddenSelectedCount > 0
        ? '$baseSummary · $hiddenSelectedCount hidden by filter'
        : baseSummary;

    return Material(
      key: const ValueKey('stacks_selection_bottom_bar'),
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Gap(8),
                FilledButton.icon(
                  key: const ValueKey('stacks_redeploy_selected'),
                  onPressed: onRedeploy,
                  icon: const Icon(AppIcons.deployments, size: 18),
                  label: Text(
                    selectedCount == 0
                        ? 'Redeploy selected'
                        : 'Redeploy selected ($selectedCount)',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Map<String, String> _serverNames(List<Server>? servers) => {
  for (final server in servers ?? const <Server>[]) server.id: server.name,
};

Future<void> _handleStackAction(
  BuildContext context,
  WidgetRef ref,
  String stackId,
  String stackName,
  StackAction action,
) async {
  final actions = ref.read(stackActionsProvider.notifier);
  if (action == StackAction.destroy || action == StackAction.stop) {
    final destroy = action == StackAction.destroy;
    final confirmed = await confirmDestructive(
      context,
      title: destroy ? 'Destroy $stackName?' : 'Stop $stackName?',
      message: destroy
          ? 'This will run docker compose down and remove the stack '
                'containers of "$stackName".'
          : 'This will stop all containers of "$stackName".',
      confirmLabel: destroy ? 'Destroy' : 'Stop',
    );
    if (!confirmed) return;
    if (!context.mounted) return;
  }

  if (action == StackAction.checkUpdates) {
    final services = await actions.checkForUpdates(stackId);
    if (!context.mounted) return;
    ref.invalidate(stacksProvider);
    final count = services?.where((service) => service.updateAvailable).length;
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

  final success = await switch (action) {
    StackAction.checkUpdates => Future<bool>.syncValue(false),
    StackAction.refreshCache => actions.refreshCache(stackId),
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
  if (!context.mounted) return;
  final actionError = ref.read(stackActionsProvider).asError?.error;
  final actionErrorMessage = actionError is String
      ? actionError.trim()
      : actionError?.toString().trim();
  final hasActionError =
      actionErrorMessage != null && actionErrorMessage.isNotEmpty;

  if (context.mounted) {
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
}

int _severityOf(StackListItem stack) {
  final info = stack.info;
  final base = switch (info.state) {
    StackState.dead || StackState.unhealthy => ResourceSeverity.attention,
    StackState.restarting ||
    StackState.deploying ||
    StackState.removing => ResourceSeverity.warning,
    StackState.running => ResourceSeverity.healthy,
    StackState.paused ||
    StackState.stopped ||
    StackState.created ||
    StackState.down ||
    StackState.unknown => ResourceSeverity.inactive,
  };
  if (base == ResourceSeverity.attention) return base;
  if (info.state == StackState.running &&
      (stack.hasPendingUpdate ||
          info.projectMissing ||
          info.missingFiles.isNotEmpty)) {
    return ResourceSeverity.warning;
  }
  return base;
}

String _stateLabel(StackListItem stack) => resourceStateLabel(stack.info.state);

String? _serverNameOf(StackListItem stack, Map<String, String> serverNames) {
  final name = serverNames[stack.info.serverId] ?? stack.info.serverName;
  return name.trim().isEmpty ? null : name.trim();
}
