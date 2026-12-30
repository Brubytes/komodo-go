import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/containers/containers_provider.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/containers/data/models/container.dart';
import 'package:komodo_go/features/containers/data/repositories/container_repository.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/data/repositories/server_repository.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../support/provider_test_templates.dart';

class _MockContainerRepository extends Mock implements ContainerRepository;

class _MockServerRepository extends Mock implements ServerRepository;

void main() {
  group('Containers provider', () {
    test('returns sorted containers across servers', () async {
      final serverRepository = _MockServerRepository();
      final containerRepository = _MockContainerRepository();

      when(serverRepository.listServers).thenAnswer(
        (_) async => Right([
          Server.fromJson(<String, dynamic>{
            'id': 'srv1',
            'name': 'Server A',
            'info': <String, dynamic>{},
          }),
          Server.fromJson(<String, dynamic>{
            'id': 'srv2',
            'name': 'Server B',
            'info': <String, dynamic>{},
          }),
        ]),
      );

      when(() => containerRepository.listDockerContainers('srv1')).thenAnswer(
        (_) async => Right([
          ContainerListItem.fromJson(<String, dynamic>{
            'id': 'c1',
            'name': 'zeta',
          }),
        ]),
      );

      when(() => containerRepository.listDockerContainers('srv2')).thenAnswer(
        (_) async => Right([
          ContainerListItem.fromJson(<String, dynamic>{
            'id': 'c2',
            'name': 'alpha',
          }),
        ]),
      );

      final container = createProviderContainer(
        overrides: [
          serverRepositoryProvider.overrideWithValue(serverRepository),
          containerRepositoryProvider.overrideWithValue(containerRepository),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(listenProvider(container, containersProvider).close);

      final result = await readAsyncProvider(
        container,
        containersProvider.future,
      );

      expect(result.items, hasLength(2));
      expect(result.items.first.container.name, 'alpha');
      expect(result.items.last.container.name, 'zeta');
      expect(result.errors, isEmpty);
    });

    test('collects errors when a server fails', () async {
      final serverRepository = _MockServerRepository();
      final containerRepository = _MockContainerRepository();

      when(serverRepository.listServers).thenAnswer(
        (_) async => Right([
          Server.fromJson(<String, dynamic>{
            'id': 'srv1',
            'name': 'Server A',
            'info': <String, dynamic>{},
          }),
          Server.fromJson(<String, dynamic>{
            'id': 'srv2',
            'name': 'Server B',
            'info': <String, dynamic>{},
          }),
        ]),
      );

      when(() => containerRepository.listDockerContainers('srv1')).thenAnswer(
        (_) async => const Left(Failure.server(message: 'nope')),
      );

      when(() => containerRepository.listDockerContainers('srv2')).thenAnswer(
        (_) async => Right([
          ContainerListItem.fromJson(<String, dynamic>{
            'id': 'c2',
            'name': 'alpha',
          }),
        ]),
      );

      final container = createProviderContainer(
        overrides: [
          serverRepositoryProvider.overrideWithValue(serverRepository),
          containerRepositoryProvider.overrideWithValue(containerRepository),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(listenProvider(container, containersProvider).close);

      final result = await readAsyncProvider(
        container,
        containersProvider.future,
      );

      expect(result.items, hasLength(1));
      expect(result.errors, hasLength(1));
      expect(result.errors.first.serverId, 'srv1');
    });

    test('returns empty result when unauthenticated', () async {
      final container = createProviderContainer(
        overrides: [containerRepositoryProvider.overrideWithValue(null)],
      );
      addTearDown(container.dispose);

      final result = await readAsyncProvider(
        container,
        containersProvider.future,
      );

      expect(result.items, isEmpty);
      expect(result.errors, isEmpty);
    });
  });

  group('Containers of all servers in one request', () {
    late _MockServerRepository serverRepository;
    late _MockContainerRepository containerRepository;
    late ProviderContainer container;

    Server server(String id, {String state = 'Ok', double cpu = 1}) =>
        Server.fromJson(<String, dynamic>{
          'id': id,
          'name': 'Server $id',
          'info': <String, dynamic>{
            'state': state,
            'stats': <String, dynamic>{'cpu_perc': cpu},
          },
        });
    ContainerListItem item(String name, String serverId) =>
        ContainerListItem.fromJson(<String, dynamic>{
          'id': name,
          'name': name,
          'server_id': serverId,
        });
    void answer(Either<Failure, List<ContainerListItem>> result) => when(
      containerRepository.listAllContainers,
    ).thenAnswer((_) async => result);
    void servers(List<Server> list) => when(
      serverRepository.listServers,
    ).thenAnswer((_) async => Right(list));
    List<String> names() => [
      for (final i in container.read(containersProvider).value!.items)
        '${i.serverName}/${i.container.name}',
    ];

    setUp(() {
      serverRepository = _MockServerRepository();
      containerRepository = _MockContainerRepository();
      servers([server('a'), server('b')]);
      answer(Right([item('Zeta', 'a'), item('alpha', 'b')]));
      container = createProviderContainer(
        overrides: [
          serverRepositoryProvider.overrideWithValue(serverRepository),
          containerRepositoryProvider.overrideWithValue(containerRepository),
        ],
      );
      addTearDown(container.dispose);
    });

    Future<void> load() {
      addTearDown(listenProvider(container, containersProvider).close);
      return container.read(containersProvider.future);
    }

    test('sorts them and never asks a single server', () async {
      await load();

      expect(names(), ['Server b/alpha', 'Server a/Zeta']);
      verify(containerRepository.listAllContainers).called(1);
      verifyNever(() => containerRepository.listDockerContainers(any()));
    });

    test('a failed request is reported for every server', () async {
      answer(const Left(Failure.server(message: 'nope')));
      await load();

      final result = container.read(containersProvider).value!;
      expect(result.items, isEmpty);
      expect(result.errors.map((e) => e.serverId), ['a', 'b']);
    });

    test('a poll keeps the last known containers when it fails', () async {
      await load();
      answer(const Left(Failure.server(message: 'nope')));
      await container.read(containersProvider.notifier).pollRefresh();

      expect(names(), ['Server b/alpha', 'Server a/Zeta']);
      expect(container.read(containersProvider).value!.errors, hasLength(2));
    });

    test('a server that changes its state reloads the list', () async {
      await load();
      servers([server('a', state: 'NotOk'), server('b')]);
      answer(Right([item('beta', 'b')]));
      await container.read(serversProvider.notifier).quietRefresh();
      await container.pump();
      await container.read(containersProvider.future);

      expect(names(), ['Server b/beta']);
    });

    test('a poll drops containers removed from a reachable server', () async {
      await load();
      answer(Right([item('alpha', 'b')]));
      await container.read(containersProvider.notifier).pollRefresh();

      expect(names(), ['Server b/alpha']);
    });

    test('new usage numbers of a server do not reload the list', () async {
      await load();
      servers([server('a', cpu: 50), server('b')]);
      await container.read(serversProvider.notifier).quietRefresh();
      await container.pump();

      expect(container.read(containersProvider).isLoading, isFalse);
      verify(containerRepository.listAllContainers).called(1);
    });
  });

  group('Container actions provider', () {
    test('stop returns false when unauthenticated', () async {
      final container = createProviderContainer(
        overrides: [containerRepositoryProvider.overrideWithValue(null)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(containerActionsProvider.notifier);
      final ok = await notifier.stop(
        serverIdOrName: 'srv1',
        containerIdOrName: 'c1',
      );

      expect(ok, isFalse);
      expectAsyncError(container.read(containerActionsProvider));
    });

    test('restart returns true on success', () async {
      final repository = _MockContainerRepository();
      when(
        () => repository.restartContainer(
          serverIdOrName: 'srv1',
          containerIdOrName: 'c1',
        ),
      ).thenAnswer((_) async => const Right(null));

      final container = createProviderContainer(
        overrides: [containerRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(containerActionsProvider.notifier);
      final ok = await notifier.restart(
        serverIdOrName: 'srv1',
        containerIdOrName: 'c1',
      );

      expect(ok, isTrue);
      expect(container.read(containerActionsProvider).hasError, isFalse);
    });
  });
}
