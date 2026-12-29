import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:komodo_go/core/demo/demo_backend.dart';

/// How much larger than the demo the synthetic fleet is.
const fleetScale = int.fromEnvironment('FLEET_SCALE', defaultValue: 40);

/// Added to every answer, like a server reached over the internet.
const fleetLatencyMs = int.fromEnvironment('FLEET_LATENCY', defaultValue: 60);

const fleetKey = 'bench-key';
const fleetSecret = 'bench-secret';

/// Starts a Komodo look-alike with a large fleet in its own isolate, so its
/// work never shows up in the measured frames. Returns its base URL.
Future<String> startFleetServer() async {
  final port = ReceivePort();
  await Isolate.spawn(_serve, port.sendPort);
  return await port.first as String;
}

/// How often each API request reached the server at [baseUrl] so far.
Future<Map<String, int>> fleetRequests(String baseUrl) async {
  final client = HttpClient();
  final response = await (await client.getUrl(Uri.parse(baseUrl))).close();
  final counts = jsonDecode(await utf8.decodeStream(response)) as Map;
  client.close();
  return counts.cast<String, int>();
}

Future<void> _serve(SendPort ready) async {
  final demo = DemoBackend(apiKey: fleetKey, apiSecret: fleetSecret);
  await demo.start();
  final client = HttpClient();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final cache = <String, List<int>>{};
  ready.send('http://127.0.0.1:${server.port}');

  Future<Object?> ask(String path, String type, Object? params) async {
    final request = await client.postUrl(demo.baseUri.replace(path: path));
    request.headers
      ..contentType = ContentType.json
      ..set('X-Api-Key', fleetKey)
      ..set('X-Api-Secret', fleetSecret);
    request.write(jsonEncode({'type': type, 'params': params}));
    final response = await request.close();
    return jsonDecode(await utf8.decodeStream(response));
  }

  final answered = <String, int>{};
  server.listen((request) async {
    if (request.method == 'GET') {
      request.response.write(jsonEncode(answered));
      return request.response.close();
    }
    final arrived = Stopwatch()..start();
    final body =
        jsonDecode(await utf8.decodeStream(request)) as Map<String, dynamic>;
    final type = body['type'] as String;
    answered[type] = (answered[type] ?? 0) + 1;
    final params = body['params'] as Map<String, dynamic>? ?? {};
    final List<int> bytes;
    if (type == 'GetStackLog') {
      bytes = utf8.encode(jsonEncode(_log(params['tail'] as int? ?? 100)));
    } else {
      bytes = cache[jsonEncode(body)] ??= utf8.encode(
        jsonEncode(
          _page(
            params,
            _grow(
              type,
              params,
              await ask(request.uri.path, type, _base(params)),
            ),
          ),
        ),
      );
    }
    final wait = fleetLatencyMs - arrived.elapsedMilliseconds;
    if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
    request.response
      ..headers.contentType = ContentType.json
      ..contentLength = bytes.length
      ..add(bytes);
    await request.response.close();
  });
}

/// `stack-1~7` is copy 7 of the demo's `stack-1`.
Map<String, dynamic> _base(Map<String, dynamic> params) => {
  for (final MapEntry(:key, :value) in params.entries)
    key: value is String ? value.split('~').first : value,
};

/// Pages like Core: `limit: 0` means everything.
Object? _page(Map<String, dynamic> params, Object? answer) {
  final limit = params['limit'] as int? ?? 0;
  if (answer is! List || limit == 0) return answer;
  final page = params['page'] as int? ?? 0;
  return answer.skip(page * limit).take(limit).toList();
}

Object? _grow(String type, Map<String, dynamic> params, Object? answer) {
  const grown = {
    'ListStacks', 'ListDeployments', 'ListBuilds', 'ListRepos', //
    'ListProcedures',
    'ListActions',
    'ListContainers',
    'ListDockerContainers',
    'ListAllContainers',
  };
  if (answer is List && (grown.contains(type) || type == 'ListServers')) {
    final copies = type == 'ListServers'
        ? 4
        : type.endsWith('Containers')
        ? fleetScale ~/ 4
        : fleetScale;
    return [
      for (var i = 0; i < copies; i++)
        for (final item in answer.cast<Map<String, dynamic>>())
          {
            ...item,
            if (item['id'] != null)
              'id': i == 0 ? item['id'] : '${item['id']}~$i',
            'name': i == 0 ? item['name'] : '${item['name']}-$i',
          },
    ];
  }
  if (type == 'GetStack' && answer is Map<String, dynamic>) {
    return {
      ...answer,
      'id': params['stack'],
      'config': {
        ...answer['config'] as Map<String, dynamic>,
        'linked_repo': '',
        'repo': '',
        'file_contents': _compose,
      },
    };
  }
  return answer;
}

/// A compose file of about 500 lines.
final String _compose = [
  'services:',
  for (var i = 0; i < 45; i++) ...[
    '  service-$i:',
    '    image: ghcr.io/example/service-$i:1.$i.0 # pinned',
    '    restart: unless-stopped',
    '    environment:',
    '      LOG_LEVEL: "info"',
    r'      DATABASE_URL: "postgres://app:${DB_PASSWORD}@postgres:5432/app"',
    '    ports:',
    '      - "${3000 + i}:3000"',
    '    volumes:',
    '      - ./data/service-$i:/data',
    '',
  ],
].join('\n');

var _logCalls = 0;

/// The tail of a log that gains five lines per request.
Map<String, dynamic> _log(int tail) {
  const services = ['api-1', 'worker-1', 'postgres-1', 'web-1'];
  final end = 20000 + _logCalls++ * 5;
  final start = DateTime.utc(2026, 12, 29, 6);
  String line(int i) {
    final time = start.add(Duration(milliseconds: i * 250)).toIso8601String();
    final level = i % 97 == 0
        ? 'ERROR'
        : i % 41 == 0
        ? 'WARN'
        : 'INFO';
    return '${services[i % 4]}  | ${time.replaceAll('Z', '123456Z')} '
        '$level GET /v1/items/$i 200 ${i % 90}ms';
  }

  return {
    'stage': 'Stack Log',
    'command': 'docker compose logs',
    'stdout': [for (var i = end - tail; i < end; i++) line(i)].join('\n'),
    'stderr': '',
    'success': true,
    'start_ts': 0,
    'end_ts': 0,
  };
}
