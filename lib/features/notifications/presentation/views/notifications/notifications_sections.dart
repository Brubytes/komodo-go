import 'dart:async';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/utils/relative_time.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/filters/app_filter_chip.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_usage_line.dart';
import 'package:komodo_go/core/widgets/scroll/new_items_hold.dart';
import 'package:komodo_go/core/widgets/segmented/app_segmented_control.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/notifications/data/models/alert.dart';
import 'package:komodo_go/features/notifications/data/models/resource_target.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/notifications/data/models/update_operator.dart';
import 'package:komodo_go/features/notifications/presentation/providers/alerts_provider.dart';
import 'package:komodo_go/features/notifications/presentation/providers/notification_filters_provider.dart';
import 'package:komodo_go/features/notifications/presentation/providers/target_display_name_provider.dart';
import 'package:komodo_go/features/notifications/presentation/providers/updates_provider.dart';
import 'package:komodo_go/features/notifications/presentation/utils/alert_navigation_utils.dart';
import 'package:komodo_go/features/notifications/presentation/utils/alerts_error_utils.dart';
import 'package:material_ui/material_ui.dart';

class AlertsTab extends ConsumerStatefulWidget {
  const AlertsTab({
    this.onOpenUpdates,
    this.selectedAlertId,
    this.showFilters = false,
    super.key,
  });

  /// Shows the filter chips. While hidden, the filter button counts the active
  /// filters.
  final bool showFilters;

  final VoidCallback? onOpenUpdates;

  /// Alert open in the detail pane, highlighted in the list.
  final String? selectedAlertId;

  @override
  ConsumerState<AlertsTab> createState() => _AlertsTabState();
}

