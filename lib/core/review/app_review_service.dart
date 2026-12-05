import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:komodo_go/core/review/app_review_driver.dart';
import 'package:komodo_go/core/review/app_review_policy.dart';
import 'package:komodo_go/core/review/app_review_storage.dart';

/// Coordinates in-app store review eligibility, suppression gates, and
/// settle-delayed native review prompts.
class AppReviewService {
  AppReviewService({
    required this._storage,
    required this._driver,
    this.policy = const AppReviewPolicy(),
    DateTime Function()? now,
    bool Function()? isKeyboardVisible,
    this._actionSettleDelay = const Duration(milliseconds: 1600),
    this._dashboardSettleDelay = const Duration(milliseconds: 1800),
    this._appStoreId = komodoGoAppStoreId,
  }) : _now = now ?? DateTime.now,
       _isKeyboardVisible = isKeyboardVisible ?? _defaultIsKeyboardVisible;

  /// Shell branch index for the Dashboard (`HomeView`).
  static const int homeTabIndex = 0;

  /// Shell branch index for Notifications / Alerts.
  static const int notificationsTabIndex = 3;

  final AppReviewStorage _storage;
  final AppReviewDriver _driver;
  final AppReviewPolicy policy;
  final DateTime Function() _now;
  final bool Function() _isKeyboardVisible;
  final Duration _actionSettleDelay;
  final Duration _dashboardSettleDelay;
  final String _appStoreId;

  var _disposed = false;
  var _isForeground = true;
  var _isRealConnection = false;
  var _attentionLoaded = false;
  var _hasCriticalAttention = true;
  var _isAttentionClear = false;
  var _sessionHadError = false;
  var _promptedThisSession = false;
  var _recordedSessionThisRun = false;
  int _activeTabIndex = homeTabIndex;
  final Set<Object> _suppressionTokens = <Object>{};

  Timer? _pendingTimer;
  Future<void> _serial = Future<void>.value();

  bool get isSupportedPlatform => _driver.isSupportedPlatform;

  static bool _defaultIsKeyboardVisible() {
    final binding = WidgetsBinding.instance;
    return binding.platformDispatcher.views.any(
      (view) => view.viewInsets.bottom > 0,
    );
  }

  /// Updates foreground/background state. Backgrounding cancels any pending
  /// prompt timer so it never fires mid-transition.
  void setForeground({required bool isForeground}) {
    _isForeground = isForeground;
    if (!isForeground) {
      _cancelPending();
    }
  }

  /// Resets per-session gates (e.g. after returning from a long background
  /// pause) and counts a new real session when connected to a real server.
  void startNewSession() {
    if (_disposed) return;
    _cancelPending();
    _sessionHadError = false;
    _promptedThisSession = false;
    _recordedSessionThisRun = false;
    if (_isRealConnection) {
      unawaited(recordRealSessionIfNeeded());
    }
  }

  /// Marks whether the active connection is a real Komodo server (not Demo
  /// Mode or unauthenticated).
  void setRealConnection({required bool isReal}) {
    if (_disposed) return;
    _isRealConnection = isReal;
    if (!isReal) {
      _cancelPending();
      return;
    }
    unawaited(recordRealSessionIfNeeded());
  }

  /// Updates the active top-level navigation branch index.
  void setActiveTabIndex(int index) {
    _activeTabIndex = index;
    if (index == notificationsTabIndex) {
      _cancelPending();
    }
  }

  /// Syncs infrastructure health from `homeAttentionProvider`.
  void updateAttentionState({
    required bool loaded,
    required bool hasCritical,
    required bool isClear,
  }) {
    _attentionLoaded = loaded;
    _hasCriticalAttention = hasCritical;
    _isAttentionClear = loaded && isClear && !hasCritical;
    if (!loaded || hasCritical) {
      _cancelPending();
    }
  }

  /// Suppresses prompts for the remainder of the current session after an API,
  /// action, or authentication error.
  void recordSessionError() {
    _sessionHadError = true;
    _cancelPending();
  }

