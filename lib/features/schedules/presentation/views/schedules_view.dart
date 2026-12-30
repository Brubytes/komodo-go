import 'dart:async';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/auto_refresh_state.dart';
import 'package:komodo_go/core/router/resource_routes.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/theme/status_colors.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/utils/relative_time.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/segmented/app_segmented_control.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/schedules/data/models/schedule.dart';
import 'package:komodo_go/features/schedules/presentation/providers/schedules_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_view_prefs_provider.dart';
import 'package:material_ui/material_ui.dart';

extension ScheduleListStatus on ScheduleItem {
  String get statusLabel => hasError
      ? 'Error'
      : enabled
      ? 'Active'
      : 'Paused';
}

enum _ScheduleFilter { all, enabled, issues }

class SchedulesView extends ConsumerStatefulWidget {
  const SchedulesView({super.key});

  @override
  ConsumerState<SchedulesView> createState() => _SchedulesViewState();
}

class _SchedulesViewState extends AutoRefreshState<SchedulesView> {
  _ScheduleFilter _filter = _ScheduleFilter.all;

  @override
  int get shellTabIndex => 1;

  @override
  Future<void> autoRefresh() =>
      ref.read(schedulesProvider.notifier).quietRefresh();

  @override
  Widget build(BuildContext context) {
    final status = ref
        .watch(resourceStateFilterProvider('schedules'))
        .firstOrNull;
    final schedulesAsync = ref.watch(schedulesProvider);

    return Scaffold(
      appBar: const MainAppBar(
        title: 'Schedules',
        icon: AppIcons.schedules,
      ),
      body: RefreshIndicator(
        onRefresh: ref.read(schedulesProvider.notifier).refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (status != null)
              Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  label: Text(status),
                  onDeleted: () => ref
                      .read(resourceStateFilterProvider('schedules').notifier)
                      .clear(),
                ),
              ),
            AsyncContent<List<ScheduleItem>>(
              value: schedulesAsync,
              errorTitle: 'Could not load schedules',
              onRetry: () => ref.invalidate(schedulesProvider),
              skeletonBuilder: (_) => const DetailTabSkeleton(),
              builder: (context, schedules) {
                final items = status == null
                    ? schedules
                    : schedules
                          .where(
                            (s) => s.statusLabel == status,
                          )
                          .toList();
                if (status != null && items.isEmpty) {
                  return const Text('No matching schedules');
                }
                final enabledCount = items.where((s) => s.enabled).length;
                final errorCount = items.where((s) => s.hasError).length;
                final filtered = _applyFilter(items);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppSegmentedControl<_ScheduleFilter>(
                      segments: [
                        AppSegmentOption(
                          value: _ScheduleFilter.all,
                          label: 'All (${items.length})',
                        ),
                        AppSegmentOption(
                          value: _ScheduleFilter.enabled,
                          label: 'Enabled ($enabledCount)',
                        ),
                        AppSegmentOption(
                          value: _ScheduleFilter.issues,
                          label: 'Errors ($errorCount)',
                        ),
                      ],
                      value: _filter,
                      onChanged: (value) => setState(() => _filter = value),
                    ),
                    const Gap(AppSpacing.md),
                    if (filtered.isEmpty)
                      AppCardSurface(
                        child: Row(
                          children: [
                            Icon(
                              AppIcons.clock,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                            const Gap(AppSpacing.sm),
                            Expanded(
                              child: Text(
                                _emptyMessage(),
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      RowGroup(
                        children: [
                          for (final item in filtered)
                            _ScheduleCard(
                              item: item,
                              onTap: () => _openTarget(context, item),
                            ),
                        ],
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  List<ScheduleItem> _applyFilter(List<ScheduleItem> items) {
    final list =
        items.where((item) {
          return switch (_filter) {
            _ScheduleFilter.all => true,
            _ScheduleFilter.enabled => item.enabled,
            _ScheduleFilter.issues => item.hasError,
          };
        }).toList()..sort((a, b) {
          if (a.hasError != b.hasError) return a.hasError ? -1 : 1;
          if (a.enabled != b.enabled) return a.enabled ? -1 : 1;
          final aNext = a.nextScheduledRun;
          final bNext = b.nextScheduledRun;
          if (aNext != null && bNext != null) return aNext.compareTo(bNext);
          if (aNext != null) return -1;
          if (bNext != null) return 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
    return list;
  }

  String _emptyMessage() => switch (_filter) {
    _ScheduleFilter.all => 'No scheduled procedures or actions configured yet.',
    _ScheduleFilter.enabled => 'No enabled schedules.',
    _ScheduleFilter.issues => 'No schedule errors.',
  };

  void _openTarget(BuildContext context, ScheduleItem item) {
    if (item.targetId.isEmpty) return;
    final routeBase = switch (item.targetType) {
      ScheduleTargetType.procedure => AppRoutes.procedures,
      ScheduleTargetType.action => AppRoutes.actions,
      ScheduleTargetType.unknown => null,
    };
    if (routeBase == null) return;
    unawaited(
      context.push(
        resourceDetailRoute(routeBase, item.targetId, name: item.name),
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({required this.item, required this.onTap});

  final ScheduleItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isProcedure = item.targetType == ScheduleTargetType.procedure;
    final next = item.nextScheduledRun;
    final last = item.lastRunAt;
    return ResourceCard(
      title: item.name,
      icon: isProcedure ? AppIcons.procedures : AppIcons.actions,
      status: ResourceStatusSpec(
        label: item.statusLabel,
        icon: item.hasError ? AppIcons.error : AppIcons.clock,
        tone: item.hasError
            ? PillTone.alert
            : item.enabled
            ? PillTone.success
            : PillTone.info,
      ),
      meta: [
        ResourceIconLabel(
          icon: AppIcons.clock,
          label: [
            if (item.schedule.isEmpty)
              'No schedule expression'
            else
              item.schedule,
            if (item.scheduleTimezone.isNotEmpty) item.scheduleTimezone,
          ].join(' · '),
        ),
        if (next != null && item.enabled)
          ResourceIconLabel(
            icon: AppIcons.play,
            label: 'Next ${formatTimeUntil(next)}',
          ),
        if (last != null)
          ResourceIconLabel(
            icon: AppIcons.history,
            label: 'Ran ${formatTimeAgo(last)}',
          ),
      ],
      // In full: nothing else shows the error.
      bottom: item.hasError
          ? Text(
              item.scheduleError!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 13,
                color: Theme.of(context).colorScheme.statusCritical,
              ),
            )
          : null,
      onTap: item.targetType == ScheduleTargetType.unknown ? null : onTap,
    );
  }
}
