import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/session/session_coordinator.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/storage/secure_storage_service.dart';
import 'package:komodo_go/features/containers/presentation/providers/containers_filters_provider.dart';
import 'package:komodo_go/features/notifications/data/models/alert.dart';
import 'package:komodo_go/features/notifications/presentation/providers/notification_filters_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_view_prefs_provider.dart';

ActiveConnectionData _connection(String id) => ActiveConnectionData(
  connectionId: id,
  name: id,
  credentials: const ApiCredentials(
    baseUrl: 'https://example.test',
    apiKey: 'key',
    apiSecret: 'secret',
  ),
  coreVersion: KomodoCoreVersion.parse('2.3.1'),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('filters are reset for another connection, not for a retry', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(sessionCoordinatorProvider, (_, _) {});
    final active = container.read(activeConnectionProvider.notifier)
      ..active = _connection('a');

    container.read(resourceServerFilterProvider('stacks').notifier).selected = {
      'server-a',
    };
    container.read(containersServerFilterProvider.notifier).serverId = 'a1';
    container.read(alertFiltersProvider.notifier).filters = const AlertFilters(
      level: SeverityLevel.critical,
    );

    active
      ..clear()
      ..active = _connection('a');
    expect(container.read(containersServerFilterProvider), 'a1');

    active
      ..clear()
      ..active = _connection('b');
    expect(container.read(containersServerFilterProvider), isNull);
    expect(container.read(resourceServerFilterProvider('stacks')), isEmpty);
    expect(container.read(alertFiltersProvider).isDefault, isTrue);
  });
}
