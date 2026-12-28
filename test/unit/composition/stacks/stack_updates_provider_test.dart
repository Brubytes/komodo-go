import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/composition/stacks/stack_updates_provider.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/notifications/data/repositories/notifications_repository.dart';
import 'package:komodo_go/shared/resources/providers/resource_activity_provider.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/provider_test_templates.dart';

class _MockNotificationsRepository extends Mock
    implements NotificationsRepository;

UpdateListItem _update(String id, String status) => UpdateListItem.fromJson({
  'id': id,
  'status': status,
  'success': status == 'Complete',
  'operation': 'DeployStack',
  'target': {'Stack': 's1'},
});

void main() {
  testWidgets('follows a running update and keeps older pages', (tester) async {
    final repository = _MockNotificationsRepository();
    var firstPageCalls = 0;
    when(
      () => repository.listUpdates(page: 0, query: any(named: 'query')),
    ).thenAnswer((_) async {
      firstPageCalls++;
      return Right(
        UpdatesPage(
          updates: [
            _update('u1', firstPageCalls < 3 ? 'InProgress' : 'Complete'),
          ],
          nextPage: 1,
        ),
      );
    });
    when(
      () => repository.listUpdates(page: 1, query: any(named: 'query')),
    ).thenAnswer(
      (_) async =>
          Right(UpdatesPage(updates: [_update('u0', 'Complete')], nextPage: 2)),
    );
    final container = createProviderContainer(
      overrides: [
        notificationsRepositoryProvider.overrideWithValue(repository),
      ],
    );
    final provider = stackUpdatesProvider('s1');
    final subscription = listenProvider(container, provider);
    await tester.pump();
    await container.read(provider.notifier).fetchNextPage();

    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    final state = container.read(provider).requireValue;
    expect(state.items.map((i) => i.id), ['u1', 'u0']);
    expect(state.items.first.status, UpdateStatus.success);
    expect(state.nextPage, 2);

    // Finished: no more polling, but an action still reloads the history.
    await tester.pump(const Duration(seconds: 20));
    expect(firstPageCalls, 3);
    container.read(resourceActivityProvider.notifier).markChanged();
    await container.read(provider.future);
    expect(firstPageCalls, 4);

    subscription.close();
    container.dispose();
  });
}
