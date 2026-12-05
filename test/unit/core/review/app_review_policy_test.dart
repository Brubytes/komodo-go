import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/review/app_review_policy.dart';
import 'package:komodo_go/core/review/app_review_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AppReviewMetrics', () {
    test('serializes and deserializes cleanly', () {
      final firstUse = DateTime.utc(2026, 5, 1, 10);
      final prompted = DateTime.utc(2026, 5, 15, 14, 30);
      final metrics = AppReviewMetrics(
        firstRealUseAt: firstUse,
        realSessionCount: 6,
        activeDays: const {'2026-05-01', '2026-05-03', '2026-05-08'},
        positiveActionCount: 4,
        lastPromptedAt: prompted,
      );

      final roundTripped = AppReviewMetrics.fromJson(metrics.toJson());
      expect(roundTripped, equals(metrics));
    });

    test('caps stored active days to the most recent entries', () {
      var metrics = AppReviewMetrics.empty;
      final start = DateTime(2026, 1, 1, 12);
      for (var i = 0; i < 40; i++) {
        metrics = metrics.recordRealSession(start.add(Duration(days: i)));
      }

      expect(metrics.realSessionCount, 40);
      expect(metrics.activeDays.length, AppReviewMetrics.maxStoredActiveDays);
      expect(metrics.activeDays.contains('2026-01-01'), isFalse);
      expect(metrics.activeDays.contains('2026-02-09'), isTrue);
    });
  });

  group('SharedPreferencesAppReviewStorage', () {
    test('persists metrics and falls back cleanly on invalid json', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final storage = SharedPreferencesAppReviewStorage(
        SharedPreferences.getInstance,
      );

      expect(await storage.load(), AppReviewMetrics.empty);

      final saved = AppReviewMetrics.empty
          .recordRealSession(DateTime.utc(2026, 5))
          .recordPositiveAction(DateTime.utc(2026, 5, 2));
      await storage.save(saved);
      expect(await storage.load(), saved);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        SharedPreferencesAppReviewStorage.storageKey,
        'not-valid-json',
      );
      expect(await storage.load(), AppReviewMetrics.empty);
    });
  });

  group('AppReviewPolicy', () {
    const policy = AppReviewPolicy();
    final day0 = DateTime.utc(2026, 5, 1, 9);
    final day6 = day0.add(const Duration(days: 6, hours: 23));
    final day7 = day0.add(const Duration(days: 7));

    test('rejects before minimum days since first real use', () {
      final metrics = AppReviewMetrics(
        firstRealUseAt: day0,
        realSessionCount: 10,
        activeDays: const {'2026-05-01', '2026-05-02', '2026-05-03'},
        positiveActionCount: 10,
      );

      for (final trigger in ReviewPromptTrigger.values) {
        expect(
          policy.isEligible(metrics: metrics, trigger: trigger, now: day6),
          isFalse,
        );
      }
    });

    test('accepts action triggers once 7 days and 3 positive actions met', () {
      final notEnough = AppReviewMetrics(
        firstRealUseAt: day0,
        realSessionCount: 10,
        activeDays: const {'2026-05-01', '2026-05-03', '2026-05-05'},
        positiveActionCount: 2,
      );
      expect(
        policy.isEligible(
          metrics: notEnough,
          trigger: ReviewPromptTrigger.positiveAction,
          now: day7,
        ),
        isFalse,
      );
      expect(
        policy.isEligible(
          metrics: notEnough,
          trigger: ReviewPromptTrigger.autoUpdateDeploy,
          now: day7,
        ),
        isFalse,
      );

      final enough = notEnough.recordPositiveAction(day7);
      expect(
        policy.isEligible(
          metrics: enough,
          trigger: ReviewPromptTrigger.positiveAction,
          now: day7,
        ),
        isTrue,
      );
      expect(
        policy.isEligible(
          metrics: enough,
          trigger: ReviewPromptTrigger.autoUpdateDeploy,
          now: day7,
        ),
        isTrue,
      );
    });

    test('accepts dashboard trigger for monitoring-only returning users', () {
      final tooFewDays = AppReviewMetrics(
        firstRealUseAt: day0,
        realSessionCount: 6,
        activeDays: const {'2026-05-01', '2026-05-08'},
      );
      expect(
        policy.isEligible(
          metrics: tooFewDays,
          trigger: ReviewPromptTrigger.dashboardAllClear,
          now: day7,
        ),
        isFalse,
      );

      final tooFewSessions = AppReviewMetrics(
        firstRealUseAt: day0,
        realSessionCount: 4,
        activeDays: const {'2026-05-01', '2026-05-04', '2026-05-08'},
      );
      expect(
        policy.isEligible(
          metrics: tooFewSessions,
          trigger: ReviewPromptTrigger.dashboardAllClear,
          now: day7,
        ),
        isFalse,
      );

      final monitoringUser = AppReviewMetrics(
        firstRealUseAt: day0,
        realSessionCount: 5,
        activeDays: const {'2026-05-01', '2026-05-04', '2026-05-08'},
      );
      expect(
        policy.isEligible(
          metrics: monitoringUser,
          trigger: ReviewPromptTrigger.dashboardAllClear,
          now: day7,
        ),
        isTrue,
      );
    });

    test('enforces cooldown between prompts', () {
      final metrics = AppReviewMetrics(
        firstRealUseAt: day0,
        realSessionCount: 12,
        activeDays: const {'2026-05-01', '2026-05-04', '2026-05-08'},
        positiveActionCount: 5,
        lastPromptedAt: day7,
      );

      expect(
        policy.isEligible(
          metrics: metrics,
          trigger: ReviewPromptTrigger.positiveAction,
          now: day7.add(const Duration(days: 119)),
        ),
        isFalse,
      );
      expect(
        policy.isEligible(
          metrics: metrics,
          trigger: ReviewPromptTrigger.positiveAction,
          now: day7.add(const Duration(days: 120)),
        ),
        isTrue,
      );
    });
  });
}
