import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/features/terminals/data/models/terminal_models.dart';
import 'package:komodo_go/features/terminals/data/services/komodo_terminal_socket.dart';

void main() {
  group('KomodoTerminalSocket.resolveEndpoint', () {
    test('defaults to https/443 when the base URL has no scheme', () {
      final endpoint = KomodoTerminalSocket.resolveEndpoint(
        'komodo.example.com',
      );
      expect(endpoint.host, 'komodo.example.com');
      expect(endpoint.port, 443);
      expect(endpoint.isSecure, isTrue);
      expect(endpoint.basePath, '');
    });

    test('keeps port and base path prefix', () {
      final endpoint = KomodoTerminalSocket.resolveEndpoint(
        'komodo.example.com:9120/komodo/',
      );
      expect(endpoint.host, 'komodo.example.com');
      expect(endpoint.port, 9120);
      expect(endpoint.isSecure, isTrue);
      expect(endpoint.basePath, '/komodo');
    });

    test('uses plain TCP/80 for http URLs', () {
      final endpoint = KomodoTerminalSocket.resolveEndpoint(
        'http://10.0.0.5/base',
      );
      expect(endpoint.port, 80);
      expect(endpoint.isSecure, isFalse);
      expect(endpoint.basePath, '/base');
    });

    test('throws a clear error when there is no host', () {
      expect(
        () => KomodoTerminalSocket.resolveEndpoint(''),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains('no host'),
          ),
        ),
      );
      expect(
        () => KomodoTerminalSocket.resolveEndpoint('https:///path'),
        throwsArgumentError,
      );
    });
  });

  group('KomodoTerminalSocket upgrade handshake', () {
    test('hostHeader brackets IPv6 and omits default ports', () {
      expect(
        KomodoTerminalSocket.hostHeader(
          host: '::1',
          port: 9120,
          isSecure: false,
        ),
        '[::1]:9120',
      );
      expect(
        KomodoTerminalSocket.hostHeader(
          host: 'fe80::1',
          port: 443,
          isSecure: true,
        ),
        '[fe80::1]',
      );
      expect(
        KomodoTerminalSocket.hostHeader(
          host: 'komodo.local',
          port: 80,
          isSecure: false,
        ),
        'komodo.local',
      );
      expect(
        KomodoTerminalSocket.hostHeader(
          host: 'komodo.local',
          port: 8443,
          isSecure: true,
        ),
        'komodo.local:8443',
      );
    });

    test('computeAcceptKey matches the RFC 6455 example', () {
      expect(
        KomodoTerminalSocket.computeAcceptKey('dGhlIHNhbXBsZSBub25jZQ=='),
        's3pPLMBiTxaQ9kYGzzhZRbK+xOo=',
      );
    });

    const key = 'dGhlIHNhbXBsZSBub25jZQ==';
    const accept = 's3pPLMBiTxaQ9kYGzzhZRbK+xOo=';

    test('verifyUpgradeResponse accepts a valid 101 response', () {
      expect(
        () => KomodoTerminalSocket.verifyUpgradeResponse(
          'HTTP/1.1 101 Switching Protocols\r\n'
          'Upgrade: websocket\r\n'
          'Connection: Upgrade\r\n'
          'sec-websocket-accept: $accept',
          key: key,
          requestTarget: '/ws/terminal',
        ),
        returnsNormally,
      );
    });

    test('verifyUpgradeResponse rejects non-101 status codes', () {
      // Contains " 101 " in the reason phrase but the status code is 400.
      expect(
        () => KomodoTerminalSocket.verifyUpgradeResponse(
          'HTTP/1.1 400 Bad 101 Request\r\nSec-WebSocket-Accept: $accept',
          key: key,
          requestTarget: '/ws/terminal',
        ),
        throwsA(isA<HttpException>()),
      );
    });

    test('verifyUpgradeResponse rejects a wrong or missing accept key', () {
      expect(
        () => KomodoTerminalSocket.verifyUpgradeResponse(
          'HTTP/1.1 101 Switching Protocols\r\nSec-WebSocket-Accept: nope',
          key: key,
          requestTarget: '/ws/terminal',
        ),
        throwsA(isA<HttpException>()),
      );
      expect(
        () => KomodoTerminalSocket.verifyUpgradeResponse(
          'HTTP/1.1 101 Switching Protocols',
          key: key,
          requestTarget: '/ws/terminal',
        ),
        throwsA(isA<HttpException>()),
      );
    });
  });

  group('KomodoTerminalSocket against a local server', () {
    late HttpServer server;
    late Completer<String> requestedPath;

    setUp(() async {
      requestedPath = Completer<String>();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
        ..listen((request) async {
          if (!requestedPath.isCompleted) {
            requestedPath.complete(request.uri.path);
          }
          final ws = await WebSocketTransformer.upgrade(request);
          ws.listen((dynamic message) {
            if (message is! String) return;
            final auth = jsonDecode(message) as Map<String, dynamic>;
            if (auth['type'] != 'ApiKeys') {
              ws.add('INVALID');
              return;
            }
            final params = auth['params'] as Map<String, dynamic>;
            if (params['key'] != 'key') {
              ws.add('Invalid API key');
              return;
            }
            ws.add('LOGGED_IN');
            // "€" is E2 82 AC; split it across two binary frames, sent
            // immediately after LOGGED_IN (before the client subscribes).
            final bytes = utf8.encode('price: €5\r\n\$ ');
            final split = bytes.indexOf(0xE2) + 1;
            ws
              ..add(bytes.sublist(0, split))
              ..add(bytes.sublist(split));
          });
        });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    Future<KomodoTerminalSocket> connect({String key = 'key'}) {
      return KomodoTerminalSocket.connect(
        baseUrl: 'http://127.0.0.1:${server.port}/komodo/',
        apiKey: key,
        apiSecret: 'secret',
        target: const TerminalTarget.server(server: 'srv'),
        terminalName: 'main',
        timeout: const Duration(seconds: 5),
      );
    }

    test(
      'keeps the base path, buffers early output and decodes split UTF-8',
      () async {
        final socket = await connect();
        expect(await requestedPath.future, '/komodo/ws/terminal');
        expect(socket.isConnected, isTrue);

        // Subscribe only after connect returned; output sent right after
        // LOGGED_IN must not be lost.
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final received = StringBuffer();
        final gotPrompt = Completer<void>();
        final sub = socket.output.listen((chunk) {
          received.write(chunk);
          if (received.toString().endsWith(r'$ ') && !gotPrompt.isCompleted) {
            gotPrompt.complete();
          }
        });

        await gotPrompt.future.timeout(const Duration(seconds: 5));
        expect(received.toString(), 'price: €5\r\n\$ ');
        expect(received.toString(), isNot(contains('�')));

        final done = socket.done.first;
        await socket.close();
        await done.timeout(const Duration(seconds: 5));
        expect(socket.isConnected, isFalse);
        await sub.cancel();
      },
    );

    test('rejected login throws and closes the socket', () async {
      await expectLater(connect(key: 'wrong'), throwsA(isA<StateError>()));
    });
  });
}
