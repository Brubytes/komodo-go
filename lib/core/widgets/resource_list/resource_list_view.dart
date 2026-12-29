import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/router/auto_refresh_state.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/pull_refresh_mixin.dart';
import 'package:komodo_go/core/widgets/async/refresh_status_header.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/empty_error_state.dart';
import 'package:komodo_go/core/widgets/filters/app_filter_chip.dart';
import 'package:komodo_go/core/widgets/filters/tag_filter_sheet.dart';
import 'package:komodo_go/core/widgets/filters/template_filter.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_batch_sheet.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_filter_disclosure.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_view_controls.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_list_config.dart';
import 'package:komodo_go/shared/resources/providers/resource_filters_provider.dart';
import 'package:komodo_go/shared/resources/resource_list_filtering.dart';
import 'package:komodo_go/shared/resources/resource_sorting.dart';
import 'package:material_ui/material_ui.dart';

/// Generic list screen for Komodo resources.
class ResourceListView<T> extends ConsumerStatefulWidget {
  const ResourceListView({
    required this.config,
    this.selectedId,
    super.key,
  });

  final ResourceListConfig<T> config;

  /// Id of the item open in the detail pane; highlighted when [config] knows
  /// how to read ids.
  final String? selectedId;

  @override
  ConsumerState<ResourceListView<T>> createState() =>
      _ResourceListViewState<T>();
}

