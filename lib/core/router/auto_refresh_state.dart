import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/router/polling_route_aware_state.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';

/// Keeps a shell tab current without user action.
///
/// While the tab is visible and the app is in the foreground, [autoRefresh]
/// runs once a minute (less often on mobile data). Coming back after at least
/// [staleAfter] refreshes right away; a short look elsewhere does not.
abstract class AutoRefreshState<T extends ConsumerStatefulWidget>
    extends PollingRouteAwareState<T> {
  static const refreshInterval = Duration(minutes: 1);
  static const staleAfter = Duration(seconds: 30);

  /// Overridable clock for tests.
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  Timer? _refreshTimer;
  DateTime? _hiddenSince;

  /// Index of the shell tab this page is the root of.
  int get shellTabIndex;

  /// Refreshes the page. Must keep the shown data and show no loading state.
  Future<void> autoRefresh();

  @override
  void initState() {
    super.initState();
    ref.listenManual<int>(
      mainShellIndexProvider,
      (_, _) => _syncAutoRefresh(),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  void onVisibilityChanged() {
    super.onVisibilityChanged();
    if (mounted) _syncAutoRefresh();
  }

  void _syncAutoRefresh() {
    final active = shouldPoll(
      isActiveTab: ref.read(mainShellIndexProvider) == shellTabIndex,
    );
    if (!active) {
      _refreshTimer?.cancel();
      _refreshTimer = null;
      _hiddenSince ??= now();
      return;
    }
    if (_refreshTimer != null) return;
    _refreshTimer = Timer.periodic(refreshInterval, (_) {
      if (shouldRunPollTick()) unawaited(autoRefresh());
    });
    final hiddenSince = _hiddenSince;
    _hiddenSince = null;
    if (hiddenSince != null && now().difference(hiddenSince) >= staleAfter) {
      // Route callbacks can arrive while the navigator builds.
      scheduleMicrotask(() {
        if (mounted) unawaited(autoRefresh());
      });
    }
  }
}
