import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/theme/status_colors.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stack_bulk_redeploy_provider.dart';
import 'package:material_ui/material_ui.dart';

/// Shows a confirmation dialog listing the selected stacks and count before
/// starting a bulk redeploy.
Future<bool> showStackBulkRedeployConfirmation(
  BuildContext context, {
  required List<StackListItem> stacks,
  required Map<String, String> serverNames,
  int skippedDeployingCount = 0,
}) async {
  if (stacks.isEmpty) return false;
  final count = stacks.length;
  final result = await showDialog<bool>(
    context: context,
    animationStyle: AppMotion.dialogStyle(context),
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      final textTheme = Theme.of(dialogContext).textTheme;
      return AlertDialog(
        key: const ValueKey('stack_bulk_redeploy_confirm_dialog'),
        title: Text('Redeploy $count stack${count == 1 ? '' : 's'}?'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Only the selected stacks below will be redeployed. '
                'Unselected stacks will remain untouched.',
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (skippedDeployingCount > 0) ...[
                const Gap(10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.statusWarningContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        AppIcons.warning,
                        size: 16,
                        color: scheme.statusWarning,
                      ),
                      const Gap(8),
                      Expanded(
                        child: Text(
                          '$skippedDeployingCount stack'
                          '${skippedDeployingCount == 1 ? '' : 's'} already '
                          'deploying ${skippedDeployingCount == 1 ? 'was' : 'were'} '
                          'excluded.',
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.statusWarning,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Gap(12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: stacks.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      color: scheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                    itemBuilder: (context, index) {
                      final stack = stacks[index];
                      final server = _resolveServerName(stack, serverNames);
                      final updates = stack.info.services
                          .where((s) => s.updateAvailable)
                          .length;
                      final updateLabel = updates > 0
                          ? '$updates image update${updates == 1 ? '' : 's'}'
                          : 'Up to date';
                      final subtitle = server == null
                          ? updateLabel
                          : '$server · $updateLabel';
                      return ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        leading: Icon(
                          updates > 0
                              ? AppIcons.updateAvailable
                              : AppIcons.stacks,
                          size: 18,
                          color: updates > 0
                              ? scheme.statusWarning
                              : scheme.onSurfaceVariant,
                        ),
                        title: Text(
                          stack.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirm_bulk_redeploy'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('Redeploy $count'),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// Starts a bulk redeploy of [stacks] and opens its progress sheet.
///
/// The deploys run in [stackBulkRedeployProvider], not in the sheet, so the
/// sheet can be closed at any time while they continue in the background;
/// [showStackBulkRedeploySheet] reopens it. Returns false when another bulk
/// redeploy is still running (its sheet is shown instead).
Future<bool> startStackBulkRedeploy(
  BuildContext context,
  WidgetRef ref, {
  required List<StackListItem> stacks,
  required Map<String, String> serverNames,
}) async {
  if (stacks.isEmpty) return false;
  final started = ref
      .read(stackBulkRedeployProvider.notifier)
      .start(stacks, serverNames: serverNames);
  if (!context.mounted) return started;
  if (!started) {
    AppSnackBar.show(
      context,
      'A bulk redeploy is already running.',
      tone: AppSnackBarTone.warning,
    );
  }
  unawaited(showStackBulkRedeploySheet(context));
  return started;
}

/// Opens the progress sheet of the current bulk redeploy, if any. Closing it
/// only hides the progress; the redeploy keeps running.
Future<void> showStackBulkRedeploySheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (_) => const _StackBulkRedeploySheet(),
  );
}

class _StackBulkRedeploySheet extends ConsumerWidget {
  const _StackBulkRedeploySheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final run = ref.watch(stackBulkRedeployProvider);
    final controller = ref.read(stackBulkRedeployProvider.notifier);

    if (run == null) return const SizedBox.shrink();

    final running = run.running;
    final total = run.total;
    final completed = run.completed;
    final failed = run.count(StackRedeployStatus.failed);
    final activeEntry = run.activeEntry;

    void close() => Navigator.pop(context);
    void finish() {
      close();
      controller.clear();
    }

    return FractionallySizedBox(
      heightFactor: 0.85,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const Gap(18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    running ? 'Redeploying stacks' : 'Bulk redeploy complete',
                    style: textTheme.headlineSmall,
                  ),
                ),
                IconButton(
                  key: const ValueKey('bulk_redeploy_close'),
                  tooltip: running ? 'Hide' : 'Close',
                  onPressed: close,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const Gap(8),
            Text(
              running
                  ? activeEntry != null
                        ? '$completed of $total completed · '
                              'Deploying ${activeEntry.stack.name}…'
                        : '$completed of $total completed'
                  : run.summary,
              key: const ValueKey('bulk_redeploy_summary'),
              style: textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Gap(10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: running && completed == 0 ? null : run.progress,
                minHeight: 6,
              ),
            ),
            if (running) ...[
              const Gap(8),
              Text(
                'You can close this sheet; the redeploy continues in the '
                'background.',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const Gap(14),
            Expanded(
              child: ListView.separated(
                itemCount: run.entries.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  color: scheme.outlineVariant.withValues(alpha: 0.35),
                ),
                itemBuilder: (context, index) => _StackRedeployTile(
                  entry: run.entries[index],
                  serverNames: run.serverNames,
                ),
              ),
            ),
            const Gap(12),
            if (running)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('bulk_redeploy_stop'),
                      onPressed: run.stopRequested
                          ? null
                          : controller.requestStop,
                      child: Text(
                        run.stopRequested
                            ? 'Stopping remaining…'
                            : 'Stop remaining',
                      ),
                    ),
                  ),
                  const Gap(12),
                  Expanded(
                    child: FilledButton.tonal(
                      key: const ValueKey('bulk_redeploy_hide'),
                      onPressed: close,
                      child: const Text('Hide'),
                    ),
                  ),
                ],
              )
            else if (failed > 0)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('bulk_redeploy_retry_failed'),
                      onPressed: controller.retryFailed,
                      icon: const Icon(Icons.refresh),
                      label: Text('Retry failed ($failed)'),
                    ),
                  ),
                  const Gap(12),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('bulk_redeploy_done'),
                      onPressed: finish,
                      child: const Text('Done'),
                    ),
                  ),
                ],
              )
            else
              FilledButton(
                key: const ValueKey('bulk_redeploy_done'),
                onPressed: finish,
                child: const Text('Done'),
              ),
          ],
        ),
      ),
    );
  }
}