class _ResourceListViewState<T> extends AutoRefreshState<ResourceListView<T>>
    with PullRefreshMixin<ResourceListView<T>> {
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  late final ScrollController _scrollController;
  ProviderSubscription<String>? _searchQuerySubscription;
  bool _isSearchVisible = false;
  bool _areFiltersExpanded = false;
  // ExpansionTile reads initiallyExpanded only when mounted.
  int _filterPanelGeneration = 0;

  /// One intro policy: only the first few cards animate on the first list
  /// frame; later arrivals just fade (never on rebuilds/polls/scrolling).
  final AppListIntro _intro = AppListIntro();

  /// Kind of the last built list state, to cross-fade only on real transitions.
  String? _lastKind;

  _Derived<T>? _derived;

  @override
  Future<void> refreshData() => widget.config.refreshList(ref);

  /// All resource lists live in the Resources tab.
  @override
  int get shellTabIndex => 1;

  /// Hides the progress bar if the silent refresh has to retry.
  bool _refreshingQuietly = false;

  @override
  Future<void> autoRefresh() async {
    if (isPulling || _refreshingQuietly) return;
    _refreshingQuietly = true;
    try {
      await widget.config.quietRefreshList(ref);
    } finally {
      _refreshingQuietly = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(resourceSearchQueryProvider(widget.config.kind)),
    );
    _searchFocusNode = FocusNode();
    _scrollController = ListScrollMemory.controllerFor(
      'resources_${widget.config.kind.name}',
    );
    _searchQuerySubscription = ref.listenManual<String>(
      resourceSearchQueryProvider(widget.config.kind),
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
  }

  @override
  void dispose() {
    _searchQuerySubscription?.close();
    _searchQuerySubscription = null;
    _searchFocusNode.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Filters/sorts [items], reusing the previous result while none of the
  /// inputs changed (so keystrokes elsewhere, polls with equal data and
  /// unrelated rebuilds don't re-filter and re-sort).
  _Derived<T> _derive(
    List<T> items, {
    required String query,
    required Set<String> selectedTags,
    required TemplateFilter templateFilter,
    required ResourceViewPrefs prefs,
    required List<TagOption> tagOptions,
    required List<bool> toggleStates,
  }) {
    final config = widget.config;
    final previous = _derived;
    if (previous != null &&
        previous.kind == config.kind &&
        _derivationKeysEqual(previous.derivationKey, config.derivationKey) &&
        listEquals(previous.toggleStates, toggleStates) &&
        previous.query == query &&
        previous.templateFilter == templateFilter &&
        previous.sortMode == prefs.sortMode &&
        previous.problemsOnly == prefs.problemsOnly &&
        setEquals(previous.selectedTags, selectedTags) &&
        setEquals(previous.states, prefs.states) &&
        setEquals(previous.servers, prefs.servers) &&
        listEquals(previous.tagOptions, tagOptions) &&
        (identical(previous.items, items) ||
            listEquals(previous.items, items))) {
      return previous;
    }

    final stateOf = config.stateLabelOf;
    final serverOf = config.serverNameOf;
    final availableTags = tagOptions.isNotEmpty
        ? tagOptions
        : [
            for (final name in collectResourceTags(items, config.tagsOf))
              TagOption(id: name, name: name),
          ];
    final tagNameById = {for (final tag in availableTags) tag.id: tag.name};

    final toggled = [
      for (final item in items)
        if (_passesToggles(item, toggleStates)) item,
    ];
    final searched = applyResourceFilters(
      toggled,
      query: query,
      selectedTags: selectedTags,
      templateFilter: templateFilter,
      tagNameById: tagNameById,
      isTemplate: config.isTemplate,
      tagsOf: config.tagsOf,
      searchFieldsOf: config.searchFieldsOf,
    );
    final filtered = prefs.process<T>(
      searched,
      severityOf: config.severityOf,
      nameOf: config.nameOf,
      updatedAtOf: config.updatedAtOf,
      stateLabelOf: config.stateLabelOf,
      serverNameOf: config.serverNameOf,
    );
    bool matchesTemplate(T item) {
      final isTemplate = config.isTemplate(item);
      return switch (templateFilter) {
        TemplateFilter.exclude => !isTemplate,
        TemplateFilter.include => true,
        TemplateFilter.only => isTemplate,
      };
    }

    final toggleCounts = <int?>[
      for (final filter in config.extraFilters)
        if (filter.showCount)
          items
              .where((item) => matchesTemplate(item) && filter.matches(item))
              .length
        else
          null,
    ];
    return _derived = _Derived<T>(
      kind: config.kind,
      derivationKey: config.derivationKey,
      toggleStates: toggleStates,
      toggleCounts: toggleCounts,
      items: items,
      query: query,
      selectedTags: selectedTags,
      templateFilter: templateFilter,
      sortMode: prefs.sortMode,
      problemsOnly: prefs.problemsOnly,
      states: prefs.states,
      servers: prefs.servers,
      tagOptions: tagOptions,
      filtered: filtered,
      availableTags: availableTags,
      tagNameById: tagNameById,
      stateOptions: stateOf == null
          ? const <String>[]
          : collectDistinct(items, stateOf),
      serverOptions: serverOf == null
          ? const <String>[]
          : collectDistinct(items, serverOf),
    );
  }

  bool _passesToggles(T item, List<bool> toggleStates) {
    final filters = widget.config.extraFilters;
    for (var i = 0; i < filters.length; i++) {
      if (toggleStates[i] && !filters[i].matches(item)) return false;
    }
    return true;
  }

  /// True when the list state kind changed since the last build (so a
  /// cross-fade is due); false on first build and on refreshes.
  bool _transition(String kind) {
    final changed = _lastKind != null && _lastKind != kind;
    _lastKind = kind;
    return changed;
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config;
    final itemsAsync = config.watchList(ref);
    final actionsState = config.watchActionsState(ref);
    final tagsAsync = config.watchTagOptions(ref);
    final searchQuery = ref.watch(resourceSearchQueryProvider(config.kind));
    final selectedTags = ref.watch(resourceTagFilterProvider(config.kind));
    final templateFilter = ref.watch(
      resourceTemplateFilterStateProvider(config.kind),
    );

    final toggleStates = [
      for (final filter in config.extraFilters) filter.watchEnabled(ref),
    ];
    final listId = config.kind.name;
    final prefs = watchResourceViewPrefs(ref, listId);
    final activeFilterCount = countActiveResourceFilters(
      extra: toggleStates.where((enabled) => enabled).length,
      query: searchQuery,
      selectedTags: selectedTags,
      templateFilter: templateFilter,
      problemsOnly: prefs.problemsOnly,
      selectedStates: prefs.states,
      selectedServers: prefs.servers,
    );
    final loadedItems = itemsAsync.value ?? <T>[];
    final tagOptions = tagsAsync.value ?? <TagOption>[];
    final derived = _derive(
      loadedItems,
      query: searchQuery,
      selectedTags: selectedTags,
      templateFilter: templateFilter,
      prefs: prefs,
      tagOptions: tagOptions,
      toggleStates: toggleStates,
    );
    final stateOptions = derived.stateOptions;
    final serverOptions = derived.serverOptions;
    final availableTags = derived.availableTags;
    final tagNameById = derived.tagNameById;

    void clearAllFilters() {
      _searchController.clear();
      ref.read(resourceSearchQueryProvider(config.kind).notifier).query = '';
      ref.read(resourceTagFilterProvider(config.kind).notifier).clear();
      ref
              .read(resourceTemplateFilterStateProvider(config.kind).notifier)
              .value =
          TemplateFilter.exclude;
      for (final filter in config.extraFilters) {
        filter.setEnabled(ref, enabled: false);
      }
      clearResourceViewFilters(ref, listId);
    }

    final panelCollapsed = !_isSearchVisible || !_areFiltersExpanded;
    final filterToggleButton = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ResourceFilterToggleButton(
          visible: _isSearchVisible,
          activeCount: activeFilterCount,
          onPressed: () {
            setState(() {
              _isSearchVisible = !_isSearchVisible;
              _areFiltersExpanded = false;
            });
            if (_isSearchVisible) {
              if (_scrollController.hasClients &&
                  _scrollController.offset > 0) {
                unawaited(
                  AppMotion.animateOrJump(_scrollController, 0, context),
                );
              }
              Future<void>.delayed(const Duration(milliseconds: 50), () {
                if (context.mounted &&
                    _isSearchVisible &&
                    !_areFiltersExpanded) {
                  _searchFocusNode.requestFocus();
                }
              });
            } else {
              FocusManager.instance.primaryFocus?.unfocus();
            }
          },
        ),
        IconButton(
          tooltip: panelCollapsed ? 'Filters' : 'Hide filters',
          icon: const Icon(Icons.tune_outlined),
          onPressed: () {
            _searchFocusNode.unfocus();
            setState(() {
              _isSearchVisible = panelCollapsed;
              _areFiltersExpanded = panelCollapsed;
              _filterPanelGeneration++;
            });
            if (panelCollapsed && _scrollController.hasClients) {
              unawaited(AppMotion.animateOrJump(_scrollController, 0, context));
            }
          },
        ),
      ],
    );
    final customAppBar = config.appBarBuilder?.call(
      context,
      ref,
      loadedItems,
      derived.filtered,
      filterToggleButton,
    );
    final extraMenuActions =
        config.extraMenuActions?.call(
          context,
          ref,
          loadedItems,
          derived.filtered,
        ) ??
        const <ResourceListMenuAction>[];
    final listHeader = itemsAsync.hasValue
        ? config.listHeaderBuilder?.call(
            context,
            ref,
            loadedItems,
            derived.filtered,
          )
        : null;
    final bottomBar = config.bottomBarBuilder?.call(
      context,
      ref,
      loadedItems,
      derived.filtered,
    );

    return PrimaryScrollController(
      controller: _scrollController,
      child: Scaffold(
        appBar:
            customAppBar ??
            MainAppBar(
              title: config.title,
              icon: config.icon,
              actions: [
                filterToggleButton,
                ResourceListActionsMenu(
                  kind: config.kind,
                  items: config.batchItemOf == null
                      ? const []
                      : loadedItems.map(config.batchItemOf!).toList(),
                  extraActions: extraMenuActions,
                  onCreate: config.onCreate == null
                      ? null
                      : () => config.onCreate!(context),
                  onRefresh: () => config.refreshList(ref),
                  onBatchCompleted: config.batchItemOf == null
                      ? null
                      : () => config.invalidateList(ref),
                ),
              ],
            ),
        bottomNavigationBar: bottomBar,
        body: Stack(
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
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        children: [
                          AppSwitcher(
                            child: _isSearchVisible
                                ? Column(
                                    key: const ValueKey(
                                      'resource_search_and_filters',
                                    ),
                                    children: [
                                      _SearchField(
                                        fieldKey: config.searchFieldKey,
                                        focusNode: _searchFocusNode,
                                        controller: _searchController,
                                        onChanged: (value) =>
                                            ref
                                                    .read(
                                                      resourceSearchQueryProvider(
                                                        config.kind,
                                                      ).notifier,
                                                    )
                                                    .query =
                                                value,
                                        onClear: () {
                                          _searchController.clear();
                                          ref
                                                  .read(
                                                    resourceSearchQueryProvider(
                                                      config.kind,
                                                    ).notifier,
                                                  )
                                                  .query =
                                              '';
                                        },
                                      ),
                                      const Gap(10),
                                      ResourceFilterDisclosure(
                                        key: ValueKey(_filterPanelGeneration),
                                        expanded: _areFiltersExpanded,
                                        activeFilterCount: activeFilterCount,
                                        onExpansionChanged: (value) {
                                          if (value) {
                                            FocusManager.instance.primaryFocus
                                                ?.unfocus();
                                          }
                                          setState(
                                            () => _areFiltersExpanded = value,
                                          );
                                        },
                                        child: _FiltersPanel(
                                          listId: listId,
                                          stateOptions: stateOptions,
                                          serverOptions: serverOptions,
                                          supportsRecentlyUpdated:
                                              config.updatedAtOf != null,
                                          resourceName: config.resourceName,
                                          toggleChips: [
                                            for (
                                              var i = 0;
                                              i < config.extraFilters.length;
                                              i++
                                            )
                                              AppFilterChip(
                                                key: ValueKey(
                                                  'resource_toggle_filter_$i',
                                                ),
                                                icon:
                                                    config.extraFilters[i].icon,
                                                label: config
                                                    .extraFilters[i]
                                                    .label,
                                                count: derived.toggleCounts[i],
                                                selected: toggleStates[i],
                                                onSelected: (value) => config
                                                    .extraFilters[i]
                                                    .setEnabled(
                                                      ref,
                                                      enabled: value,
                                                    ),
                                              ),
                                          ],
                                          templateFilter: templateFilter,
                                          selectedTags: selectedTags,
                                          availableTags: availableTags,
                                          onTemplateFilterChanged: (value) =>
                                              ref
                                                      .read(
                                                        resourceTemplateFilterStateProvider(
                                                          config.kind,
                                                        ).notifier,
                                                      )
                                                      .value =
                                                  value,
                                          onSelectTags: (value) =>
                                              ref
                                                      .read(
                                                        resourceTagFilterProvider(
                                                          config.kind,
                                                        ).notifier,
                                                      )
                                                      .selected =
                                                  value,
                                          onClearTags: () => ref
                                              .read(
                                                resourceTagFilterProvider(
                                                  config.kind,
                                                ).notifier,
                                              )
                                              .clear(),
                                        ),
                                      ),
                                    ],
                                  )
                                : const SizedBox.shrink(),
                          ),
                          if (activeFilterCount > 0 &&
                              panelCollapsed &&
                              (!_isSearchVisible ||
                                  activeFilterCount >
                                      (searchQuery.trim().isNotEmpty
                                          ? 1
                                          : 0))) ...[
                            const Gap(8),
                            ResourceActiveFilterChips(
                              listId: listId,
                              onClearAll: clearAllFilters,
                              extraChips: [
                                if (!_isSearchVisible &&
                                    searchQuery.trim().isNotEmpty)
                                  ActiveFilterChip(
                                    label: 'Search: ${searchQuery.trim()}',
                                    onRemove: () {
                                      _searchController.clear();
                                      ref
                                              .read(
                                                resourceSearchQueryProvider(
                                                  config.kind,
                                                ).notifier,
                                              )
                                              .query =
                                          '';
                                    },
                                  ),
                                for (var i = 0; i < toggleStates.length; i++)
                                  if (toggleStates[i])
                                    ActiveFilterChip(
                                      label: config.extraFilters[i].activeLabel,
                                      onRemove: () => config.extraFilters[i]
                                          .setEnabled(ref, enabled: false),
                                    ),
                                for (final tag in selectedTags)
                                  ActiveFilterChip(
                                    label: 'Tag: ${tagNameById[tag] ?? tag}',
                                    onRemove: () => ref
                                        .read(
                                          resourceTagFilterProvider(
                                            config.kind,
                                          ).notifier,
                                        )
                                        .toggle(tag),
                                  ),
                                if (templateFilter != TemplateFilter.exclude)
                                  ActiveFilterChip(
                                    label: templateFilter == TemplateFilter.only
                                        ? 'Only templates'
                                        : 'With templates',
                                    onRemove: () =>
                                        ref
                                            .read(
                                              resourceTemplateFilterStateProvider(
                                                config.kind,
                                              ).notifier,
                                            )
                                            .value = TemplateFilter
                                            .exclude,
                                  ),
                              ],
                            ),
                          ],
                          if (_isSearchVisible || activeFilterCount > 0)
                            const Gap(12),
                        ],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: RefreshStatusHeader(
                      async: itemsAsync,
                      pulling: isPulling || _refreshingQuietly,
                      onRetry: refreshData,
                      bannerPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    ),
                  ),
                  if (listHeader != null)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      sliver: SliverToBoxAdapter(child: listHeader),
                    ),
                  ...itemsAsync.when(
                    skipLoadingOnRefresh: true,
                    skipLoadingOnReload: true,
                    skipError: true,
                    data: (items) {
                      final filtered = derived.filtered;
                      if (filtered.isEmpty) {
                        final fade = _transition('empty');
                        return [
                          _SliverFadeIn(
                            key: const ValueKey('resource_list_empty'),
                            play: fade,
                            sliver: SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              sliver: SliverToBoxAdapter(
                                child: _EmptyState(
                                  icon: config.icon,
                                  resourceName: config.resourceName,
                                  emptyHint: config.emptyStateHint,
                                  hasFilters:
                                      hasActiveResourceFilters(
                                        query: searchQuery,
                                        selectedTags: selectedTags,
                                        templateFilter: templateFilter,
                                      ) ||
                                      toggleStates.any((enabled) => enabled) ||
                                      prefs.activeCount > 0,
                                  onClearFilters: clearAllFilters,
                                  tagOptions: availableTags,
                                  onSelectTags: (value) =>
                                      ref
                                              .read(
                                                resourceTagFilterProvider(
                                                  config.kind,
                                                ).notifier,
                                              )
                                              .selected =
                                          value,
                                ),
                              ),
                            ),
                          ),
                        ];
                      }

                      _lastKind = 'data';
                      return [
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            0,
                            16,
                            24 + MediaQuery.paddingOf(context).bottom,
                          ),
                          sliver: SliverRowGroup(
                            itemCount: filtered.length,
                            itemBuilder: (context, i) {
                              final item = filtered[i];
                              final card = config.cardBuilder(
                                context,
                                ref,
                                item,
                                resourceDisplayTags(
                                  config.tagsOf(item),
                                  tagNameById,
                                ),
                              );
                              final idOf = config.idOf;
                              return KeyedSubtree(
                                key: card.key == null
                                    ? null
                                    : ObjectKey(card.key),
                                child: _intro.wrap(
                                  i,
                                  SelectionHighlight(
                                    selected:
                                        widget.selectedId != null &&
                                        idOf != null &&
                                        idOf(item) == widget.selectedId,
                                    child: card,
                                  ),
                                  id: card.key,
                                ),
                              );
                            },
                          ),
                        ),
                      ];
                    },
                    loading: () => [
                      _SliverFadeIn(
                        key: const ValueKey('resource_list_loading'),
                        play: _transition('loading'),
                        sliver: SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          sliver: SliverToBoxAdapter(
                            child: _ResourceSkeletonList(
                              title: config.skeletonTitle,
                              subtitle: config.skeletonSubtitle,
                              chipLeft: config.skeletonChipLeft,
                              chipRight: config.skeletonChipRight,
                            ),
                          ),
                        ),
                      ),
                    ],
                    error: (error, stack) => [
                      _SliverFadeIn(
                        key: const ValueKey('resource_list_error'),
                        play: _transition('error'),
                        sliver: SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          sliver: SliverToBoxAdapter(
                            child: ErrorStateView.fromError(
                              title: 'Failed to load ${config.resourceName}',
                              error: error,
                              onRetry: () => config.invalidateList(ref),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            ActionBusyOverlay(busy: actionsState.isLoading),
          ],
        ),
      ),
    );
  }
}

