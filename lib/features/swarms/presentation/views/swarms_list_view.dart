import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/resource_routes.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/swarms/data/models/swarm.dart';
import 'package:komodo_go/features/swarms/presentation/providers/swarms_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_view_prefs_provider.dart';
import 'package:material_ui/material_ui.dart';

class SwarmsListView extends ConsumerWidget {
  const SwarmsListView({this.selectedId, super.key});

  final String? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(resourceStateFilterProvider('swarms')).firstOrNull;
    final swarmsAsync = ref.watch(swarmsProvider);

    return Scaffold(
      appBar: const MainAppBar(
        title: 'Swarms',
        icon: AppIcons.swarms,
        markColor: AppTokens.resourceSwarms,
        markUseGradient: true,
        centerTitle: true,
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(swarmsProvider.notifier).refresh(),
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
                      .read(resourceStateFilterProvider('swarms').notifier)
                      .clear(),
                ),
              ),
            AsyncContent<List<SwarmListItem>>(
              value: swarmsAsync,
              errorTitle: 'Could not load swarms',
              onRetry: () => ref.invalidate(swarmsProvider),
              skeletonBuilder: (_) => const DetailTabSkeleton(),
              builder: (context, items) {
                final swarms = status == null
                    ? items
                    : items.where(
                        (s) => !s.template && s.state.label == status,
                      );
                if (status != null && swarms.isEmpty) {
                  return const Text('No matching swarms');
                }
                if (swarms.isEmpty) {
                  final scheme = Theme.of(context).colorScheme;
                  return AppCardSurface(
                    child: Row(
                      children: [
                        Icon(AppIcons.swarms, color: scheme.onSurfaceVariant),
                        const Gap(AppSpacing.sm),
                        Expanded(
                          child: Text(
                            'No Docker Swarms configured on this Komodo Core instance.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final swarm in swarms) ...[
                      _SwarmListCard(
                        swarm: swarm,
                        selected: swarm.id == selectedId,
                        onTap: () => context.openDetail(
                          resourceDetailRoute(
                            AppRoutes.swarms,
                            swarm.id,
                            name: swarm.name,
                          ),
                        ),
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
}

class _SwarmListCard extends StatelessWidget {
  const _SwarmListCard({
    required this.swarm,
    required this.selected,
    required this.onTap,
  });

  final SwarmListItem swarm;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final tone = switch (swarm.state) {
      SwarmState.healthy => PillTone.success,
      SwarmState.unhealthy => PillTone.warning,
      SwarmState.down => PillTone.alert,
      SwarmState.unknown => PillTone.neutral,
    };

    return AppCardSurface(
      radius: 20,
      padding: EdgeInsets.zero,
      showBorder: selected,
      tintColor: selected ? scheme.primary : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppTokens.resourceSwarms.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  AppIcons.swarms,
                  size: 20,
                  color: AppTokens.resourceSwarms,
                ),
              ),
              const Gap(AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      swarm.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Gap(4),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        TextPill(label: swarm.state.label, tone: tone),
                        ValuePill(
                          label: 'Servers',
                          value: '${swarm.serverIds.length}',
                        ),
                      ],
                    ),
                    if (swarm.error != null) ...[
                      const Gap(4),
                      Text(
                        swarm.error!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(AppIcons.chevron, size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