class _AlertsTabState extends ConsumerState<AlertsTab>
    with NewItemsHoldState<AlertsTab> {
  late final _intro = AppListIntro();

  // True while a pull-to-refresh runs: the pull spinner is the indicator, so
  // the thin progress bar stays hidden to avoid two indicators.
  var _pulling = false;

  VoidCallback? get onOpenUpdates => widget.onOpenUpdates;

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(alertFiltersProvider);
    final unfilteredAsync = ref.watch(alertsProvider);
    final alertsAsync = filters.isDefault
        ? unfilteredAsync
        : ref.watch(filteredAlertsProvider(filters));

    final scope = filters.copyWith(clearLevel: true);
    final scopeItems = scope.isDefault
        ? unfilteredAsync.value?.items
        : ref.watch(filteredAlertsProvider(scope)).value?.items;
    int? count(SeverityLevel level) =>
        scopeItems?.where((a) => a.level == level).length;
    final alertItems = alertsAsync.value?.items;
    // New alerts above the viewport are held back (see NewItemsHold).
    final shownAlerts = alertItems == null
        ? null
        : hold.apply(alertItems, (a) => a.id, scrollPixels);
    final unresolvedCount = unfilteredAsync.value?.items
        .where((a) => !a.resolved)
        .length;

    Future<void> refreshActive() async {
      await Future.wait([
        ref.read(alertsProvider.notifier).refresh(),
        if (!scope.isDefault)
          ref.read(filteredAlertsProvider(scope).notifier).refresh(),
        if (filters != scope)
          ref.read(filteredAlertsProvider(filters).notifier).refresh(),
      ]);
    }

    Future<void> fetchMoreActive() => filters.isDefault
        ? ref.read(alertsProvider.notifier).fetchNextPage()
        : ref.read(filteredAlertsProvider(filters).notifier).fetchNextPage();

    void updateFilters(AlertFilters next) {
      ref.read(alertFiltersProvider.notifier).filters = next;
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          child: AppSegmentedControl<bool>(
            value: filters.unresolvedOnly,
            segments: [
              AppSegmentOption(
                value: true,
                label: unresolvedCount == null
                    ? 'Open'
                    : 'Open ($unresolvedCount)',
              ),
              const AppSegmentOption(value: false, label: 'History'),
            ],
            onChanged: (open) =>
                updateFilters(AlertFilters(unresolvedOnly: open)),
          ),
        ),
        _FilterBar(
          visible: widget.showFilters,
          chips: [
            AppFilterChip(
              key: const ValueKey('alerts_filter_critical'),
              label: 'Critical',
              count: count(SeverityLevel.critical),
              selected: filters.level == SeverityLevel.critical,
              onSelected: (value) => updateFilters(
                value
                    ? filters.copyWith(level: SeverityLevel.critical)
                    : filters.copyWith(clearLevel: true),
              ),
            ),
            AppFilterChip(
              key: const ValueKey('alerts_filter_warning'),
              label: 'Warning',
              count: count(SeverityLevel.warning),
              selected: filters.level == SeverityLevel.warning,
              onSelected: (value) => updateFilters(
                value
                    ? filters.copyWith(level: SeverityLevel.warning)
                    : filters.copyWith(clearLevel: true),
              ),
            ),
            AppFilterChip(
              key: const ValueKey('alerts_filter_ok'),
              label: 'OK',
              count: count(SeverityLevel.ok),
              selected: filters.level == SeverityLevel.ok,
              onSelected: (value) => updateFilters(
                value
                    ? filters.copyWith(level: SeverityLevel.ok)
                    : filters.copyWith(clearLevel: true),
              ),
            ),
            _TargetTypeFilterChip(
              key: const ValueKey('alerts_filter_target'),
              selected: filters.targetType,
              onChanged: (target) => updateFilters(
                target == null
                    ? filters.copyWith(clearTargetType: true)
                    : filters.copyWith(targetType: target),
              ),
            ),
          ],
        ),
        Expanded(
          child: Stack(
            children: [
              RefreshIndicator(
                onRefresh: () async {
                  setState(() => _pulling = true);
                  try {
                    await refreshActive();
                  } finally {
                    if (mounted) setState(() => _pulling = false);
                  }
                },
                child: alertsAsync.hasBlockingError
                    ? _alertsError(alertsAsync.error!, filters: filters)
                    : AsyncContent<AlertsState>(
                        value: alertsAsync,
                        fill: true,
                        showProgress: !_pulling,
                        errorTitle: 'Failed to load alerts',
                        onRetry: () => unawaited(refreshActive()),
                        skeletonBuilder: (_) => const _RowsSkeletonList(),
                        builder: (context, state) {
                          if (state.items.isEmpty && filters.isDefault) {
                            return const NotificationsEmptyState(
                              icon: AppIcons.ok,
                              title: 'No open alerts',
                              description: 'You’re all caught up.',
                            );
                          }

                          final items = shownAlerts ?? state.items;
                          final hasMore = state.nextPage != null;

                          return NotificationListener<ScrollNotification>(
                            onNotification: (notification) {
                              trackScroll(notification);
                              if (notification.metrics.pixels >=
                                  notification.metrics.maxScrollExtent - 200) {
                                unawaited(fetchMoreActive());
                              }
                              return false;
                            },
                            child: _GroupedList(
                              key: ValueKey(filters),
                              itemCount: items.length,
                              itemBuilder: (context, index) => _intro.wrap(
                                index,
                                AlertTile(
                                  alert: items[index],
                                  selected:
                                      items[index].id == widget.selectedAlertId,
                                ),
                                id: items[index].id,
                              ),
                              empty: () {
                                final filtered =
                                    filters.level != null ||
                                    filters.targetType != null;
                                return _FilteredEmptyMessage(
                                  message: filtered
                                      ? 'No matching alerts'
                                      : 'No resolved alerts',
                                  showAllLabel: filtered
                                      ? 'Clear filters'
                                      : 'Show open alerts',
                                  onShowAll: () => updateFilters(
                                    AlertFilters(
                                      unresolvedOnly:
                                          !filtered || filters.unresolvedOnly,
                                    ),
                                  ),
                                );
                              },
                              footer: hasMore
                                  ? PaginationFooter(
                                      isLoading: state.isLoadingMore,
                                      failure: state.loadMoreFailure,
                                      onLoadMore: () =>
                                          unawaited(fetchMoreActive()),
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
              ),
              NewItemsPill(
                count: hold.pending,
                noun: 'alert',
                onPressed: () => unawaited(showHeldItems()),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// First-load failure (e.g. no permission): scrollable so pull-to-refresh
  /// still works.
  Widget _alertsError(Object error, {required AlertFilters filters}) {
    return NotificationsErrorState(
      title: alertsUnavailableTitle(error),
      message: alertsUnavailableMessage(error),
      onRetry: () => filters.isDefault
          ? ref.invalidate(alertsProvider)
          : ref.invalidate(filteredAlertsProvider(filters)),
      secondaryActionLabel: onOpenUpdates == null ? null : 'Open updates',
      onSecondaryAction: onOpenUpdates,
    );
  }
}

/// Filter chips, folded away until the filter button opens them.
class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.chips, required this.visible});

  final List<Widget> chips;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return AppExpand(
      expanded: visible,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: AppFilterChipBar(verticalPadding: 2, children: chips),
      ),
    );
  }
}

class _FilteredEmptyMessage extends StatelessWidget {
  const _FilteredEmptyMessage({
    required this.message,
    required this.showAllLabel,
    required this.onShowAll,
  });

  final String message;
  final String showAllLabel;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
      child: Column(
        children: [
          Text(
            message,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const Gap(AppSpacing.sm),
          TextButton(onPressed: onShowAll, child: Text(showAllLabel)),
        ],
      ),
    );
  }
}

class UpdatesTab extends ConsumerStatefulWidget {
  const UpdatesTab({
    this.selectedUpdateId,
    this.showFilters = false,
    super.key,
  });

  /// Shows the filter chips. While hidden, the filter button counts the active
  /// filters.
  final bool showFilters;

  /// Update open in the detail pane, highlighted in the list.
  final String? selectedUpdateId;

  @override
  ConsumerState<UpdatesTab> createState() => _UpdatesTabState();
}

class _UpdatesTabState extends ConsumerState<UpdatesTab>
    with NewItemsHoldState<UpdatesTab> {
  late final _intro = AppListIntro();

  // See _AlertsTabState._pulling.
  var _pulling = false;

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(updateFiltersProvider);
    final unfilteredAsync = ref.watch(updatesProvider);
    final updatesAsync = filters.isDefault
        ? unfilteredAsync
        : ref.watch(filteredUpdatesProvider(filters));

    final unfilteredItems = unfilteredAsync.value?.items;
    final updateItems = updatesAsync.value?.items;
    // New updates above the viewport are held back (see NewItemsHold).
    final shownUpdates = updateItems == null
        ? null
        : hold.apply(updateItems, (u) => u.id, scrollPixels);
    final failedCount = unfilteredItems
        ?.where((u) => u.status == UpdateStatus.failed)
        .length;
    final runningCount = unfilteredItems
        ?.where((u) => u.status == UpdateStatus.running)
        .length;

    Future<void> refreshActive() => filters.isDefault
        ? ref.read(updatesProvider.notifier).refresh()
        : ref.read(filteredUpdatesProvider(filters).notifier).refresh();

    Future<void> fetchMoreActive() => filters.isDefault
        ? ref.read(updatesProvider.notifier).fetchNextPage()
        : ref.read(filteredUpdatesProvider(filters).notifier).fetchNextPage();

    void updateFilters(UpdateFilters next) {
      ref.read(updateFiltersProvider.notifier).filters = next;
    }

    return Column(
      children: [
        _FilterBar(
          visible: widget.showFilters,
          chips: [
            AppFilterChip(
              key: const ValueKey('updates_filter_failed'),
              label: 'Failed',
              count: failedCount,
              selected: filters.status == UpdateStatus.failed,
              onSelected: (value) => updateFilters(
                value
                    ? filters.copyWith(status: UpdateStatus.failed)
                    : filters.copyWith(clearStatus: true),
              ),
            ),
            AppFilterChip(
              key: const ValueKey('updates_filter_running'),
              label: 'Running',
              count: runningCount,
              selected: filters.status == UpdateStatus.running,
              onSelected: (value) => updateFilters(
                value
                    ? filters.copyWith(status: UpdateStatus.running)
                    : filters.copyWith(clearStatus: true),
              ),
            ),
            AppFilterChip(
              key: const ValueKey('updates_filter_queued'),
              label: 'Queued',
              selected: filters.status == UpdateStatus.queued,
              onSelected: (value) => updateFilters(
                value
                    ? filters.copyWith(status: UpdateStatus.queued)
                    : filters.copyWith(clearStatus: true),
              ),
            ),
            AppFilterChip(
              key: const ValueKey('updates_filter_success'),
              label: 'Success',
              selected: filters.status == UpdateStatus.success,
              onSelected: (value) => updateFilters(
                value
                    ? filters.copyWith(status: UpdateStatus.success)
                    : filters.copyWith(clearStatus: true),
              ),
            ),
            _TargetTypeFilterChip(
              key: const ValueKey('updates_filter_target'),
              selected: filters.targetType,
              onChanged: (target) => updateFilters(
                target == null
                    ? filters.copyWith(clearTargetType: true)
                    : filters.copyWith(targetType: target),
              ),
            ),
          ],
        ),
        Expanded(
          child: Stack(
            children: [
              RefreshIndicator(
                onRefresh: () async {
                  setState(() => _pulling = true);
                  try {
                    await refreshActive();
                  } finally {
                    if (mounted) setState(() => _pulling = false);
                  }
                },
                child: AsyncContent<UpdatesState>(
                  value: updatesAsync,
                  fill: true,
                  showProgress: !_pulling,
                  errorTitle: 'Failed to load updates',
                  onRetry: () => unawaited(refreshActive()),
                  skeletonBuilder: (_) => const _RowsSkeletonList(),
                  builder: (context, state) {
                    if (state.items.isEmpty && filters.isDefault) {
                      return const NotificationsEmptyState(
                        icon: AppIcons.updateAvailable,
                        title: 'No updates',
                        description: 'No recent activity yet.',
                      );
                    }

                    final items = shownUpdates ?? state.items;
                    final hasMore = state.nextPage != null;

                    return NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        trackScroll(notification);
                        if (notification.metrics.pixels >=
                            notification.metrics.maxScrollExtent - 200) {
                          unawaited(fetchMoreActive());
                        }
                        return false;
                      },
                      child: _GroupedList(
                        itemCount: items.length,
                        itemBuilder: (context, index) => _intro.wrap(
                          index,
                          UpdateTile(
                            update: items[index],
                            selected:
                                items[index].id == widget.selectedUpdateId,
                          ),
                          id: items[index].id,
                        ),
                        empty: () => _FilteredEmptyMessage(
                          message:
                              filters.status == UpdateStatus.failed &&
                                  filters.targetType == null
                              ? 'No failed updates'
                              : 'No matching updates',
                          showAllLabel: 'Show all updates',
                          onShowAll: () => updateFilters(const UpdateFilters()),
                        ),
                        footer: hasMore
                            ? PaginationFooter(
                                isLoading: state.isLoadingMore,
                                failure: state.loadMoreFailure,
                                onLoadMore: () => unawaited(fetchMoreActive()),
                              )
                            : null,
                      ),
                    );
                  },
                ),
              ),
              NewItemsPill(
                count: hold.pending,
                noun: 'update',
                onPressed: () => unawaited(showHeldItems()),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TargetTypeFilterChip extends StatelessWidget {
  const _TargetTypeFilterChip({
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final ResourceTargetType? selected;
  final ValueChanged<ResourceTargetType?> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = selected == null ? 'Resource' : selected!.displayName;
    return PopupMenuButton<Object?>(
      tooltip: 'Filter by resource type',
      onSelected: (value) =>
          onChanged(value is ResourceTargetType ? value : null),
      itemBuilder: (context) => [
        PopupMenuItem<Object?>(
          value: _clearTargetSentinel,
          child: Row(
            children: [
              Icon(
                selected == null ? AppIcons.check : AppIcons.widgets,
                size: 16,
              ),
              const Gap(8),
              const Text('All resources'),
            ],
          ),
        ),
        const PopupMenuDivider(),
        for (final type in notificationFilterTargetTypes)
          PopupMenuItem<Object?>(
            value: type,
            child: Row(
              children: [
                Icon(
                  selected == type
                      ? AppIcons.check
                      : notificationTargetIcon(type),
                  size: 16,
                ),
                const Gap(8),
                Text(type.displayName),
              ],
            ),
          ),
      ],
      child: IgnorePointer(
        child: AppFilterChip(
          label: label,
          selected: selected != null,
          onSelected: (_) {},
        ),
      ),
    );
  }
}

const _clearTargetSentinel = Object();

/// Scrolling list of rows in one card, with a footer below it.
class _GroupedList extends StatelessWidget {
  const _GroupedList({
    required this.itemCount,
    required this.itemBuilder,
    required this.empty,
    this.footer,
    super.key,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Widget Function() empty;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          sliver: itemCount == 0
              ? SliverToBoxAdapter(child: empty())
              : SliverRowGroup(itemCount: itemCount, itemBuilder: itemBuilder),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom,
            ),
            child: footer,
          ),
        ),
      ],
    );
  }
}

/// Row for one alert: what it is about, its severity and what happened.
class AlertTile extends ConsumerWidget {
  const AlertTile({required this.alert, this.selected = false, super.key});

  final Alert alert;

  /// Highlights the tile as the alert open in the detail pane.
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final route = routeForAlert(alert);
    final happened = alert.payload.displayTitle;
    final primary = alert.payload.primaryName?.trim() ?? '';
    final target = alert.target;
    // Only fills in when the payload carries no name; the row keeps its
    // height while the name loads.
    final targetName = target == null || primary.isNotEmpty
        ? null
        : switch (ref.watch(targetDisplayNameProvider(target))) {
            AsyncValue(:final value?) => value,
            AsyncError() => target.displayName,
            _ => null,
          };
    final subject = primary.isNotEmpty ? primary : targetName ?? '';

    return SelectionHighlight(
      selected: selected,
      child: ResourceCard(
        icon: notificationTargetIcon(target?.type),
        title: subject.isEmpty ? happened : subject,
        status: ResourceStatusSpec(
          label: _labelForSeverity(alert.level),
          icon: AppIcons.alert,
          tone: severityTone(alert.level),
        ),
        details: _RowDetails(
          text: [
            if (subject.isNotEmpty) happened,
            if (alert.resolved) 'Resolved',
          ].join(' · '),
          time: formatTimeAgo(alert.timestamp.millisecondsSinceEpoch),
        ),
        // Tapping the row opens the alert (in the pane when side by side);
        // the icon jumps to its target.
        onTap: alert.id.isEmpty
            ? null
            : () => context.openDetail(
                '${AppRoutes.alertDetails}/${Uri.encodeComponent(alert.id)}',
              ),
        trailing: route == null
            ? const SizedBox(width: 40)
            : OpenResourceButton(
                key: ValueKey('alert_open_resource_${alert.id}'),
                route: route,
                replaceStack: true,
              ),
      ),
    );
  }
}

/// Web colors of the alert levels.
PillTone severityTone(SeverityLevel level) => switch (level) {
  SeverityLevel.ok => PillTone.success,
  SeverityLevel.warning => PillTone.warning,
  SeverityLevel.critical => PillTone.alert,
  SeverityLevel.unknown => PillTone.unknown,
};

/// Muted second line of a row with the time on the right.
class _RowDetails extends StatelessWidget {
  const _RowDetails({required this.text, required this.time});

  final String text;
  final String time;

  static TextStyle? styleOf(BuildContext context) =>
      Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontSize: 13,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );

  @override
  Widget build(BuildContext context) {
    final style = styleOf(context);
    if (usesLargeText(context)) {
      return Wrap(
        spacing: AppSpacing.sm,
        children: [
          if (text.isNotEmpty) Text(text, style: style),
          Text(time, style: style),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        const Gap(AppSpacing.sm),
        Text(time, style: style),
      ],
    );
  }
}

/// Row for one update. Inside a resource's own screen it is reduced to what
/// ran, the outcome and when.
class UpdateTile extends ConsumerWidget {
  const UpdateTile({
    required this.update,
    super.key,
    this.currentTargetId,
    this.selected = false,
  });

  final UpdateListItem update;

  /// Highlights the tile as the update open in the detail pane.
  final bool selected;

  /// Id of the resource whose detail screen embeds this tile. When the
  /// update targets it, the target name and the "Open resource" action are
  /// omitted (they would only link back to the current page).
  final String? currentTargetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final route = routeForUpdate(update);
    final operation = update.operation.isNotEmpty
        ? _humanizeVariant(update.operation)
        : 'Update';
    final target = update.target;
    final operator = updateOperatorLabel([
      update.username,
      update.operatorName,
    ]);
    final isCurrent =
        currentTargetId != null &&
        target != null &&
        target.id == currentTargetId;
    final targetName = target == null
        ? 'Unknown target'
        : ref
              .watch(targetDisplayNameProvider(target))
              .maybeWhen(
                data: (value) => value,
                orElse: () => target.displayName,
              );

    final resourceRoute =
        isCurrent ||
            target == null ||
            target.type == ResourceTargetType.system ||
            target.type == ResourceTargetType.unknown
        ? null
        : routeForTarget(target, displayName: targetName);
    final status = updateStatusSpec(update);
    final time = formatTimeAgo(update.timestamp.millisecondsSinceEpoch);
    void open() => context.openDetail(route!);

    // Nothing for a second line: badge and time go to the end of the row, so
    // the title is centered next to them.
    if (isCurrent && operator == null && !usesLargeText(context)) {
      final scheme = Theme.of(context).colorScheme;
      return SelectionHighlight(
        selected: selected,
        child: ResourceCard(
          icon: _outcomeIcon(status.tone),
          iconColor: pillToneAccent(scheme, status.tone),
          title: operation,
          trailing: Padding(
            // Lines up with the badge of rows without a trailing widget.
            padding: const EdgeInsets.only(left: AppSpacing.sm, right: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 3,
              children: [
                StatePill(label: status.label, tone: status.tone),
                Text(time, style: _RowDetails.styleOf(context)),
              ],
            ),
          ),
          onTap: route == null ? null : open,
        ),
      );
    }

    return SelectionHighlight(
      selected: selected,
      child: ResourceCard(
        icon: isCurrent
            ? _outcomeIcon(status.tone)
            : notificationTargetIcon(target?.type),
        title: isCurrent ? operation : targetName,
        status: status,
        details: _RowDetails(
          text: [
            if (!isCurrent) operation,
            ?operator,
          ].join(' · '),
          time: time,
        ),
        onTap: route == null ? null : open,
        trailing: resourceRoute == null
            ? (isCurrent ? null : const SizedBox(width: 40))
            : OpenResourceButton(
                key: ValueKey('update_open_resource_${update.id}'),
                route: resourceRoute,
              ),
      ),
    );
  }
}

IconData _outcomeIcon(PillTone tone) => switch (tone) {
  PillTone.success => AppIcons.check,
  PillTone.alert => AppIcons.close,
  PillTone.warning => AppIcons.loading,
  _ => AppIcons.pending,
};

/// One line for an update of the current resource: outcome, what ran, when.
class UpdateSummaryRow extends StatelessWidget {
  const UpdateSummaryRow({required this.update, super.key});

  final UpdateListItem update;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final status = updateStatusSpec(update);
    final route = routeForUpdate(update);
    return InkWell(
      onTap: route == null ? null : () => context.openDetail(route),
      borderRadius: RowGroupItem.radiusOf(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(
              _outcomeIcon(status.tone),
              size: 18,
              color: pillToneAccent(scheme, status.tone),
              semanticLabel: status.label,
            ),
            const Gap(12),
            Expanded(
              child: Text(
                update.operation.isEmpty
                    ? 'Update'
                    : _humanizeVariant(update.operation),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyLarge?.copyWith(fontSize: 15),
              ),
            ),
            const Gap(AppSpacing.sm),
            Text(
              formatTimeAgo(update.timestamp.millisecondsSinceEpoch),
              style: textTheme.bodyMedium?.copyWith(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small "open external" icon on notification rows: jumps straight to the
/// resource the row is about, while tapping the row opens its details.
class OpenResourceButton extends StatelessWidget {
  const OpenResourceButton({
    required this.route,
    this.replaceStack = false,
    super.key,
  });

  final String route;

  /// Switches branch with `go` instead of pushing on the current stack.
  final bool replaceStack;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Open resource',
      visualDensity: VisualDensity.compact,
      style: const ButtonStyle(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      iconSize: 18,
      padding: const EdgeInsets.all(AppSpacing.xs),
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      onPressed: () =>
          replaceStack ? context.go(route) : unawaited(context.push(route)),
      icon: const Icon(AppIcons.externalLink),
    );
  }
}

class PaginationFooter extends StatelessWidget {
  const PaginationFooter({
    required this.isLoading,
    required this.onLoadMore,
    this.failure,
    super.key,
  });

  final bool isLoading;

  /// Shown above the button when the last attempt failed.
  final Failure? failure;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Center(child: AppInlineSkeleton(size: 20)),
      );
    }

    final failure = this.failure;
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (failure != null) ...[
          Text(
            "Couldn't load more. ${failure.displayMessage}",
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
          const Gap(AppSpacing.sm),
        ],
        FilledButton.tonal(
          onPressed: onLoadMore,
          child: Text(failure == null ? 'Load more' : 'Try again'),
        ),
      ],
    );
  }
}

class NotificationsEmptyState extends StatelessWidget {
  const NotificationsEmptyState({
    required this.icon,
    required this.title,
    required this.description,
    this.scrollable = true,
    super.key,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      const Gap(64),
      Icon(
        icon,
        size: 64,
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
      ),
      const Gap(AppSpacing.lg),
      Center(
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      const Gap(AppSpacing.sm),
      Center(
        child: Text(
          description,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.7),
          ),
          textAlign: TextAlign.center,
        ),
      ),
    ];
    if (scrollable) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: children,
      );
    }
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

class _RowsSkeletonList extends StatelessWidget {
  const _RowsSkeletonList();

  @override
  Widget build(BuildContext context) => const SingleChildScrollView(
    physics: NeverScrollableScrollPhysics(),
    child: ResourceCardSkeletonList(
      title: 'Resource name',
      subtitle: 'What happened to it',
    ),
  );
}

class NotificationsErrorState extends StatelessWidget {
  const NotificationsErrorState({
    required this.title,
    required this.message,
    required this.onRetry,
    this.retryLabel = 'Retry',
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.scrollable = true,
    super.key,
  });

  final String title;
  final String message;
  final VoidCallback onRetry;
  final String retryLabel;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      const Gap(64),
      Icon(
        AppIcons.formError,
        size: 64,
        color: Theme.of(context).colorScheme.error,
      ),
      const Gap(AppSpacing.lg),
      Center(
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      const Gap(AppSpacing.sm),
      Center(
        child: Text(
          message,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.7),
          ),
          textAlign: TextAlign.center,
        ),
      ),
      const Gap(AppSpacing.xl),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          FilledButton.tonal(
            onPressed: onRetry,
            child: Text(retryLabel),
          ),
          if (secondaryActionLabel != null && onSecondaryAction != null)
            FilledButton(
              onPressed: onSecondaryAction,
              child: Text(secondaryActionLabel!),
            ),
        ],
      ),
    ];
    if (scrollable) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: children,
      );
    }
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