/// Fades [sliver] in on creation when [play] is set (sliver-safe).
class _SliverFadeIn extends StatefulWidget {
  const _SliverFadeIn({required this.sliver, required this.play, super.key});

  final Widget sliver;
  final bool play;

  @override
  State<_SliverFadeIn> createState() => _SliverFadeInState();
}

class _SliverFadeInState extends State<_SliverFadeIn> {
  late bool _visible = !widget.play;

  @override
  void initState() {
    super.initState();
    if (!_visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _visible = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SliverAnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: AppMotion.reducedOf(context) ? AppMotion.fast : AppMotion.base,
      curve: AppMotion.enter,
      sliver: widget.sliver,
    );
  }
}

class _FiltersPanel extends StatelessWidget {
  const _FiltersPanel({
    required this.listId,
    required this.stateOptions,
    required this.serverOptions,
    required this.supportsRecentlyUpdated,
    required this.resourceName,
    required this.toggleChips,
    required this.templateFilter,
    required this.selectedTags,
    required this.availableTags,
    required this.onTemplateFilterChanged,
    required this.onSelectTags,
    required this.onClearTags,
  });

  final String listId;
  final List<String> stateOptions;
  final List<String> serverOptions;
  final bool supportsRecentlyUpdated;
  final String resourceName;
  final List<Widget> toggleChips;
  final TemplateFilter templateFilter;
  final Set<String> selectedTags;
  final List<TagOption> availableTags;
  final ValueChanged<TemplateFilter> onTemplateFilterChanged;
  final ValueChanged<Set<String>> onSelectTags;
  final VoidCallback onClearTags;

