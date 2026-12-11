import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/features/swarms/data/models/swarm.dart';
import 'package:komodo_go/features/swarms/presentation/providers/swarms_provider.dart';
import 'package:komodo_go/features/swarms/presentation/views/swarm_detail_view.dart';
import 'package:komodo_go/features/swarms/presentation/views/swarms_list_view.dart';
import 'package:komodo_go/shared/resources/providers/resource_name_resolver_provider.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSwarms extends Swarms {
  _FakeSwarms(this._items);
  final List<SwarmListItem> _items;

  @override
  Future<List<SwarmListItem>> build() async => _items;
}

void main() {
  const sampleSwarm = SwarmListItem(
    id: 'sw-1',
    name: 'Production Swarm',
    serverIds: ['srv-1', 'srv-2'],
    state: SwarmState.healthy,
  );

  testWidgets(
    'SwarmsListView renders swarm cards with state and server count',
    (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            swarmsProvider.overrideWith(() => _FakeSwarms([sampleSwarm])),
          ],
          child: const MaterialApp(home: SwarmsListView()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Production Swarm'), findsOneWidget);
      expect(find.text('Healthy'), findsOneWidget);
      expect(find.text('Servers'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    },
  );

  testWidgets(
    'SwarmDetailView switches Services, Nodes, Tasks, and Configs tabs',
    (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            swarmsProvider.overrideWith(() => _FakeSwarms([sampleSwarm])),
            resourceNameResolverProvider.overrideWithValue(
              (ref) async => ref.id == 'srv-1' ? 'prod-manager' : null,
            ),
            swarmDetailProvider('sw-1').overrideWith(
              (_) async => const SwarmDetail(
                id: 'sw-1',
                name: 'Production Swarm',
                description: 'Cluster description',
                serverIds: ['srv-1'],
              ),
            ),
            swarmServicesProvider('sw-1').overrideWith(
              (_) async => const [
                SwarmServiceItem(
                  id: 'svc-1',
                  name: 'api-gateway',
                  image: 'ghcr.io/app/gateway:1.0@sha256:deadbeef',
                  mode: 'Replicated',
                  runningTasks: 3,
                  desiredTasks: 3,
                  state: SwarmState.healthy,
                ),
              ],
            ),
            swarmNodesProvider('sw-1').overrideWith(
              (_) async => const [
                SwarmNodeItem(
                  id: 'n-1',
                  hostname: 'prod-node-01',
                  role: 'manager',
                  availability: 'active',
                  state: 'ready',
                ),
              ],
            ),
            swarmTasksProvider('sw-1').overrideWith(
              (_) async => const [
                SwarmTaskItem(
                  id: 'tsk-1',
                  nodeId: 'n-1',
                  serviceId: 'svc-1',
                  containerId: 'abcdef1234567890',
                  state: 'running',
                  desiredState: 'running',
                ),
              ],
            ),
            swarmConfigsProvider('sw-1').overrideWith(
              (_) async => const [
                SwarmConfigItem(id: 'c-1', name: 'routes.yaml', inUse: true),
              ],
            ),
            swarmSecretsProvider('sw-1').overrideWith(
              (_) async => const [
                SwarmSecretItem(id: 's-1', name: 'jwt-key', inUse: true),
              ],
            ),
            swarmServiceLogProvider(
              swarmId: 'sw-1',
              service: 'api-gateway',
            ).overrideWith(
              (_) async => const SwarmServiceLog(stdout: 'ready on :8080\n'),
            ),
            swarmServiceInspectionProvider(
              swarmId: 'sw-1',
              service: 'api-gateway',
            ).overrideWith((_) async => const {'ID': 'svc-1'}),
          ],
          child: const MaterialApp(
            home: SwarmDetailView(
              swarmId: 'sw-1',
              swarmName: 'Production Swarm',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('prod-manager'), findsOneWidget);
      expect(find.byType(DetailAttentionBanner), findsNothing);
      expect(find.text('api-gateway'), findsOneWidget);
      expect(find.text('3/3'), findsOneWidget);

      await tester.tap(
        find.descendant(of: find.byType(TabBar), matching: find.text('Nodes')),
      );
      await tester.pumpAndSettle();
      expect(find.text('prod-node-01'), findsOneWidget);
      expect(find.text('Manager'), findsOneWidget);

      await tester.tap(
        find.descendant(of: find.byType(TabBar), matching: find.text('Tasks')),
      );
      await tester.pumpAndSettle();
      expect(find.text('abcdef123456'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(TabBar),
          matching: find.text('Configs'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('routes.yaml'), findsOneWidget);
      final removeButton = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, AppIcons.delete),
      );
      expect(removeButton.onPressed, isNull);

      await tester.tap(find.text('Secrets (1)'));
      await tester.pumpAndSettle();
      expect(find.text('jwt-key'), findsOneWidget);
    },
  );

  testWidgets('SwarmDetailView shows an attention banner for a down swarm', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          swarmsProvider.overrideWith(
            () => _FakeSwarms(const [
              SwarmListItem(
                id: 'sw-1',
                name: 'Production Swarm',
                serverIds: ['srv-1'],
                state: SwarmState.down,
                error: 'manager unreachable',
              ),
            ]),
          ),
          swarmDetailProvider('sw-1').overrideWith(
            (_) async => throw Exception('boom'),
          ),
          swarmServicesProvider('sw-1').overrideWith((_) async => const []),
          swarmNodesProvider('sw-1').overrideWith((_) async => const []),
          swarmTasksProvider('sw-1').overrideWith((_) async => const []),
          swarmConfigsProvider('sw-1').overrideWith((_) async => const []),
          swarmSecretsProvider('sw-1').overrideWith((_) async => const []),
        ],
        child: const MaterialApp(
          home: SwarmDetailView(
            swarmId: 'sw-1',
            swarmName: 'Production Swarm',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Swarm is down: manager unreachable'), findsOneWidget);
    // Falls back to the list item's server ids when the detail load fails.
    expect(find.text('srv-1'), findsOneWidget);
  });
}
