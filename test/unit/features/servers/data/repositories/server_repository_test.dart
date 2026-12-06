import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/api_exception.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/servers/data/models/server_docker.dart';
import 'package:komodo_go/features/servers/data/models/system_stats.dart';
import 'package:komodo_go/features/servers/data/repositories/server_repository.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements KomodoApiClient {
  KomodoApiCapabilities capabilitiesValue = KomodoApiCapabilities.v23AndNewer;

  @override
  KomodoApiCapabilities get capabilities => capabilitiesValue;
}

class _FakeRpcRequest extends Fake implements RpcRequest<dynamic>;

T _rightOrFail<T>(Either<Failure, T> result) => result.fold(
  (failure) => fail('Expected Right, got $failure'),
  (value) => value,
);

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeRpcRequest());
  });

  group('ServerRepository', () {
    late _MockApiClient client;
    late ServerRepository repository;

    setUp(() {
      client = _MockApiClient();
      repository = ServerRepository(
        client,
        updateWaitTimeout: const Duration(milliseconds: 50),
        updatePollInterval: const Duration(milliseconds: 5),
      );
    });

    RpcRequest<dynamic> capturedRead() =>
        verify(() => client.read(captureAny())).captured.single
            as RpcRequest<dynamic>;

    RpcRequest<dynamic> capturedWrite() =>
        verify(() => client.write(captureAny())).captured.single
            as RpcRequest<dynamic>;

    RpcRequest<dynamic> capturedExecute() =>
        verify(() => client.execute(captureAny())).captured.single
            as RpcRequest<dynamic>;

    test('listServers returns parsed servers', () async {
      when(() => client.read(any())).thenAnswer(
        (_) async => [
          {
            'id': 'server-1',
            'name': 'alpha',
            'info': {'state': 'Ok', 'address': '10.0.0.1'},
          },
        ],
      );

      final result = await repository.listServers();

      result.fold((failure) => fail('Expected servers, got $failure'), (
        servers,
      ) {
        expect(servers, hasLength(1));
        expect(servers.first.id, 'server-1');
        expect(servers.first.name, 'alpha');
      });
    });

    test('getServer maps unauthorized errors to auth failure', () async {
      when(
        () => client.read(any()),
      ).thenThrow(const ApiException(message: 'Unauthorized', statusCode: 401));

      final result = await repository.getServer('server-1');

      result.fold(
        (failure) => expect(failure, const Failure.auth()),
        (_) => fail('Expected auth failure'),
      );
    });

    test('listServers sends ListServers with exact query payload', () async {
      when(() => client.read(any())).thenAnswer((_) async => <dynamic>[]);

      await repository.listServers();

      final request = capturedRead();
      expect(request.type, 'ListServers');
      expect(request.params, <String, dynamic>{
        'query': <String, dynamic>{
          'terms': '',
          'names': <String>[],
          'templates': 'Include',
          'tags': <String>[],
          'tag_behavior': 'All',
          'specific': <String, dynamic>{},
        },
        'sort_by': 'Name',
        'sort_desc': false,
        'page': 0,
        'limit': 50,
      });
    });

    test('getServer sends GetServer with server param', () async {
      when(() => client.read(any())).thenAnswer(
        (_) async => <String, dynamic>{'id': 'server-1', 'name': 'alpha'},
      );

      final result = await repository.getServer('server-1');

      expect(_rightOrFail(result).name, 'alpha');

      final request = capturedRead();
      expect(request.type, 'GetServer');
      expect(request.params, <String, dynamic>{'server': 'server-1'});
    });

    test('getSystemStats sends GetSystemStats with server param', () async {
      when(
        () => client.read(any()),
      ).thenAnswer((_) async => <String, dynamic>{});

      final result = await repository.getSystemStats('server-1');

      _rightOrFail(result);

      final request = capturedRead();
      expect(request.type, 'GetSystemStats');
      expect(request.params, <String, dynamic>{'server': 'server-1'});
    });

    test('historical stats use API granularity and parse records', () async {
      when(() => client.read(any())).thenAnswer(
        (_) async => <String, dynamic>{
          'stats': [
            {
              'ts': 1710000000000,
              'cpu_perc': 12.5,
              'mem_used_gb': 4,
              'mem_total_gb': 8,
              'disk_used_gb': 50,
              'disk_total_gb': 100,
              'network_ingress_bytes': 2000,
              'network_egress_bytes': 1000,
              'disks': [
                {
                  'mount': '/',
                  'file_system': 'ext4',
                  'used_gb': 50,
                  'total_gb': 100,
                },
              ],
            },
          ],
          'next_page': 1,
        },
      );

      final result = await repository.getHistoricalSystemStats(
        serverIdOrName: 'server-1',
        granularity: ServerStatsGranularity.fiveMinutes,
      );

      final page = _rightOrFail(result);
      expect(page.nextPage, 1);
      expect(page.stats.single.memPercent, 50);
      expect(page.stats.single.disks.single.mount, '/');
      final request = capturedRead();
      expect(request.type, 'GetHistoricalServerStats');
      expect(request.params, <String, dynamic>{
        'server': 'server-1',
        'granularity': '5-min',
        'page': 0,
      });
    });

    test('listSystemProcesses parses process metrics', () async {
      when(() => client.read(any())).thenAnswer(
        (_) async => [
          {
            'pid': 42,
            'name': 'worker',
            'exe': '/usr/bin/worker',
            'cmd': ['worker', '--serve'],
            'cpu_perc': 8.5,
            'mem_mb': 128,
            'disk_read_kb': 20,
            'disk_write_kb': 10,
          },
        ],
      );

      final process = _rightOrFail(
        await repository.listSystemProcesses('server-1'),
      ).single;
      expect(process.pid, 42);
      expect(process.command, ['worker', '--serve']);
      expect(capturedRead().type, 'ListSystemProcesses');
    });

    test(
      'getSystemInformation sends GetSystemInformation with server param',
      () async {
        when(
          () => client.read(any()),
        ).thenAnswer((_) async => <String, dynamic>{});

        final result = await repository.getSystemInformation('server-1');

        _rightOrFail(result);

        final request = capturedRead();
        expect(request.type, 'GetSystemInformation');
        expect(request.params, <String, dynamic>{'server': 'server-1'});
      },
    );

    test('listDockerNetworks sends ListNetworks and parses names', () async {
      when(() => client.read(any())).thenAnswer(
        (_) async => [
          {'name': ' bridge '},
          {'other': 'ignored'},
          {'name': ''},
        ],
      );

      final result = await repository.listDockerNetworks('server-1');

      expect(_rightOrFail(result), ['bridge']);

      final request = capturedRead();
      expect(request.type, 'ListNetworks');
      expect(request.params, <String, dynamic>{'server': 'server-1'});
    });

    test('Komodo 2.2 lists networks with ListDockerNetworks', () async {
      client.capabilitiesValue = KomodoApiCapabilities.v22;
      when(() => client.read(any())).thenAnswer((_) async => <dynamic>[]);

      await repository.listDockerNetworks('server-1');

      expect(capturedRead().type, 'ListDockerNetworks');
    });

    test(
      'updateServerConfig sends UpdateServer via write with id and config',
      () async {
        when(() => client.write(any())).thenAnswer(
          (_) async => <String, dynamic>{'id': 'server-1', 'name': 'alpha'},
        );

        final result = await repository.updateServerConfig(
          serverId: 'server-1',
          partialConfig: {'address': 'https://periphery:8120'},
        );

        expect(_rightOrFail(result).id, 'server-1');

        final request = capturedWrite();
        expect(request.type, 'UpdateServer');
        expect(request.params, <String, dynamic>{
          'id': 'server-1',
          'config': {'address': 'https://periphery:8120'},
        });
        verifyNever(() => client.execute(any()));
      },
    );

    test(
      'listImages, inspectImage, and listImageHistory parse v2.3+ payloads',
      () async {
        when(() => client.read(any())).thenAnswer(
          (_) async => [
            {
              'id': 'sha256:ed2dcc5679354d1c17b64f71343e311652c575a6',
              'name': 'alpine:3.21',
              'tags': ['alpine:3.21'],
              'created': 1793901648,
              'size': 8130729,
              'in_use': true,
            },
          ],
        );

        final images = _rightOrFail(await repository.listImages('server-1'));
        expect(images.single.displayName, 'alpine:3.21');
        expect(images.single.shortId, 'ed2dcc567935');
        expect(images.single.inUse, isTrue);
        expect(capturedRead().type, 'ListImages');

        when(() => client.read(any())).thenAnswer(
          (_) async => <String, dynamic>{
            'Id': 'sha256:ed2dcc567935',
            'Os': 'linux',
            'Architecture': 'arm64',
            'Variant': 'v8',
            'Size': 8130729,
            'GraphDriver': {'Name': 'overlay2'},
            'Config': {
              'WorkingDir': '/',
              'Cmd': ['/bin/sh'],
              'Volumes': ['/data'],
            },
            'RootFS': {
              'Layers': ['sha256:layer1'],
            },
          },
        );

        final inspection = _rightOrFail(
          await repository.inspectImage(
            serverIdOrName: 'server-1',
            image: 'alpine:3.21',
          ),
        );
        expect(inspection.platformDisplay, 'linux/arm64/v8');
        expect(inspection.graphDriverName, 'overlay2');
        expect(inspection.volumes, ['/data']);
        final inspectReq = capturedRead();
        expect(inspectReq.type, 'InspectImage');
        expect(inspectReq.params, {
          'server': 'server-1',
          'image': 'alpine:3.21',
        });

        when(() => client.read(any())).thenAnswer(
          (_) async => [
            {
              'Id': 'sha256:ed2dcc',
              'Created': 1793901648,
              'CreatedBy': 'CMD ["/bin/sh"]',
              'Size': 0,
              'Tags': ['alpine:3.21'],
            },
          ],
        );

        final history = _rightOrFail(
          await repository.listImageHistory(
            serverIdOrName: 'server-1',
            image: 'alpine:3.21',
          ),
        );
        expect(history.single.createdBy, 'CMD ["/bin/sh"]');
        expect(capturedRead().type, 'ListImageHistory');
      },
    );

    test(
      'Komodo 2.2 uses legacy Docker RPC names for images/volumes/networks',
      () async {
        client.capabilitiesValue = KomodoApiCapabilities.v22;
        when(() => client.read(any())).thenAnswer((_) async => <dynamic>[]);

        await repository.listImages('server-1');
        expect(capturedRead().type, 'ListDockerImages');

        await repository.listImageHistory(
          serverIdOrName: 'server-1',
          image: 'alpine:3.21',
        );
        expect(capturedRead().type, 'ListDockerImageHistory');

        await repository.listVolumes('server-1');
        expect(capturedRead().type, 'ListDockerVolumes');

        await repository.listNetworks('server-1');
        expect(capturedRead().type, 'ListDockerNetworks');

        when(() => client.read(any()))
            .thenAnswer((_) async => <String, dynamic>{});
        await repository.inspectImage(
          serverIdOrName: 'server-1',
          image: 'alpine:3.21',
        );
        expect(capturedRead().type, 'InspectDockerImage');

        await repository.inspectVolume(
          serverIdOrName: 'server-1',
          volume: 'vol-1',
        );
        expect(capturedRead().type, 'InspectDockerVolume');

        await repository.inspectNetwork(
          serverIdOrName: 'server-1',
          network: 'net-1',
        );
        expect(capturedRead().type, 'InspectDockerNetwork');
      },
    );

    test(
      'volumes and networks inspect parses list and map containers',
      () async {
        when(() => client.read(any())).thenAnswer(
          (_) async => [
            {
              'name': 'pg-data',
              'driver': 'local',
              'mountpoint': '/var/lib/docker/volumes/pg-data/_data',
              'scope': 'local',
              'in_use': true,
            },
          ],
        );
        final volumes = _rightOrFail(await repository.listVolumes('server-1'));
        expect(volumes.single.name, 'pg-data');
        expect(capturedRead().type, 'ListVolumes');

        when(() => client.read(any())).thenAnswer(
          (_) async => <String, dynamic>{
            'Name': 'pg-data',
            'Driver': 'local',
            'UsageData': {'Size': 4096, 'RefCount': 2},
          },
        );
        final volInspect = _rightOrFail(
          await repository.inspectVolume(
            serverIdOrName: 'server-1',
            volume: 'pg-data',
          ),
        );
        expect(volInspect.usageSize, 4096);
        expect(volInspect.usageRefCount, 2);
        expect(capturedRead().type, 'InspectVolume');

        when(() => client.read(any())).thenAnswer(
          (_) async => <String, dynamic>{
            'Name': 'app-net',
            'Id': 'net-123',
            'Driver': 'bridge',
            'IPAM': {
              'Driver': 'default',
              'Config': [
                {'Subnet': '172.18.0.0/16', 'Gateway': '172.18.0.1'},
              ],
            },
            'Containers': [
              {
                'ContainerID': 'abc123',
                'Name': 'demo-alpine',
                'IPv4Address': '172.18.0.2/16',
              },
            ],
          },
        );
        final netInspect = _rightOrFail(
          await repository.inspectNetwork(
            serverIdOrName: 'server-1',
            network: 'app-net',
          ),
        );
        expect(netInspect.ipamConfigs.single.subnet, '172.18.0.0/16');
        expect(netInspect.containers.single.name, 'demo-alpine');
        expect(capturedRead().type, 'InspectNetwork');
      },
    );

    test('createNetwork uses /write; delete/prune/bulk use /execute', () async {
      when(() => client.write(any()))
          .thenAnswer((_) async => <String, dynamic>{});
      when(() => client.execute(any()))
          .thenAnswer((_) async => <String, dynamic>{});

      _rightOrFail(
        await repository.createNetwork(
          serverIdOrName: 'server-1',
          name: 'edge-net',
        ),
      );
      final createReq = capturedWrite();
      expect(createReq.type, 'CreateNetwork');
      expect(createReq.params, {'server': 'server-1', 'name': 'edge-net'});

      _rightOrFail(
        await repository.deleteImage(
          serverIdOrName: 'server-1',
          name: 'alpine:3.21',
        ),
      );
      expect(capturedExecute().type, 'DeleteImage');

      _rightOrFail(
        await repository.deleteVolume(
          serverIdOrName: 'server-1',
          name: 'pg-data',
        ),
      );
      expect(capturedExecute().type, 'DeleteVolume');

      _rightOrFail(
        await repository.deleteNetwork(
          serverIdOrName: 'server-1',
          name: 'edge-net',
        ),
      );
      expect(capturedExecute().type, 'DeleteNetwork');

      for (final kind in ServerPruneKind.values) {
        _rightOrFail(
          await repository.prune(serverIdOrName: 'server-1', kind: kind),
        );
        final req = capturedExecute();
        expect(req.type, kind.rpcType);
        expect(req.params, {'server': 'server-1'});
      }

      for (final action in ServerContainerBulkAction.values) {
        _rightOrFail(
          await repository.bulkContainerAction(
            serverIdOrName: 'server-1',
            action: action,
          ),
        );
        final req = capturedExecute();
        expect(req.type, action.rpcType);
        expect(req.params, {'server': 'server-1'});
      }
    });

    test('createNetwork maps a failed Update to a Failure', () async {
      when(() => client.write(any())).thenAnswer(
        (_) async => <String, dynamic>{
          'id': 'u1',
          'status': 'Complete',
          'success': false,
          'logs': [
            {
              'stage': 'Create Network',
              'stderr': 'network with name edge-net already exists',
              'success': false,
            },
          ],
        },
      );

      final result = await repository.createNetwork(
        serverIdOrName: 'server-1',
        name: 'edge-net',
      );

      expect(
        result.getLeft().toNullable(),
        const Failure.server(
          message: 'network with name edge-net already exists',
        ),
      );
    });

    test('createNetwork waits for an in-progress Update', () async {
      when(() => client.write(any())).thenAnswer(
        (_) async => <String, dynamic>{'id': 'u1', 'status': 'InProgress'},
      );
      when(() => client.read(any())).thenAnswer(
        (_) async => <String, dynamic>{
          'id': 'u1',
          'status': 'Complete',
          'success': false,
        },
      );

      final result = await repository.createNetwork(
        serverIdOrName: 'server-1',
        name: 'edge-net',
      );

      expect(result.isLeft(), isTrue);
      expect(capturedRead().type, 'GetUpdate');
    });

    test('execute actions wait for completion before succeeding', () async {
      when(() => client.execute(any())).thenAnswer(
        (_) async => <String, dynamic>{'id': 'u2', 'status': 'InProgress'},
      );
      when(() => client.read(any())).thenAnswer(
        (_) async => <String, dynamic>{
          'id': 'u2',
          'status': 'Complete',
          'success': true,
        },
      );

      final outcome = _rightOrFail(
        await repository.prune(
          serverIdOrName: 'server-1',
          kind: ServerPruneKind.images,
        ),
      );

      expect(outcome, UpdateOutcome.completed);
      final poll = capturedRead();
      expect(poll.type, 'GetUpdate');
      expect(poll.params, {'id': 'u2'});
    });

    test('execute actions surface a late failure', () async {
      when(() => client.execute(any())).thenAnswer(
        (_) async => <String, dynamic>{'id': 'u3', 'status': 'InProgress'},
      );
      when(() => client.read(any())).thenAnswer(
        (_) async => <String, dynamic>{
          'id': 'u3',
          'status': 'Complete',
          'success': false,
          'logs': [
            {
              'stage': 'Delete Image',
              'stderr': 'image is referenced in multiple repositories',
              'success': false,
            },
          ],
        },
      );

      final result = await repository.deleteImage(
        serverIdOrName: 'server-1',
        name: 'alpine:3.21',
      );

      expect(
        result.getLeft().toNullable(),
        const Failure.server(
          message: 'image is referenced in multiple repositories',
        ),
      );
    });

    test(
      'execute actions still running after the timeout report started',
      () async {
        when(() => client.execute(any())).thenAnswer(
          (_) async => <String, dynamic>{'id': 'u4', 'status': 'InProgress'},
        );
        when(() => client.read(any())).thenAnswer(
          (_) async => <String, dynamic>{'id': 'u4', 'status': 'InProgress'},
        );

        final outcome = _rightOrFail(
          await repository.deleteVolume(
            serverIdOrName: 'server-1',
            name: 'pg-data',
          ),
        );

        expect(outcome, UpdateOutcome.started);
      },
    );
  });
}