final _variantCamelPattern = RegExp('(?<=[a-z0-9])(?=[A-Z])');

String _humanizeVariant(String value) {
  final withSpaces = value.replaceAllMapped(
    _variantCamelPattern,
    (_) => ' ',
  );
  if (withSpaces.isEmpty) return value;
  return withSpaces[0].toUpperCase() + withSpaces.substring(1);
}

/// Icon of the resource a notification is about.
IconData notificationTargetIcon(ResourceTargetType? type) {
  return switch (type) {
    ResourceTargetType.system => AppIcons.settings,
    ResourceTargetType.server => AppIcons.server,
    ResourceTargetType.stack => AppIcons.stacks,
    ResourceTargetType.deployment => AppIcons.deployments,
    ResourceTargetType.build => AppIcons.builds,
    ResourceTargetType.repo => AppIcons.repos,
    ResourceTargetType.procedure => AppIcons.procedures,
    ResourceTargetType.action => AppIcons.actions,
    ResourceTargetType.resourceSync => AppIcons.syncs,
    ResourceTargetType.builder => AppIcons.factory,
    ResourceTargetType.alerter => AppIcons.notifications,
    ResourceTargetType.unknown || null => AppIcons.widgets,
  };
}

String _labelForSeverity(SeverityLevel level) {
  return switch (level) {
    SeverityLevel.ok => 'Ok',
    SeverityLevel.warning => 'Warning',
    SeverityLevel.critical => 'Critical',
    SeverityLevel.unknown => 'Alert',
  };
}

/// Outcome of an update in the web UI's colors.
ResourceStatusSpec updateStatusSpec(UpdateListItem update) {
  final (label, icon, tone) = switch (update.status) {
    UpdateStatus.running => ('Running', AppIcons.loading, PillTone.warning),
    UpdateStatus.queued => ('Queued', AppIcons.waiting, PillTone.info),
    UpdateStatus.success => ('Success', AppIcons.ok, PillTone.success),
    UpdateStatus.failed => ('Failed', AppIcons.error, PillTone.alert),
    UpdateStatus.canceled => ('Canceled', AppIcons.canceled, PillTone.neutral),
    UpdateStatus.unknown =>
      update.success
          ? ('Success', AppIcons.ok, PillTone.success)
          : ('Unknown', AppIcons.unknown, PillTone.unknown),
  };
  return ResourceStatusSpec(label: label, icon: icon, tone: tone);
}
