import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/settings/add_connection_sheet.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/connections/connection_profile.dart';
import 'package:komodo_go/core/demo/demo_config.dart';
import 'package:komodo_go/core/providers/connections_provider.dart';
import 'package:komodo_go/core/providers/demo_mode_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/app_floating_action_button.dart';
import 'package:komodo_go/core/widgets/empty_error_state.dart';
import 'package:komodo_go/core/widgets/empty_state_view.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/menus/komodo_popup_menu.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/auth/presentation/widgets/edit_connection_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

class ConnectionsView extends ConsumerStatefulWidget {
  const ConnectionsView({super.key});

  @override
  ConsumerState<ConnectionsView> createState() => _ConnectionsViewState();
}

class _ConnectionsViewState extends ConsumerState<ConnectionsView> {
  late final _intro = AppListIntro();

  @override
  Widget build(BuildContext context) {
    final connectionsAsync = ref.watch(connectionsProvider);
    final authAsync = ref.watch(authProvider);

    return Scaffold(
      appBar: MainAppBar(
        title: 'Connections',
        icon: AppIcons.network,
        onTitleLongPress: () => _showDemoEnableSheet(context, ref),
      ),
      floatingActionButton: AppSecondaryFab.extended(
        onPressed: authAsync.isLoading
            ? null
            : () => AddConnectionSheet.show(context),
        icon: const Icon(AppIcons.add),
        label: const Text('Add'),
      ),
      body: connectionsAsync.whenStale(
        data: (connectionsState) {
          final connections = connectionsState.connections;
          final activeId = connectionsState.activeConnectionId;

          if (connections.isEmpty) {
            return const EmptyStateView(
              icon: AppIcons.server,
              title: 'No saved connections yet.',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.lg),
            itemBuilder: (context, index) {
              final connection = connections[index];
              final isActive = connection.id == activeId;

              final cardRadius = BorderRadius.circular(AppTokens.radiusLg);

              return _intro.wrap(
                index,
                id: connection.id,
                AppCardSurface(
                  padding: EdgeInsets.zero,
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: cardRadius,
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: Icon(
                        isActive ? AppIcons.ok : AppIcons.server,
                        color: isActive
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      title: Text(connection.name),
                      subtitle: Text(connection.baseUrl),
                      onTap:
                          authAsync.isLoading ||
                              authAsync.value?.connection?.id == connection.id
                          ? null
                          : () async {
                              await ref
                                  .read(authProvider.notifier)
                                  .selectConnection(connection.id);
                            },
                      trailing: PopupMenuButton<_ConnectionAction>(
                        onSelected: (action) async {
                          switch (action) {
                            case _ConnectionAction.edit:
                              await EditConnectionSheet.show(
                                context,
                                connection: connection,
                              );
                            case _ConnectionAction.delete:
                              await _deleteConnection(
                                context,
                                ref,
                                connection,
                              );
                          }
                        },
                        itemBuilder: (context) {
                          final scheme = Theme.of(context).colorScheme;
                          return [
                            komodoPopupMenuItem(
                              value: _ConnectionAction.edit,
                              icon: AppIcons.edit,
                              label: 'Edit',
                              iconColor: scheme.primary,
                            ),
                            komodoPopupMenuItem(
                              value: _ConnectionAction.delete,
                              icon: AppIcons.delete,
                              label: 'Delete',
                              destructive: true,
                            ),
                          ];
                        },
                      ),
                    ),
                  ),
                ),
              );
            },
            separatorBuilder: (_, _) => const Gap(AppSpacing.sm),
            itemCount: connections.length,
          );
        },
        loading: () => const _ConnectionsSkeletonList(),
        error: (error, _) => ErrorStateView.fromError(
          title: 'Failed to load connections',
          error: error,
          onRetry: () => ref.invalidate(connectionsProvider),
        ),
      ),
    );
  }

  Future<void> _deleteConnection(
    BuildContext context,
    WidgetRef ref,
    ConnectionProfile connection,
  ) async {
    final isDemo = isDemoConnection(connection);
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (context) => AlertDialog(
        title: const Text('Delete connection'),
        content: Text(
          isDemo
              ? 'Remove "${connection.name}"? This disables demo mode and the demo instance will disappear. You can re-enable it by long-pressing the Connections header.'
              : 'Remove "${connection.name}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed ?? false) {
      if (isDemoConnection(connection)) {
        await ref.read(demoModeProvider.notifier).setEnabled(enabled: false);
        return;
      }
      await ref
          .read(connectionsProvider.notifier)
          .deleteConnection(connection.id);
    }
  }

  Future<void> _showDemoEnableSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    if (!demoAvailable) {
      await showModalBottomSheet<void>(
        context: context,
        sheetAnimationStyle: AppMotion.sheetStyle(context),
        useSafeArea: true,
        useRootNavigator: true,
        showDragHandle: true,
        builder: (context) => Padding(
          padding: const EdgeInsets.fromLTRB(
            20,
            AppSpacing.md,
            20,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Demo mode unavailable',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Gap(AppSpacing.sm),
              const Text('Demo mode is not available in this build.'),
              const Gap(AppSpacing.md),
            ],
          ),
        ),
      );
      return;
    }

    final shouldEnable = await showModalBottomSheet<bool>(
      context: context,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      useSafeArea: true,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          20,
          AppSpacing.md,
          20,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enable demo mode?',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Gap(AppSpacing.sm),
            const Text(
              'Enabling demo mode adds a local demo instance to your connections. '
              'You can disable it again by deleting the demo connection from this list.',
            ),
            const Gap(AppSpacing.lg),
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Enable demo'),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (shouldEnable ?? false) {
      await ref.read(demoModeProvider.notifier).setEnabled(enabled: true);
    }
  }
}

enum _ConnectionAction { edit, delete }

class _ConnectionsSkeletonList extends StatelessWidget {
  const _ConnectionsSkeletonList();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Skeletonizer(
      child: ListView.separated(
        padding: const EdgeInsets.all(AppSpacing.lg),
        itemCount: 4,
        separatorBuilder: (_, _) => const Gap(AppSpacing.sm),
        itemBuilder: (_, _) => AppCardSurface(
          padding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const CircleAvatar(radius: 16),
                const Gap(AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Connection name', style: textTheme.titleSmall),
                      const Gap(AppSpacing.xs),
                      Text('Base URL • User', style: textTheme.bodySmall),
                    ],
                  ),
                ),
                const Gap(AppSpacing.sm),
                const Chip(label: Text('Active')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
