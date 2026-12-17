import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/review/app_review_policy.dart';
import 'package:komodo_go/core/review/app_review_provider.dart';
import 'package:komodo_go/core/theme/status_colors.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/data/repositories/stack_repository.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_activity_provider.dart';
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
                    borderRadius: BorderRadius.circular(12),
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

/// Opens a modal progress sheet that redeploys each selected stack via the
/// standard `StackRepository.deployStack` workflow and reports progress,
/// successes, skips, and failures individually.
Future<void> showStackBulkRedeploySheet(
  BuildContext context, {
  required List<StackListItem> stacks,
  required Map<String, String> serverNames,
  VoidCallback? onCompleted,
}) async {
  if (stacks.isEmpty) return;
  await showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (_) => _StackBulkRedeploySheet(
      stacks: stacks,
      serverNames: serverNames,
      onCompleted: onCompleted,
    ),
  );
}

enum _StackRedeployStatus {
  pending,
  deploying,
  succeeded,

  /// Komodo accepted the deploy but it was still running when we stopped
  /// waiting for it; its final result is not known here.
  started,
  failed,
  skippedDeploying,
  cancelled,
}

class _StackRedeployEntry {
  _StackRedeployEntry({
    required this.stack,
    this.status = _StackRedeployStatus.pending,
  });

  final StackListItem stack;
  _StackRedeployStatus status;
  String? error;

  bool get isDone => switch (status) {
    _StackRedeployStatus.pending || _StackRedeployStatus.deploying => false,
    _StackRedeployStatus.succeeded ||
    _StackRedeployStatus.started ||
    _StackRedeployStatus.failed ||
    _StackRedeployStatus.skippedDeploying ||
    _StackRedeployStatus.cancelled => true,
  };
}

class _StackBulkRedeploySheet extends ConsumerStatefulWidget {
  const _StackBulkRedeploySheet({
    required this.stacks,
    required this.serverNames,
    this.onCompleted,
  });

  final List<StackListItem> stacks;
  final Map<String, String> serverNames;
  final VoidCallback? onCompleted;

  @override
  ConsumerState<_StackBulkRedeploySheet> createState() =>
      _StackBulkRedeploySheetState();
}

