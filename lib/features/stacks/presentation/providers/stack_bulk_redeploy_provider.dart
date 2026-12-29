import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/review/app_review_policy.dart';
import 'package:komodo_go/core/review/app_review_provider.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/data/repositories/stack_repository.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_activity_provider.dart';
import 'package:riverpod/riverpod.dart';

enum StackRedeployStatus {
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

@immutable
class StackRedeployEntry {
  const StackRedeployEntry({
    required this.stack,
    this.status = StackRedeployStatus.pending,
    this.error,
  });

  final StackListItem stack;
  final StackRedeployStatus status;
  final String? error;

  bool get isDone => switch (status) {
    StackRedeployStatus.pending || StackRedeployStatus.deploying => false,
    StackRedeployStatus.succeeded ||
    StackRedeployStatus.started ||
    StackRedeployStatus.failed ||
    StackRedeployStatus.skippedDeploying ||
    StackRedeployStatus.cancelled => true,
  };

  StackRedeployEntry withStatus(StackRedeployStatus status, {String? error}) =>
      StackRedeployEntry(stack: stack, status: status, error: error);
}

/// Progress of a bulk stack redeploy. Lives outside the progress sheet so the
/// sheet can be hidden while the deploys keep running.
@immutable
class StackBulkRedeployState {
  const StackBulkRedeployState({
    required this.entries,
    required this.serverNames,
    this.running = false,
    this.stopRequested = false,
  });

  final List<StackRedeployEntry> entries;
  final Map<String, String> serverNames;
  final bool running;
  final bool stopRequested;

  int get total => entries.length;
  int get completed => entries.where((e) => e.isDone).length;
  int count(StackRedeployStatus status) =>
      entries.where((e) => e.status == status).length;
  StackRedeployEntry? get activeEntry => entries
      .where((e) => e.status == StackRedeployStatus.deploying)
      .firstOrNull;
  double get progress => total == 0 ? 1 : completed / total;

  /// Short result summary, e.g. "3 succeeded · 1 failed".
  String get summary {
    final succeeded = count(StackRedeployStatus.succeeded);
    final started = count(StackRedeployStatus.started);
    final failed = count(StackRedeployStatus.failed);
    final skipped = count(StackRedeployStatus.skippedDeploying);
    final cancelled = count(StackRedeployStatus.cancelled);
    return <String>[
      if (succeeded > 0 ||
          (started == 0 && failed == 0 && skipped == 0 && cancelled == 0))
        '$succeeded succeeded',
      if (started > 0) '$started still running',
      if (failed > 0) '$failed failed',
      if (skipped > 0) '$skipped skipped',
      if (cancelled > 0) '$cancelled cancelled',
    ].join(' · ');
  }

  StackBulkRedeployState copyWith({
    List<StackRedeployEntry>? entries,
    bool? running,
    bool? stopRequested,
  }) => StackBulkRedeployState(
    entries: entries ?? this.entries,
    serverNames: serverNames,
    running: running ?? this.running,
    stopRequested: stopRequested ?? this.stopRequested,
  );
}

typedef _Instance = ({String id, String baseUrl});

/// The current (or last finished) bulk redeploy, `null` when there is none.
final stackBulkRedeployProvider =
    NotifierProvider<StackBulkRedeployController, StackBulkRedeployState?>(
      StackBulkRedeployController.new,
    );

///
/// A run belongs to the Komodo instance it was started on: stack ids mean
/// nothing (or something else) on another one. Once the active connection
/// changes, waiting stacks are never deployed and nothing can be retried.
class StackBulkRedeployController extends Notifier<StackBulkRedeployState?> {
  /// Instance the current run was started on.
  _Instance? _instance;

  /// Identifies the current run; [reset] outdates it.
  var _runId = 0;

  @override
  StackBulkRedeployState? build() => null;

  _Instance? get _activeInstance {
    final active = ref.read(activeConnectionProvider);
    return active == null
        ? null
        : (id: active.connectionId, baseUrl: active.credentials.baseUrl);
  }

  bool get isRunning => state?.running ?? false;

