import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/builders/builder_detail_view.dart';
import 'package:komodo_go/composition/stacks/stack_config_editor.dart';
import 'package:komodo_go/composition/syncs/advanced_sync_section.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/features/builders/data/repositories/builder_repository.dart';
import 'package:komodo_go/features/builders/presentation/providers/builders_provider.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/views/stack_detail/stack_action_bar.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockBuilderRepository extends Mock implements BuilderRepository;

class _StubServers extends Servers {
  _StubServers(this._servers);
  final List<Server> _servers;

  @override
  Future<List<Server>> build() async => _servers;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppSyntaxHighlight.ensureInitialized();
  });

  testWidgets(
    'StackConfigEditorContent switches source modes and edits hooks, build_extra_args, skip_secret_interp',
    (tester) async {
      final key = GlobalKey<StackConfigEditorContentState>();
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: StackConfigEditorContent(
                key: key,
                stackIdOrName: 'stack-1',
                initialConfig: const StackConfig(
                  fileContents: 'services:\n  web:\n    image: nginx:alpine\n',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch UI Defined -> Files on Host
      await tester.tap(find.text('Files on Host'));
      await tester.pumpAndSettle();
      expect(
        key.currentState!.buildPartialConfigParams()['files_on_host'],
        true,
      );

      // Switch Files on Host -> Git Repo and set repo
      await tester.tap(find.text('Git Repo'));
      await tester.pumpAndSettle();
      expect(
        key.currentState!.buildPartialConfigParams().containsKey(
          'files_on_host',
        ),
        isFalse,
      );

      // Toggle skip_secret_interp
      final skipSwitch = find.byKey(const ValueKey('stack_skip_secret_interp'));
      await tester.ensureVisible(skipSwitch);
      await tester.tap(skipSwitch);
      await tester.pumpAndSettle();
      expect(
        key.currentState!.buildPartialConfigParams()['skip_secret_interp'],
        true,
      );

      // Expand Deploy Hooks and enter pre_deploy + post_deploy
      final hooksCard = find.byKey(const ValueKey('stack_cfg_hooks'));
      await tester.ensureVisible(hooksCard);
      await tester.tap(find.text('Deploy Hooks'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('stack_pre_deploy_path')),
        'scripts',
      );
      await tester.enterText(
        find.byKey(const ValueKey('stack_pre_deploy_command')),
        './pre.sh',
      );
      await tester.enterText(
        find.byKey(const ValueKey('stack_post_deploy_command')),
        './post.sh',
      );
      await tester.pumpAndSettle();

      // Expand Advanced and add a build extra arg
      final advancedCard = find.byKey(const ValueKey('stack_cfg_advanced'));
      await tester.ensureVisible(advancedCard);
      await tester.tap(find.text('Advanced'));
      await tester.pumpAndSettle();

      final addBuildArg = find.byKey(const ValueKey('stack_add_build_arg'));
      await tester.ensureVisible(addBuildArg);
      await tester.tap(addBuildArg);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Build argument (e.g. --no-cache)'),
        '--no-cache',
      );
      await tester.pumpAndSettle();

      final params = key.currentState!.buildPartialConfigParams();
      expect(params['pre_deploy'], {'path': 'scripts', 'command': './pre.sh'});
      expect(params['post_deploy'], {'path': '', 'command': './post.sh'});
      expect(params['build_extra_args'], ['--no-cache']);
    },
  );

  testWidgets('StackActionBar exposes Refresh cache action', (tester) async {
    final actions = <StackAction>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StackActionBar(
            state: StackState.running,
            needsDeploy: false,
            onAction: actions.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    expect(find.text('Refresh cache'), findsOneWidget);

    await tester.tap(find.text('Refresh cache'));
    await tester.pumpAndSettle();
    expect(actions, [StackAction.refreshCache]);
  });

  testWidgets(
    'AdvancedSyncSection renders expandable variable & user-group diffs and multi-file picker',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const sync = KomodoResourceSync(
        id: 'sync-1',
        name: 'ops-sync',
        config: ResourceSyncConfig(
          resourcePath: ['resources/stacks.toml', 'resources/vars.toml'],
        ),
        info: ResourceSyncInfo(
          variableUpdates: [
            SyncDiffData(
              operation: SyncDiffOperation.update,
              name: 'API_LOG_LEVEL',
              current: 'value = "info"',
              proposed: 'value = "warn"',
            ),
          ],
          userGroupUpdates: [
            SyncDiffData(
              operation: SyncDiffOperation.create,
              name: 'platform-ops',
              proposed: '[[user_group]]\nname = "platform-ops"',
            ),
          ],
          remoteContents: [
            SyncFileContents(
              resourcePath: 'resources/stacks.toml',
              path: 'stacks.toml',
              contents: '[[stack]]\nname = "web"',
            ),
            SyncFileContents(
              resourcePath: 'resources/vars.toml',
              path: 'vars.toml',
              contents: '[[variable]]\nname = "API_LOG_LEVEL"',
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: AdvancedSyncSection(
                  syncResource: sync,
                  onUpdated: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Variable diff expands to show current + proposed TOML
      expect(find.text('Variable changes (1)'), findsOneWidget);
      await tester.tap(find.text('Update Variable'));
      await tester.pumpAndSettle();
      expect(find.text('value = "info"'), findsOneWidget);
      expect(find.text('value = "warn"'), findsOneWidget);

      // User group diff expands to show proposed TOML
      expect(find.text('User group changes (1)'), findsOneWidget);
      final groupTile = find.text('Create User Group');
      await tester.ensureVisible(groupTile);
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      expect(
        find.text('[[user_group]]\nname = "platform-ops"'),
        findsOneWidget,
      );

      // Multi-file picker switches between stacks.toml and vars.toml
      final editBtn = find.byKey(const ValueKey('edit_sync_file'));
      await tester.ensureVisible(editBtn);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('sync_file_picker')), findsOneWidget);
      expect(find.text('[[stack]]\nname = "web"'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('sync_file_picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('resources/vars.toml').last);
      await tester.pumpAndSettle();

      expect(find.text('[[variable]]\nname = "API_LOG_LEVEL"'), findsOneWidget);
    },
  );

  testWidgets(
    'BuilderDetailView edits full AWS fields and supports switching builder type',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _MockBuilderRepository();
      Map<String, dynamic>? savedConfig;
      when(
        () => repo.updateBuilderConfig(
          id: any(named: 'id'),
          config: any(named: 'config'),
        ),
      ).thenAnswer((invocation) async {
        savedConfig =
            invocation.namedArguments[#config] as Map<String, dynamic>?;
        return const Right(null);
      });

      final awsJson = <String, dynamic>{
        'id': 'b-aws',
        'name': 'AWS Pool',
        'description': 'Ephemeral EC2 builders',
        'template': false,
        'tags': ['prod'],
        'config': <String, dynamic>{
          'type': 'Aws',
          'params': <String, dynamic>{
            'region': 'eu-central-1',
            'instance_type': 'c6i.large',
            'volume_gb': 40,
            'ami_id': 'ami-111',
            'subnet_id': 'subnet-222',
            'security_group_ids': ['sg-aaa'],
            'key_pair_name': 'ops-key',
            'user_data': '#!/bin/bash\necho hi',
            'port': 8120,
            'use_https': true,
            'assign_public_ip': false,
            'use_public_ip': false,
            'periphery_public_key': 'pub-key-1',
            'insecure_tls': false,
            'secrets': ['NPM_TOKEN'],
            'git_providers': [
              {
                'domain': 'github.com',
                'https': true,
                'accounts': [
                  {'username': 'bot'},
                ],
              },
            ],
            'image_registries': [
              {
                'domain': 'ghcr.io',
                'accounts': [
                  {'username': 'bot'},
                ],
              },
            ],
          },
        },
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            builderRepositoryProvider.overrideWithValue(repo),
            builderJsonProvider('b-aws').overrideWith((ref) async => awsJson),
            komodoApiCapabilitiesProvider.overrideWithValue(
              KomodoApiCapabilities.v23AndNewer,
            ),
            serversProvider.overrideWith(
              () => _StubServers(const [Server(id: 'srv-1', name: 'Local')]),
            ),
          ],
          child: const MaterialApp(
            home: BuilderDetailView(builderIdOrName: 'b-aws'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ami-111'), findsOneWidget);
      expect(find.text('subnet-222'), findsOneWidget);
      expect(find.text('ops-key'), findsOneWidget);

      // Update AMI ID and save
      await tester.enterText(
        find.byKey(const ValueKey('builder_aws_ami_id')),
        'ami-999',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(savedConfig, isNotNull);
      expect(savedConfig!['type'], 'Aws');
      final params = savedConfig!['params'] as Map<String, dynamic>;
      expect(params['ami_id'], 'ami-999');
      expect(params['subnet_id'], 'subnet-222');
      expect(params['security_group_ids'], ['sg-aaa']);
      expect(params['key_pair_name'], 'ops-key');
      expect(params['secrets'], ['NPM_TOKEN']);
      expect(params.containsKey('git_providers'), isFalse);
      expect(params.containsKey('image_registries'), isFalse);

      // Switch builder type to URL and verify URL fields appear
      await tester.tap(find.text('URL'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('builder_url_address')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('builder_url_public_key')),
        findsOneWidget,
      );

      // Drain AppSnackBar auto-dismiss timer cleanly.
      await tester.pump(const Duration(seconds: 5));
    },
  );
}
