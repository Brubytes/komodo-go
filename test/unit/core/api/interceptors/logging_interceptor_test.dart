import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/api/interceptors/logging_interceptor.dart';

void main() {
  final interceptor = LoggingInterceptor(enabled: false);
  Map<Object?, Object?> sanitize(Map<String, Object?> value) =>
      interceptor.sanitizeForLog(value)! as Map<Object?, Object?>;

  test('redacts private keys in onboarding key responses', () {
    final sanitized = sanitize({
      'public_key': 'pub-123',
      'private_key': 'priv-secret',
      'nested': {'ssh_private_key': 'also-secret'},
    });

    expect(sanitized['public_key'], 'pub-123');
    expect(sanitized['private_key'], '***');
    expect((sanitized['nested']! as Map)['ssh_private_key'], '***');
  });

  test('redacts data of CreateSwarmSecret requests', () {
    final sanitized = sanitize({
      'type': 'CreateSwarmSecret',
      'params': {'name': 'db-pass', 'data': 'hunter2'},
    });

    final params = sanitized['params']! as Map;
    expect(params['name'], 'db-pass');
    expect(params['data'], '***');
  });

  test('keeps data of other request types', () {
    final sanitized = sanitize({
      'type': 'UpdateStack',
      'params': {
        'id': 'stack-1',
        'data': {'name': 'web'},
      },
    });

    expect((sanitized['params']! as Map)['data'], {'name': 'web'});
  });
}