  /// Temporarily blocks prompts while sensitive UI is active (e.g. unsaved
  /// editor changes or fullscreen log inspection).
  Object acquireSuppression() {
    final token = Object();
    _suppressionTokens.add(token);
    _cancelPending();
    return token;
  }

  void releaseSuppression(Object token) {
    _suppressionTokens.remove(token);
  }

  /// Records a single real-server session for the current app run.
  Future<void> recordRealSessionIfNeeded() {
    if (_disposed || !_isRealConnection || _recordedSessionThisRun) {
      return Future<void>.value();
    }
    _recordedSessionThisRun = true;
    return _enqueue(() async {
      if (_disposed || !_isRealConnection) return;
      final current = await _storage.load();
      await _storage.save(current.recordRealSession(_now()));
    });
  }

  /// Records a user-initiated positive action on a real connection and
  /// schedules a calm review prompt check if eligible.
  Future<void> recordPositiveAction({
    ReviewPromptTrigger trigger = ReviewPromptTrigger.positiveAction,
  }) {
    if (_disposed || !_isRealConnection) return Future<void>.value();
    return _enqueue(() async {
      if (_disposed || !_isRealConnection) return;
      final current = await _storage.load();
      final updated = current.recordPositiveAction(_now());
      await _storage.save(updated);
      _schedulePrompt(trigger, _actionSettleDelay);
    });
  }

  /// Considers prompting when the Dashboard settles in a clean "All clear"
  /// state on a returning session.
  void onDashboardAllClear() {
    if (!_canAttemptNow(ReviewPromptTrigger.dashboardAllClear)) return;
    _schedulePrompt(
      ReviewPromptTrigger.dashboardAllClear,
      _dashboardSettleDelay,
    );
  }

  /// Opens Komodo Go's store listing directly (for the manual Settings row).
  Future<bool> openStoreListing() {
    return _driver.openStoreListing(appStoreId: _appStoreId);
  }

  void dispose() {
    _disposed = true;
    _cancelPending();
  }

  void _cancelPending() {
    _pendingTimer?.cancel();
    _pendingTimer = null;
  }

  void _schedulePrompt(ReviewPromptTrigger trigger, Duration delay) {
    if (!_canAttemptNow(trigger)) return;
    _cancelPending();
    _pendingTimer = Timer(delay, () {
      _pendingTimer = null;
      unawaited(_enqueue(() => _attemptPrompt(trigger)));
    });
  }

  bool _canAttemptNow(ReviewPromptTrigger trigger) {
    if (_disposed) return false;
    if (!_isForeground) return false;
    if (!_isRealConnection) return false;
    if (_sessionHadError) return false;
    if (_promptedThisSession) return false;
    if (!_attentionLoaded || _hasCriticalAttention) return false;
    if (_activeTabIndex == notificationsTabIndex) return false;
    if (_suppressionTokens.isNotEmpty) return false;
    if (_isKeyboardVisible()) return false;
    if (trigger == ReviewPromptTrigger.dashboardAllClear) {
      if (_activeTabIndex != homeTabIndex || !_isAttentionClear) {
        return false;
      }
    }
    return true;
  }

  Future<void> _attemptPrompt(ReviewPromptTrigger trigger) async {
    if (!_canAttemptNow(trigger)) return;

    final now = _now();
    final metrics = await _storage.load();
    if (!policy.isEligible(metrics: metrics, trigger: trigger, now: now)) {
      return;
    }

    final available = await _driver.isAvailable();
    if (!available || !_canAttemptNow(trigger)) return;

    _promptedThisSession = true;
    await _storage.save(metrics.recordPrompted(now));
    await _driver.requestReview();
  }

  Future<void> _enqueue(Future<void> Function() task) {
    final next = _serial.then((_) => task());
    _serial = next.catchError((Object _) {});
    return next;
  }
}
