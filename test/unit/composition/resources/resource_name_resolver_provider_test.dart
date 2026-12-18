import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resource_name_resolver_provider.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/data/repositories/server_repository.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_ref.dart';
import 'package:mocktail/mocktail.dart';

class _MockServerRepository extends Mock implements ServerRepository;

class _FixedServers extends Servers {
  _FixedServers(this._servers);

  final List<Server> _servers;

  @override
  Future<List<Server>> build() async => _servers;
}

void main() {
  test(
    'composedResourceNameResolverProvider reuses loaded list providers '
    'without firing extra RPCs',
    () async {
      final repo = _MockServerRepository();
      when(() => repo.getServer('srv-miss')).thenAnswer(
        (_) async => const Right(Server(id: 'srv-miss', name: 'Fetched')),
      );

      final container = ProviderContainer(
        overrides: [
          serverRepositoryProvider.overrideWithValue(repo),
          serversProvider.overrideWith(
            () => _FixedServers(const [
              Server(id: 'srv-1', name: 'Primary Node'),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Keep serversProvider alive and loaded, simulating an active dashboard.
      final sub = container.listen(serversProvider, (_, _) {});
      addTearDown(sub.close);
      await container.read(serversProvider.future);

      final resolver = container.read(composedResourceNameResolverProvider);

      final hit = await resolver(
        const ResourceRef(kind: ResourceKind.servers, id: 'srv-1'),
      );
      expect(hit, 'Primary Node');
      verifyNever(() => repo.getServer('srv-1'));

      final miss = await resolver(
        const ResourceRef(kind: ResourceKind.servers, id: 'srv-miss'),
      );
      expect(miss, 'Fetched');
      verify(() => repo.getServer('srv-miss')).called(1);
    },
  );
}
