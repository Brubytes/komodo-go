import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/demo/demo_backend.dart';

typedef _Json = Map<String, dynamic>;

void main() {
  late Dio client;
  setUp(() async {
    final backend = DemoBackend(apiKey: 'key', apiSecret: 'secret');
    await backend.start();
    addTearDown(backend.stop);
    client = Dio(
      BaseOptions(
        baseUrl: backend.baseUrl,
        headers: {
          'X-Api-Key': backend.apiKey,
          'X-Api-Secret': backend.apiSecret,
        },
      ),
    );
    addTearDown(client.close);
  });

  Future<T> read<T>(String type, [_Json params = const {}]) async {
    final result = await client.post<T>(
      '/read',
      data: {'type': type, 'params': params},
    );
    return result.data as T;
  }

  test(
    'demo separates two open alerts from the resolved critical alert',
    () async {
      Future<List<_Json>> alerts(_Json query) async {
        final result = await read<_Json>('ListAlerts', {
          'page': 0,
          'query': query,
        });
        return (result['alerts'] as List<dynamic>).cast<_Json>();
      }

      final open = await alerts({'resolved': false});
      expect(open.map((a) => a['level']), ['Critical', 'Warning']);
      final critical = await alerts({'resolved': false, 'level': 'CRITICAL'});
      expect(critical, hasLength(1));
      final past = await alerts({'resolved': true, 'level': 'CRITICAL'});
      expect(past.single['resolved'], isTrue);
      expect(past.single['data'].toString(), contains('Edge Config'));
    },
  );

  test(
    'stack search matches terms across case and returns empty for misses',
    () async {
      Future<String> search(
        List<String> terms, {
        String combinator = 'And',
        bool invert = false,
      }) async {
        final log = await read<_Json>('SearchStackLog', {
          'stack': 'stack-2',
          'services': ['api'],
          'terms': terms,
          'combinator': combinator,
          'invert': invert,
          'timestamps': false,
        });
        return log['stdout'] as String;
      }

      expect(
        await search(['error']),
        'api-1       | ERROR GET /v1/updates 503 upstream unavailable',
      );
      expect(await search(['missing-text']), isEmpty);
      expect(await search(['error', 'warn']), isEmpty);
      expect(
        (await search(['error', 'warn'], combinator: 'Or')).split('\n'),
        hasLength(2),
      );
      final inverted = await search(['error'], invert: true);
      expect(inverted, contains('WARN'));
      expect(inverted, isNot(contains('ERROR')));
      expect(inverted.split('\n'), everyElement(startsWith('api-1')));
    },
  );

  test('stack log scopes services before taking the tail', () async {
    final log = await read<_Json>('GetStackLog', {
      'stack': 'Staging Stack',
      'services': ['web', 'worker'],
      'tail': 2,
    });
    final lines = (log['stdout'] as String).split('\n');
    expect(lines, hasLength(2));
    expect(lines, everyElement(startsWith('web-1')));
    expect(lines.last, contains('/containers'));
  });

  test('stack details and service inventory agree by ID and name', () async {
    final stacks = await read<List<dynamic>>('ListStacks');
    for (final stack in stacks.cast<_Json>()) {
      final detail = await read<_Json>('GetStack', {'stack': stack['id']});
      final services = await read<List<dynamic>>('ListStackServices', {
        'stack': stack['name'],
      });
      final listed = (stack['info'] as _Json)['services'] as List<dynamic>;
      expect(detail['description'], stack['description']);
      expect(services, hasLength(listed.length));
      for (final (index, service) in services.cast<_Json>().indexed) {
        expect({...service}..remove('container'), listed[index]);
      }
      if (stack['name'] == 'Staging Stack') {
        expect(services, hasLength(2));
        expect(detail['description'], contains('Staging'));
      }
    }
  });

  test('queued deployment does not report a failed step', () async {
    final queued = await read<_Json>('GetUpdate', {'id': 'update-5'});
    expect(queued['status'], 'Queued');
    expect(queued['logs'], isEmpty);
  });

  test(
    'Billing failure, alert, latest execution and published versions agree',
    () async {
      final builds = await read<List<dynamic>>('ListBuilds');
      final billing = builds.cast<_Json>().singleWhere(
        (item) => item['name'] == 'Billing Image',
      );
      final id = billing['id'] as String;
      final build = await read<_Json>('GetBuild', {'build': id});
      final alerts = await read<_Json>('ListAlerts');
      final alert = (alerts['alerts'] as List<dynamic>)
          .cast<_Json>()
          .singleWhere((item) => (item['target'] as _Json)['Build'] == id);
      expect(alert['resolved'], false);
      final data = alert['data'] as _Json;
      expect(data['BuildFailed'], {'name': billing['name']});
      final query = {
        'target.type': 'Build',
        'target.id': id,
        'operation': 'RunBuild',
      };
      final page = await read<_Json>('ListUpdates', {'query': query});
      final runs = (page['updates'] as List<dynamic>).cast<_Json>();
      expect(runs.map((run) => run['success']), [false, true]);
      expect(
        runs.map((run) => (run['target'] as _Json)['Build']),
        everyElement(id),
      );
      final latest = await read<_Json>('GetUpdate', {'id': runs.first['id']});
      expect(latest['operation'], 'RunBuild');
      expect(latest['status'], 'Complete');
      expect(latest['success'], false);
      final log = (latest['logs'] as List<dynamic>).single as _Json;
      expect(log['stderr'], isNotEmpty);
      expect(log['success'], false);
      expect(latest['end_ts'], alert['ts']);
      expect((billing['info'] as _Json)['state'], 'Failed');
      expect((billing['info'] as _Json)['last_built_at'], latest['end_ts']);
      expect((build['info'] as _Json)['last_built_at'], latest['end_ts']);
      final versions = await read<List<dynamic>>('ListBuildVersions', {
        'build': id,
      });
      final version = versions.single as _Json;
      expect(version['version'], runs.last['version']);
      expect(version['ts'], lessThan(latest['start_ts'] as int));
      final other = await read<_Json>('ListUpdates', {
        'query': {...query, 'operation': 'DeployStack'},
      });
      expect(other['updates'], isEmpty);
    },
  );

  test('demo network changes are visible across RPC endpoints', () async {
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

  test('ensureRunning restarts a dead server on the same port', () async {
    final backend = DemoBackend(apiKey: 'key', apiSecret: 'secret');
    addTearDown(backend.stop);
    await backend.start();
    final url = backend.baseUrl;
    expect(await backend.ensureRunning(), isFalse);

    await backend.stop();

    expect(await backend.ensureRunning(), isFalse);
    expect(backend.baseUrl, url);
  });
}