class _StackRedeployTile extends StatelessWidget {
  const _StackRedeployTile({required this.entry, required this.serverNames});

  final StackRedeployEntry entry;
  final Map<String, String> serverNames;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final server = _resolveServerName(entry.stack, serverNames);
    final (leading, subtitle, subtitleColor) = switch (entry.status) {
      StackRedeployStatus.pending => (
        Icon(Icons.schedule_outlined, color: scheme.onSurfaceVariant),
        'Waiting…',
        scheme.onSurfaceVariant,
      ),
      StackRedeployStatus.deploying => (
        const SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        'Deploying…',
        scheme.primary,
      ),
      StackRedeployStatus.succeeded => (
        Icon(Icons.check_circle_outline, color: scheme.statusSuccess),
        'Redeploy succeeded',
        scheme.statusSuccess,
      ),
      StackRedeployStatus.started => (
        Icon(Icons.hourglass_top_outlined, color: scheme.primary),
        'Deploy started · still running',
        scheme.primary,
      ),
      StackRedeployStatus.failed => (
        Icon(Icons.error_outline, color: scheme.error),
        entry.error ?? 'Redeploy failed',
        scheme.error,
      ),
      StackRedeployStatus.skippedDeploying => (
        Icon(Icons.block_outlined, color: scheme.statusWarning),
        'Skipped · Already deploying',
        scheme.statusWarning,
      ),
      StackRedeployStatus.cancelled => (
        Icon(Icons.remove_circle_outline, color: scheme.onSurfaceVariant),
        'Cancelled',
        scheme.onSurfaceVariant,
      ),
    };

    return ListTile(
      key: ValueKey('bulk_redeploy_item_${entry.stack.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: SizedBox(width: 24, height: 24, child: Center(child: leading)),
      title: Text(
        entry.stack.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        server == null ? subtitle : '$server · $subtitle',
        style: textTheme.bodySmall?.copyWith(color: subtitleColor),
      ),
    );
  }
}

/// Compact status row shown above the stacks list while a bulk redeploy runs
/// (or has finished) so a hidden progress sheet can be reopened.
class StackBulkRedeployBanner extends ConsumerWidget {
  const StackBulkRedeployBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(stackBulkRedeployProvider);
    if (run == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final failed = run.count(StackRedeployStatus.failed);
    final tone = run.running
        ? scheme.primary
        : failed > 0
        ? scheme.error
        : scheme.statusSuccess;
    final activeEntry = run.activeEntry;
    final subtitle = run.running
        ? activeEntry != null
              ? '${run.completed} of ${run.total} · '
                    'Deploying ${activeEntry.stack.name}…'
              : '${run.completed} of ${run.total} completed'
        : run.summary;

    return Material(
      key: const ValueKey('stacks_bulk_redeploy_banner'),
      color: tone.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        side: BorderSide(color: tone.withValues(alpha: 0.25)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showStackBulkRedeploySheet(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (run.running)
                    const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(
                      failed > 0
                          ? Icons.error_outline
                          : Icons.check_circle_outline,
                      size: 18,
                      color: tone,
                    ),
                  const Gap(10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          run.running
                              ? 'Redeploying stacks'
                              : 'Bulk redeploy complete',
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (run.running)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        Icons.chevron_right,
                        color: scheme.onSurfaceVariant,
                      ),
                    )
                  else
                    IconButton(
                      key: const ValueKey('stacks_bulk_redeploy_dismiss'),
                      tooltip: 'Dismiss',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () =>
                          ref.read(stackBulkRedeployProvider.notifier).clear(),
                    ),
                ],
              ),
              if (run.running) ...[
                const Gap(8),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: run.completed == 0 ? null : run.progress,
                      minHeight: 4,
                    ),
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

String? _resolveServerName(
  StackListItem stack,
  Map<String, String> serverNames,
) {
  final name = serverNames[stack.info.serverId] ?? stack.info.serverName;
  final trimmed = name.trim();
  return trimmed.isEmpty ? null : trimmed;
}
