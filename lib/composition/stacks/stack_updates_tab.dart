import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resource_name_resolver_provider.dart';
import 'package:komodo_go/composition/stacks/stack_updates_provider.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/scroll/new_items_hold.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/notifications/presentation/providers/updates_provider.dart'
    show UpdatesState;
import 'package:komodo_go/features/notifications/presentation/views/notifications/notifications_sections.dart'
    show
        NotificationsEmptyState,
        PaginationFooter,
        UpdateSummaryRow,
        UpdateTile;
import 'package:komodo_go/shared/resources/providers/resource_name_resolver_provider.dart';
import 'package:material_ui/material_ui.dart';

class StackUpdatesTab extends ConsumerStatefulWidget {
  const StackUpdatesTab({
    required this.stackId,
    this.enablePullRefresh = true,
    super.key,
  });

  final String stackId;
  final bool enablePullRefresh;

  @override
  ConsumerState<StackUpdatesTab> createState() => _StackUpdatesTabState();
}

class _StackUpdatesTabState extends ConsumerState<StackUpdatesTab>
    with NewItemsHoldState<StackUpdatesTab> {
  /// Pull-to-refresh running: its spinner replaces the thin progress bar.
  var _pulling = false;

  String get stackId => widget.stackId;

  Future<void> _pull() async {
    setState(() => _pulling = true);
    try {
      await ref.read(stackUpdatesProvider(stackId).notifier).refresh();
    } finally {
      if (mounted) setState(() => _pulling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stackUpdatesAsync = ref.watch(stackUpdatesProvider(stackId));
    // New updates above the viewport are held back (see NewItemsHold).
    final loaded = stackUpdatesAsync.value?.items;
    final shown = loaded == null
        ? null
        : hold.apply(loaded, (u) => u.id, scrollPixels);

    final content = NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        trackScroll(notification);
        if (notification.metrics.pixels >=
            notification.metrics.maxScrollExtent - 200) {
          unawaited(
            ref.read(stackUpdatesProvider(stackId).notifier).fetchNextPage(),
          );
        }
        return false;
      },
      child: DetailTabScrollView(
        scrollKey: PageStorageKey('stack_${stackId}_updates'),
        sliver: SliverAsyncContent<UpdatesState>(
          value: stackUpdatesAsync,
          errorTitle: 'Failed to load updates',
          onRetry: () => ref.invalidate(stackUpdatesProvider(stackId)),
          showProgress: !_pulling,
          bannerPadding: const EdgeInsets.only(bottom: 12),
          skeletonBuilder: (_) => const Column(
            children: [
              AppSkeletonCard(showChips: false),
              Gap(12),
              AppSkeletonCard(showChips: false),
              Gap(12),
              AppSkeletonCard(showChips: false),
            ],
          ),
          builder: (context, state) {
            final items = shown ?? state.items;
            if (items.isEmpty) {
              return const SliverToBoxAdapter(
                child: NotificationsEmptyState(
                  icon: AppIcons.updateAvailable,
                  title: 'No updates',
                  description: 'No recent activity for this stack.',
                  scrollable: false,
                ),
              );
            }

            return SliverMainAxisGroup(
              slivers: [
                SliverRowGroup(
                  itemCount: items.length,
                  itemBuilder: (context, index) => UpdateTile(
                    update: items[index],
                    currentTargetId: stackId,
                  ),
                ),
                if (state.nextPage != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: PaginationFooter(
                        isLoading: state.isLoadingMore,
                        onLoadMore: () => ref
                            .read(stackUpdatesProvider(stackId).notifier)
                            .fetchNextPage(),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );

    return ProviderScope(
      overrides: [
        resourceNameResolverProvider.overrideWith(
          (ref) => ref.watch(composedResourceNameResolverProvider),
        ),
      ],
      child: Stack(
        children: [
          if (widget.enablePullRefresh)
            RefreshIndicator(onRefresh: _pull, child: content)
          else
            content,
          NewItemsPill(
            count: hold.pending,
            noun: 'update',
            topInset:
                NestedScrollView.sliverOverlapAbsorberHandleFor(
                  context,
                ).layoutExtent ??
                0,
            onPressed: () => unawaited(showHeldItems()),
          ),
        ],
      ),
    );
  }
}

/// The last few updates of a stack, below its services. Shows nothing while
/// they load or when there are none.
class RecentStackUpdates extends ConsumerWidget {
  const RecentStackUpdates({
    required this.stackId,
    required this.onShowAll,
    super.key,
  });

  final String stackId;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updates = ref.watch(stackUpdatesProvider(stackId)).value?.items;
    if (updates == null || updates.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          GroupHeader(
            icon: AppIcons.notifications,
            title: 'Updates',
            padding: const EdgeInsets.only(left: 4),
            trailing: TextButton(
              onPressed: onShowAll,
              child: const Text('Show all'),
            ),
          ),
          RowGroup(
            children: [
              for (final update in updates.take(3))
                UpdateSummaryRow(update: update),
            ],
          ),
        ],
      ),
    );
  }
}
