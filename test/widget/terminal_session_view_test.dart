import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/features/terminals/data/models/terminal_models.dart';
import 'package:komodo_go/features/terminals/data/services/komodo_terminal_socket.dart';
import 'package:komodo_go/features/terminals/presentation/providers/terminals_provider.dart';
import 'package:komodo_go/features/terminals/presentation/views/terminal_session_view.dart';
import 'package:material_ui/material_ui.dart';

class _FakeTerminalConnection implements TerminalConnection {
  final _output = StreamController<String>.broadcast();
  final _done = StreamController<void>.broadcast();
  final List<String> sentInputs = [];
  var _connected = true;

  @override
  Stream<String> get output => _output.stream;

  @override
  Stream<void> get done => _done.stream;

  @override
  bool get isConnected => _connected;

  void emit(String text) => _output.add(text);

  @override
  void sendInput(String data) => sentInputs.add(data);

  @override
  void sendResize({required int cols, required int rows}) {}

  @override
  Future<void> close() async {
    _connected = false;
    await _done.close();
    await _output.close();
  }
}

void main() {
  testWidgets(
    'TerminalSessionView connects, renders status, and sends extra keys',
    (
      tester,
    ) async {
      const target = TerminalTarget.server(server: 'srv-1');
      final fakeConn = _FakeTerminalConnection();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            targetTerminalsProvider(target).overrideWith(
              (_) async => const [
                TerminalInfo(name: 'main', command: 'bash'),
                TerminalInfo(name: 'ops', command: 'sh'),
              ],
            ),
          ],
          child: MaterialApp(
            home: TerminalSessionView(
              target: target,
              title: 'Primary Node',
              socketFactory: (_, _, _) async => fakeConn,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Primary Node'), findsOneWidget);
      expect(find.text('Connected'), findsOneWidget);
      expect(find.text('main'), findsOneWidget);
      expect(find.text('ops'), findsOneWidget);

      await tester.tap(find.text('Ctrl+C'));
      await tester.tap(find.text('TAB'));
      await tester.tap(find.text('ESC'));
      await tester.pump();

      expect(fakeConn.sentInputs, containsAll(['\x03', '\t', '\x1b']));
    },
  );
}
