import 'dart:async';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/resource_routes.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/utils/relative_time.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/segmented/app_segmented_control.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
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

class _SchedulesViewState extends ConsumerState<SchedulesView> {
  _ScheduleFilter _filter = _ScheduleFilter.all;

  @override
  Widget build(BuildContext context) {
    final status = ref
        .watch(resourceStateFilterProvider('schedules'))
        .firstOrNull;
    final schedulesAsync = ref.watch(schedulesProvider);

    return Scaffold(
      appBar: const MainAppBar(
        title: 'Schedules',
        icon: AppIcons.clock,
        markColor: AppTokens.resourceSchedules,
        markUseGradient: true,
        centerTitle: true,
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(schedulesProvider.notifier).refresh(),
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
                      for (final item in filtered) ...[
                        _ScheduleCard(
                          item: item,
                          onTap: () => _openTarget(context, item),
                        ),
                        const Gap(AppSpacing.sm),
                      ],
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
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isProcedure = item.targetType == ScheduleTargetType.procedure;
    final accent = isProcedure
        ? AppTokens.resourceProcedures
        : AppTokens.resourceActions;
    final icon = isProcedure ? AppIcons.procedures : AppIcons.actions;

    return AppCardSurface(
      radius: 20,
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: item.targetType == ScheduleTargetType.unknown ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 18, color: accent),
                  ),
                  const Gap(AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Gap(2),
                        Text(
                          item.schedule.isNotEmpty
                              ? item.schedule
                              : 'No schedule expression',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Gap(AppSpacing.xs),
                  TextPill(
                    label: item.hasError
                        ? 'Error'
                        : (item.enabled ? 'Active' : 'Paused'),
                    tone: item.hasError
                        ? PillTone.alert
                        : (item.enabled ? PillTone.success : PillTone.neutral),
                  ),
                ],
              ),
              const Gap(AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  ValuePill(label: 'Type', value: item.targetType.label),
                  ValuePill(label: 'Format', value: item.scheduleFormat),
                  if (item.nextScheduledRun != null && item.enabled)
                    ValuePill(
                      label: 'Next',
                      value: formatTimeUntil(item.nextScheduledRun!),
                    ),
                  if (item.lastRunAt != null)
                    ValuePill(
                      label: 'Last',
                      value: formatTimeAgo(item.lastRunAt!),
                    ),
                  if (item.scheduleTimezone.isNotEmpty)
                    ValuePill(label: 'TZ', value: item.scheduleTimezone),
                ],
              ),
              if (item.hasError) ...[
                const Gap(AppSpacing.sm),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(AppIcons.error, size: 16, color: scheme.error),
                      const Gap(AppSpacing.xs),
                      Expanded(
                        child: Text(
                          item.scheduleError!,
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