  /// Starts redeploying [stacks] one after another. Returns false (and does
  /// nothing) while another bulk redeploy is still running.
  bool start(
    List<StackListItem> stacks, {
    required Map<String, String> serverNames,
  }) {
    if (isRunning || stacks.isEmpty) return false;
    _instance = _activeInstance;
    state = StackBulkRedeployState(
      serverNames: serverNames,
      entries: [
        for (final stack in stacks)
          StackRedeployEntry(
            stack: stack,
            status: stack.info.state == StackState.deploying
                ? StackRedeployStatus.skippedDeploying
                : StackRedeployStatus.pending,
          ),
      ],
    );
    unawaited(_run());
    return true;
  }

  /// Redeploys the stacks that failed in the last run again.
  void retryFailed() {
    final current = state;
    if (current == null || current.running) return;
    if (current.count(StackRedeployStatus.failed) == 0) return;
    if (_activeInstance != _instance) {
      reset();
      return;
    }
    state = current.copyWith(
      entries: [
        for (final entry in current.entries)
          if (entry.status == StackRedeployStatus.failed)
            entry.withStatus(StackRedeployStatus.pending)
          else
            entry,
      ],
    );
    unawaited(_run());
  }

  /// Lets the current deploy finish and cancels the ones still waiting.
  void requestStop() {
    final current = state;
    if (current == null || !current.running) return;
    state = current.copyWith(stopRequested: true);
  }

  /// Forgets a finished run. Ignored while it is still running.
  void clear() {
    if (isRunning) return;
    state = null;
  }

  /// Drops the run with its results, also while it is running. A deploy
  /// Komodo already accepted continues there; waiting stacks are not deployed.
  void reset() {
    _runId++;
    _instance = null;
    if (state != null) state = null;
  }

  void _setEntry(StackRedeployEntry entry) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(
      entries: [
        for (final e in current.entries)
          if (e.stack.id == entry.stack.id) entry else e,
      ],
    );
  }

  Future<void> _run() async {
    final runId = ++_runId;
    // False once this run was reset or the active connection changed.
    bool isCurrent() {
      if (!ref.mounted || runId != _runId) return false;
      if (_activeInstance == _instance) return true;
      reset();
      return false;
    }

    final repository = ref.read(stackRepositoryProvider);
    if (repository == null) {
      final current = state!;
      state = current.copyWith(
        running: false,
        entries: [
          for (final entry in current.entries)
            if (entry.status == StackRedeployStatus.pending)
              entry.withStatus(
                StackRedeployStatus.failed,
                error: 'No active Komodo connection.',
              )
            else
              entry,
        ],
      );
      return;
    }

    state = state!.copyWith(running: true, stopRequested: false);

    // Best-effort live refresh before deploying so we never trigger a
    // duplicate deployment for a stack that just transitioned to deploying.
    final liveStates = await _fetchLiveStates(repository);
    if (!isCurrent()) return;

    var attempted = 0;
    var succeededThisRun = 0;
    var failedThisRun = 0;

    final pendingIds = [
      for (final entry in state!.entries)
        if (entry.status == StackRedeployStatus.pending) entry.stack.id,
    ];

    for (final id in pendingIds) {
      final current = state!;
      final entry = current.entries.firstWhere((e) => e.stack.id == id);
      if (entry.status != StackRedeployStatus.pending) continue;

      if (current.stopRequested) {
        state = current.copyWith(
          entries: [
            for (final e in current.entries)
              if (e.status == StackRedeployStatus.pending)
                e.withStatus(StackRedeployStatus.cancelled)
              else
                e,
          ],
        );
        break;
      }

      final liveState = liveStates[id] ?? _cachedState(id);
      if (liveState == StackState.deploying) {
        _setEntry(entry.withStatus(StackRedeployStatus.skippedDeploying));
        continue;
      }

      attempted++;
      _setEntry(entry.withStatus(StackRedeployStatus.deploying));

      // New credentials for the same instance close the previous client.
      final result = await (ref.read(stackRepositoryProvider) ?? repository)
          .deployStackAndWait(id);
      if (!isCurrent()) return;

      _setEntry(
        result.fold(
          (failure) {
            failedThisRun++;
            return entry.withStatus(
              StackRedeployStatus.failed,
              error: failure.displayMessage,
            );
          },
          (outcome) {
            if (outcome == UpdateOutcome.completed) {
              succeededThisRun++;
              return entry.withStatus(StackRedeployStatus.succeeded);
            }
            return entry.withStatus(StackRedeployStatus.started);
          },
        ),
      );
    }

    state = state!.copyWith(running: false, stopRequested: false);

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
}
