import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

part 'fixtures/admin.dart';
part 'fixtures/automation.dart';
part 'fixtures/builds.dart';
part 'fixtures/docker.dart';
part 'fixtures/notifications.dart';
part 'fixtures/servers.dart';
part 'fixtures/swarms.dart';
part 'fixtures/workloads.dart';
part 'handlers/execute.dart';
part 'handlers/read.dart';
part 'handlers/write.dart';

class DemoBackend {
  DemoBackend({required this.apiKey, required this.apiSecret, this.port = 0});

  final String apiKey;
  final String apiSecret;
  final int port;

  HttpServer? _server;

  /// Port of the last start, reused so stored connections stay valid.
  int? _lastPort;

  Uri get baseUri {
    final server = _server;
    if (server == null) {
      throw StateError('DemoBackend not started');
    }
    return Uri.parse('http://127.0.0.1:${server.port}');
  }

  String get baseUrl => baseUri.toString();

  Future<void> start() async {
    if (_server != null) return;

    // Load demo UI-defined stack compose.yml from assets.
    // This makes it obvious that the demo stack is configurable.
    try {
      final loaded = await rootBundle.loadString(
        'assets/demo_mode/ui_defined_stack/compose.yml',
      );
      if (loaded.trim().isNotEmpty) {
        _demoUiStackComposeYml = loaded;
      }
    } on Object {
      // Keep fallback.
    }

    final wantedPort = _lastPort ?? port;
    HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, wantedPort);
    } on SocketException {
      if (wantedPort == 0) rethrow;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    }
    _server = server;
    _lastPort = server.port;
    unawaited(_serve(server));
  }

  /// Restarts the server when it no longer answers, which happens after the
  /// system suspended the app. Returns whether the port had to change.
  Future<bool> ensureRunning() async {
    if (await _answers()) return false;
    final previousPort = _lastPort;
    try {
      await stop();
    } on Object {
      // The socket is gone already.
    }
    await start();
    return _lastPort != previousPort;
  }

  Future<bool> _answers() async {
    final server = _server;
    if (server == null) return false;
    const timeout = Duration(seconds: 1);
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      // Any status counts, only POST is supported.
      final request = await client
          .get(InternetAddress.loopbackIPv4.address, server.port, '/')
          .timeout(timeout);
      await request.close().timeout(timeout);
      return true;
    } on Object {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close(force: true);
    }
  }

  Future<void> _serve(HttpServer server) async {
    // A failing accept must not end the loop or become an unhandled error;
    // ensureRunning restarts a dead server.
    await for (final request in server.handleError((Object _) {})) {
      try {
        if (request.method != 'POST') {
          _jsonError(request, 405, 'Only POST is supported');
          continue;
        }

        final incomingKey = request.headers.value('X-Api-Key') ?? '';
        final incomingSecret = request.headers.value('X-Api-Secret') ?? '';
        if (incomingKey != apiKey || incomingSecret != apiSecret) {
          _jsonError(request, 401, 'Invalid API credentials');
          continue;
        }

        final rawBody = await utf8.decoder.bind(request).join();
        final decoded = jsonDecode(rawBody);
        if (decoded is! Map<String, dynamic>) {
          _jsonError(request, 400, 'Invalid JSON body');
          continue;
        }

        final type = decoded['type'];
        final params = decoded['params'];
        if (type is! String || (params != null && params is! Map)) {
          _jsonError(request, 400, 'Invalid RPC shape');
          continue;
        }

        final paramsMap = (params is Map)
            ? params.map((k, v) => MapEntry(k.toString(), v))
            : <String, dynamic>{};

        final response = _handleRpc(request.uri.path, type, paramsMap);
        await _jsonOk(request, response);
      } on Object catch (e) {
        _jsonError(request, 500, 'Unhandled demo backend error: $e');
      }
    }
  }

  Object _handleRpc(String path, String type, Map<String, dynamic> params) {
    switch (path) {
      case '/read':
        return _handleRead(type, params);
      case '/write':
        return _handleWrite(type, params);
      case '/execute':
        return _handleExecute(type, params);
      case '/auth':
        return <String, dynamic>{};
      default:
        return <String, dynamic>{};
    }
  }
}

Future<void> _jsonOk(HttpRequest request, Object body) async {
  request.response.statusCode = 200;
  request.response.headers.contentType = ContentType.json;
  request.response.write(jsonEncode(body));
  await request.response.close();
}

void _jsonError(HttpRequest request, int statusCode, String message) {
  request.response.statusCode = statusCode;
  request.response.headers.contentType = ContentType.json;
  request.response.write(
    jsonEncode(<String, dynamic>{'error': message, 'trace': null}),
  );
  unawaited(request.response.close());
}
