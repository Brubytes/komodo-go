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
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/empty_error_state.dart';
import 'package:komodo_go/core/widgets/empty_state_view.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group_list_view.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/auth/presentation/widgets/edit_connection_sheet.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stack_bulk_redeploy_provider.dart';
import 'package:material_ui/material_ui.dart';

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
        actions: [
          IconButton(
            key: const ValueKey('connections_add'),
            tooltip: 'Add connection',
            icon: const Icon(AppIcons.add),
            onPressed: authAsync.isLoading
                ? null
                : () => AddConnectionSheet.show(context),
          ),
        ],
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

          return RowGroupListView<ConnectionProfile>(
            items: connections,
            idOf: (connection) => connection.id,
            intro: _intro,
            itemBuilder: (context, connection) => ResourceCard(
              icon: AppIcons.server,
              title: connection.name,
              titleMaxLines: 2,
              status: connection.id == activeId
                  ? const ResourceStatusSpec(
                      label: 'Active',
                      icon: AppIcons.ok,
                      tone: PillTone.success,
                    )
                  : null,
              details: Text(
                connection.baseUrl,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              onTap:
                  authAsync.isLoading ||
                      authAsync.value?.connection?.id == connection.id
                  ? null
                  : () => _selectConnection(connection),
              menuBuilder: () => editDeleteMenu(
                onEdit: () => EditConnectionSheet.show(
                  this.context,
                  connection: connection,
                ),
                onDelete: () =>
                    _deleteConnection(this.context, ref, connection),
              ),
            ),
          );
        },
        loading: () => const ResourceCardSkeletonList(
          title: 'Connection name',
          subtitle: 'https://komodo.example.com',
          count: 4,
        ),
        error: (error, _) => ErrorStateView.fromError(
          title: 'Failed to load connections',
          error: error,
          onRetry: () => ref.invalidate(connectionsProvider),
        ),
      ),
    );
  }

  Future<void> _selectConnection(ConnectionProfile connection) async {
    final run = ref.read(stackBulkRedeployProvider);
    if (run != null && run.running) {
      final waiting = run.count(StackRedeployStatus.pending);
      final confirmed = await confirmDestructive(
        context,
        title: 'Stop the bulk redeploy?',
        message:
            'Stacks are still being redeployed on this connection. If you '
            'switch to "${connection.name}", the current deploy finishes on '
            'the server'
            '${waiting == 0 ? '.' : ', but $waiting waiting '
                      'stack${waiting == 1 ? ' is' : 's are'} not deployed.'}',
        dismissLabel: 'Stay',
        confirmLabel: 'Switch',
      );
      if (!confirmed || !mounted) return;
    }
    await ref.read(authProvider.notifier).selectConnection(connection.id);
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
