import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/swarms/data/models/swarm.dart';
import 'package:komodo_go/features/swarms/data/repositories/swarm_repository.dart';

import '../../support/backend_test_config.dart';
import '../../support/backend_test_helpers.dart';

void main() {
  final config = BackendTestConfig.fromEnvironment();
  final missingConfigReason = config == null
      ? 'Set KOMODO_TEST_BASE_URL, KOMODO_TEST_API_KEY, and '
            'KOMODO_TEST_API_SECRET to run backend tests.'
      : null;

  group(
    'Docker Swarm (real backend)',
    () {
      late KomodoApiClient client;
      late SwarmRepository repository;

      setUp(() {
        client = buildTestClient(requireConfig(config), RpcRecorder());
        repository = SwarmRepository(client);
      });

      test(
        'reads swarm detail, nodes, services, tasks, configs, secrets & logs',
        () async {
          final swarms = _expectRight(await repository.listSwarms());
          if (swarms.isEmpty) return;

          final swarmId = swarms.first.id;
          final detail = _expectRight(await repository.getSwarm(swarmId));
          expect(detail.name, isNotEmpty);

          final nodes = _expectRight(await repository.listNodes(swarmId));
          expect(nodes, isNotEmpty);
          expect(nodes.first.hostname, isNotEmpty);

          final services = _expectRight(await repository.listServices(swarmId));
          if (services.isNotEmpty) {
            // Komodo serializes SwarmServiceListItem with PascalCase keys
            // (`Mode`, `State`, `RunningTasks`, `DesiredTasks`). A key
            // mismatch would leave these at their defaults.
            for (final service in services) {
              expect(
                service.mode,
                isIn(const [
                  'Replicated',
                  'Global',
                  'ReplicatedJob',
                  'GlobalJob',
                ]),
                reason: 'Mode of ${service.name}',
              );
              expect(
                service.state,
                isNot(SwarmState.unknown),
                reason: 'State of ${service.name}',
              );
              expect(service.runningTasks, greaterThanOrEqualTo(0));
              expect(service.desiredTasks, greaterThanOrEqualTo(0));
            }
            expect(
              services.any((s) => s.desiredTasks > 0 || s.runningTasks > 0),
              isTrue,
              reason: 'RunningTasks/DesiredTasks were not parsed',
            );

            final svc = services.first;
            final inspected = _expectRight(
              await repository.inspectService(
                swarmIdOrName: swarmId,
                service: svc.name,
              ),
            );
            expect(inspected, isNotEmpty);

            final log = _expectRight(
              await repository.getServiceLog(
                swarmIdOrName: swarmId,
                service: svc.name,
                tail: 20,
              ),
            );
            expect(log.success, isTrue);
          }

          final tasks = _expectRight(await repository.listTasks(swarmId));
          expect(tasks, isA<List<Object?>>());

          final configs = _expectRight(await repository.listConfigs(swarmId));
          expect(configs, isA<List<Object?>>());

          final secrets = _expectRight(await repository.listSecrets(swarmId));
          expect(secrets, isA<List<Object?>>());
        },
      );

      test(
        'creates and removes a Swarm config and updates node availability',
        () async {
          final swarms = _expectRight(await repository.listSwarms());
          if (swarms.isEmpty) return;
          final swarmId = swarms.first.id;
          final nodes = _expectRight(await repository.listNodes(swarmId));
          if (nodes.isEmpty) return;

          final cfgName = 'contract-cfg-${_randomToken(Random())}';
          var created = false;
          try {
            _expectRight(
              await repository.createConfig(
                swarmIdOrName: swarmId,
                name: cfgName,
                data: 'mode=contract\n',
              ),
            );
            created = true;

            _expectRight(
              await repository.updateNodeAvailability(
                swarmIdOrName: swarmId,
                node: nodes.first.id,
                availability: nodes.first.availability.isNotEmpty
                    ? nodes.first.availability
                    : 'active',
              ),
            );
          } finally {
            if (created) {
              _expectRight(
                await repository.removeConfigs(
                  swarmIdOrName: swarmId,
                  configs: [cfgName],
                ),
              );
            }
          }
        },
      );
    },
    skip: missingConfigReason ?? config?.skipReason(),
  );
}

T _expectRight<T>(Either<Failure, T> result) =>
    result.fold((f) => fail('Expected success, got $f'), (v) => v);

String _randomToken(Random random) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return List.generate(6, (_) => chars[random.nextInt(chars.length)]).join();
}
