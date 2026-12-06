import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/servers/data/repositories/server_repository.dart';
import 'package:komodo_go/features/terminals/data/models/terminal_models.dart';
import 'package:komodo_go/features/terminals/data/repositories/terminal_repository.dart';
import 'package:komodo_go/features/terminals/data/services/komodo_terminal_socket.dart';

import '../../support/backend_test_config.dart';
import '../../support/backend_test_helpers.dart';

void main() {
  final config = BackendTestConfig.fromEnvironment();
  final missingConfigReason = config == null
      ? 'Set KOMODO_TEST_BASE_URL, KOMODO_TEST_API_KEY, and '
            'KOMODO_TEST_API_SECRET to run backend tests.'
      : null;

  group(
    'Interactive WebSocket Terminals (real backend)',
    () {
      late KomodoApiClient client;
      late ServerRepository serverRepository;
      late TerminalRepository terminalRepository;

      setUp(() {
        client = buildTestClient(requireConfig(config), RpcRecorder());
        serverRepository = ServerRepository(client);
        terminalRepository = TerminalRepository(client);
      });

      test(
        'creates server terminal, authenticates WS, sends resize & echoes stdout',
        () async {
          final cfg = requireConfig(config);
          final servers = _expectRight(await serverRepository.listServers());
          expect(servers, isNotEmpty);
          final target = TerminalTarget.server(server: servers.first.id);
          final termName = 'contract-term-${_randomToken(Random())}';
          KomodoTerminalSocket? socket;

          try {
            final created = _expectRight(
              await terminalRepository.createTerminal(
                target: target,
                name: termName,
                command: 'sh',
              ),
            );
            expect(created.name, termName);

            final listed = _expectRight(
              await terminalRepository.listTerminals(target),
            );
            expect(listed.any((t) => t.name == termName), isTrue);

            socket = await KomodoTerminalSocket.connect(
              baseUrl: cfg.baseUrl,
              apiKey: cfg.apiKey,
              apiSecret: cfg.apiSecret,
              target: target,
              terminalName: termName,
            );
            expect(socket.isConnected, isTrue);

            final received = StringBuffer();
            final markerCompleter = Completer<void>();
            final sub = socket.output.listen((chunk) {
              received.write(chunk);
              if (received.toString().contains('KOMODO_WS_LIVE_OK') &&
                  !markerCompleter.isCompleted) {
                markerCompleter.complete();
              }
            });

            socket
              ..sendResize(cols: 100, rows: 30)
              ..sendInput('echo KOMODO_WS_LIVE_OK\n');

            await markerCompleter.future.timeout(const Duration(seconds: 10));
            expect(received.toString(), contains('KOMODO_WS_LIVE_OK'));
            await sub.cancel();
          } finally {
            await socket?.close();
            await terminalRepository.deleteTerminal(
              target: target,
              terminal: termName,
            );
          }
        },
      );
    },
    skip: missingConfigReason ?? config?.skipReason(),
  );
}

T _expectRight<T>(Either<Failure, T> result) =>
    result.fold((f) => fail('Expected success, got $f'), (v) => v);

String _randomToken(Random random) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return List.generate(6, (_) => chars[random.nextInt(chars.length)]).join();
}
