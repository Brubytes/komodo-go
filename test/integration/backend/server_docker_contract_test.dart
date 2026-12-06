import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/servers/data/models/server_docker.dart';
import 'package:komodo_go/features/servers/data/repositories/server_repository.dart';

import '../../support/backend_test_config.dart';
import '../../support/backend_test_helpers.dart';

void main() {
  final config = BackendTestConfig.fromEnvironment();
  final missingConfigReason = config == null
      ? 'Set KOMODO_TEST_BASE_URL, KOMODO_TEST_API_KEY, and '
            'KOMODO_TEST_API_SECRET to run backend tests.'
      : null;

  group(
    'Server Docker resources & maintenance (real backend)',
    () {
      late ServerRepository repository;
      late KomodoApiClient client;

      setUp(() {
        client = buildTestClient(requireConfig(config), RpcRecorder());
        repository = ServerRepository(client);
      });

      test('list and inspect images, volumes, and networks', () async {
        final servers = _expectRight(await repository.listServers());
        expect(servers, isNotEmpty);
        final serverId = servers.first.id;

        final images = _expectRight(await repository.listImages(serverId));
        if (images.isNotEmpty) {
          final targetImage = images.first;
          final inspection = _expectRight(
            await repository.inspectImage(
              serverIdOrName: serverId,
              image: targetImage.apiIdentifier,
            ),
          );
          expect(inspection.id, isNotEmpty);
          expect(inspection.raw, isNotEmpty);

          final history = _expectRight(
            await repository.listImageHistory(
              serverIdOrName: serverId,
              image: targetImage.apiIdentifier,
            ),
          );
          expect(history, isNotEmpty);
        }

        final volumes = _expectRight(await repository.listVolumes(serverId));
        if (volumes.isNotEmpty) {
          final volInspect = _expectRight(
            await repository.inspectVolume(
              serverIdOrName: serverId,
              volume: volumes.first.name,
            ),
          );
          expect(volInspect.name, volumes.first.name);
        }

        final networks = _expectRight(await repository.listNetworks(serverId));
        expect(networks, isNotEmpty);
        final netInspect = _expectRight(
          await repository.inspectNetwork(
            serverIdOrName: serverId,
            network: networks.first.name,
          ),
        );
        expect(netInspect.name, networks.first.name);
      });

      test('create, inspect, and delete a custom Docker network', () async {
        final servers = _expectRight(await repository.listServers());
        expect(servers, isNotEmpty);
        final serverId = servers.first.id;
        final netName = 'komodo-contract-net-${_randomToken(Random())}';
        var created = false;

        try {
          _expectRight(
            await repository.createNetwork(
              serverIdOrName: serverId,
              name: netName,
            ),
          );
          created = true;

          final inspection = _expectRight(
            await repository.inspectNetwork(
              serverIdOrName: serverId,
              network: netName,
            ),
          );
          expect(inspection.name, netName);

          // Komodo caches ListNetworks on its server monitoring interval
          // (default 15s), so wait for the next cache poll.
          await retryAsync(
            () async {
              final networks = _expectRight(
                await repository.listNetworks(serverId),
              );
              expect(networks.any((n) => n.name == netName), isTrue);
            },
            attempts: 25,
            delay: const Duration(seconds: 1),
          );

          _expectRight(
            await repository.deleteNetwork(
              serverIdOrName: serverId,
              name: netName,
            ),
          );
          created = false;

          await retryAsync(
            () async {
              final networks = _expectRight(
                await repository.listNetworks(serverId),
              );
              expect(networks.any((n) => n.name == netName), isFalse);
            },
            attempts: 25,
            delay: const Duration(seconds: 1),
          );
        } finally {
          if (created) {
            await repository.deleteNetwork(
              serverIdOrName: serverId,
              name: netName,
            );
          }
        }
      });

      test('executes prune and bulk container lifecycle actions', () async {
        final servers = _expectRight(await repository.listServers());
        expect(servers, isNotEmpty);
        final serverId = servers.first.id;

        _expectRight(
          await repository.prune(
            serverIdOrName: serverId,
            kind: ServerPruneKind.buildx,
          ),
        );
        _expectRight(
          await repository.prune(
            serverIdOrName: serverId,
            kind: ServerPruneKind.networks,
          ),
        );
        _expectRight(
          await repository.bulkContainerAction(
            serverIdOrName: serverId,
            action: ServerContainerBulkAction.pauseAll,
          ),
        );
        _expectRight(
          await repository.bulkContainerAction(
            serverIdOrName: serverId,
            action: ServerContainerBulkAction.unpauseAll,
          ),
        );
      });
    },
    skip: missingConfigReason ?? config?.skipReason(),
  );
}

T _expectRight<T>(Either<Failure, T> result) {
  return result.fold(
    (failure) => fail('Expected success, got $failure'),
    (value) => value,
  );
}

String _randomToken(Random random) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return List.generate(6, (_) => chars[random.nextInt(chars.length)]).join();
}
