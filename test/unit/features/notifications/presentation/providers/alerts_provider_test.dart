import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/notifications/data/models/alert.dart';
import 'package:komodo_go/features/notifications/data/repositories/notifications_repository.dart';
import 'package:komodo_go/features/notifications/presentation/providers/alerts_provider.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../support/provider_test_templates.dart';

class _MockNotificationsRepository extends Mock
    implements NotificationsRepository;

/// Open warnings; a higher [ts] is newer.
AlertsPage _page(List<int> ts, int? next) => AlertsPage(
  alerts: [
    for (final t in ts)
      Alert(
        id: 'a$t',
        ts: t,
        resolved: false,
        level: SeverityLevel.warning,
        payload: const AlertPayload(variant: 'Test', data: {}),
      ),
  ],
  nextPage: next,
);

void main() {
  late _MockNotificationsRepository repository;
  late ProviderContainer container;

  void whenPage(int page, Either<Failure, AlertsPage> result) => when(
    () => repository.listAlerts(
      page: page,
      query: any(named: 'query'),
    ),
  ).thenAnswer((_) async => result);

  Alerts alerts() => container.read(alertsProvider.notifier);
  AlertsState state() => container.read(alertsProvider).requireValue;
  List<String> ids() => [for (final alert in state().items) alert.id];

  setUp(() async {
    repository = _MockNotificationsRepository();
    whenPage(0, Right(_page([9, 8], 1)));
    whenPage(1, Right(_page([7, 6], 2)));
    container = createProviderContainer(
      overrides: [
        notificationsRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    container.listen(alertsProvider, (_, _) {});
    await container.read(alertsProvider.future);
  });

  test('a failed load-more is reported and cleared by the retry', () async {
    whenPage(1, const Left(Failure.server(message: 'boom')));
    await alerts().fetchNextPage();
    expect(state().loadMoreFailure?.displayMessage, 'boom');
    expect(state().isLoadingMore, isFalse);
    expect(ids(), ['a9', 'a8']);

    whenPage(1, Right(_page([7, 6], null)));
    await alerts().fetchNextPage();
    expect(state().loadMoreFailure, isNull);
    expect(ids(), ['a9', 'a8', 'a7', 'a6']);
  });

  test('pollRefresh drops resolved alerts and keeps older pages', () async {
    await alerts().fetchNextPage();
    whenPage(0, Right(_page([10, 8], 1)));
    final loading = <bool>[];
    container.listen(alertsProvider, (_, next) => loading.add(next.isLoading));

    await alerts().pollRefresh();

    expect(ids(), ['a10', 'a8', 'a7', 'a6']);
    expect(state().nextPage, 2);
    expect(loading, [false]);
  });

  test('pollRefresh stays silent without changes and on errors', () async {
    var changes = 0;
    container.listen(alertsProvider, (_, _) => changes++);

    await alerts().pollRefresh();
    whenPage(0, const Left(Failure.server(message: 'boom')));
    await alerts().pollRefresh();

    expect(changes, 0);
    expect(ids(), ['a9', 'a8']);
  });
}
