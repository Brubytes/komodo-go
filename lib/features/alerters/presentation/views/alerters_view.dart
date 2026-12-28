import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/detail/detail_pill_list.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/alerters/data/models/alerter_list_item.dart';
import 'package:komodo_go/features/alerters/presentation/providers/alerters_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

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
                skeletonBuilder: (_) => const _AlertersSkeletonList(),
                builder: (context, items) {
                  if (items.isEmpty) return const _EmptyState();

                  return ListView.separated(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      16 + MediaQuery.paddingOf(context).bottom,
                    ),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Gap(12),
                    itemBuilder: (context, index) => _intro.wrap(
                      index,
                      SelectionHighlight(
                        selected: items[index].id == widget.selectedId,
                        child: _AlerterTile(item: items[index]),
                      ),
                      id: items[index].id,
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
    final scheme = Theme.of(context).colorScheme;
    final info = item.info;
    final endpointType = info.endpointType.trim();
    final cardRadius = BorderRadius.circular(AppTokens.radiusLg);

    return AppCardSurface(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        borderRadius: cardRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              context.openDetail('${AppRoutes.komodoAlerters}/${item.id}'),
          borderRadius: cardRadius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 88),
            child: SizedBox(
              width: double.infinity,
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 76, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: scheme.secondary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(
                                  AppTokens.radiusMd,
                                ),
                              ),
                              child: Icon(
                                AppIcons.notifications,
                                color: scheme.secondary,
                                size: 16,
                              ),
                            ),
                            const Gap(12),
                            Expanded(
                              child: Text(
                                item.name,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                        if (endpointType.isNotEmpty) ...[
                          const Gap(8),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              _IconLabel(
                                icon: AppIcons.plug,
                                label: endpointType,
                              ),
                            ],
                          ),
                        ],
                        const Gap(10),
                        DetailPillList(
                          items: item.tags,
                          maxItems: 4,
                          showEmptyLabel: false,
                          leading: [
                            TextPill(
                              label: info.enabled ? 'Enabled' : 'Disabled',
                              tone: info.enabled
                                  ? PillTone.success
                                  : PillTone.neutral,
                            ),
                            if (item.template)
                              const TextPill(label: 'Template'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: 6,
                    top: 6,
                    bottom: 6,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Switch.adaptive(
                          value: info.enabled,
                          onChanged: (value) async {
                            final ok = await ref
                                .read(alerterActionsProvider.notifier)
                                .setEnabled(id: item.id, enabled: value);

                            if (!context.mounted) return;
                            AppSnackBar.show(
                              context,
                              ok
                                  ? 'Alerter updated'
                                  : 'Failed to update alerter',
                              tone: ok
                                  ? AppSnackBarTone.success
                                  : AppSnackBarTone.error,
                            );
                          },
                        ),
                        PopupMenuButton<_AlerterAction>(
                          onSelected: (action) async {
                            switch (action) {
                              case _AlerterAction.edit:
                                context.openDetail(
                                  '${AppRoutes.komodoAlerters}/${item.id}',
                                );
                                return;
                              case _AlerterAction.test:
                                await _test(context, ref);
                                return;
                              case _AlerterAction.delete:
                                await _delete(context, ref);
                                return;
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: _AlerterAction.edit,
                              child: Row(
                                children: [
                                  Icon(
                                    AppIcons.edit,
                                    color: scheme.primary,
                                    size: 18,
                                  ),
                                  const Gap(10),
                                  const Text('Edit'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: _AlerterAction.test,
                              child: Row(
                                children: [
                                  Icon(
                                    AppIcons.activity,
                                    color: scheme.primary,
                                    size: 18,
                                  ),
                                  const Gap(10),
                                  const Text('Test'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: _AlerterAction.delete,
                              child: Row(
                                children: [
                                  Icon(
                                    AppIcons.delete,
                                    color: scheme.error,
                                    size: 18,
                                  ),
                                  const Gap(10),
                                  const Text('Delete'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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

class _AlertersSkeletonList extends StatelessWidget {
  const _AlertersSkeletonList();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Skeletonizer(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            for (var i = 0; i < 6; i++) ...[
              if (i > 0) const Gap(12),
              AppCardSurface(
                padding: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 76, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const CircleAvatar(radius: 16),
                          const Gap(12),
                          Expanded(
                            child: Text(
                              'Alerter name',
                              style: textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const Gap(8),
                      Text('Endpoint type', style: textTheme.bodySmall),
                      const Gap(10),
                      const Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Chip(label: Text('Enabled')),
                          Chip(label: Text('Template')),
                          Chip(label: Text('Tag')),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _AlerterAction { edit, test, delete }

class _IconLabel extends StatelessWidget {
  const _IconLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: scheme.onSurfaceVariant),
        const Gap(6),
        Text(
          label,
          style: textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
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
