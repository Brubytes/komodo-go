import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/data/repositories/server_repository.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/provider_test_templates.dart';

class _MockServerRepository extends Mock implements ServerRepository;

typedef _Result = Either<Failure, List<Server>>;

final _repository = NotifierProvider<_Repository, ServerRepository>(
  _Repository.new,
);

class _Repository extends Notifier<ServerRepository> {
  @override
  ServerRepository build() => throw UnimplementedError();

  // Reads better than a setter on a notifier.
  // ignore: use_setters_to_change_properties
  void change(ServerRepository value) => state = value;
}

class _Fixed extends _Repository {
  _Fixed(this.initial);

  final ServerRepository initial;

  @override
  ServerRepository build() => initial;
}

_Result _servers(String name) => Right([Server(id: 'a', name: name)]);

void main() {
  late _MockServerRepository repository;
  late ProviderContainer container;
  late List<AsyncValue<List<Server>>> states;

  Servers notifier() => container.read(serversProvider.notifier);
  String shown() => container.read(serversProvider).value!.single.name;

  setUp(() async {
    repository = _MockServerRepository();
    when(repository.listServers).thenAnswer((_) async => _servers('one'));
    container = createProviderContainer(
      overrides: [
        _repository.overrideWith(() => _Fixed(repository)),
        serverRepositoryProvider.overrideWith((ref) => ref.watch(_repository)),
      ],
    );
    addTearDown(container.dispose);
    states = [];
    container.listen(serversProvider, (_, next) => states.add(next));
    await container.read(serversProvider.future);
    states.clear();
  });

  test('the same data notifies nobody', () async {
    await notifier().quietRefresh();

    verify(repository.listServers).called(2);
    expect(states, isEmpty);
  });

  test('new data appears without a loading state', () async {
    when(repository.listServers).thenAnswer((_) async => _servers('two'));
    await notifier().quietRefresh();

    expect(shown(), 'two');
    expect(states.where((s) => s.isLoading), isEmpty);
  });

  test('a failure is reported next to the data, success clears it', () async {
    when(repository.listServers).thenAnswer(
      (_) async => const Left(Failure.server(message: 'nope')),
    );
    await notifier().quietRefresh();
    await container.pump();

    expect(container.read(serversProvider).hasError, isTrue);
    expect(shown(), 'one');

    when(repository.listServers).thenAnswer((_) async => _servers('one'));
    await notifier().quietRefresh();
    expect(container.read(serversProvider).hasError, isFalse);
  });

  test('a poll ignores a failure', () async {
    when(repository.listServers).thenAnswer(
      (_) async => const Left(Failure.server(message: 'nope')),
    );
    await notifier().pollRefresh();

    expect(states, isEmpty);
  });

  test('a late answer of the previous connection is dropped', () async {
    final late = Completer<_Result>();
    when(repository.listServers).thenAnswer((_) => late.future);
    final refresh = notifier().quietRefresh();

    final other = _MockServerRepository();
    when(other.listServers).thenAnswer((_) async => _servers('other'));
    container.read(_repository.notifier).change(other);
    await container.read(serversProvider.future);
    expect(shown(), 'other');

    late.complete(_servers('old connection'));
    await refresh;
    expect(shown(), 'other');
  });
}
