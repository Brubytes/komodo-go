import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:komodo_go/features/containers/data/repositories/container_repository.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/data/repositories/deployment_repository.dart';
import 'package:komodo_go/features/notifications/data/models/resource_target.dart';
import 'package:komodo_go/features/notifications/data/repositories/notifications_repository.dart';
import 'package:komodo_go/features/stacks/data/repositories/stack_repository.dart';
import 'package:komodo_go/shared/docker/container_health.dart';

import '../../support/backend_test_config.dart';
import '../../support/backend_test_helpers.dart';

/// Komodo Core 2.4 features against a real 2.4 Core with a connected
/// Periphery: unhealthy deployments and container health, stack services
/// that were never deployed, no-op updates, and canceling a deploy.
///
/// Containers are run on the first server (Core's own Periphery), so this
/// needs Docker there and pulls `busybox`.
void registerKomodo24ContractTests() {
  final config = BackendTestConfig.fromEnvironment();
  final missingConfigReason = config == null
      ? 'Set KOMODO_TEST_BASE_URL, KOMODO_TEST_API_KEY, and '
            'KOMODO_TEST_API_SECRET to run backend tests.'
      : null;
  final isV24 =
      config != null &&
      KomodoCoreVersion.parse(config.coreVersion).isAtLeast(2, 4, 0);

  group(
    'Komodo 2.4 features (real backend)',
    () {
      late KomodoApiClient client;
      late StackRepository stacks;
      late DeploymentRepository deployments;
      late String serverId;
      late String prefix;

      setUp(() async {
        final cfg = requireConfig(config);
        await resetBackendIfConfigured(cfg);
        client = buildTestClient(cfg, RpcRecorder());
        stacks = StackRepository(client);
        deployments = DeploymentRepository(client);
        final servers = await client.read(
          const RpcRequest(type: 'ListServers', params: <String, dynamic>{}),
        );
        serverId = (servers as List)
            .cast<Map<String, dynamic>>()
            .first['id']
            .toString();
        prefix = 'zz-k24-${_token(Random())}';
      });

      /// Runs an execute RPC and waits for its Update to finish.
      Future<Map<String, dynamic>> run(
        String type,
        Map<String, dynamic> params, {
        Duration timeout = const Duration(seconds: 120),
      }) async {
        final response = await client.execute(
          RpcRequest(type: type, params: params),
        );
        final id = readUpdateId(response);
        expect(id, isNotNull, reason: '$type returned no Update');
        final update = await waitForUpdateCompletion(
          client,
          id!,
          timeout: timeout,
        );
        expect(update, isNotNull, reason: '$type did not finish in time');
        return update!;
      }

      Future<T> eventually<T>(
        Future<T?> Function() probe, {
        Duration timeout = const Duration(seconds: 90),
        String what = 'condition',
      }) async {
        final stopwatch = Stopwatch()..start();
        while (stopwatch.elapsed < timeout) {
          final value = await probe();
          if (value != null) return value;
          await Future<void>.delayed(const Duration(seconds: 2));
        }
        fail('Timed out waiting for $what');
      }

      test(
        'failing healthcheck: deployment Unhealthy, container health',
        () async {
          final name = '$prefix-dep';
          String? id;
          try {
            final created = await client.write(
              RpcRequest(
                type: 'CreateDeployment',
                params: <String, dynamic>{
                  'name': name,
                  'config': <String, dynamic>{
                    'server_id': serverId,
                    'image': <String, dynamic>{
                      'type': 'Image',
                      'params': <String, dynamic>{'image': 'busybox:1.37'},
                    },
                    'command': 'sleep 3600',
                    'extra_args': <String>[
                      '--health-cmd=false',
                      '--health-interval=1s',
                      '--health-retries=1',
                    ],
                  },
                },
              ),
            );
            id = readIdFromMap(created as Map<String, dynamic>);

            // 2.4 config field: round-trips, on by default.
            final detail = expectRight(await deployments.getDeployment(id));
            expect(detail.config?.sendUnhealthyAlerts, isTrue);
            expectRight(
              await deployments.updateDeploymentConfig(
                deploymentId: id,
                partialConfig: <String, dynamic>{
                  'send_unhealthy_alerts': false,
                },
              ),
            );
            expect(
              expectRight(
                await deployments.getDeployment(id),
              ).config?.sendUnhealthyAlerts,
              isFalse,
            );

            final deployed = await run('Deploy', <String, dynamic>{
              'deployment': id,
            });
            expect(deployed['success'], isTrue);

            final deploymentId = id;
            final state = await eventually(
              what: 'deployment state Unhealthy',
              () async {
                final listed = expectRight(
                  await deployments.listDeployments(),
                ).firstWhere((d) => d.id == deploymentId);
                final state = listed.info?.state;
                return state == DeploymentState.unhealthy ? state : null;
              },
            );
            expect(state.isRunning, isTrue);

            final containers = expectRight(
              await ContainerRepository(client).listDockerContainers(serverId),
            );
            final container = containers.firstWhere((c) => c.name == name);
            expect(container.health, ContainerHealth.unhealthy);
          } finally {
            if (id != null) {
              try {
                await run('DestroyDeployment', <String, dynamic>{
                  'deployment': id,
                });
              } on Object catch (_) {}
              await client.write(
                RpcRequest(
                  type: 'DeleteDeployment',
                  params: <String, dynamic>{'id': id},
                ),
              );
            }
          }
        },
        timeout: const Timeout(Duration(minutes: 4)),
      );

      test(
        'stack: force_recreate, no-op updates, not_deployed services',
        () async {
          final name = '$prefix-stack';
          const upOnly =
              'services:\n'
              '  up:\n'
              '    image: busybox:1.37\n'
              '    command: sleep 3600\n';
          String? id;
          try {
            final created = await client.write(
              RpcRequest(
                type: 'CreateStack',
                params: <String, dynamic>{
                  'name': name,
                  'config': <String, dynamic>{
                    'server_id': serverId,
                    'file_contents': upOnly,
                  },
                },
              ),
            );
            id = readIdFromMap(created as Map<String, dynamic>);
            final stackId = id;

            final defaults = expectRight(await stacks.getStack(stackId)).config;
            expect(defaults.forceRecreate, isFalse);
            expect(defaults.sendUnhealthyAlerts, isTrue);
            expectRight(
              await stacks.updateStackConfig(
                stackId: stackId,
                partialConfig: <String, dynamic>{'force_recreate': true},
              ),
            );
            expect(
              expectRight(await stacks.getStack(stackId)).config.forceRecreate,
              isTrue,
            );

            final deployed = await run('DeployStack', <String, dynamic>{
              'stack': stackId,
            });
            expect(deployed['success'], isTrue);

            // Nothing changed since the deploy above: recorded as no-op.
            final ifChanged = await run(
              'DeployStackIfChanged',
              <String, dynamic>{'stack': stackId},
            );
            expect(ifChanged['no_op'], isTrue);
            final noOpId = readUpdateId(ifChanged);

            final notifications = NotificationsRepository(client);
            final query = <String, dynamic>{
              'target.type': ResourceTargetType.stack.apiType,
              'target.id': stackId,
            };
            final all = expectRight(
              await notifications.listUpdates(page: 0, query: query),
            ).updates;
            final noOp = all.firstWhere((u) => u.id == noOpId);
            expect(noOp.noOp, isTrue);
            final hidden = expectRight(
              await notifications.listUpdates(
                page: 0,
                query: query,
                hideNoOps: true,
              ),
            ).updates;
            expect(hidden.any((u) => u.id == noOpId), isFalse);
            expect(hidden.any((u) => u.operation == 'DeployStack'), isTrue);

            // A service added to the files after the last deploy is listed
            // as not deployed (2.4 lists every service in the files).
            expectRight(
              await stacks.updateStackConfig(
                stackId: stackId,
                partialConfig: <String, dynamic>{
                  'file_contents':
                      '$upOnly  later:\n'
                      '    image: busybox:1.37\n'
                      '    command: sleep 3600\n',
                },
              ),
            );
            final services = await eventually(
              what: 'service "later" listed',
              () async {
                final services = expectRight(
                  await stacks.listStackServices(stackId),
                );
                return services.any((s) => s.service == 'later')
                    ? services
                    : null;
              },
            );
            final later = services.firstWhere((s) => s.service == 'later');
            expect(later.notDeployed, isTrue);
            expect(later.container, isNull);
            final up = services.firstWhere((s) => s.service == 'up');
            expect(up.notDeployed, isFalse);
            expect(up.container, isNotNull);
          } finally {
            if (id != null) {
              try {
                await run('DestroyStack', <String, dynamic>{'stack': id});
              } on Object catch (_) {}
              await client.write(
                RpcRequest(
                  type: 'DeleteStack',
                  params: <String, dynamic>{'id': id},
                ),
              );
            }
          }
        },
        timeout: const Timeout(Duration(minutes: 4)),
      );

      test(
        'CancelStackDeploy stops a deploy in progress',
        () async {
          final name = '$prefix-cancel';
          String? id;
          try {
            final created = await client.write(
              RpcRequest(
                type: 'CreateStack',
                params: <String, dynamic>{
                  'name': name,
                  'config': <String, dynamic>{
                    'server_id': serverId,
                    'file_contents':
                        'services:\n'
                        '  web:\n'
                        '    image: busybox:1.37\n'
                        '    command: sleep 3600\n',
                    // Keeps the deploy busy long enough to cancel it.
                    'pre_deploy': <String, dynamic>{
                      'path': '',
                      'command': 'sleep 60',
                    },
                  },
                },
              ),
            );
            id = readIdFromMap(created as Map<String, dynamic>);
            final stackId = id;

            final stopwatch = Stopwatch()..start();
            final deploy = await client.execute(
              RpcRequest(
                type: 'DeployStack',
                params: <String, dynamic>{'stack': stackId},
              ),
            );
            final deployUpdateId = readUpdateId(deploy)!;
            // Let the deploy reach its pre-deploy command.
            await Future<void>.delayed(const Duration(seconds: 3));

            expectRight(await stacks.cancelStackDeploy(stackId));

            final finished = await waitForUpdateCompletion(
              client,
              deployUpdateId,
              timeout: const Duration(seconds: 50),
            );
            expect(
              finished,
              isNotNull,
              reason: 'the deploy should end well before its 60s pre-deploy',
            );
            expect(finished!['success'], isFalse);
            expect(stopwatch.elapsed, lessThan(const Duration(seconds: 55)));
          } finally {
            if (id != null) {
              try {
                await run('DestroyStack', <String, dynamic>{'stack': id});
              } on Object catch (_) {}
              await client.write(
                RpcRequest(
                  type: 'DeleteStack',
                  params: <String, dynamic>{'id': id},
                ),
              );
            }
          }
        },
        timeout: const Timeout(Duration(minutes: 3)),
      );
    },
    skip:
        missingConfigReason ??
        config?.skipReason() ??
        (isV24 ? null : 'Set KOMODO_TEST_CORE_VERSION=2.4.0 or newer.'),
  );
}

void main() => registerKomodo24ContractTests();

String _token(Random random) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return List.generate(6, (_) => chars[random.nextInt(chars.length)]).join();
}
