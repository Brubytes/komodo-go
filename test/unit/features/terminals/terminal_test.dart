import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/features/terminals/data/models/terminal_models.dart';
import 'package:komodo_go/features/terminals/data/repositories/terminal_repository.dart';
import 'package:komodo_go/features/terminals/data/services/komodo_terminal_socket.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements KomodoApiClient;

class _FakeRpcRequest extends Fake implements RpcRequest<dynamic>;

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeRpcRequest());
  });

  group('TerminalTarget & KomodoTerminalSocket framing', () {
    test('toRawQueryString keeps literal brackets for Komodo serde_qs', () {
      const serverTarget = TerminalTarget.server(server: 'Local OrbStack');
      expect(
        serverTarget.toRawQueryString(),
        'target[type]=Server&target[params][server]=Local+OrbStack',
      );

      const containerTarget = TerminalTarget.container(
        server: 'srv-1',
        container: 'demo-alpine',
      );
      expect(
        containerTarget.toRawQueryString(),
        'target[type]=Container&target[params][server]=srv-1&target[params][container]=demo-alpine',
      );
    });

    test('encodeInputFrame appends 0x01 control byte', () {
      final frame = KomodoTerminalSocket.encodeInputFrame('ls\n');
      expect(frame.last, 0x01);
      expect(utf8.decode(frame.sublist(0, frame.length - 1)), 'ls\n');
    });

    test('encodeResizeFrame appends 0xFF control byte after JSON', () {
      final frame = KomodoTerminalSocket.encodeResizeFrame(cols: 120, rows: 36);
      expect(frame.last, 0xFF);
      final decoded = jsonDecode(
        utf8.decode(frame.sublist(0, frame.length - 1)),
      ) as Map<String, dynamic>;
      expect(decoded, {'rows': 36, 'cols': 120});
    });

    test('DemoTerminalSocket echoes input and simulates commands', () async {
      final socket = DemoTerminalSocket(targetLabel: 'primary', shell: 'bash');
      final chunks = <String>[];
      final sub = socket.output.listen(chunks.add);

      await Future<void>.delayed(Duration.zero);
      socket.sendInput('whoami\n');
      await Future<void>.delayed(Duration.zero);

      final combined = chunks.join();
      expect(combined, contains('Connected to primary'));
      expect(combined, contains('root'));

      await sub.cancel();
      await socket.close();
    });
  });

  group('TerminalRepository', () {
    late _MockApiClient client;
    late TerminalRepository repository;

    setUp(() {
      client = _MockApiClient();
      repository = TerminalRepository(client);
    });

    test('listTerminals, createTerminal, and deleteTerminal', () async {
      const target = TerminalTarget.server(server: 'srv-1');
      when(() => client.read(any())).thenAnswer(
        (_) async => [
          {
            'name': 'main',
            'command': 'bash',
            'stored_size_kb': 1.5,
            'created_at': 1700000000000,
          },
        ],
      );
      final listed = (await repository.listTerminals(target)).fold(
        (f) => fail('Got $f'),
        (v) => v,
      );
      expect(listed.single.name, 'main');
      expect(listed.single.command, 'bash');

      when(() => client.write(any())).thenAnswer(
        (_) async => {'name': 'debug', 'command': 'sh', 'stored_size_kb': 0},
      );
      final created = (await repository.createTerminal(
        target: target,
        name: 'debug',
        command: 'sh',
      )).fold((f) => fail('Got $f'), (v) => v);
      expect(created.name, 'debug');

      final deleted = await repository.deleteTerminal(
        target: target,
        terminal: 'debug',
      );
      expect(deleted.isRight(), isTrue);
    });
  });
}
