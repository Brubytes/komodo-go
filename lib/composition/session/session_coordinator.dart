import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/demo/demo_bootstrap.dart';
import 'package:komodo_go/core/demo/demo_config.dart';
import 'package:komodo_go/core/network/app_lifecycle_provider.dart';
import 'package:komodo_go/core/platform/user_certificates.dart';
import 'package:komodo_go/core/providers/connections_provider.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/router/auto_refresh_state.dart';
import 'package:komodo_go/core/utils/debug_log.dart';
import 'package:komodo_go/features/containers/presentation/providers/containers_filters_provider.dart';
import 'package:komodo_go/features/notifications/presentation/providers/alerts_provider.dart';
import 'package:komodo_go/features/notifications/presentation/providers/notification_filters_provider.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stack_bulk_redeploy_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_view_prefs_provider.dart';
import 'package:komodo_go/shared/resources/providers/resources_target_provider.dart';

/// App-wide reactions to a changed connection or app lifecycle that span
/// several features. Watched once from `KomodoApp`.
final sessionCoordinatorProvider = Provider<void>((ref) {
  String? lastConnectionId;
  DateTime? leftAt;

  ref
    ..listen(
      activeConnectionProvider.select((active) => active?.connectionId),
      (_, id) {
        if (id == null) return;
        // Filters name servers and states of one Komodo instance; on another
        // one they would hide everything. Sort orders carry over fine.
        if (lastConnectionId != null && lastConnectionId != id) {
          ref
            ..invalidate(resourceProblemsOnlyProvider)
            ..invalidate(resourceStateFilterProvider)
            ..invalidate(resourceServerFilterProvider)
            ..invalidate(resourcesTargetProvider)
            ..invalidate(containersServerFilterProvider)
            ..invalidate(alertFiltersProvider)
            ..invalidate(updateFiltersProvider);
        }
        lastConnectionId = id;
      },
      fireImmediately: true,
    )
    // A bulk redeploy and its results belong to the instance it started on.
    ..listen(
      activeConnectionProvider.select(
        (active) => (active?.connectionId, active?.credentials.baseUrl),
      ),
      (_, _) {
        if (ref.read(stackBulkRedeployProvider.exists)) {
          ref.read(stackBulkRedeployProvider.notifier).reset();
        }
      },
    )
    ..listen<AppLifecycleState>(appLifecycleProvider, (_, lifecycle) {
      if (lifecycle != AppLifecycleState.resumed) {
        leftAt ??= DateTime.now();
        return;
      }
      final away = DateTime.now().difference(leftAt ?? DateTime.now());
      leftAt = null;
      // The user may come back from installing their CA.
      unawaited(UserCertificates.instance.load());
      final active = ref.read(activeConnectionProvider);
      if (active == null) return;
      if (active.connectionId == demoConnectionId) unawaited(_reviveDemo(ref));
      // The navigation badge counts alerts on every tab, so it cannot rely on
      // the tabs that refresh themselves.
      if (away >= AutoRefreshState.staleAfter &&
          ref.read(alertsProvider.exists)) {
        unawaited(ref.read(alertsProvider.notifier).pollRefresh());
      }
    });
});

/// The system may close the demo's local server while the app is suspended.
Future<void> _reviveDemo(Ref ref) async {
  try {
    final addressChanged = await DemoBootstrap.ensureRunning();
    if (addressChanged && ref.mounted) {
      await ref.read(connectionsProvider.notifier).reload();
    }
  } on Object catch (e) {
    debugLog('Could not restart the demo server', name: 'Demo', error: e);
  }
}