class _StackBulkRedeploySheetState
    extends ConsumerState<_StackBulkRedeploySheet> {
  late final List<_StackRedeployEntry> _entries;
  var _running = true;
  var _stopRequested = false;

  @override
  void initState() {
    super.initState();
    _entries = [
      for (final stack in widget.stacks)
        _StackRedeployEntry(
          stack: stack,
          status: stack.info.state == StackState.deploying
              ? _StackRedeployStatus.skippedDeploying
              : _StackRedeployStatus.pending,
        ),
    ];
    unawaited(_runEntries());
  }

  Future<void> _runEntries({bool retryFailedOnly = false}) async {
    final repository = ref.read(stackRepositoryProvider);
    if (repository == null) {
      if (!mounted) return;
      setState(() {
        for (final entry in _entries) {
          if (entry.status == _StackRedeployStatus.pending ||
              (retryFailedOnly &&
                  entry.status == _StackRedeployStatus.failed)) {
            entry
              ..status = _StackRedeployStatus.failed
              ..error = 'No active Komodo connection.';
          }
        }
        _running = false;
      });
      return;
    }

    setState(() {
      _running = true;
      _stopRequested = false;
      if (retryFailedOnly) {
        for (final entry in _entries) {
          if (entry.status == _StackRedeployStatus.failed) {
            entry
              ..status = _StackRedeployStatus.pending
              ..error = null;
          }
        }
      }
    });

    // Best-effort live refresh before deploying so we never trigger a
    // duplicate deployment for a stack that just transitioned to deploying.
    final liveStates = await _fetchLiveStates(repository);
    if (!mounted) return;

    var attempted = 0;
    var succeededThisRun = 0;
    var failedThisRun = 0;

    for (final entry in _entries) {
      if (entry.status != _StackRedeployStatus.pending) continue;

      if (_stopRequested) {
        setState(() {
          for (final remaining in _entries) {
            if (remaining.status == _StackRedeployStatus.pending) {
              remaining.status = _StackRedeployStatus.cancelled;
            }
          }
        });
        break;
      }

      final currentState =
          liveStates[entry.stack.id] ?? _cachedState(entry.stack.id);
      if (currentState == StackState.deploying) {
        setState(() {
          entry.status = _StackRedeployStatus.skippedDeploying;
        });
        continue;
      }

      attempted++;
      setState(() {
        entry
          ..status = _StackRedeployStatus.deploying
          ..error = null;
      });

      final result = await repository.deployStackAndWait(entry.stack.id);
      if (!mounted) return;

      setState(() {
        result.fold(
          (failure) {
            failedThisRun++;
            entry
              ..status = _StackRedeployStatus.failed
              ..error = failure.displayMessage;
          },
          (outcome) {
            if (outcome == UpdateOutcome.completed) {
              succeededThisRun++;
              entry.status = _StackRedeployStatus.succeeded;
            } else {
              entry.status = _StackRedeployStatus.started;
            }
          },
        );
      });
    }

    if (!mounted) return;
    setState(() => _running = false);

    if (attempted > 0) {
      ref.invalidate(stacksProvider);
      ref
          .read(resourceActivityProvider.notifier)
          .markChanged(
            scopes: {ActivityScope.stacks, ActivityScope.containers},
          );
      final review = ref.read(appReviewServiceProvider);
      if (failedThisRun > 0) {
        review.recordSessionError();
      } else if (succeededThisRun > 0) {
        unawaited(
          review.recordPositiveAction(
            trigger: ReviewPromptTrigger.autoUpdateDeploy,
          ),
        );
      }
    }
    widget.onCompleted?.call();
  }

  Future<Map<String, StackState>> _fetchLiveStates(
    StackRepository repository,
  ) async {
    final result = await repository.listStacks();
    return result.fold(
      (_) => const <String, StackState>{},
      (items) => {for (final item in items) item.id: item.info.state},
    );
  }

  StackState? _cachedState(String stackId) {
    final cached = ref.read(stacksProvider).value;
    if (cached == null) return null;
    for (final item in cached) {
      if (item.id == stackId) return item.info.state;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final total = _entries.length;
    final completed = _entries.where((e) => e.isDone).length;
    final succeeded = _entries
        .where((e) => e.status == _StackRedeployStatus.succeeded)
        .length;
    final started = _entries
        .where((e) => e.status == _StackRedeployStatus.started)
        .length;
    final failed = _entries
        .where((e) => e.status == _StackRedeployStatus.failed)
        .length;
    final skipped = _entries
        .where((e) => e.status == _StackRedeployStatus.skippedDeploying)
        .length;
    final cancelled = _entries
        .where((e) => e.status == _StackRedeployStatus.cancelled)
        .length;
    final activeEntry = _entries
        .where((e) => e.status == _StackRedeployStatus.deploying)
        .firstOrNull;
    final progress = total == 0 ? 1.0 : completed / total;

    final summaryParts = <String>[
      if (succeeded > 0 ||
          (started == 0 && failed == 0 && skipped == 0 && cancelled == 0))
        '$succeeded succeeded',
      if (started > 0) '$started still running',
      if (failed > 0) '$failed failed',
      if (skipped > 0) '$skipped skipped',
      if (cancelled > 0) '$cancelled cancelled',
    ];

    return PopScope(
      canPop: !_running,
      child: FractionallySizedBox(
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
                      _running
                          ? 'Redeploying stacks'
                          : 'Bulk redeploy complete',
                      style: textTheme.headlineSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _running ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Gap(8),
              Text(
                _running
                    ? activeEntry != null
                          ? '$completed of $total completed · '
                                'Deploying ${activeEntry.stack.name}…'
                          : '$completed of $total completed'
                    : summaryParts.join(' · '),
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
                  value: _running && completed == 0 ? null : progress,
                  minHeight: 6,
                ),
              ),
              const Gap(14),
              Expanded(
                child: ListView.separated(
                  itemCount: _entries.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                  itemBuilder: (context, index) {
                    final entry = _entries[index];
                    final server = _resolveServerName(
                      entry.stack,
                      widget.serverNames,
                    );
                    final (
                      leading,
                      subtitle,
                      subtitleColor,
                    ) = switch (entry.status) {
                      _StackRedeployStatus.pending => (
                        Icon(
                          Icons.schedule_outlined,
                          color: scheme.onSurfaceVariant,
                        ),
                        'Waiting…',
                        scheme.onSurfaceVariant,
                      ),
                      _StackRedeployStatus.deploying => (
                        const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        'Deploying…',
                        scheme.primary,
                      ),
                      _StackRedeployStatus.succeeded => (
                        Icon(
                          Icons.check_circle_outline,
                          color: scheme.statusSuccess,
                        ),
                        'Redeploy succeeded',
                        scheme.statusSuccess,
                      ),
                      _StackRedeployStatus.started => (
                        Icon(
                          Icons.hourglass_top_outlined,
                          color: scheme.primary,
                        ),
                        'Deploy started · still running',
                        scheme.primary,
                      ),
                      _StackRedeployStatus.failed => (
                        Icon(Icons.error_outline, color: scheme.error),
                        entry.error ?? 'Redeploy failed',
                        scheme.error,
                      ),
                      _StackRedeployStatus.skippedDeploying => (
                        Icon(
                          Icons.block_outlined,
                          color: scheme.statusWarning,
                        ),
                        'Skipped · Already deploying',
                        scheme.statusWarning,
                      ),
                      _StackRedeployStatus.cancelled => (
                        Icon(
                          Icons.remove_circle_outline,
                          color: scheme.onSurfaceVariant,
                        ),
                        'Cancelled',
                        scheme.onSurfaceVariant,
                      ),
                    };

                    return ListTile(
                      key: ValueKey('bulk_redeploy_item_${entry.stack.id}'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      leading: SizedBox(
                        width: 24,
                        height: 24,
                        child: Center(child: leading),
                      ),
                      title: Text(
                        entry.stack.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        server == null ? subtitle : '$server · $subtitle',
                        style: textTheme.bodySmall?.copyWith(
                          color: subtitleColor,
                        ),
                      ),
                    );
                  },
                ),
              ),
              const Gap(12),
              if (_running)
                OutlinedButton(
                  key: const ValueKey('bulk_redeploy_stop'),
                  onPressed: _stopRequested
                      ? null
                      : () => setState(() => _stopRequested = true),
                  child: Text(
                    _stopRequested ? 'Stopping remaining…' : 'Stop remaining',
                  ),
                )
              else if (failed > 0)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('bulk_redeploy_retry_failed'),
                        onPressed: () => _runEntries(retryFailedOnly: true),
                        icon: const Icon(Icons.refresh),
                        label: Text('Retry failed ($failed)'),
                      ),
                    ),
                    const Gap(12),
                    Expanded(
                      child: FilledButton(
                        key: const ValueKey('bulk_redeploy_done'),
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Done'),
                      ),
                    ),
                  ],
                )
              else
                FilledButton(
                  key: const ValueKey('bulk_redeploy_done'),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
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
