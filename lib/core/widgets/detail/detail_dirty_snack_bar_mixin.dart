import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/review/app_review_provider.dart';
import 'package:komodo_go/core/review/app_review_service.dart';
import 'package:komodo_go/core/router/route_observer.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_unsaved_changes.dart';
import 'package:material_ui/material_ui.dart';

class _DirtyBarSnapshot {
  const _DirtyBarSnapshot({
    required this.onDiscard,
    required this.onSave,
    required this.message,
    required this.saveEnabled,
    required this.changeCount,
    required this.saving,
  });

  final VoidCallback onDiscard;
  final VoidCallback onSave;
  final String message;
  final bool saveEnabled;
  final int? changeCount;
  final bool saving;
}

/// Separate [RouteAware] subscriber so the mixin never shadows the host
/// state's own route callbacks (e.g. `PollingRouteAwareState`).
class _DirtyBarRouteAware with RouteAware {
  _DirtyBarRouteAware({required this.onPushNext, required this.onPopNext});

  final VoidCallback onPushNext;
  final VoidCallback onPopNext;

  @override
  void didPushNext() => onPushNext();

  @override
  void didPopNext() => onPopNext();
}

mixin DetailDirtySnackBarMixin<T extends StatefulWidget> on State<T> {
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _dirtySnackBar;
  ScaffoldMessengerState? _dirtySnackBarMessenger;
  final ValueNotifier<_DirtyBarSnapshot?> _barState =
      ValueNotifier<_DirtyBarSnapshot?>(null);
  ModalRoute<void>? _subscribedRoute;
  late final _DirtyBarRouteAware _routeAware = _DirtyBarRouteAware(
    onPushNext: _handleRoutePushNext,
    onPopNext: _handleRoutePopNext,
  );
  bool _desiredDirty = false;
  bool _tickerActive = true;
  bool _coveredByNextRoute = false;
  bool _waitingForMessage = false;
  AppReviewService? _reviewService;
  Object? _reviewSuppressionToken;

  bool get isDirtySnackBarVisible => _dirtySnackBar != null;

  bool get _canDisplay => mounted && _tickerActive && !_coveredByNextRoute;

  void _acquireReviewSuppression() {
    if (_reviewSuppressionToken != null) return;
    if (this case final ConsumerState consumer) {
      final service = consumer.ref.read(appReviewServiceProvider);
      _reviewService = service;
      _reviewSuppressionToken = service.acquireSuppression();
    }
  }

  void _releaseReviewSuppression() {
    final token = _reviewSuppressionToken;
    if (token == null) return;
    _reviewSuppressionToken = null;
    _reviewService?.releaseSuppression(token);
  }

  void _subscribeRoute(ModalRoute<void>? route) {
    if (route == _subscribedRoute) return;
    _unsubscribeRoute();
    if (route == null) return;
    _subscribedRoute = route;
    for (final observer in allAppRouteObservers) {
      observer.subscribe(_routeAware, route);
    }
  }

  void _unsubscribeRoute() {
    if (_subscribedRoute == null) return;
    for (final observer in allAppRouteObservers) {
      observer.unsubscribe(_routeAware);
    }
    _subscribedRoute = null;
  }

  void _syncVisibility() {
    if (!_canDisplay) {
      _removeCurrentBarPreservingDesired();
      return;
    }
    if (_desiredDirty && _dirtySnackBar == null && _barState.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _presentIfNeeded());
    }
  }

  void _removeCurrentBarPreservingDesired() {
    final active = _dirtySnackBar;
    if (active == null) return;
    _dirtySnackBar = null;
    final messenger = _dirtySnackBarMessenger;
    if (messenger == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!messenger.mounted) return;
      if (_dirtySnackBar == null && (!_canDisplay || !_desiredDirty)) {
        messenger.removeCurrentSnackBar();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _dirtySnackBarMessenger = ScaffoldMessenger.maybeOf(context);
    final route = ModalRoute.of(context);
    if (route is ModalRoute<void>) {
      _subscribeRoute(route);
    }
    final nextTickerActive = TickerMode.valuesOf(context).enabled;
    if (nextTickerActive != _tickerActive) {
      _tickerActive = nextTickerActive;
      _syncVisibility();
    }
  }

  void _handleRoutePushNext() {
    if (_coveredByNextRoute) return;
    _coveredByNextRoute = true;
    _syncVisibility();
  }

  void _handleRoutePopNext() {
    if (!_coveredByNextRoute) return;
    _coveredByNextRoute = false;
    _syncVisibility();
  }

  void syncDirtySnackBar({
    required bool dirty,
    required VoidCallback onDiscard,
    required VoidCallback onSave,
    String message = 'Unsaved changes',
    bool saveEnabled = true,
    int? changeCount,
    bool saving = false,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!dirty) {
        hideDirtySnackBar();
      } else {
        showDirtySnackBar(
          onDiscard: onDiscard,
          onSave: onSave,
          message: message,
          saveEnabled: saveEnabled,
          changeCount: changeCount,
          saving: saving,
        );
      }
    });
  }

  void showDirtySnackBar({
    required VoidCallback onDiscard,
    required VoidCallback onSave,
    String message = 'Unsaved changes',
    bool saveEnabled = true,
    int? changeCount,
    bool saving = false,
  }) {
    _desiredDirty = true;
    _barState.value = _DirtyBarSnapshot(
      onDiscard: onDiscard,
      onSave: onSave,
      message: message,
      saveEnabled: saveEnabled,
      changeCount: changeCount,
      saving: saving,
    );
    _acquireReviewSuppression();

    if (!_canDisplay) {
      _removeCurrentBarPreservingDesired();
      return;
    }

    // Already shown: updating `_barState` refreshes the bar in place without
    // hiding and re-animating the SnackBar.
    if (_dirtySnackBar != null) return;

    _presentSnackBar();
  }

  void _presentSnackBar() {
    if (!mounted || _barState.value == null) return;
    final messenger = _dirtySnackBarMessenger ?? ScaffoldMessenger.of(context);

    // A message ("Action submitted") is on screen: come back once it is gone.
    final messageClosed = AppSnackBar.closedOn(messenger);
    if (messageClosed != null) {
      if (_waitingForMessage) return;
      _waitingForMessage = true;
      unawaited(
        messageClosed.whenComplete(() {
          _waitingForMessage = false;
          _presentIfNeeded();
        }),
      );
      return;
    }

    final controller = messenger.showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        duration: const Duration(days: 1),
        dismissDirection: DismissDirection.none,
        behavior: SnackBarBehavior.floating,
        content: ValueListenableBuilder<_DirtyBarSnapshot?>(
          valueListenable: _barState,
          builder: (context, state, _) {
            if (state == null) return const SizedBox.shrink();
            return DetailUnsavedChangesBar(
              message: state.message,
              changeCount: state.changeCount,
              saving: state.saving,
              saveEnabled: state.saveEnabled,
              onDiscard: state.onDiscard,
              onSave: state.onSave,
            );
          },
        ),
      ),
      snackBarAnimationStyle: AppMotion.snackBarStyle(context),
    );

    _dirtySnackBar = controller;
    unawaited(
      controller.closed.then((_) {
        if (!mounted) return;
        if (_dirtySnackBar == controller) {
          _dirtySnackBar = null;
          if (_desiredDirty) {
            // Replaced by a message while edits are still unsaved.
            _presentIfNeeded();
          } else {
            _releaseReviewSuppression();
          }
        }
      }),
    );
  }

  void _presentIfNeeded() {
    if (!_canDisplay || !_desiredDirty || _dirtySnackBar != null) return;
    _presentSnackBar();
  }

  void hideDirtySnackBar() {
    _desiredDirty = false;
    _barState.value = null;
    _releaseReviewSuppression();
    if (_dirtySnackBar == null) return;
    _dirtySnackBarMessenger?.hideCurrentSnackBar();
    _dirtySnackBar = null;
  }

  @override
  void dispose() {
    _unsubscribeRoute();
    _desiredDirty = false;
    _releaseReviewSuppression();
    if (_dirtySnackBar != null) {
      final messenger = _dirtySnackBarMessenger;
      if (messenger != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!messenger.mounted) return;
          messenger.removeCurrentSnackBar();
        });
      }
      _dirtySnackBar = null;
    }
    _barState.dispose();
    super.dispose();
  }

  void reShowDirtySnackBarIfStillDirty({
    required bool Function() isStillDirty,
    required VoidCallback onDiscard,
    required VoidCallback onSave,
    String message = 'Unsaved changes',
    bool saveEnabled = true,
    int? changeCount,
    bool saving = false,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (isStillDirty()) {
        showDirtySnackBar(
          onDiscard: onDiscard,
          onSave: onSave,
          message: message,
          saveEnabled: saveEnabled,
          changeCount: changeCount,
          saving: saving,
        );
      }
    });
  }
}
