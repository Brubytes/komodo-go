import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/api/api_call.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';

void main() {
  const request = RpcRequest(type: 'Any', params: <String, dynamic>{});

  Future<Duration?> retryAfter(
    DioExceptionType type,
    Future<dynamic> Function(KomodoApiClient client) send,
  ) async {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.reject(
            DioException(requestOptions: options, type: type),
          ),
        ),
      );
    final result = await apiCall(() => send(KomodoApiClient(dio)));
    final failure = result.fold<Failure>((f) => f, (_) => fail('no failure'));
    return providerRetry(0, FailureException(failure));
  }

  test('a read that could not reach the server is retried', () async {
    expect(
      await retryAfter(
        DioExceptionType.connectionError,
        (client) => client.read(request),
      ),
      isNotNull,
    );
  });

  test('a timed out read is not retried', () async {
    expect(
      await retryAfter(
        DioExceptionType.receiveTimeout,
        (client) => client.read(request),
      ),
      isNull,
    );
  });

  test('writes and executes are never retried', () async {
    for (final type in DioExceptionType.values) {
      expect(await retryAfter(type, (c) => c.write(request)), isNull);
      expect(await retryAfter(type, (c) => c.execute(request)), isNull);
    }
  });
}
