import 'dart:async';

import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/admin/data/models/admin_models.dart';
import 'package:komodo_go/features/admin/presentation/providers/admin_provider.dart';
import 'package:material_ui/material_ui.dart';

class CoreMaintenanceView extends ConsumerWidget {
  const CoreMaintenanceView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coreInfoAsync = ref.watch(komodoCoreInfoProvider);
    final busy = ref.watch(adminActionsProvider).isLoading;

    return Scaffold(
      appBar: const MainAppBar(
        title: 'Core Maintenance',
        icon: AppIcons.maintenance,
        centerTitle: true,
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(komodoCoreInfoProvider);
          await ref.read(komodoCoreInfoProvider.future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            AsyncContent<KomodoCoreInfo?>(
              value: coreInfoAsync,
              errorTitle: 'Could not load Core info',
              onRetry: () => ref.invalidate(komodoCoreInfoProvider),
              skeletonBuilder: (_) => const DetailTabSkeleton(count: 1),
              builder: (context, info) {
                if (info == null) return const SizedBox.shrink();
                return DetailSubCard(
                  title: info.title.isNotEmpty ? info.title : 'Komodo Core',
                  icon: AppIcons.info,
                  child: Column(
                    children: [
                      DetailKeyValueRow(
                        label: 'Monitoring interval',
                        value: info.monitoringInterval.isNotEmpty
                            ? info.monitoringInterval
                            : '—',
                      ),
                      DetailKeyValueRow(
                        label: 'Timezone',
                        value: info.timezone.isNotEmpty
                            ? info.timezone
                            : 'UTC (default)',
                      ),
                      DetailKeyValueRow(
                        label: 'Webhook base URL',
                        value: info.webhookBaseUrl.isNotEmpty
                            ? info.webhookBaseUrl
                            : '—',
                      ),
                      DetailKeyValueRow(
                        label: 'Pagination limit',
                        value: '${info.defaultPaginationLimit}',
                      ),
                      DetailKeyValueRow(
                        label: 'UI writes disabled',
                        value: info.uiWriteDisabled ? 'Yes' : 'No',
                      ),
                    ],
                  ),
                );
              },
            ),
            const Gap(AppSpacing.md),
            _MaintenanceActionCard(
              icon: AppIcons.database,
              title: 'Backup Core database',
              description: 'Trigger a snapshot backup of the Komodo Core MongoDB database.',
              buttonLabel: 'Run backup',
              busy: busy,
              onPressed: () => unawaited(_backupDatabase(context, ref)),
            ),
            const Gap(AppSpacing.sm),
            _MaintenanceActionCard(
              icon: AppIcons.repos,
              title: 'Clear repo cache',
              description:
                  'Remove cached Git repository clones stored on Komodo Core.',
              buttonLabel: 'Clear cache',
              busy: busy,
              destructive: true,
              onPressed: () => unawaited(_clearRepoCache(context, ref)),
            ),
            const Gap(AppSpacing.sm),
            _MaintenanceActionCard(
              icon: AppIcons.code,
              title: 'Export resources to TOML',
              description: 'Generate a full Komodo Resource Sync TOML export of all resources.',
              buttonLabel: 'Export TOML',
              busy: busy,
              onPressed: () => unawaited(_exportToml(context, ref)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _backupDatabase(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Backup Core database?',
      message: 'Trigger an on-demand database backup on Komodo Core?',
      confirmLabel: 'Run backup',
      destructive: false,
    );
    if (!confirmed || !context.mounted) return;
    final ok = await ref
        .read(adminActionsProvider.notifier)
        .backupCoreDatabase();
    if (!context.mounted) return;
    _feedback(
      context,
      ref,
      ok,
      'Core database backup triggered',
      'Failed to trigger database backup',
    );
  }

  Future<void> _clearRepoCache(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Clear repo cache?',
      message: 'Delete cached repository clones on Komodo Core? Repositories will be re-cloned on next pull.',
      confirmLabel: 'Clear cache',
    );
    if (!confirmed || !context.mounted) return;
    final ok = await ref.read(adminActionsProvider.notifier).clearRepoCache();
    if (!context.mounted) return;
    _feedback(
      context,
      ref,
      ok,
      'Cleared Core repo cache',
      'Failed to clear repo cache',
    );
  }

  Future<void> _exportToml(BuildContext context, WidgetRef ref) async {
    final toml = await ref
        .read(adminActionsProvider.notifier)
        .exportAllResourcesToToml();
    if (!context.mounted) return;
    if (toml == null) {
      _feedback(
        context,
        ref,
        false,
        '',
        'Failed to export resources to TOML',
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        expand: false,
        builder: (context, scrollController) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Icon(
                    AppIcons.code,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const Gap(AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Exported resources (TOML)',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: toml));
                      if (sheetContext.mounted) {
                        AppSnackBar.show(
                          sheetContext,
                          'Copied TOML export',
                          tone: AppSnackBarTone.success,
                        );
                      }
                    },
                    icon: const Icon(AppIcons.copy, size: 16),
                    label: const Text('Copy'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  DetailCodeBlock(
                    code: toml.isEmpty ? '# No resources exported' : toml,
                    tabletMaxHeight: 540,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _feedback(
    BuildContext context,
    WidgetRef ref,
    bool ok,
    String success,
    String fallbackError,
  ) {
    if (ok) {
      AppSnackBar.show(context, success, tone: AppSnackBarTone.success);
      return;
    }
    final err = ref.read(adminActionsProvider).asError?.error;
    AppSnackBar.show(
      context,
      err != null ? 'Failed: $err' : fallbackError,
      tone: AppSnackBarTone.error,
    );
  }
}

class _MaintenanceActionCard extends StatelessWidget {
  const _MaintenanceActionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.buttonLabel,
    required this.busy,
    required this.onPressed,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final String buttonLabel;
  final bool busy;
  final bool destructive;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final accent = destructive ? scheme.error : scheme.primary;

    return AppCardSurface(
      radius: 18,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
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
                  title,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Gap(2),
                Text(
                  description,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Gap(AppSpacing.sm),
                FilledButton.tonal(
                  style: destructive
                      ? FilledButton.styleFrom(
                          backgroundColor: scheme.errorContainer,
                          foregroundColor: scheme.onErrorContainer,
                        )
                      : null,
                  onPressed: busy ? null : onPressed,
                  child: Text(buttonLabel),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
