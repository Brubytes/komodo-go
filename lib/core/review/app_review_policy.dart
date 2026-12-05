import 'package:flutter/foundation.dart';

/// Komodo Go's Apple App Store numeric identifier (used for store deep links).
const String komodoGoAppStoreId = '6758161017';

/// User moments where Komodo Go may consider showing the native in-app review
/// sheet.
enum ReviewPromptTrigger {
  /// A user-initiated positive resource action (deploy, start, restart, run,
  /// save config, create resource) completed cleanly.
  positiveAction,

  /// Every selected candidate in Auto-update review deployed successfully.
  autoUpdateDeploy,

  /// The Dashboard finished loading cleanly with "All clear" on a returning
  /// session (covers monitoring-first / read-only users).
  dashboardAllClear,
}

/// Formats [date] as a local calendar day key (`YYYY-MM-DD`).
String formatReviewDayKey(DateTime date) {
  final local = date.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Persisted usage counters that drive in-app review eligibility.
@immutable
class AppReviewMetrics {
  const AppReviewMetrics({
    this.firstRealUseAt,
    this.realSessionCount = 0,
    this.activeDays = const <String>{},
    this.positiveActionCount = 0,
    this.lastPromptedAt,
  });

  factory AppReviewMetrics.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(Object? value) {
      if (value is! String || value.isEmpty) return null;
      return DateTime.tryParse(value);
    }

    int parseInt(Object? value) {
      if (value is int && value >= 0) return value;
      return 0;
    }

    final rawDays = json['active_days'];
    final days = <String>{
      if (rawDays is List)
        for (final entry in rawDays)
          if (entry is String && entry.isNotEmpty) entry,
    };

    return AppReviewMetrics(
      firstRealUseAt: parseDate(json['first_real_use_at']),
      realSessionCount: parseInt(json['real_session_count']),
      activeDays: _capActiveDays(days),
      positiveActionCount: parseInt(json['positive_action_count']),
      lastPromptedAt: parseDate(json['last_prompted_at']),
    );
  }

  static const empty = AppReviewMetrics();

  /// Maximum distinct calendar day keys kept in storage.
  static const int maxStoredActiveDays = 30;

  final DateTime? firstRealUseAt;
  final int realSessionCount;
  final Set<String> activeDays;
  final int positiveActionCount;
  final DateTime? lastPromptedAt;

  AppReviewMetrics recordRealSession(DateTime now) {
    final nextDays = _capActiveDays({...activeDays, formatReviewDayKey(now)});
    return AppReviewMetrics(
      firstRealUseAt: firstRealUseAt ?? now,
      realSessionCount: realSessionCount + 1,
      activeDays: nextDays,
      positiveActionCount: positiveActionCount,
      lastPromptedAt: lastPromptedAt,
    );
  }

  AppReviewMetrics recordPositiveAction(DateTime now) {
    final nextDays = _capActiveDays({...activeDays, formatReviewDayKey(now)});
    return AppReviewMetrics(
      firstRealUseAt: firstRealUseAt ?? now,
      realSessionCount: realSessionCount,
      activeDays: nextDays,
      positiveActionCount: positiveActionCount + 1,
      lastPromptedAt: lastPromptedAt,
    );
  }

  AppReviewMetrics recordPrompted(DateTime now) {
    return AppReviewMetrics(
      firstRealUseAt: firstRealUseAt,
      realSessionCount: realSessionCount,
      activeDays: activeDays,
      positiveActionCount: positiveActionCount,
      lastPromptedAt: now,
    );
  }

  Map<String, dynamic> toJson() {
    final sortedDays = activeDays.toList()..sort();
    return <String, dynamic>{
      if (firstRealUseAt != null)
        'first_real_use_at': firstRealUseAt!.toUtc().toIso8601String(),
      'real_session_count': realSessionCount,
      'active_days': sortedDays,
      'positive_action_count': positiveActionCount,
      if (lastPromptedAt != null)
        'last_prompted_at': lastPromptedAt!.toUtc().toIso8601String(),
    };
  }

  static Set<String> _capActiveDays(Set<String> days) {
    if (days.length <= maxStoredActiveDays) {
      return Set<String>.unmodifiable(days);
    }
    final sorted = days.toList()..sort();
    return Set<String>.unmodifiable(
      sorted.sublist(sorted.length - maxStoredActiveDays),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppReviewMetrics &&
      other.firstRealUseAt == firstRealUseAt &&
      other.realSessionCount == realSessionCount &&
      setEquals(other.activeDays, activeDays) &&
      other.positiveActionCount == positiveActionCount &&
      other.lastPromptedAt == lastPromptedAt;

  @override
  int get hashCode => Object.hash(
    firstRealUseAt,
    realSessionCount,
    Object.hashAllUnordered(activeDays),
    positiveActionCount,
    lastPromptedAt,
  );
}

/// Pure eligibility rules for when Komodo Go may request a store review.
class AppReviewPolicy {
  const AppReviewPolicy({
    this.minDaysSinceFirstUse = const Duration(days: 7),
    this.minPositiveActions = 3,
    this.minSessionsForPassivePrompt = 5,
    this.minDistinctActiveDaysForPassivePrompt = 3,
    this.promptCooldown = const Duration(days: 120),
    this.sessionResumeThreshold = const Duration(minutes: 30),
  });

  final Duration minDaysSinceFirstUse;
  final int minPositiveActions;
  final int minSessionsForPassivePrompt;
  final int minDistinctActiveDaysForPassivePrompt;
  final Duration promptCooldown;
  final Duration sessionResumeThreshold;

  bool isEligible({
    required AppReviewMetrics metrics,
    required ReviewPromptTrigger trigger,
    required DateTime now,
  }) {
    final firstUse = metrics.firstRealUseAt;
    if (firstUse == null) return false;
    if (now.difference(firstUse) < minDaysSinceFirstUse) return false;

    final lastPrompted = metrics.lastPromptedAt;
    if (lastPrompted != null && now.difference(lastPrompted) < promptCooldown) {
      return false;
    }

    final hasActiveEngagement =
        metrics.positiveActionCount >= minPositiveActions;
    return switch (trigger) {
      ReviewPromptTrigger.positiveAction ||
      ReviewPromptTrigger.autoUpdateDeploy => hasActiveEngagement,
      ReviewPromptTrigger.dashboardAllClear =>
        hasActiveEngagement ||
            (metrics.realSessionCount >= minSessionsForPassivePrompt &&
                metrics.activeDays.length >=
                    minDistinctActiveDaysForPassivePrompt),
    };
  }
}
