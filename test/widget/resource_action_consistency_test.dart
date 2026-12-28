import 'package:flutter_test/flutter_test.dart' hide Tags;
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/deployments/deployment_detail_sections.dart';
import 'package:komodo_go/composition/deployments/deployment_detail_view.dart';
import 'package:komodo_go/composition/deployments/deployments_list_view.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/menus/komodo_select_menu_field.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/data/repositories/deployment_repository.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_provider.dart';
import 'package:komodo_go/features/deployments/presentation/widgets/deployment_card.dart';
import 'package:komodo_go/features/providers/data/models/docker_registry_account.dart';
import 'package:komodo_go/features/providers/presentation/providers/docker_registry_provider.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/views/stack_detail/stack_action_bar.dart';
import 'package:komodo_go/features/stacks/presentation/views/stack_detail/stack_header.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_confirm.dart';
import 'package:komodo_go/features/tags/data/models/tag.dart';
import 'package:komodo_go/features/tags/presentation/providers/tags_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockDeploymentRepository extends Mock implements DeploymentRepository;

class _TestDeployments extends Deployments {
  _TestDeployments(this._items);
  final List<Deployment> _items;

  @override
  Future<List<Deployment>> build() async => _items;
}

class _TestServers extends Servers {
  @override
  Future<List<Server>> build() async => const [];
}

class _TestRegistries extends DockerRegistryAccounts {
  @override
  Future<List<DockerRegistryAccount>> build() async => const [];
}

class _TestTags extends Tags {
  @override
  Future<List<KomodoTag>> build() async => const [];
}

Deployment _deployment(
  String state, {
  bool update = false,
  String swarmId = '',
}) => Deployment.fromJson({
  'id': 'd1',
  'name': 'Web',
  'config': <String, dynamic>{},
  'info': {
    'state': state,
    'image': 'nginx',
    'update_available': update,
    'swarm_id': swarmId,
  },
});

StackListItem _stack(String state, {String swarmId = ''}) =>
    StackListItem.fromJson({
      'id': 's1',
      'name': 'App',
      'info': {'state': state, 'swarm_id': swarmId},
    });

List<String> _labels(List<DetailActionGroup> groups) => [
  for (final group in groups)
    for (final item in group.items) item.label,
];

