import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/features/terminals/data/models/terminal_models.dart';
import 'package:komodo_go/features/terminals/data/services/komodo_terminal_socket.dart';
import 'package:komodo_go/features/terminals/presentation/providers/terminals_provider.dart';
import 'package:komodo_go/features/terminals/presentation/views/terminal_session_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

class _FakeTerminalConnection implements TerminalConnection {
  final _output = StreamController<String>.broadcast();
  final _done = StreamController<void>.broadcast();
  final List<String> sentInputs = [];
  final sizes = <(int, int)>[];
  var _connected = true;

  @override
  Stream<String> get output => _output.stream;

  @override
  Stream<void> get done => _done.stream;

  @override
  bool get isConnected => _connected;

  void emit(String text) => _output.add(text);

  /// The server or the network ends the session.
  void drop() {
    _connected = false;
    _done.add(null);
  }

  @override
  void sendInput(String data) => sentInputs.add(data);

  @override
  void sendResize({required int cols, required int rows}) =>
      sizes.add((cols, rows));

  @override
  Future<void> close() async {
    _connected = false;
    await _done.close();
    await _output.close();
  }
}

class _FailingActions extends TerminalActions {
  @override
  Future<bool> deleteTerminal({
    required TerminalTarget target,
    required String terminal,
  }) async {
    state = AsyncValue.error('Permission denied', StackTrace.current);
    return false;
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
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(find.text('main'), findsOneWidget);
      expect(find.text('ops'), findsOneWidget);

      final chips = tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .toList();
      expect([for (final chip in chips) chip.selected], [true, false]);
      expect(chips.every((chip) => chip.onSelected != null), isTrue);
      // Tapping the open session does not reconnect it.
      await tester.tap(find.text('main'));
      await tester.pump();
      expect(find.text('CONNECTED'), findsOneWidget);
      expect(fakeConn.isConnected, isTrue);

      final terminal = tester
          .widget<TerminalView>(find.byType(TerminalView))
          .terminal;
      fakeConn
        ..emit('first')
        ..emit(' second');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(terminal.buffer.getText(), contains('first second'));

      fakeConn.sizes.clear();
      terminal.onResize!(90, 30, 0, 0);
      terminal.onResize!(100, 40, 0, 0);
      await tester.pump(const Duration(milliseconds: 90));
      expect(fakeConn.sizes, [(100, 40)]);

      await tester.tap(find.text('Ctrl+C'));
      await tester.tap(find.text('TAB'));
      await tester.tap(find.text('ESC'));
      await tester.pump();

      expect(fakeConn.sentInputs, containsAll(['\x03', '\t', '\x1b']));
    },
  );

  group('session handling', () {
    const target = TerminalTarget.server(server: 'srv-1');
    late List<_FakeTerminalConnection> connections;
    late List<String> connectedTo;

    setUp(() {
      connections = [];
      connectedTo = [];
    });

    Future<Terminal> pumpView(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            targetTerminalsProvider(target).overrideWith(
              (_) async => const [TerminalInfo(name: 'ops', command: 'sh')],
            ),
            terminalActionsProvider.overrideWith(_FailingActions.new),
          ],
          child: MaterialApp(
            home: TerminalSessionView(
              target: target,
              title: 'Primary Node',
              socketFactory: (_, name, _) async {
                connectedTo.add(name);
                connections.add(_FakeTerminalConnection());
                return connections.last;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester.widget<TerminalView>(find.byType(TerminalView)).terminal;
    }

    /// Cancelling the old streams completes outside the fake test clock.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    void lifecycle(WidgetTester tester, List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);

    const leave = [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ];
    const comeBack = [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ];

    testWidgets('reattaches to the session dropped in the background', (
      tester,
    ) async {
      final terminal = await pumpView(tester);
      connections.single.emit('history');
      await tester.pump(const Duration(milliseconds: 20));

      lifecycle(tester, leave);
      connections.single.drop();
      await tester.pump();
      lifecycle(tester, comeBack);
      await settle(tester);

      expect(connectedTo, ['ops', 'ops']);
      expect(find.text('CONNECTED'), findsOneWidget);
      // The server replays the history, so the old screen must be gone.
      connections.last.emit('history');
      await tester.pump(const Duration(milliseconds: 20));
      expect('history'.allMatches(terminal.buffer.getText()), hasLength(1));
    });

    testWidgets('a session that ended before stays ended', (tester) async {
      await pumpView(tester);
      connections.single.drop();
      await tester.pumpAndSettle();

      lifecycle(tester, [...leave, ...comeBack]);
      await tester.pumpAndSettle();

      expect(connectedTo, ['ops']);
      expect(find.text('DISCONNECTED'), findsOneWidget);
    });

    testWidgets('a failed delete is reported and reattaches', (tester) async {
      await pumpView(tester);

      await tester.tap(find.byTooltip('Delete session'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await settle(tester);

      expect(
        find.text('Failed to delete session: Permission denied'),
        findsOneWidget,
      );
      expect(connectedTo, ['ops', 'ops']);

      // Let the snack bar run out.
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('arrows and paste follow the modes set by the program', (
      tester,
    ) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async =>
            call.method == 'Clipboard.getData' ? {'text': 'one\ntwo'} : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpView(tester);
      final connection = connections.single;

      await tester.tap(find.text('↑'));
      expect(connection.sentInputs.last, '\x1b[A');

      // Application cursor keys and bracketed paste, as vim switches on.
      connection.emit('\x1b[?1h\x1b[?2004h');
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.text('↑'));
      expect(connection.sentInputs.last, '\x1bOA');

      await tester.ensureVisible(find.text('Paste'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paste'));
      await tester.pump();
      expect(connection.sentInputs.last, '\x1b[200~one\ntwo\x1b[201~');
    });
  });
}
