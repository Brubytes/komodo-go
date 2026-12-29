import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/composition/widgets/widget_config_app.dart';
import 'package:komodo_go/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const channel = MethodChannel('app.komodo_go/widget_config');
  late List<MethodCall> calls;
  late bool reachable;

  Map<String, String> option(String id, String title, String type) => {
    'id': id,
    'title': title,
    'subtitle': type,
    'type': type,
    'data': 'data-$id',
  };

  Future<void> pump(WidgetTester tester, String kind) async {
    calls = [];
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      return switch (call.method) {
        'load' => {
          'kind': kind,
          'connections': [
            {'id': 'a', 'name': 'Homelab'},
            {'id': 'b', 'name': 'Rack'},
          ],
          'connectionId': null,
          'pick': null,
          'actions': <Object?>[],
        },
        'options' when !reachable => throw PlatformException(
          code: 'unreachable',
        ),
        'options' => [
          option('1', 'Restart web', 'Stack'),
          option('2', 'Nightly backup', 'Procedure'),
        ],
        _ => null,
      };
    });
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const WidgetConfigView()),
    );
    await tester.pumpAndSettle();
  }

  setUp(() => reachable = true);

  testWidgets('Quick run saves the chosen actions in order', (tester) async {
    await pump(tester, 'QUICK_RUN');
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
      reason: 'nothing chosen yet',
    );
    await tester.tap(find.text('Nightly backup'));
    await tester.pump();
    await tester.tap(find.text('Restart web'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(calls.last.method, 'save');
    expect(calls.last.arguments, {
      'connectionId': null,
      'pick': null,
      'actions': ['data-2', 'data-1'],
    });
  });

  testWidgets('another connection loads its own options', (tester) async {
    await pump(tester, 'SERVERS');
    await tester.tap(find.text('Rack'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'options');
    expect(calls.last.arguments, {'connectionId': 'b'});
  });

  testWidgets('says so when the server does not answer', (tester) async {
    reachable = false;
    await pump(tester, 'SCHEDULES');
    expect(find.text('No connection'), findsOneWidget);
  });
}
