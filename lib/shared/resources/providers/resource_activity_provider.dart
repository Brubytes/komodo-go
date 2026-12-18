import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod/riverpod.dart';

/// Which family of resources an activity pulse concerns. Watchers only react
/// to the scopes they care about instead of refetching on every action.
enum ActivityScope {
  servers,
  stacks,
  deployments,
  builds,
  repos,
  procedures,
  actions,
  syncs,
  containers,
}

/// Versioned counters: [total] bumps on every pulse, [versions] per scope.
@immutable
class ResourceActivity {
  const ResourceActivity({this.total = 0, this.versions = const {}});

  final int total;
  final Map<ActivityScope, int> versions;

  int versionOf(ActivityScope scope) => versions[scope] ?? 0;

  ResourceActivity bump(Set<ActivityScope> scopes) {
    final next = {...versions};
    for (final scope in scopes) {
      next[scope] = (next[scope] ?? 0) + 1;
    }
    return ResourceActivity(total: total + 1, versions: next);
  }
}

/// A lightweight signal that resource data may have changed on Komodo.
///
/// Execute RPCs can return before derived list/detail state has settled. The
/// immediate pulse refreshes promptly, the follow-ups reconcile async state
/// transitions. Pulses carry the affected [ActivityScope]s; `null` means all.
final resourceActivityProvider =
    NotifierProvider<ResourceActivityNotifier, ResourceActivity>(
      ResourceActivityNotifier.new,
    );

/// Counter for one scope; only changes when that scope is pulsed.
final Provider<int> Function(ActivityScope) resourceScopeActivityProvider =
    Provider.family<int, ActivityScope>(
      (ref, scope) => ref.watch(
        resourceActivityProvider.select(
          (activity) => activity.versionOf(scope),
        ),
      ),
    ).call;

/// Counter that changes on every pulse (activity feeds).
final Provider<int> resourceAnyActivityProvider = Provider<int>(
  (ref) => ref.watch(
    resourceActivityProvider.select((activity) => activity.total),
  ),
);

/// Wires a provider to activity pulses as a *refresh*, not a *reload*.
///
/// `ref.watch(activityProvider)` inside `build` makes every pulse a dependency
/// change, which Riverpod treats as a reload: the state becomes
/// `AsyncLoading(previous)` and a plain `.when` flips to a spinner although
/// data exists. `ref.listen` + `invalidateSelf` instead yields
/// `AsyncData(previous)` with `isLoading` (a refresh), so UIs keep their
/// content. Call these from `build`.
extension ResourceActivityRefresh on Ref {
  /// Refreshes this provider whenever [scope] is pulsed.
  void refreshOnActivity(ActivityScope scope) {
    listen<int>(
      resourceScopeActivityProvider(scope),
      (_, _) => invalidateSelf(),
    );
  }

  /// Refreshes this provider on every pulse of any scope.
  void refreshOnAnyActivity() {
    listen<int>(resourceAnyActivityProvider, (_, _) => invalidateSelf());
  }
}

class ResourceActivityNotifier extends Notifier<ResourceActivity> {
  /// Delays of the follow-up pulses after the immediate one. Docker stop can
  /// take a few seconds of graceful shutdown, so the last pulse lands later.
  @visibleForTesting
  static const followUps = [Duration(seconds: 2), Duration(seconds: 8)];

  final List<_ScheduledPulse> _scheduled = <_ScheduledPulse>[];

  @override
  ResourceActivity build() {
    ref.onDispose(() {
      for (final entry in _scheduled) {
        entry.timer.cancel();
      }
      _scheduled.clear();
    });
    return const ResourceActivity();
  }

  void markChanged({Set<ActivityScope>? scopes}) {
    final affected = scopes ?? ActivityScope.values.toSet();
    state = state.bump(affected);
    for (final delay in followUps) {
      _schedulePulse(delay, affected);
    }
  }

  void _schedulePulse(Duration delay, Set<ActivityScope> scopes) {
    // Coalesce overlapping follow-up timers for the same delay so rapid or
    // batch actions don't trigger redundant refetch waves.
    for (var i = _scheduled.length - 1; i >= 0; i--) {
      final existing = _scheduled[i];
      if (existing.delay != delay) continue;
      existing.scopes.removeAll(scopes);
      if (existing.scopes.isEmpty) {
        existing.timer.cancel();
        _scheduled.removeAt(i);
      }
    }

    final pendingScopes = Set<ActivityScope>.of(scopes);
    late final _ScheduledPulse entry;
    final timer = Timer(delay, () {
      _scheduled.remove(entry);
      if (pendingScopes.isNotEmpty) {
        state = state.bump(pendingScopes);
      }
    });
    entry = _ScheduledPulse(delay: delay, scopes: pendingScopes, timer: timer);
    _scheduled.add(entry);
  }
}

class _ScheduledPulse {
  _ScheduledPulse({
    required this.delay,
    required this.scopes,
    required this.timer,
  });

  final Duration delay;
  final Set<ActivityScope> scopes;
  final Timer timer;
}