  @override
  Widget build(BuildContext context) {
    final templateLabel = switch (templateFilter) {
      TemplateFilter.exclude => 'Off',
      TemplateFilter.include => 'Include',
      TemplateFilter.only => 'Only',
    };

    return AppCardSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ResourceViewFiltersSection(
            listId: listId,
            stateOptions: stateOptions,
            serverOptions: serverOptions,
            supportsRecentlyUpdated: supportsRecentlyUpdated,
            extraChips: [
              const ResourceChipGroupDivider(),
              ...toggleChips,
              AppFilterMenuChip<TemplateFilter>(
                key: const ValueKey('resource_template_filter'),
                icon: AppIcons.factory,
                label: templateFilter == TemplateFilter.exclude
                    ? 'Templates'
                    : 'Templates: $templateLabel',
                active: templateFilter != TemplateFilter.exclude,
                value: templateFilter,
                options: const [
                  AppFilterMenuOption(
                    value: TemplateFilter.exclude,
                    label: 'Exclude templates',
                  ),
                  AppFilterMenuOption(
                    value: TemplateFilter.include,
                    label: 'Include templates',
                  ),
                  AppFilterMenuOption(
                    value: TemplateFilter.only,
                    label: 'Only templates',
                  ),
                ],
                onSelected: onTemplateFilterChanged,
              ),
              AppFilterChip(
                key: const ValueKey('resource_tag_filter'),
                icon: AppIcons.tag,
                label: 'Tags',
                count: selectedTags.isEmpty ? null : selectedTags.length,
                selected: selectedTags.isNotEmpty,
                onSelected: (_) async {
                  final next = await TagFilterSheet.show(
                    context,
                    availableTags: availableTags,
                    selected: selectedTags,
                    resourceName: resourceName,
                  );
                  if (next != null) {
                    onSelectTags(next);
                  }
                },
              ),
            ],
          ),
          if (selectedTags.isNotEmpty) ...[
            const Gap(8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _buildSelectedTagPills(selectedTags, availableTags),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildSelectedTagPills(
    Set<String> tags,
    List<TagOption> availableTags,
  ) {
    final tagNameById = {for (final tag in availableTags) tag.id: tag.name};
    final labels = [
      for (final tag in tags) tagNameById[tag] ?? tag,
    ]..sort();
    final capped = labels.take(6).toList();
    final remaining = labels.length - capped.length;
    return [
      for (final tag in capped) TextPill(label: tag),
      if (remaining > 0) ValuePill(label: 'More', value: '+$remaining'),
    ];
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.fieldKey,
    required this.focusNode,
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final Key fieldKey;
  final FocusNode focusNode;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: fieldKey,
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

class _ResourceSkeletonList extends StatelessWidget {
  const _ResourceSkeletonList({
    required this.title,
    required this.subtitle,
    required this.chipLeft,
    required this.chipRight,
  });

  final String title;
  final String subtitle;
  final String chipLeft;
  final String? chipRight;

  @override
  Widget build(BuildContext context) {
    return ResourceCardSkeletonList(
      title: title,
      subtitle: subtitle,
      metaLeft: chipLeft,
      metaRight: chipRight,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.resourceName,
    required this.emptyHint,
    required this.hasFilters,
    required this.onClearFilters,
    required this.tagOptions,
    required this.onSelectTags,
  });

  final IconData icon;
  final String resourceName;
  final String? emptyHint;
  final bool hasFilters;
  final VoidCallback onClearFilters;
  final List<TagOption> tagOptions;
  final ValueChanged<Set<String>> onSelectTags;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final message = hasFilters
        ? 'No $resourceName match your filters.'
        : emptyHint ?? 'Create $resourceName in the Komodo web interface.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 64,
              color: scheme.primary.withValues(alpha: 0.5),
            ),
            const Gap(16),
            Text('No $resourceName found', style: textTheme.titleMedium),
            const Gap(8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            if (hasFilters) ...[
              const Gap(16),
              FilledButton(
                onPressed: onClearFilters,
                child: const Text('Clear filters'),
              ),
            ],
            if (!hasFilters && tagOptions.isNotEmpty) ...[
              const Gap(16),
              OutlinedButton.icon(
                icon: const Icon(AppIcons.tag),
                label: const Text('Filter by tag'),
                onPressed: () async {
                  final next = await TagFilterSheet.show(
                    context,
                    availableTags: tagOptions,
                    selected: const <String>{},
                    resourceName: resourceName,
                  );
                  if (next != null) {
                    onSelectTags(next);
                  }
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Memoized result of filtering/sorting a list, plus the inputs it was
/// derived from.
class _Derived<T> {
  _Derived({
    required this.kind,
    required this.derivationKey,
    required this.toggleStates,
    required this.toggleCounts,
    required this.items,
    required this.query,
    required this.selectedTags,
    required this.templateFilter,
    required this.sortMode,
    required this.problemsOnly,
    required this.states,
    required this.servers,
    required this.tagOptions,
    required this.filtered,
    required this.availableTags,
    required this.tagNameById,
    required this.stateOptions,
    required this.serverOptions,
  });

  final ResourceKind kind;
  final Object? derivationKey;
  final List<bool> toggleStates;
  final List<int?> toggleCounts;
  final List<T> items;
  final String query;
  final Set<String> selectedTags;
  final TemplateFilter templateFilter;
  final ResourceSortMode sortMode;
  final bool problemsOnly;
  final Set<String> states;
  final Set<String> servers;
  final List<TagOption> tagOptions;

  final List<T> filtered;
  final List<TagOption> availableTags;
  final Map<String, String> tagNameById;
  final List<String> stateOptions;
  final List<String> serverOptions;
}

bool _derivationKeysEqual(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is List && b is List) return listEquals(a, b);
  return a == b;
}
