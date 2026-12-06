import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/features/builders/data/repositories/builder_repository.dart';
import 'package:komodo_go/features/servers/data/repositories/server_repository.dart';
import 'package:komodo_go/features/stacks/data/repositories/stack_repository.dart';
import 'package:komodo_go/features/syncs/data/repositories/sync_repository.dart';
import 'package:komodo_go/shared/resources/data/resource_management_repository.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';

import '../../support/backend_test_config.dart';
import '../../support/backend_test_helpers.dart';

void main() {
  final config = BackendTestConfig.fromEnvironment();
  final missingConfigReason = config == null
      ? 'Set KOMODO_TEST_BASE_URL, KOMODO_TEST_API_KEY, and '
            'KOMODO_TEST_API_SECRET to run backend tests.'
      : null;

  group(
    'Stack, Sync & Builder config gaps contract (real backend)',
    () {
      late KomodoApiClient client;
      late ResourceManagementRepository managementRepo;
      late StackRepository stackRepo;
      late SyncRepository syncRepo;
      late BuilderRepository builderRepo;
      late ServerRepository serverRepo;

      setUp(() {
        final recorder = RpcRecorder();
        client = buildTestClient(requireConfig(config), recorder);
        managementRepo = ResourceManagementRepository(client);
        stackRepo = StackRepository(client);
        syncRepo = SyncRepository(client);
        builderRepo = BuilderRepository(client);
        serverRepo = ServerRepository(client);
      });

      test(
        'Stack mode switch, pre/post deploy hooks, build_extra_args, skip_secret_interp, and RefreshStackCache',
        () async {
          final ts = DateTime.now().millisecondsSinceEpoch;
          final created = expectRight(
            await managementRepo.create(
              kind: ResourceKind.stacks,
              name: 'c5-stack-$ts',
              config: const <String, dynamic>{},
            ),
          );
          final stackId = created.id;

          try {
            final updated = expectRight(
              await stackRepo.updateStackConfig(
                stackId: stackId,
                partialConfig: <String, dynamic>{
                  'files_on_host': true,
                  'skip_secret_interp': true,
                  'build_extra_args': <String>['--no-cache', '--pull'],
                  'pre_deploy': <String, dynamic>{
                    'path': 'scripts',
                    'command': 'echo pre-deploy',
                  },
                  'post_deploy': <String, dynamic>{
                    'path': '.',
                    'command': 'echo post-deploy',
                  },
                },
              ),
            );

            expect(updated.config.filesOnHost, isTrue);
            expect(updated.config.skipSecretInterp, isTrue);
            expect(updated.config.buildExtraArgs, ['--no-cache', '--pull']);
            expect(updated.config.preDeploy.path, 'scripts');
            expect(updated.config.preDeploy.command.trim(), 'echo pre-deploy');
            expect(updated.config.postDeploy.path, '.');
            expect(
              updated.config.postDeploy.command.trim(),
              'echo post-deploy',
            );

            // RefreshStackCache RPC on /write succeeds cleanly
            expectRight(await stackRepo.refreshStackCache(stackId));

            // Switch back to UI Defined mode
            final uiStack = expectRight(
              await stackRepo.updateStackConfig(
                stackId: stackId,
                partialConfig: <String, dynamic>{
                  'files_on_host': false,
                  'file_contents':
                      'services:\n  web:\n    image: nginx:alpine\n',
                },
              ),
            );
            expect(uiStack.config.filesOnHost, isFalse);
            expect(uiStack.config.fileContents, contains('nginx:alpine'));
          } finally {
            await managementRepo.delete(
              kind: ResourceKind.stacks,
              id: stackId,
            );
          }
        },
      );

      test(
        'Sync parses variable_updates and user_group_updates from RefreshResourceSyncPending',
        () async {
          final ts = DateTime.now().millisecondsSinceEpoch;
          final created = expectRight(
            await managementRepo.create(
              kind: ResourceKind.syncs,
              name: 'c5-sync-$ts',
              config: <String, dynamic>{
                'include_resources': false,
                'include_variables': true,
                'include_user_groups': true,
                'file_contents':
                    '[[variable]]\nname = "C5_VAR_$ts"\nvalue = "v1"\n\n'
                    '[[user_group]]\nname = "c5-group-$ts"\neveryone = false\n',
              },
            ),
          );
          final syncId = created.id;

          try {
            final refreshed = expectRight(
              await syncRepo.refreshPending(syncId),
            );
            expect(refreshed.info.variableUpdates, hasLength(1));
            expect(refreshed.info.variableUpdates.first.name, 'C5_VAR_$ts');
            expect(
              refreshed.info.variableUpdates.first.proposed,
              contains('C5_VAR_$ts'),
            );

            expect(refreshed.info.userGroupUpdates, hasLength(1));
            expect(
              refreshed.info.userGroupUpdates.first.name,
              'c5-group-$ts',
            );
            expect(
              refreshed.info.userGroupUpdates.first.proposed,
              contains('c5-group-$ts'),
            );
          } finally {
            await managementRepo.delete(
              kind: ResourceKind.syncs,
              id: syncId,
            );
          }
        },
      );

      test(
        'Builder switches types (Url -> Aws with full fields -> Server)',
        () async {
          final ts = DateTime.now().millisecondsSinceEpoch;
          final servers = expectRight(await serverRepo.listServers());
          final serverId = servers.isNotEmpty ? servers.first.id : null;

          final created = expectRight(
            await managementRepo.create(
              kind: ResourceKind.builders,
              name: 'c5-builder-$ts',
              config: <String, dynamic>{
                'type': 'Url',
                'params': <String, dynamic>{
                  'address': 'https://builder-$ts.invalid:8120',
                },
              },
            ),
          );
          final builderId = created.id;

          try {
            // Switch Url -> Aws with all extended AWS config fields
            expectRight(
              await builderRepo.updateBuilderConfig(
                id: builderId,
                config: <String, dynamic>{
                  'type': 'Aws',
                  'params': <String, dynamic>{
                    'region': 'eu-central-1',
                    'instance_type': 'c6i.large',
                    'volume_gb': 60,
                    'ami_id': 'ami-0123456789abcdef0',
                    'subnet_id': 'subnet-abcdef12',
                    'security_group_ids': <String>['sg-111', 'sg-222'],
                    'key_pair_name': 'komodo-key',
                    'user_data': '#!/bin/bash\necho ready',
                    'port': 8120,
                    'use_https': true,
                    'assign_public_ip': true,
                    'use_public_ip': false,
                    'periphery_public_key': 'pub-key-c5',
                    'insecure_tls': false,
                    'secrets': <String>['NPM_TOKEN'],
                  },
                },
              ),
            );

            final awsJson = expectRight(
              await builderRepo.getBuilderJson(builderIdOrName: builderId),
            );
            final awsCfg = awsJson['config'] as Map<String, dynamic>;
            expect(awsCfg['type'], 'Aws');
            final awsParams = awsCfg['params'] as Map<String, dynamic>;
            expect(awsParams['ami_id'], 'ami-0123456789abcdef0');
            expect(awsParams['subnet_id'], 'subnet-abcdef12');
            expect(awsParams['security_group_ids'], ['sg-111', 'sg-222']);
            expect(awsParams['key_pair_name'], 'komodo-key');
            expect(awsParams['user_data'], '#!/bin/bash\necho ready');
            expect(awsParams['periphery_public_key'], 'pub-key-c5');
            expect(awsParams['insecure_tls'], isFalse);
            expect(awsParams['secrets'], ['NPM_TOKEN']);

            // Switch Aws -> Server when a live server exists
            if (serverId != null) {
              expectRight(
                await builderRepo.updateBuilderConfig(
                  id: builderId,
                  config: <String, dynamic>{
                    'type': 'Server',
                    'params': <String, dynamic>{
                      'server_ids': <String>[serverId],
                    },
                  },
                ),
              );
              final srvJson = expectRight(
                await builderRepo.getBuilderJson(builderIdOrName: builderId),
              );
              final srvCfg = srvJson['config'] as Map<String, dynamic>;
              expect(srvCfg['type'], 'Server');
              final srvParams = srvCfg['params'] as Map<String, dynamic>;
              expect(srvParams['server_ids'], [serverId]);
            }
          } finally {
            await builderRepo.deleteBuilder(id: builderId);
          }
        },
      );
    },
    skip: missingConfigReason,
  );
}
