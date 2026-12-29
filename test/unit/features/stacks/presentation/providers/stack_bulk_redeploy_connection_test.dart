import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/session/session_coordinator.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/api/resource_list_read.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/storage/secure_storage_service.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/data/repositories/stack_repository.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stack_bulk_redeploy_provider.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements KomodoApiClient;

class _Stacks extends Stacks {
  @override
  Future<List<StackListItem>> build() async => const [];
}

/// Records where every deploy was sent.
class _Repository extends StackRepository {
  _Repository(this.connection, this.deploys, this.result)
    : super(_MockApiClient());

  final String? connection;
  final List<String> deploys;
  final Future<Either<Failure, UpdateOutcome>> Function() result;

  @override
  Future<Either<Failure, List<StackListItem>>> listStacks([
    ResourceListOptions options = const ResourceListOptions(),
  ]) async => const Right([]);

  @override
  Future<Either<Failure, UpdateOutcome>> deployStackAndWait(
    String stackIdOrName, {
    Duration timeout = const Duration(minutes: 3),
    Duration pollInterval = const Duration(seconds: 1),
  }) {
    deploys.add('$connection:$stackIdOrName');
    return result();
  }
}

ActiveConnectionData _connection(String id, {String key = 'key'}) =>
    ActiveConnectionData(
      connectionId: id,
      name: id,
      credentials: ApiCredentials(
        baseUrl: 'https://$id.test',
        apiKey: key,
        apiSecret: 'secret',
      ),
      coreVersion: KomodoCoreVersion.parse('2.4.0'),
    );

StackListItem _stack(String id) => StackListItem(
  id: id,
  name: id,
  info: const StackListItemInfo(state: StackState.running),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const failed = Left<Failure, UpdateOutcome>(Failure.server(message: 'no'));

  late List<String> deploys;
  late Future<Either<Failure, UpdateOutcome>> Function() result;

  ProviderContainer create({bool coordinator = false}) {
    final container = ProviderContainer(
      overrides: [
        stacksProvider.overrideWith(_Stacks.new),
        stackRepositoryProvider.overrideWith(
          (ref) => _Repository(
            ref.watch(activeConnectionProvider)?.connectionId,
            deploys,
            () => result(),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    if (coordinator) container.listen(sessionCoordinatorProvider, (_, _) {});
    container.read(activeConnectionProvider.notifier).active = _connection('a');
    return container;
  }

  setUp(() {
    deploys = [];
    result = () async => failed;
  });

  test('a retry never reaches another connection', () async {
    // Without the coordinator: the controller alone must be safe.
    final container = create();
    final run = container.read(stackBulkRedeployProvider.notifier)
      ..start([_stack('s1')], serverNames: const {});
    await pumpEventQueue();
    expect(deploys, ['a:s1']);

    container.read(activeConnectionProvider.notifier).active = _connection('b');
    run.retryFailed();
    await pumpEventQueue();

    expect(deploys, ['a:s1']);
    expect(container.read(stackBulkRedeployProvider), isNull);
  });

  test('a retry works on the same connection with new credentials', () async {
    final container = create(coordinator: true);
    final run = container.read(stackBulkRedeployProvider.notifier)
      ..start([_stack('s1')], serverNames: const {});
    await pumpEventQueue();

    container.read(activeConnectionProvider.notifier).active = _connection(
      'a',
      key: 'new',
    );
    run.retryFailed();
    await pumpEventQueue();

    expect(deploys, ['a:s1', 'a:s1']);
  });

  for (final coordinator in [true, false]) {
    test(
      'switching cancels waiting stacks (coordinator: $coordinator)',
      () async {
        final container = create(coordinator: coordinator);
        final first = Completer<Either<Failure, UpdateOutcome>>();
        result = () => first.future;
        container.read(stackBulkRedeployProvider.notifier).start([
          _stack('s1'),
          _stack('s2'),
        ], serverNames: const {});
        await pumpEventQueue();
        expect(deploys, ['a:s1']);

        container.read(activeConnectionProvider.notifier).active = _connection(
          'b',
        );
        if (coordinator) {
          expect(container.read(stackBulkRedeployProvider), isNull);
        }
        first.complete(const Right(UpdateOutcome.completed));
        await pumpEventQueue();

        expect(deploys, ['a:s1']);
        expect(container.read(stackBulkRedeployProvider), isNull);
      },
    );
  }

  test('a run on the new connection is not touched by the old one', () async {
    final container = create(coordinator: true);
    final old = Completer<Either<Failure, UpdateOutcome>>();
    result = () => old.future;
    final run = container.read(stackBulkRedeployProvider.notifier)
      ..start([_stack('s1'), _stack('s2')], serverNames: const {});
    await pumpEventQueue();

    container.read(activeConnectionProvider.notifier).active = _connection('b');
    result = () async => const Right(UpdateOutcome.completed);
    expect(run.start([_stack('s1')], serverNames: const {}), isTrue);
    old.complete(failed);
    await pumpEventQueue();

    expect(deploys, ['a:s1', 'b:s1']);
    final state = container.read(stackBulkRedeployProvider)!;
    expect(state.running, isFalse);
    expect(state.summary, '1 succeeded');
  });
}
