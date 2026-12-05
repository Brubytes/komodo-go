import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/home/home_attention_provider.dart';
import 'package:komodo_go/core/demo/demo_config.dart';
import 'package:komodo_go/core/network/app_lifecycle_provider.dart';
import 'package:komodo_go/core/review/app_review_provider.dart';
import 'package:komodo_go/core/review/app_review_service.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_provider.dart';
import 'package:komodo_go/features/procedures/presentation/providers/procedures_provider.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/syncs/presentation/providers/syncs_provider.dart';

/// Bridges cross-feature app signals (auth/demo state, lifecycle, active tab,
/// and dashboard health) into [AppReviewService].
///
/// Watched once from `MainShell` so listeners stay alive for the authenticated
/// session without triggering extra API fetches.
final appReviewCoordinatorProvider = Provider<void>((ref) {
  final service = ref.watch(appReviewServiceProvider);
  DateTime? backgroundedAt;

  void syncAuth(AsyncValue<AuthState> authAsync) {
    final authState = authAsync.value;
    if (authAsync.hasError || authState is AuthStateError) {
      service
        ..setRealConnection(isReal: false)
        ..recordSessionError();
      return;
    }
    final connection = authState?.connection;
    final isReal =
        (authState?.isAuthenticated ?? false) &&
        connection != null &&
        !isDemoConnection(connection);
    service.setRealConnection(isReal: isReal);
  }

  void syncAttention(AsyncValue<HomeAttentionSnapshot> attentionAsync) {
    if (attentionAsync.hasError) {
      service
        ..updateAttentionState(loaded: false, hasCritical: true, isClear: false)
        ..recordSessionError();
      return;
    }

    final snapshot = attentionAsync.value;
    if (snapshot == null || attentionAsync.isLoading) {
      service.updateAttentionState(
        loaded: false,
        hasCritical: true,
        isClear: false,
      );
      return;
    }

    final servers = ref.read(serversProvider);
    final stacks = ref.read(stacksProvider);
    final deployments = ref.read(deploymentsProvider);
    final builds = ref.read(buildsProvider);
    final repos = ref.read(reposProvider);
    final procedures = ref.read(proceduresProvider);
    final actions = ref.read(actionsProvider);
    final syncs = ref.read(syncsProvider);

    final coreSources = <AsyncValue<List<dynamic>>>[
      servers,
      stacks,
      deployments,
      builds,
      repos,
      procedures,
      actions,
      syncs,
    ];
    final hasCoreError = coreSources.any((source) => source.hasError);
    if (hasCoreError) {
      service
        ..updateAttentionState(loaded: false, hasCritical: true, isClear: false)
        ..recordSessionError();
      return;
    }

    final hasPrimaryData = servers.hasValue;
    final hasAnyResource = coreSources.any(
      (source) => source.value?.isNotEmpty ?? false,
    );
    final hasCritical = snapshot.items.any((item) => item.isCritical);
    final isClear = hasPrimaryData && hasAnyResource && snapshot.isClear;

    service.updateAttentionState(
      loaded: hasPrimaryData,
      hasCritical: hasCritical,
      isClear: isClear,
    );
    if (isClear) {
      service.onDashboardAllClear();
    }
  }

  void syncLifecycle(AppLifecycleState lifecycle) {
    final isResumed = lifecycle == AppLifecycleState.resumed;
    if (!isResumed) {
      backgroundedAt ??= DateTime.now();
      service.setForeground(isForeground: false);
      return;
    }

    final pausedAt = backgroundedAt;
    backgroundedAt = null;
    service.setForeground(isForeground: true);
    if (pausedAt != null &&
        DateTime.now().difference(pausedAt) >=
            service.policy.sessionResumeThreshold) {
      service.startNewSession();
    }
  }

  // Initial sync from current provider values.
  syncAuth(ref.read(authProvider));
  service.setActiveTabIndex(ref.read(mainShellIndexProvider));
  syncLifecycle(ref.read(appLifecycleProvider));
  syncAttention(ref.read(homeAttentionProvider));

  ref
    ..listen<AsyncValue<AuthState>>(authProvider, (_, next) => syncAuth(next))
    ..listen<AppLifecycleState>(
      appLifecycleProvider,
      (_, next) => syncLifecycle(next),
    )
    ..listen<int>(mainShellIndexProvider, (_, next) {
      service.setActiveTabIndex(next);
      if (next == AppReviewService.homeTabIndex) {
        service.onDashboardAllClear();
      }
    })
    ..listen<AsyncValue<HomeAttentionSnapshot>>(
      homeAttentionProvider,
      (_, next) => syncAttention(next),
    );
});
