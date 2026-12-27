import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/storage/secure_storage_service.dart';
import 'package:komodo_go/features/notifications/data/models/alert.dart';
import 'package:komodo_go/features/notifications/presentation/providers/alerts_provider.dart';
import 'package:komodo_go/features/notifications/presentation/views/notifications/notifications_sections.dart';
import 'package:komodo_go/shared/resources/providers/resource_name_resolver_provider.dart';
import 'package:material_ui/material_ui.dart';

/// Alert whose target resolves to the same name as its payload, like most
/// real alerts (e.g. "Server Cpu" for server `node-n`).
Alert _alert(int n) => Alert.fromJson({
  'id': 'a$n',
  'ts': 1700000000000 + n,
  'resolved': false,
  'level': 'Warning',
  'target': {'type': 'Server', 'id': 'srv-$n'},
  'data': {
    'type': 'ServerCpu',
    'data': {'name': 'node-$n'},
  },
});

class _Alerts extends Alerts {
  _Alerts(this.items);

  final List<Alert> items;

  @override
  Future<AlertsState> build() async =>
      AlertsState(items: items, nextPage: null);
}

void main() {
  // Regression: tiles re-created while scrolling up showed the generic target
  // label ("Server") for a frame before the resolved name, so their height
  // changed above the viewport and the list jumped (flicker on iOS).
  testWidgets('scrolling up does not shift tiles when target names resolve', (
    tester,
  ) async {
    final alerts = [for (var n = 60; n >= 1; n--) _alert(n)];
    final container = ProviderContainer(
      overrides: [
        alertsProvider.overrideWith(() => _Alerts(alerts)),
        resourceNameResolverProvider.overrideWith(
          (ref) =>
              (resource) async => 'node-${resource.id.substring(4)}',
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(activeConnectionProvider.notifier)
        .active = ActiveConnectionData(
      connectionId: 'connection-1',
      name: 'Test',
      credentials: const ApiCredentials(
        baseUrl: 'https://example.test',
        apiKey: 'key',
        apiSecret: 'secret',
      ),
      coreVersion: KomodoCoreVersion.parse('2.4.0'),
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: SizedBox(height: 600, child: AlertsTab())),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).last)
        .position;

    // Go to the end, then come back up step by step so tiles above the
    // viewport are rebuilt from scratch.
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();

    for (var step = 0; step < 8; step++) {
      position.jumpTo(position.pixels - 400);
      await tester.pump();

      final tile = find.byType(AlertTile).last;
      final id = tester.widget<AlertTile>(tile).alert.id;
      final finder = find.byWidgetPredicate(
        (w) => w is AlertTile && w.alert.id == id,
      );
      final top = tester.getTopLeft(finder).dy;

      // Let pending name lookups resolve and rebuild.
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(finder).dy, top, reason: 'step $step ($id)');
    }

    expect(find.text('Server'), findsNothing);
  });
}
