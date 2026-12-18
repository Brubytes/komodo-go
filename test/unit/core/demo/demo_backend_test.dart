import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/demo/demo_backend.dart';

void main() {
  test('demo network changes are visible across RPC endpoints', () async {
    final backend = DemoBackend(apiKey: 'key', apiSecret: 'secret');
    await backend.start();
    addTearDown(backend.stop);
    final client = Dio(
      BaseOptions(
        baseUrl: backend.baseUrl,
        headers: {
          'X-Api-Key': backend.apiKey,
          'X-Api-Secret': backend.apiSecret,
        },
      ),
    );
    addTearDown(client.close);

    Future<List<String>> networkNames() async {
      final result = await client.post<List<dynamic>>(
        '/read',
        data: {'type': 'ListDockerNetworks'},
      );
      return result.data!
          .cast<Map<String, dynamic>>()
          .map((n) => n['name'] as String)
          .toList();
    }

    const params = {'name': 'demo-test-network'};
    final initial = await networkNames();
    await client.post<void>(
      '/write',
      data: {'type': 'CreateNetwork', 'params': params},
    );
    expect(await networkNames(), contains(params['name']));
    await client.post<void>(
      '/execute',
      data: {'type': 'DeleteNetwork', 'params': params},
    );
    expect(await networkNames(), initial);
  });
}
