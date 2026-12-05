import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/review/app_review_driver.dart';
import 'package:komodo_go/core/review/app_review_policy.dart';
import 'package:komodo_go/core/review/app_review_service.dart';
import 'package:komodo_go/core/review/app_review_storage.dart';

class _InMemoryStorage implements AppReviewStorage {
  _InMemoryStorage([this.metrics = AppReviewMetrics.empty]);

  AppReviewMetrics metrics;

  @override
  Future<AppReviewMetrics> load() async => metrics;

  @override
  Future<void> save(AppReviewMetrics value) async {
    metrics = value;
  }
}

class _FakeDriver implements AppReviewDriver {
  _FakeDriver({this.available = true});

  final bool available;
  int requestReviewCalls = 0;
  String? openedAppStoreId;

  @override
  bool get isSupportedPlatform => true;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<void> requestReview() async {
    requestReviewCalls++;
  }

  @override
  Future<bool> openStoreListing({required String appStoreId}) async {
    openedAppStoreId = appStoreId;
    return true;
  }
}

void main() {
  final day0 = DateTime.utc(2026, 5, 1, 9);
  final day8 = day0.add(const Duration(days: 8));

  AppReviewMetrics matureMetrics({
    int positiveActions = 3,
    int sessions = 5,
    Set<String> activeDays = const {'2026-05-01', '2026-05-04', '2026-05-08'},
  }) => AppReviewMetrics(
    firstRealUseAt: day0,
    realSessionCount: sessions,
    activeDays: activeDays,
    positiveActionCount: positiveActions,
  );

  AppReviewService buildService({
    required _InMemoryStorage storage,
    required _FakeDriver driver,
    DateTime Function()? now,
    bool Function()? isKeyboardVisible,
  }) => AppReviewService(
    storage: storage,
    driver: driver,
    now: now ?? () => day8,
    isKeyboardVisible: isKeyboardVisible ?? () => false,
    actionSettleDelay: const Duration(milliseconds: 10),
    dashboardSettleDelay: const Duration(milliseconds: 10),
  );

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 40));

  group('AppReviewService', () {
    test('never tracks or prompts in Demo Mode', () async {
      final storage = _InMemoryStorage(matureMetrics());
      final driver = _FakeDriver();
      final service = buildService(storage: storage, driver: driver)
        ..updateAttentionState(loaded: true, hasCritical: false, isClear: true)
        ..setRealConnection(isReal: false);
      addTearDown(service.dispose);

      await service.recordPositiveAction();
      service.onDashboardAllClear();
      await settle();

      expect(storage.metrics.positiveActionCount, 3);
      expect(driver.requestReviewCalls, 0);
    });

    test(
      'prompts once after settle delay for an eligible positive action',
      () async {
        final storage = _InMemoryStorage(matureMetrics(positiveActions: 2));
        final driver = _FakeDriver();
        final service = buildService(storage: storage, driver: driver)
          ..setRealConnection(isReal: true)
          ..updateAttentionState(
            loaded: true,
            hasCritical: false,
            isClear: false,
          );
        addTearDown(service.dispose);

        await service.recordPositiveAction();
        await settle();

        expect(storage.metrics.positiveActionCount, 3);
        expect(storage.metrics.lastPromptedAt, day8);
        expect(driver.requestReviewCalls, 1);

        // A second positive action in the same session never re-prompts.
        await service.recordPositiveAction();
        await settle();
        expect(driver.requestReviewCalls, 1);
      },
    );

    test('prompts after clean auto-update deploy', () async {
      final storage = _InMemoryStorage(matureMetrics());
      final driver = _FakeDriver();
      final service = buildService(storage: storage, driver: driver)
        ..setRealConnection(isReal: true)
        ..updateAttentionState(loaded: true, hasCritical: false, isClear: true);
      addTearDown(service.dispose);

      await service.recordPositiveAction(
        trigger: ReviewPromptTrigger.autoUpdateDeploy,
      );
      await settle();

      expect(driver.requestReviewCalls, 1);
    });

    test('prompts on dashboard All clear for monitoring-only user', () async {
      final storage = _InMemoryStorage(matureMetrics(positiveActions: 0));
      final driver = _FakeDriver();
      final service = buildService(storage: storage, driver: driver)
        ..setRealConnection(isReal: true)
        ..setActiveTabIndex(AppReviewService.homeTabIndex)
        ..updateAttentionState(loaded: true, hasCritical: false, isClear: true)
        ..onDashboardAllClear();
      addTearDown(service.dispose);

      await settle();
      expect(driver.requestReviewCalls, 1);
    });

    test(
      'cancels dashboard prompt if user leaves Home tab before settle',
      () async {
        final storage = _InMemoryStorage(matureMetrics(positiveActions: 0));
        final driver = _FakeDriver();
        final service = buildService(storage: storage, driver: driver)
          ..setRealConnection(isReal: true)
          ..setActiveTabIndex(AppReviewService.homeTabIndex)
          ..updateAttentionState(
            loaded: true,
            hasCritical: false,
            isClear: true,
          )
          ..onDashboardAllClear();
        addTearDown(service.dispose);

        service.setActiveTabIndex(1);
        await settle();
        expect(driver.requestReviewCalls, 0);
      },
    );

    test('blocks prompts when attention has critical items', () async {
      final storage = _InMemoryStorage(matureMetrics());
      final driver = _FakeDriver();
      final service = buildService(storage: storage, driver: driver)
        ..setRealConnection(isReal: true)
        ..updateAttentionState(loaded: true, hasCritical: true, isClear: false);
      addTearDown(service.dispose);

      await service.recordPositiveAction();
      await settle();
      expect(driver.requestReviewCalls, 0);
    });

    test(
      'suppresses prompts for the session after an error until new session',
      () async {
        final storage = _InMemoryStorage(matureMetrics());
        final driver = _FakeDriver();
        final service = buildService(storage: storage, driver: driver)
          ..setRealConnection(isReal: true)
          ..updateAttentionState(
            loaded: true,
            hasCritical: false,
            isClear: true,
          )
          ..recordSessionError();
        addTearDown(service.dispose);

        await service.recordPositiveAction();
        await settle();
        expect(driver.requestReviewCalls, 0);

        service.startNewSession();
        await service.recordPositiveAction();
        await settle();
        expect(driver.requestReviewCalls, 1);
      },
    );

    test('blocks prompts while UI suppression or keyboard is active or on Alerts tab', () async {
      var keyboardOpen = true;
      final storage = _InMemoryStorage(matureMetrics());
      final driver = _FakeDriver();
      final service =
          buildService(
              storage: storage,
              driver: driver,
              isKeyboardVisible: () => keyboardOpen,
            )
            ..setRealConnection(isReal: true)
            ..updateAttentionState(
              loaded: true,
              hasCritical: false,
              isClear: true,
            );
      addTearDown(service.dispose);

      // Blocked while keyboard is open.
      await service.recordPositiveAction();
      await settle();
      expect(driver.requestReviewCalls, 0);

      // Blocked while on Notifications/Alerts tab.
      keyboardOpen = false;
      service.setActiveTabIndex(AppReviewService.notificationsTabIndex);
      await service.recordPositiveAction();
      await settle();
      expect(driver.requestReviewCalls, 0);

      // Blocked while editing / fullscreen logs suppression is acquired.
      service.setActiveTabIndex(1);
      final token = service.acquireSuppression();
      await service.recordPositiveAction();
      await settle();
      expect(driver.requestReviewCalls, 0);

      // Allowed once suppression is released.
      service.releaseSuppression(token);
      await service.recordPositiveAction();
      await settle();
      expect(driver.requestReviewCalls, 1);
    });

    test(
      'does not record cooldown when native review API is unavailable',
      () async {
        final storage = _InMemoryStorage(matureMetrics());
        final driver = _FakeDriver(available: false);
        final service = buildService(storage: storage, driver: driver)
          ..setRealConnection(isReal: true)
          ..updateAttentionState(
            loaded: true,
            hasCritical: false,
            isClear: true,
          );
        addTearDown(service.dispose);

        await service.recordPositiveAction();
        await settle();

        expect(driver.requestReviewCalls, 0);
        expect(storage.metrics.lastPromptedAt, isNull);
      },
    );

    test('openStoreListing forwards the configured App Store ID', () async {
      final storage = _InMemoryStorage();
      final driver = _FakeDriver();
      final service = buildService(storage: storage, driver: driver);
      addTearDown(service.dispose);

      final opened = await service.openStoreListing();
      expect(opened, isTrue);
      expect(driver.openedAppStoreId, komodoGoAppStoreId);
    });
  });
}
