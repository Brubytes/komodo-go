import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/settings/auto_update_review_view.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/storage/secure_storage_service.dart';
import 'package:komodo_go/features/deployments/data/repositories/deployment_repository.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/data/repositories/stack_repository.dart';
import 'package:komodo_go/shared/resources/data/update_control_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockStackRepository extends Mock implements StackRepository;

class _MockDeploymentRepository extends Mock implements DeploymentRepository;

class _MockUpdateControlRepository extends Mock
    implements UpdateControlRepository;

StackListItem _stack(
  String id, {
  String swarmId = '',
  bool allServices = false,
}) => StackListItem.fromJson(<String, dynamic>{
  'id': id,
  'name': 'Stack $id',
  'info': <String, dynamic>{
    'swarm_id': swarmId,
    'auto_update_all_services': allServices,
    'state': 'running',
    'services': [
      {'service': 'web', 'image': 'web:1', 'update_available': true},
      {'service': 'db', 'image': 'db:1', 'update_available': false},
    ],
  },
});

void main() {
  late _MockStackRepository stacks;
  late _MockDeploymentRepository deployments;
  late _MockUpdateControlRepository control;

  setUp(() {
    stacks = _MockStackRepository();
    deployments = _MockDeploymentRepository();
    control = _MockUpdateControlRepository();
    when(
      () => deployments.listUpdateCandidates(),
    ).thenAnswer((_) async => const Right([]));
    when(
      () => stacks.deployStack(any(), services: any(named: 'services')),
    ).thenAnswer((_) async => const Right(null));
    when(
      () => control.checkGlobalCandidates(),
    ).thenAnswer((_) async => const Right(null));
  });

  void whenCandidates(List<StackListItem> items) => when(
    () => stacks.listUpdateCandidates(),
  ).thenAnswer((_) async => Right(items));

  Future<void> pumpView(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          stackRepositoryProvider.overrideWithValue(stacks),
          deploymentRepositoryProvider.overrideWithValue(deployments),
          updateControlRepositoryProvider.overrideWithValue(control),
        ],
        child: const MaterialApp(home: AutoUpdateReviewView()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('deploys the services whose image has an update', (tester) async {
    whenCandidates([_stack('a'), _stack('swarm', swarmId: 'sw-1')]);
    await pumpView(tester);

    await tester.ensureVisible(find.text('Deploy selected (2)'));
    await tester.tap(find.text('Deploy selected (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deploy'));
    await tester.pumpAndSettle();

    verify(() => stacks.deployStack('a', services: ['web'])).called(1);
    // Swarm stacks cannot be deployed per service.
    verify(() => stacks.deployStack('swarm')).called(1);
    verifyNever(() => stacks.deployStackIfChanged(any()));

    // Let the snack bar run out.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('redeploys the whole stack when it is set up that way', (
    tester,
  ) async {
    whenCandidates([_stack('a', allServices: true)]);
    await pumpView(tester);
    expect(find.textContaining('Redeploys the whole stack'), findsOneWidget);

    await tester.ensureVisible(find.text('Deploy selected (1)'));
    await tester.tap(find.text('Deploy selected (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deploy'));
    await tester.pumpAndSettle();

    verify(() => stacks.deployStack('a')).called(1);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('stops deploying when the connection changes', (tester) async {
    whenCandidates([_stack('a'), _stack('b')]);
    await pumpView(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AutoUpdateReviewView)),
    );
    when(
      () => stacks.deployStack('a', services: any(named: 'services')),
    ).thenAnswer((_) async {
      container
          .read(activeConnectionProvider.notifier)
          .active = ActiveConnectionData(
        connectionId: 'other',
        name: 'Other',
        credentials: const ApiCredentials(
          baseUrl: 'https://other.test',
          apiKey: 'k',
          apiSecret: 's',
        ),
        coreVersion: KomodoCoreVersion.parse('2.4.0'),
      );
      return const Right(null);
    });

    await tester.ensureVisible(find.text('Deploy selected (2)'));
    await tester.tap(find.text('Deploy selected (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deploy'));
    await tester.pump(const Duration(seconds: 1));

    verifyNever(
      () => stacks.deployStack('b', services: any(named: 'services')),
    );
  });

  testWidgets('a new check keeps deselected candidates deselected', (
    tester,
  ) async {
    whenCandidates([_stack('a'), _stack('b')]);
    await pumpView(tester);
    await tester.tap(find.text('Stack a'));
    await tester.pumpAndSettle();
    expect(find.text('Deploy selected (1)'), findsOneWidget);

    whenCandidates([_stack('a'), _stack('b'), _stack('c')]);
    await tester.ensureVisible(find.byKey(const ValueKey('global_check_now')));
    await tester.tap(find.byKey(const ValueKey('global_check_now')));
    await tester.pumpAndSettle();

    // Only the new candidate was added to the selection.
    expect(find.text('Deploy selected (2)'), findsOneWidget);
  });
}
