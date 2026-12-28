import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/views/server_detail/server_config_editor.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<ServerConfigEditorContentState> pumpEditor(
    WidgetTester tester, {
    bool showPasskey = false,
  }) async {
    final key = GlobalKey<ServerConfigEditorContentState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ServerConfigEditorContent(
              key: key,
              showPasskey: showPasskey,
              initialConfig: const ServerConfig(
                address: 'https://periphery:8120',
                region: 'eu-west',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return key.currentState!;
  }

  Finder field(String text) => find.byWidgetPredicate(
    (w) => w is EditableText && w.controller.text == text,
    skipOffstage: false,
  );

  testWidgets('cleared text fields are saved as empty', (tester) async {
    final state = await pumpEditor(tester);
    expect(state.buildPartialConfigParams(), isEmpty);

    tester.widget<EditableText>(field('eu-west')).controller.text = '';
    tester
            .widget<EditableText>(field('https://periphery:8120'))
            .controller
            .text =
        '';

    expect(state.buildPartialConfigParams(), {'address': '', 'region': ''});
  });

  testWidgets('the passkey only shows for a Core that has it', (tester) async {
    final summary = find.textContaining('Passkey', skipOffstage: false);
    await pumpEditor(tester);
    expect(summary, findsNothing);
    await pumpEditor(tester, showPasskey: true);
    expect(summary, findsWidgets);
  });
}
