import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/detail/detail_action_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group_list_view.dart';
import 'package:komodo_go/features/alerters/data/models/alerter_list_item.dart';
import 'package:komodo_go/features/alerters/presentation/providers/alerters_provider.dart';
import 'package:material_ui/material_ui.dart';

class AlertersView extends ConsumerStatefulWidget {
  const AlertersView({this.selectedId, super.key});

  /// Id of the alerter open in the detail pane, highlighted in the list.
  final String? selectedId;

  @override
  ConsumerState<AlertersView> createState() => _AlertersViewState();
}

class _AlertersViewState extends ConsumerState<AlertersView> {
  late final _intro = AppListIntro();
  late final ScrollController _scrollController =
      ListScrollMemory.controllerFor(
        'alerters',
      );

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final alertersAsync = ref.watch(alertersProvider);
    final actionsState = ref.watch(alerterActionsProvider);

    return PrimaryScrollController(
      controller: _scrollController,
      child: Scaffold(
        appBar: MainAppBar(
          title: 'Alerters',
          icon: AppIcons.notifications,
          actions: [
            IconButton(
              key: const ValueKey('alerters_create_button'),
              tooltip: 'Create alerter',
              icon: const Icon(AppIcons.add),
              onPressed: () =>
                  context.openDetail('${AppRoutes.komodoAlerters}/new'),
            ),
          ],
        ),
        body: Stack(
          children: [
            RefreshIndicator(
              onRefresh: () => refreshProviders(ref, [alertersProvider.future]),
              child: AsyncContent<List<AlerterListItem>>(
                value: alertersAsync,
                fill: true,
                showProgress: false,
                errorTitle: 'Failed to load alerters',
                onRetry: () => ref.invalidate(alertersProvider),
                skeletonBuilder: (_) => const ResourceCardSkeletonList(
                  title: 'Alerter name',
                  metaLeft: 'Endpoint type',
                ),
                builder: (context, items) {
                  if (items.isEmpty) return const _EmptyState();

                  return RowGroupListView<AlerterListItem>(
                    controller: _scrollController,
                    items: items,
                    idOf: (item) => item.id,
                    intro: _intro,
                    itemBuilder: (context, item) => SelectionHighlight(
                      selected: item.id == widget.selectedId,
                      child: _AlerterTile(item: item),
                    ),
                  );
                },
              ),
            ),
            ActionBusyOverlay(busy: actionsState.isLoading),
          ],
        ),
      ),
    );
  }
}

class _AlerterTile extends ConsumerWidget {
  const _AlerterTile({required this.item});

  final AlerterListItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = item.info.enabled;
    final endpointType = item.info.endpointType.trim();
    void open() => context.openDetail('${AppRoutes.komodoAlerters}/${item.id}');

    return ResourceCard(
      icon: AppIcons.notifications,
      title: item.name,
      status: enabled
          ? const ResourceStatusSpec(
              label: 'Enabled',
              icon: AppIcons.ok,
              tone: PillTone.success,
            )
          : const ResourceStatusSpec(
              label: 'Disabled',
              icon: AppIcons.paused,
              tone: PillTone.info,
            ),
      meta: [
        if (endpointType.isNotEmpty)
          ResourceIconLabel(icon: AppIcons.plug, label: endpointType),
      ],
      pills: [
        if (item.template) const TextPill(label: 'Template'),
        ...resourceTagPills(item.tags, max: 4),
      ],
      menuBuilder: () => [
        DetailActionGroup(
          items: [
            DetailActionItem(
              label: 'Edit',
              icon: AppIcons.edit,
              onSelected: open,
            ),
            DetailActionItem(
              label: enabled ? 'Disable' : 'Enable',
              icon: enabled ? AppIcons.pause : AppIcons.play,
              onSelected: () =>
                  unawaited(_setEnabled(context, ref, enabled: !enabled)),
            ),
            DetailActionItem(
              label: 'Test',
              icon: AppIcons.activity,
              onSelected: () => unawaited(_test(context, ref)),
            ),
            DetailActionItem(
              label: 'Delete',
              icon: AppIcons.delete,
              destructive: true,
              onSelected: () => unawaited(_delete(context, ref)),
            ),
          ],
        ),
      ],
      onTap: open,
    );
  }

  Future<void> _setEnabled(
    BuildContext context,
    WidgetRef ref, {
    required bool enabled,
  }) async {
    final ok = await ref
        .read(alerterActionsProvider.notifier)
        .setEnabled(id: item.id, enabled: enabled);

    if (!context.mounted) return;
    AppSnackBar.show(
      context,
      ok ? 'Alerter updated' : 'Failed to update alerter',
      tone: ok ? AppSnackBarTone.success : AppSnackBarTone.error,
    );
  }

  Future<void> _test(BuildContext context, WidgetRef ref) async {
    final ok = await ref
        .read(alerterActionsProvider.notifier)
        .test(idOrName: item.id);

    if (!context.mounted) return;
    AppSnackBar.show(
      context,
      ok ? 'Test triggered' : 'Failed to trigger test',
      tone: ok ? AppSnackBarTone.success : AppSnackBarTone.error,
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete alerter',
      message: 'Delete "${item.name}"?',
      confirmLabel: 'Delete',
    );
    if (!confirmed) return;
    if (!context.mounted) return;

    final ok = await ref
        .read(alerterActionsProvider.notifier)
        .delete(id: item.id);

    if (!context.mounted) return;
    AppSnackBar.show(
      context,
      ok ? 'Alerter deleted' : 'Failed to delete alerter',
      tone: ok ? AppSnackBarTone.success : AppSnackBarTone.error,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      primary: false,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const Gap(48),
        Icon(
          AppIcons.notifications,
          size: 64,
          color: scheme.primary.withValues(alpha: 0.5),
        ),
        const Gap(16),
        Text(
          'No alerters found',
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const Gap(8),
        Text(
          'Tap + to create and configure a new alerter.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: scheme.onSurface.withValues(alpha: 0.7),
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
