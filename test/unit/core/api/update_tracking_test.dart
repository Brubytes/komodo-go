import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/api_exception.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements KomodoApiClient;

class _FakeRpcRequest extends Fake implements RpcRequest<dynamic>;

void main() {
  setUpAll(() => registerFallbackValue(_FakeRpcRequest()));

  late _MockApiClient client;

  setUp(() => client = _MockApiClient());

  Future<UpdateOutcome> resolve(Object? response) => resolveUpdateOutcome(
    client,
    response,
    timeout: const Duration(milliseconds: 50),
    pollInterval: const Duration(milliseconds: 5),
  );

  test('non-update responses count as completed', () async {
    expect(await resolve(null), UpdateOutcome.completed);
    expect(await resolve(<String, dynamic>{}), UpdateOutcome.completed);
    verifyNever(() => client.read(any()));
  });

  test('completed successful update is completed', () async {
    expect(
      await resolve({'id': 'u1', 'status': 'Complete', 'success': true}),
      UpdateOutcome.completed,
    );
    verifyNever(() => client.read(any()));
  });

  test('completed failed update throws with the failing log output', () async {
    await expectLater(
      resolve({
        'id': 'u1',
        'status': 'Complete',
        'success': false,
        'logs': [
          {
            'stage': 'Create Network',
            'stderr': 'network exists',
            'success': false,
          },
        ],
      }),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'network exists',
        ),
      ),
    );
  });

  test('in-progress update polls GetUpdate until complete', () async {
    var calls = 0;
    when(() => client.read(any())).thenAnswer((_) async {
      calls++;
      return calls < 3
          ? {'id': 'u1', 'status': 'InProgress', 'success': false}
          : {'id': 'u1', 'status': 'Complete', 'success': true};
    });

    expect(
      await resolve({
        '_id': {r'$oid': 'u1'},
        'status': 'InProgress',
      }),
      UpdateOutcome.completed,
    );
    final request =
        verify(() => client.read(captureAny())).captured.last
            as RpcRequest<dynamic>;
    expect(request.type, 'GetUpdate');
    expect(request.params, {'id': 'u1'});
    expect(calls, 3);
  });

  test('in-progress update that finishes failed throws', () async {
    when(() => client.read(any())).thenAnswer(
      (_) async => {
        'id': 'u1',
        'status': 'Complete',
        'success': false,
        'operation': 'DeleteImage',
      },
    );

    await expectLater(
      resolve({'id': 'u1', 'status': 'InProgress'}),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'DeleteImage failed on the server.',
        ),
      ),
    );
  });

  test(
    'update still running after the timeout is reported as started',
    () async {
      when(() => client.read(any())).thenAnswer(
        (_) async => {'id': 'u1', 'status': 'InProgress'},
      );

      expect(
        await resolve({'id': 'u1', 'status': 'InProgress'}),
        UpdateOutcome.started,
      );
    },
  );

  test('waitForUpdateCompletion returns null on timeout', () async {
    when(() => client.read(any())).thenAnswer(
      (_) async => {'id': 'u1', 'status': 'Queued'},
    );

    expect(
      await waitForUpdateCompletion(
        client,
        'u1',
        timeout: const Duration(milliseconds: 20),
        pollInterval: const Duration(milliseconds: 5),
      ),
      isNull,
    );
  });

  test('a failed poll is not the result of the operation', () async {
    var calls = 0;
    when(() => client.read(any())).thenAnswer((_) async {
      if (++calls == 1) {
        throw const ApiException(message: 'Could not connect to server');
      }
      return {'id': 'u1', 'status': 'Complete', 'success': true};
    });

    expect(
      await resolve({'id': 'u1', 'status': 'InProgress'}),
      UpdateOutcome.completed,
    );
    expect(calls, 2);
  });

  test('an unreadable update leaves the operation as started', () async {
    when(
      () => client.read(any()),
    ).thenThrow(const ApiException(message: 'nope', statusCode: 403));

    expect(
      await resolve({'id': 'u1', 'status': 'InProgress'}),
      UpdateOutcome.started,
    );
    verify(() => client.read(any())).called(1);
  });
}
