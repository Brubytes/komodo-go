import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/auto_refresh_state.dart';
import 'package:komodo_go/core/router/resource_routes.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/swarms/data/models/swarm.dart';
import 'package:komodo_go/features/swarms/presentation/providers/swarms_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_view_prefs_provider.dart';
import 'package:material_ui/material_ui.dart';

class SwarmsListView extends ConsumerStatefulWidget {
  const SwarmsListView({this.selectedId, super.key});

  final String? selectedId;

  @override
  ConsumerState<SwarmsListView> createState() => _SwarmsListViewState();
}

class _SwarmsListViewState extends AutoRefreshState<SwarmsListView> {
  @override
  int get shellTabIndex => 1;

  @override
  Future<void> autoRefresh() =>
      ref.read(swarmsProvider.notifier).quietRefresh();

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(resourceStateFilterProvider('swarms')).firstOrNull;
    final swarmsAsync = ref.watch(swarmsProvider);

    return Scaffold(
      appBar: const MainAppBar(
        title: 'Swarms',
        icon: AppIcons.swarms,
      ),
      body: RefreshIndicator(
        onRefresh: ref.read(swarmsProvider.notifier).refresh,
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
                return RowGroup(
                  children: [
                    for (final swarm in swarms)
                      _SwarmRow(
                        key: ValueKey('swarm_card_${swarm.id}'),
                        swarm: swarm,
                        selected: swarm.id == widget.selectedId,
                        onTap: () => context.openDetail(
                          resourceDetailRoute(
                            AppRoutes.swarms,
                            swarm.id,
                            name: swarm.name,
                          ),
                        ),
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
}

/// Same mapping as the web UI.
PillTone swarmStateTone(SwarmState state) => switch (state) {
  SwarmState.healthy => PillTone.success,
  SwarmState.unhealthy => PillTone.alert,
  SwarmState.down => PillTone.info,
  SwarmState.unknown => PillTone.unknown,
};

ResourceStatusSpec swarmStatusSpec(SwarmState state) => ResourceStatusSpec(
  label: state.label,
  icon: switch (state) {
    SwarmState.healthy => AppIcons.ok,
    SwarmState.unhealthy => AppIcons.error,
    SwarmState.down => AppIcons.pending,
    SwarmState.unknown => AppIcons.unknown,
  },
  tone: swarmStateTone(state),
);

class _SwarmRow extends StatelessWidget {
  const _SwarmRow({
    super.key,
    required this.swarm,
    required this.selected,
    required this.onTap,
  });

  final SwarmListItem swarm;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final servers = swarm.serverIds.length;
    final error = swarm.error?.trim() ?? '';
    return SelectionHighlight(
      selected: selected,
      child: ResourceCard(
        title: swarm.name,
        icon: AppIcons.swarms,
        status: swarmStatusSpec(swarm.state),
        meta: [
          ResourceIconLabel(
            icon: AppIcons.server,
            label: '$servers ${servers == 1 ? 'server' : 'servers'}',
          ),
          if (error.isNotEmpty)
            ResourceIconLabel(
              icon: AppIcons.warning,
              label: error,
              tone: PillTone.alert,
            ),
        ],
        onTap: onTap,
      ),
    );
  }
}