void main() {
  setUpAll(AppSyntaxHighlight.ensureInitialized);

  Future<DetailActionBar> deploymentBar(
    WidgetTester tester,
    Deployment deployment,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: DeploymentActionBar(
            deployment: deployment,
            canCancelDeploy: true,
            onAction: (_) {},
          ),
        ),
      ),
    );
    return tester.widget(find.byType(DetailActionBar));
  }

  group('deployment action bar', () {
    testWidgets(
      'restart leads while running, deploy when it brings an update',
      (
        tester,
      ) async {
        var bar = await deploymentBar(tester, _deployment('running'));
        expect(bar.primary.label, 'Restart');
        expect(bar.secondary.map((b) => b.label), ['Redeploy', 'Stop']);

        bar = await deploymentBar(tester, _deployment('running', update: true));
        expect(bar.primary.label, 'Redeploy');
        expect(bar.secondary.map((b) => b.label), ['Restart', 'Stop']);
      },
    );

    testWidgets('a deploy in progress only offers to cancel it', (
      tester,
    ) async {
      final bar = await deploymentBar(tester, _deployment('deploying'));
      expect(bar.primary.onPressed, isNull);
      expect(bar.secondary.single.label, 'Cancel deploy');
      expect(bar.moreGroups, isEmpty);
      expect(
        deploymentMenuGroups(DeploymentState.deploying, (_) {}),
        isEmpty,
      );
    });

    testWidgets('Swarm mode hides what Core refuses', (tester) async {
      final bar = await deploymentBar(
        tester,
        _deployment('running', swarmId: 'sw'),
      );
      expect(bar.primary.label, 'Redeploy');
      expect(bar.secondary, isEmpty);
      for (final labels in [
        _labels(bar.moreGroups),
        _labels(
          deploymentMenuGroups(
            DeploymentState.running,
            (_) {},
            onSwarm: true,
          ),
        ),
      ]) {
        expect(labels, contains('Destroy'));
        expect(labels.join(' '), isNot(matches('Stop|Restart|Pause|Pull')));
      }
    });
  });

  testWidgets('Swarm mode hides container actions of stacks', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: StackActionBar(
            state: StackState.running,
            onSwarm: true,
            onAction: (_) {},
          ),
        ),
      ),
    );
    final bar = tester.widget<DetailActionBar>(find.byType(DetailActionBar));
    expect(bar.primary.label, 'Deploy');
    expect(bar.secondary, isEmpty);
    for (final labels in [
      _labels(bar.moreGroups),
      _labels(stackMenuGroups(StackState.running, (_) {}, onSwarm: true)),
    ]) {
      expect(labels, contains('Destroy'));
      expect(labels.join(' '), isNot(matches('Stop|Restart|Pause|Pull')));
    }
  });

  group('redeploying a running deployment asks first', () {
    late _MockDeploymentRepository repository;

    setUp(() {
      repository = _MockDeploymentRepository();
      when(() => repository.deploy('d1')).thenAnswer(
        (_) async => const Left(Failure.server(message: 'image not found')),
      );
    });

    Future<void> pump(WidgetTester tester, Widget home) async {
      final deployment = _deployment('running');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deploymentRepositoryProvider.overrideWithValue(repository),
            deploymentsProvider.overrideWith(
              () => _TestDeployments([deployment]),
            ),
            deploymentDetailProvider.overrideWith(
              (ref, id) async => deployment,
            ),
            serversProvider.overrideWith(_TestServers.new),
            dockerRegistryAccountsProvider.overrideWith(_TestRegistries.new),
            tagsProvider.overrideWith(_TestTags.new),
          ],
          child: MaterialApp(home: home),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> confirmAndExpectError(WidgetTester tester) async {
      await tester.pumpAndSettle();
      expect(find.text('Redeploy Web?'), findsOneWidget);
      verifyNever(() => repository.deploy('d1'));

      await tester.tap(find.widgetWithText(FilledButton, 'Redeploy').last);
      await tester.pumpAndSettle();
      verify(() => repository.deploy('d1')).called(1);
      expect(find.textContaining('image not found'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    testWidgets('from the detail screen', (tester) async {
      await pump(
        tester,
        const DeploymentDetailView(deploymentId: 'd1', deploymentName: 'Web'),
      );
      await tester.tap(find.text('Redeploy'));
      await confirmAndExpectError(tester);
    });

    testWidgets('from the list', (tester) async {
      await pump(tester, const DeploymentsListView());
      await tester.tap(find.byKey(const ValueKey('deployment_card_menu_d1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Redeploy'));
      await confirmAndExpectError(tester);
    });
  });

  group('stack deploy confirmation', () {
    for (final (state, needsDeploy, asks) in [
      (StackState.running, false, true),
      (StackState.unhealthy, false, true),
      (StackState.running, true, false),
      (StackState.down, false, false),
      (null, false, true),
    ]) {
      testWidgets('$state, needs deploy: $needsDeploy', (tester) async {
        bool? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => result = await confirmStackAction(
                  context,
                  action: StackAction.redeploy,
                  name: 'App',
                  state: state,
                  needsDeploy: needsDeploy,
                ),
                child: const Text('go'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('go'));
        await tester.pumpAndSettle();
        expect(
          find.text('Deploy App?'),
          asks ? findsOneWidget : findsNothing,
        );
        expect(result, asks ? isNull : isTrue);
      });
    }
  });

  test('new commits only count for a stack that is deployed', () {
    final stack = KomodoStack.fromJson({
      'id': 's1',
      'name': 'App',
      'config': {'repo': 'owner/repo'},
      'info': {'latest_hash': 'b', 'deployed_hash': 'a'},
    });
    bool needsDeploy(StackListItem? item) =>
        stackNeedsDeploy(stack: stack, listItem: item, updateCount: 0);

    expect(needsDeploy(_stack('running')), isTrue);
    expect(needsDeploy(_stack('down')), isFalse);
    expect(needsDeploy(null), isFalse);
  });

  testWidgets('deployment registry is saved as username', (tester) async {
    final key = GlobalKey<DeploymentConfigEditorContentState>();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DeploymentConfigEditorContent(
                key: key,
                initialConfig: const DeploymentConfig(
                  image: {
                    'type': 'Image',
                    'params': {'image': 'nginx'},
                  },
                ),
                imageLabel: 'nginx',
                registryAccounts: const [
                  DockerRegistryAccount(
                    id: 'id-1',
                    domain: 'ghcr.io',
                    username: 'octo',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = tester
        .widgetList<KomodoSelectMenuField<String>>(
          find.byType(KomodoSelectMenuField<String>, skipOffstage: false),
        )
        .singleWhere(
          (f) => f.items.any((item) => item.label == 'octo@ghcr.io'),
        );
    field.onChanged!(
      field.items.singleWhere((item) => item.label == 'octo@ghcr.io').value,
    );

    expect(key.currentState!.buildPartialConfigParams(), {
      'image_registry_account': 'octo',
    });
  });
}
