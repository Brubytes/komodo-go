import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/home/dismissed_updates_provider.dart';
import 'package:komodo_go/core/demo/demo_config.dart';
import 'package:komodo_go/core/network/app_lifecycle_provider.dart';
import 'package:komodo_go/core/platform/home_widgets.dart';
import 'package:komodo_go/core/providers/connections_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/utils/debug_log.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_filters_provider.dart';

/// Keeps the Home Screen widgets in step with the app and opens what is
/// tapped on them. Watched once from `KomodoApp`.
final homeWidgetsCoordinatorProvider = Provider<void>((ref) {
  final widgets = ref.watch(homeWidgetsProvider);
  if (!widgets.supported) return;
  final coordinator = _HomeWidgetsCoordinator(ref, widgets);
  ref
    ..listen(
      connectionsProvider,
      (_, _) => unawaited(coordinator.sync()),
      fireImmediately: true,
    )
    ..listen(
      dismissedUpdatesProvider,
      (_, _) => unawaited(coordinator.sync()),
    )
    // What was just changed in the app should be on the Home Screen, too.
    ..listen(appLifecycleProvider, (_, lifecycle) {
      if (lifecycle == AppLifecycleState.paused) unawaited(widgets.reload());
    })
    ..listen(authProvider, (_, _) => coordinator.openPending());
  widgets.listen(() => unawaited(coordinator.takeLink()));
  unawaited(coordinator.takeLink());
});

class _HomeWidgetsCoordinator {
  _HomeWidgetsCoordinator(this._ref, this._widgets);

  final Ref _ref;
  final HomeWidgets _widgets;

  HomeWidgetLink? _pending;

  /// One sync at a time; changes in between lead to exactly one more.
  Future<void>? _running;
  var _again = false;

  Future<void> sync() async {
    if (_running != null) {
      _again = true;
      return;
    }
    do {
      _again = false;
      _running = _sync();
      try {
        await _running;
      } on Object catch (e) {
        debugLog('Sync failed', name: 'Widgets', error: e);
      }
      _running = null;
    } while (_again && _ref.mounted);
  }

  Future<void> _sync() async {
    final state = _ref.read(connectionsProvider).value;
    if (state == null) return;
    final store = await _ref.read(connectionsStoreProvider.future);
    final dismissed = await _ref.read(dismissedUpdatesProvider.future);

    // After a logout on purpose the widgets must not keep the credentials.
    final loggedOut = state.activeConnectionId == null && store.isLoggedOut;
    final connections = <HomeWidgetConnection>[];
    for (final profile in state.connections) {
      if (loggedOut) break;
      final isDemo = isDemoConnection(profile);
      // Only offered while it is in use.
      if (isDemo && profile.id != state.activeConnectionId) continue;
      final credentials = isDemo
          ? null
          : await store.getCredentials(profile.id);
      if (!isDemo && credentials == null) continue;
      connections.add(
        HomeWidgetConnection(
          id: profile.id,
          name: isDemo ? 'Demo' : profile.name,
          isDemo: isDemo,
          baseUrl: credentials?.baseUrl,
          headers: {
            ...?credentials?.additionalHeaders(),
            if (credentials != null) ...{
              'X-Api-Key': credentials.apiKey,
              'X-Api-Secret': credentials.apiSecret,
            },
          },
        ),
      );
    }
    if (!_ref.mounted) return;
    await _widgets.sync(
      connections: connections,
      activeId: state.activeConnectionId,
      dismissedUpdateIds: dismissed,
    );
  }

  Future<void> takeLink() async {
    final link = await _widgets.takeLink();
    if (link == null || !_ref.mounted) return;
    _pending = link;
    openPending();
  }

  void openPending() {
    final link = _pending;
    final async = _ref.read(authProvider);
    final auth = async.value;
    if (link == null || async.isLoading || auth == null || auth.isLoading) {
      return;
    }
    if (auth is! AuthStateAuthenticated) {
      // The login page explains the problem; don't jump away later.
      _pending = null;
      return;
    }
    final known = _ref.read(connectionsProvider).value?.connections ?? const [];
    final id = link.connectionId;
    if (id != null &&
        id != auth.connection.id &&
        known.any((c) => c.id == id)) {
      // Once per link: if it fails, the login page takes over.
      _pending = HomeWidgetLink(route: link.route);
      unawaited(_ref.read(authProvider.notifier).selectConnection(id));
      return;
    }
    _pending = null;
    // After the router has moved from the splash to the shell.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (_ref.mounted) _go(link.route);
      })
      ..ensureVisualUpdate();
  }

  void _go(String route) {
    final uri = Uri.parse(route);
    if (uri.path == AppRoutes.stacks && uri.queryParameters['updates'] == '1') {
      // Held until the list watches it.
      final filter = _ref.listen(stacksPendingUpdateFilterProvider, (_, _) {});
      _ref.read(stacksPendingUpdateFilterProvider.notifier).enabled = true;
      Timer(const Duration(seconds: 2), filter.close);
      _ref.read(appRouterProvider).go(AppRoutes.stacks);
      return;
    }
    _ref.read(appRouterProvider).go(route);
  }
}
