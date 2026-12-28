import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/swarms/data/models/swarm.dart';
import 'package:komodo_go/features/swarms/data/repositories/swarm_repository.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements KomodoApiClient {
  @override
  KomodoApiCapabilities get capabilities => KomodoApiCapabilities.v23;
}

class _FakeRpcRequest extends Fake implements RpcRequest<dynamic>;

T _right<T>(Either<Failure, T> result) =>
    result.fold((f) => fail('Expected Right, got $f'), (v) => v);

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeRpcRequest());
  });

  group('SwarmRepository', () {
    late _MockApiClient client;
    late SwarmRepository repository;

    setUp(() {
      client = _MockApiClient();
      repository = SwarmRepository(client);
    });

    test(
      'parses swarms, nodes, services, tasks, configs, secrets, and logs',
      () async {
        when(() => client.read(any())).thenAnswer(
          (_) async => [
            {
              'id': 'sw-1',
              'name': 'Prod Swarm',
              'info': {
                'server_ids': ['srv-1'],
                'state': 'Healthy',
              },
            },
          ],
        );
        final swarms = _right(await repository.listSwarms());
        expect(swarms.single.state, SwarmState.healthy);
        expect(swarms.single.serverIds, ['srv-1']);

        when(() => client.read(any())).thenAnswer(
          (_) async => [
            {
              'ID': 'n-1',
              'Hostname': 'node-1',
              'Role': 'manager',
              'Availability': 'active',
              'State': 'ready',
              'ManagerAddr': '10.0.0.1:2377',
            },
          ],
        );
        final nodes = _right(await repository.listNodes('sw-1'));
        expect(nodes.single.isManager, isTrue);
        expect(nodes.single.isReady, isTrue);

        when(() => client.read(any())).thenAnswer(
          (_) async => [
            {
              'ID': 'svc-1',
              'Name': 'web',
              'Image': 'nginx:1.27@sha256:abc123',
              'Mode': 'Replicated',
              'Replicas': 2,
              'RunningTasks': 2,
              'DesiredTasks': 2,
              'State': 'Healthy',
            },
          ],
        );
        final services = _right(await repository.listServices('sw-1'));
        expect(services.single.shortImage, 'nginx:1.27');
        expect(services.single.runningTasks, 2);

        when(() => client.read(any())).thenAnswer(
          (_) async => {'stdout': 'hello\n', 'stderr': '', 'success': true},
        );
        final log = _right(
          await repository.getServiceLog(swarmIdOrName: 'sw-1', service: 'web'),
        );
        expect(log.combinedOutput, 'hello');
      },
    );

    test(
      'executes node availability, config, secret, and service removal',
      () async {
        when(
          () => client.execute(any()),
        ).thenAnswer((_) async => <String, dynamic>{});

        _right(
          await repository.updateNodeAvailability(
            swarmIdOrName: 'sw-1',
            node: 'n-1',
            availability: 'drain',
          ),
        );
        _right(
          await repository.createConfig(
            swarmIdOrName: 'sw-1',
            name: 'cfg-1',
            data: 'k=v',
          ),
        );
        _right(
          await repository.removeConfigs(
            swarmIdOrName: 'sw-1',
            configs: ['cfg-1'],
          ),
        );
        _right(
          await repository.createSecret(
            swarmIdOrName: 'sw-1',
            name: 'sec-1',
            data: 'pw',
          ),
        );
        _right(
          await repository.removeSecrets(
            swarmIdOrName: 'sw-1',
            secrets: ['sec-1'],
          ),
        );
        _right(
          await repository.removeServices(
            swarmIdOrName: 'sw-1',
            services: ['web'],
          ),
        );

        final captured = verify(() => client.execute(captureAny())).captured
            .cast<RpcRequest<dynamic>>();
        expect(captured.map((r) => r.type).toList(), [
          'UpdateSwarmNode',
          'CreateSwarmConfig',
          'RemoveSwarmConfigs',
          'CreateSwarmSecret',
          'RemoveSwarmSecrets',
          'RemoveSwarmServices',
        ]);
      },
    );
  });

  group('SwarmRepository operations', () {
    late _MockApiClient client;
    late SwarmRepository repository;

    setUp(() {
      client = _MockApiClient();
      repository = SwarmRepository(
        client,
        updateWaitTimeout: const Duration(milliseconds: 5),
        updatePollInterval: const Duration(milliseconds: 1),
      );
      when(() => client.execute(any())).thenAnswer(
        (_) async => {'id': 'u1', 'status': 'InProgress', 'success': false},
      );
    });

    Future<Either<Failure, UpdateOutcome>> remove() =>
        repository.removeServices(swarmIdOrName: 'sw-1', services: ['web']);

    test('reports an operation that fails while running', () async {
      when(() => client.read(any())).thenAnswer(
        (_) async => {
          'id': 'u1',
          'status': 'Complete',
          'success': false,
          'logs': [
            {'success': false, 'stderr': 'service is in use'},
          ],
        },
      );

      final failure = (await remove()).fold((f) => f, (_) => null);
      expect(failure?.displayMessage, contains('service is in use'));
    });

    test('reports success only when the update finished', () async {
      when(() => client.read(any())).thenAnswer(
        (_) async => {'id': 'u1', 'status': 'Complete', 'success': true},
      );
      expect(_right(await remove()), UpdateOutcome.completed);

      when(() => client.read(any())).thenAnswer(
        (_) async => {'id': 'u1', 'status': 'InProgress'},
      );
      expect(_right(await remove()), UpdateOutcome.started);
    });
  });
}
