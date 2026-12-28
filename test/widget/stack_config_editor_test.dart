import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/composition/stacks/stack_config_editor.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/widgets/menus/komodo_select_menu_field.dart';
import 'package:komodo_go/features/providers/data/models/docker_registry_account.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(AppSyntaxHighlight.ensureInitialized);

  for (final missing in [false, true]) {
    testWidgets(
      'missing selection warnings require a stored value ($missing)',
      (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: StackConfigEditorContent(
                  stackIdOrName: 'qa',
                  initialConfig: StackConfig(
                    serverId: missing ? 'missing' : '',
                    registryAccount: missing ? 'missing' : '',
                    linkedRepo: missing ? 'missing' : '',
                    repo: 'owner/repo',
                  ),
                  servers: const [Server(id: 'server', name: 'Local')],
                  repos: const [
                    RepoListItem(
                      id: 'repo',
                      name: 'Repo',
                      info: RepoListItemInfo(),
                    ),
                  ],
                  registryAccounts: const [
                    DockerRegistryAccount(
                      id: 'registry',
                      domain: 'docker.io',
                      username: 'qa',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final warnings = find.textContaining(
          'Current value not found',
          skipOffstage: false,
        );
        expect(warnings, missing ? findsNWidgets(2) : findsNothing);
        expect(
          find.text(
            'Current registry account is not in the account list.',
            skipOffstage: false,
          ),
          missing ? findsOneWidget : findsNothing,
        );
      },
    );
  }

  testWidgets('additional env files are written as {path, track} objects', (
    tester,
  ) async {
    final key = GlobalKey<StackConfigEditorContentState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StackConfigEditorContent(
              key: key,
              stackIdOrName: 'qa',
              initialConfig: const StackConfig(
                additionalEnvFiles: [
                  StackAdditionalEnvFile(path: 'keep.env', track: false),
                  StackAdditionalEnvFile(path: 'drop.env'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final state = key.currentState!;
    expect(
      state.buildPartialConfigParams(),
      isNot(contains('additional_env_files')),
    );

    final fields = state.debugAdditionalEnvFileControllers;
    expect(fields.map((c) => c.text), ['keep.env', 'drop.env']);
    fields[1].text = 'new.env';

    expect(state.buildPartialConfigParams()['additional_env_files'], [
      {'path': 'keep.env', 'track': false},
      {'path': 'new.env', 'track': true},
    ]);
  });

  Future<StackConfigEditorContentState> pumpEditor(
    WidgetTester tester,
    StackConfig config, {
    List<DockerRegistryAccount> accounts = const [],
    List<RepoListItem> repos = const [],
    String gitProvider = '',
  }) async {
    final key = GlobalKey<StackConfigEditorContentState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StackConfigEditorContent(
              key: key,
              stackIdOrName: 'qa',
              initialConfig: config,
              webhookBaseUrl: 'https://komodo.example.com/',
              gitProvider: gitProvider,
              registryAccounts: accounts,
              repos: repos,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return key.currentState!;
  }

  // The fields sit in collapsed sections, so drive the menu's callback.
  void select<T>(WidgetTester tester, String label, String item) {
    final field = tester
        .widgetList<KomodoSelectMenuField<T>>(
          find.byWidgetPredicate(
            (w) => w is KomodoSelectMenuField<T>,
            skipOffstage: false,
          ),
        )
        .singleWhere((w) => w.decoration.labelText == label);
    field.onChanged!(field.items.singleWhere((i) => i.label == item).value);
  }

  const accounts = [
    DockerRegistryAccount(id: 'id-1', domain: 'ghcr.io', username: 'octo'),
    DockerRegistryAccount(id: 'id-2', domain: 'docker.io', username: 'octo'),
  ];

  testWidgets('registry accounts are saved as domain and username', (
    tester,
  ) async {
    final state = await pumpEditor(
      tester,
      const StackConfig(),
      accounts: accounts,
    );

    select<({String domain, String username})>(
      tester,
      'Registry account',
      'docker.io · octo',
    );

    expect(state.buildPartialConfigParams(), {
      'registry_provider': 'docker.io',
      'registry_account': 'octo',
    });
  });

  testWidgets('a registry set in the web UI is recognised and can be cleared', (
    tester,
  ) async {
    final state = await pumpEditor(
      tester,
      const StackConfig(registryProvider: 'ghcr.io', registryAccount: 'octo'),
      accounts: accounts,
    );
    expect(state.buildPartialConfigParams(), isEmpty);
    expect(
      find.text('ghcr.io · octo', skipOffstage: false),
      findsOneWidget,
    );

    select<({String domain, String username})>(
      tester,
      'Registry account',
      'None',
    );

    expect(state.buildPartialConfigParams(), {
      'registry_provider': '',
      'registry_account': '',
    });
  });

  testWidgets('a repo left on a files-on-host stack is not touched', (
    tester,
  ) async {
    final state = await pumpEditor(
      tester,
      const StackConfig(filesOnHost: true, repo: 'owner/repo', linkedRepo: 'r'),
    );

    expect(state.buildPartialConfigParams(), isEmpty);
  });

  testWidgets('the linked repo can be removed', (tester) async {
    final state = await pumpEditor(
      tester,
      const StackConfig(linkedRepo: 'repo'),
      repos: const [
        RepoListItem(id: 'repo', name: 'Repo', info: RepoListItemInfo()),
      ],
    );

    select<String>(tester, 'Repo', 'None');

    expect(state.buildPartialConfigParams()['linked_repo'], '');
  });

  for (final (provider, listener) in [
    ('', 'github'),
    ('github.com', 'github'),
    ('gitlab.example.com', 'gitlab'),
  ]) {
    testWidgets('webhook URL uses the $listener listener for "$provider"', (
      tester,
    ) async {
      await pumpEditor(
        tester,
        const StackConfig(repo: 'owner/repo'),
        gitProvider: provider,
      );

      expect(
        find.byWidgetPredicate(
          (w) =>
              w is EditableText &&
              w.controller.text ==
                  'https://komodo.example.com/listener/$listener/stack/qa/deploy',
          skipOffstage: false,
        ),
        findsOneWidget,
      );
    });
  }
}
