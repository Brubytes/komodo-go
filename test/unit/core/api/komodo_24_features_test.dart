import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/features/containers/data/models/container.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/data/repositories/deployment_repository.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/notifications/data/repositories/notifications_repository.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/data/repositories/stack_repository.dart';
import 'package:komodo_go/shared/docker/container_health.dart';
import 'package:mocktail/mocktail.dart';

/// Features that need Komodo Core 2.4: requests are only sent to 2.4+.
class _MockApiClient extends Mock implements KomodoApiClient {
  _MockApiClient(this.capabilities);

  @override
  final KomodoApiCapabilities capabilities;
}

class _FakeRpcRequest extends Fake implements RpcRequest<dynamic>;

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeRpcRequest());
  });

  RpcRequest<dynamic> captured(
    Future<dynamic> Function(RpcRequest<dynamic>) Function() call,
  ) =>
      verify(() => call()(captureAny())).captured.single as RpcRequest<dynamic>;

  group('cancel deploy', () {
    test('CancelStackDeploy is sent to Komodo 2.4', () async {
      final client = _MockApiClient(KomodoApiCapabilities.v24AndNewer);
      when(() => client.execute(any())).thenAnswer((_) async => {});

      final result = await StackRepository(client).cancelStackDeploy('web');

      expect(result.isRight(), isTrue);
      final request = captured(() => client.execute);
      expect(request.type, 'CancelStackDeploy');
      expect(request.params, <String, dynamic>{'stack': 'web'});
    });

    test('CancelDeploy is sent to Komodo 2.4', () async {
      final client = _MockApiClient(KomodoApiCapabilities.v24AndNewer);
      when(() => client.execute(any())).thenAnswer((_) async => {});

      final result = await DeploymentRepository(client).cancelDeploy('api');

      expect(result.isRight(), isTrue);
      final request = captured(() => client.execute);
      expect(request.type, 'CancelDeploy');
      expect(request.params, <String, dynamic>{'deployment': 'api'});
    });

    test('older Cores fail without a request', () async {
      final client = _MockApiClient(KomodoApiCapabilities.v23);

      expect(
        (await StackRepository(client).cancelStackDeploy('web')).isLeft(),
        isTrue,
      );
      expect(
        (await DeploymentRepository(client).cancelDeploy('api')).isLeft(),
        isTrue,
      );
      verifyNever(() => client.execute(any()));
    });
  });

  group('no-op updates', () {
    Future<Map<String, dynamic>?> sentQuery(
      KomodoApiCapabilities capabilities, {
      required bool hideNoOps,
      Map<String, dynamic>? query,
    }) async {
      final client = _MockApiClient(capabilities);
      when(() => client.read(any())).thenAnswer(
        (_) async => <String, dynamic>{'updates': <dynamic>[]},
      );
      await NotificationsRepository(
        client,
      ).listUpdates(page: 0, query: query, hideNoOps: hideNoOps);
      final params = captured(() => client.read).params as Map;
      return params['query'] as Map<String, dynamic>?;
    }

    test('2.4 hides no-ops on request, keeping the other filters', () async {
      expect(
        await sentQuery(
          KomodoApiCapabilities.v24AndNewer,
          hideNoOps: true,
          query: {'success': false},
        ),
        <String, dynamic>{
          'success': false,
          'no_op': <String, dynamic>{
            r'$in': <Object?>[false, null],
          },
        },
      );
    });

    test('no filter unless asked, or on older Cores', () async {
      expect(
        await sentQuery(KomodoApiCapabilities.v24AndNewer, hideNoOps: false),
        isNull,
      );
      expect(
        await sentQuery(KomodoApiCapabilities.v23, hideNoOps: true),
        isNull,
      );
    });

    test('UpdateListItem reads no_op', () {
      expect(UpdateListItem.fromJson({'no_op': true}).noOp, isTrue);
      expect(UpdateListItem.fromJson(<String, dynamic>{}).noOp, isFalse);
    });
  });

  group('2.4 model fields', () {
    test('container health parses Docker values and defaults to none', () {
      ContainerHealth healthOf(Object? health) => ContainerListItem.fromJson({
        'name': 'web',
        'state': 'running',
        'health': ?health,
      }).health;

      expect(healthOf('unhealthy'), ContainerHealth.unhealthy);
      expect(healthOf('healthy'), ContainerHealth.healthy);
      expect(healthOf('starting'), ContainerHealth.starting);
      expect(healthOf(''), ContainerHealth.none);
      expect(healthOf('none'), ContainerHealth.none);
      expect(healthOf(null), ContainerHealth.none);
    });

    test('stack services read not_deployed and container health', () {
      final service = StackService.fromJson({
        'service': 'web',
        'not_deployed': true,
        'container': {'name': 'web-1', 'health': 'unhealthy'},
      });

      expect(service.notDeployed, isTrue);
      expect(service.container?.health, ContainerHealth.unhealthy);
      expect(
        StackService.fromJson({'service': 'db'}).notDeployed,
        isFalse,
      );
    });

    test('config defaults match Core: unhealthy alerts on, no recreate', () {
      const stack = StackConfig();
      expect(stack.sendUnhealthyAlerts, isTrue);
      expect(stack.forceRecreate, isFalse);
      expect(const DeploymentConfig().sendUnhealthyAlerts, isTrue);

      final parsed = StackConfig.fromJson({
        'force_recreate': true,
        'send_unhealthy_alerts': false,
      });
      expect(parsed.forceRecreate, isTrue);
      expect(parsed.sendUnhealthyAlerts, isFalse);
      expect(
        DeploymentConfig.fromJson({
          'send_unhealthy_alerts': false,
        }).sendUnhealthyAlerts,
        isFalse,
      );
    });
  });
}
