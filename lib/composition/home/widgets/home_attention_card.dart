import 'dart:async';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/home/dismissed_updates_provider.dart';
import 'package:komodo_go/composition/home/home_attention_provider.dart';
import 'package:komodo_go/composition/home/widgets/home_sections.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/theme/status_colors.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/utils/relative_time.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/notifications/presentation/providers/target_display_name_provider.dart';
import 'package:komodo_go/features/notifications/presentation/views/notifications/notifications_sections.dart';
import 'package:material_ui/material_ui.dart';

/// Maximum rows shown before collapsing behind "Show all".
const homeAttentionVisibleRows = 6;

/// Top-of-dashboard card listing everything that needs the user's attention.
class HomeAttentionCard extends ConsumerStatefulWidget {
  const HomeAttentionCard({super.key});

  @override
  ConsumerState<HomeAttentionCard> createState() => _HomeAttentionCardState();
}

class _HomeAttentionCardState extends ConsumerState<HomeAttentionCard> {
  var _expanded = false;

  @override
  Widget build(BuildContext context) {
    final attention = ref.watch(homeAttentionProvider);

    return HomeAsyncSection<HomeAttentionSnapshot>(
      value: attention,
      skeletonHeight: 120,
      error: (e) => HomeErrorTile(message: e.toString()),
      data: (snapshot) {
        if (snapshot.isClear) {
          return _ClearRow(incomplete: snapshot.incomplete);
        }

        final items = snapshot.items;
        final visible = _expanded
            ? items
            : items.take(homeAttentionVisibleRows).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GroupHeader(
              title: 'Needs attention',
              icon: AppIcons.alert,
              padding: const EdgeInsets.only(left: 4, bottom: 2),
              trailing: TextButton(
                onPressed: () => context.go(AppRoutes.notifications),
                child: const Text('Notifications'),
              ),
            ),
            RowGroup(
              children: [
                for (final item in visible) _AttentionRow(item: item),
                if (items.length > homeAttentionVisibleRows)
                  TextButton(
                    onPressed: () => setState(() => _expanded = !_expanded),
                    child: Text(
                      _expanded ? 'Show less' : 'Show all ${items.length}',
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _ClearRow extends StatelessWidget {
  const _ClearRow({required this.incomplete});

  final bool incomplete;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return AppCardSurface(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(
              incomplete ? AppIcons.unknown : AppIcons.ok,
              size: 22,
              color: incomplete
                  ? scheme.onSurfaceVariant
                  : scheme.statusSuccess,
            ),
            const Gap(10),
            Expanded(
              // Not "All clear": stopped resources stay red in the tiles.
              child: Text(
                incomplete
                    ? 'Could not check alerts and updates'
                    : 'No open alerts or failures',
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttentionRow extends ConsumerWidget {
  const _AttentionRow({required this.item});

  final HomeAttentionItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final detail = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: 13,
      color: scheme.onSurfaceVariant,
    );
    final route = item.route;

    var title = item.title;
    var reason = item.reason;
    final target = item.updateTarget;
    if (target != null) {
      title = ref
          .watch(targetDisplayNameProvider(target))
          .maybeWhen(data: (v) => v, orElse: () => target.displayName);
      reason = '${item.reason} · ${item.title}';
    }

    final time = item.timestamp;
    final row = ResourceCard(
      key: ValueKey('home_attention_${item.kind.name}_${item.title}'),
      title: title,
      icon: _iconFor(item),
      status: ResourceStatusSpec(
        label: item.kind == HomeAttentionKind.failedUpdate
            ? 'Failed'
            : item.isCritical
            ? 'Critical'
            : 'Warning',
        icon: AppIcons.alert,
        tone: item.isCritical ? PillTone.alert : PillTone.warning,
      ),
      details: Row(
        children: [
          Expanded(
            child: Text(
              reason,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: detail,
            ),
          ),
          if (time != null) ...[
            const Gap(8),
            Text(formatTimeAgo(time.millisecondsSinceEpoch), style: detail),
          ],
        ],
      ),
      onTap: route == null ? null : () => unawaited(context.push(route)),
    );

    final updateId = item.updateId;
    if (!item.isDismissible || updateId == null) return row;

    return Dismissible(
      key: ValueKey('home_attention_dismiss_$updateId'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(AppIcons.close, size: 20, color: scheme.onSurfaceVariant),
      ),
      onDismissed: (_) {
        final notifier = ref.read(dismissedUpdatesProvider.notifier);
        unawaited(notifier.dismiss(updateId));
        AppSnackBar.show(
          context,
          'Dismissed',
          actionLabel: 'Undo',
          onAction: () => unawaited(notifier.restore(updateId)),
        );
      },
      child: row,
    );
  }
}

IconData _iconFor(HomeAttentionItem item) => switch (item.kind) {
  HomeAttentionKind.server => AppIcons.server,
  HomeAttentionKind.stack => AppIcons.stacks,
  HomeAttentionKind.deployment => AppIcons.deployments,
  HomeAttentionKind.build => AppIcons.builds,
  HomeAttentionKind.repo => AppIcons.repos,
  HomeAttentionKind.procedure => AppIcons.procedures,
  HomeAttentionKind.action => AppIcons.actions,
  HomeAttentionKind.sync => AppIcons.syncs,
  HomeAttentionKind.alert => notificationTargetIcon(item.targetType),
  HomeAttentionKind.failedUpdate => notificationTargetIcon(
    item.updateTarget?.type,
  ),
};
