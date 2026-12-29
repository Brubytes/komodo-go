import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/widgets/detail/detail_code_editor.dart';
import 'package:komodo_go/core/widgets/detail/literal_code_editor.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syntax_highlight/syntax_highlight.dart';

void main() {
  setUpAll(AppSyntaxHighlight.ensureInitialized);

  testWidgets('inline and fullscreen editors preserve literal code input', (
    tester,
  ) async {
    final controller = CodeEditorController(
      text: 'services: {}',
      lightHighlighter: Highlighter(
        language: 'yaml',
        theme: AppSyntaxHighlight.lightTheme,
      ),
      darkHighlighter: Highlighter(
        language: 'yaml',
        theme: AppSyntaxHighlight.darkTheme,
      ),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DetailCodeEditor(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> checkEditor() async {
      final field = find.byWidgetPredicate(
        (w) => w is EditableText && w.controller == controller,
      );
      await tester.showKeyboard(field);
      final config = tester.testTextInput.setClientArgs!;
      expect(config['autocorrect'], false);
      expect(config['enableSuggestions'], false);
      expect(config['smartQuotesType'], '0');
      expect(config['smartDashesType'], '0');
      await tester.enterText(
        field,
        '{"services":{"qa":{"image":"nginx:alpine"}}}',
      );
      await tester.pump();
    }

    await checkEditor();
    await tester.tap(find.byTooltip('Open in full screen'));
    await tester.pumpAndSettle();
    await checkEditor();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(controller.text, '{"services":{"qa":{"image":"nginx:alpine"}}}');
    // A closed fullscreen editor must detach its controller listener.
    controller.text = 'services: {}';
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('line numbers follow wrapped lines while typing', (tester) async {
    final controller = AppSyntaxHighlight.createController(
      language: 'yaml',
      text: List.generate(20, (i) => 'key$i: value').join('\n'),
    );
    addTearDown(controller.dispose);
    const style = TextStyle(fontFamily: 'monospace', fontSize: 14);
    Widget page(double width, Key key) => MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            key: key,
            width: width,
            height: 500,
            child: LiteralCodeEditor(controller: controller, textStyle: style),
          ),
        ),
      ),
    );
    String numbers() => tester
        .widget<EditableText>(
          find.byWidgetPredicate(
            (w) => w is EditableText && w.controller != controller,
          ),
        )
        .controller
        .text;

    await tester.pumpWidget(page(300, const Key('a')));
    await tester.pumpAndSettle();
    expect(numbers().split('\n').where((l) => l.isNotEmpty), hasLength(20));

    final long = 'key3: ${'word ' * 40}';
    final edits = <String>[
      controller.text.replaceFirst('key3: value', long),
      controller.text.replaceFirst('key3: value', '$long\n\n$long'),
      controller.text.replaceFirst('key0: value\n', ''),
      '',
      'a\n',
      '$long\n',
      List.generate(30, (i) => i.isEven ? long : 'x$i').join('\n'),
    ];
    for (final (index, text) in edits.indexed) {
      await tester.pumpWidget(page(300, const Key('a')));
      controller.text = text;
      await tester.pumpAndSettle();
      final typed = numbers();
      // An editor that starts with this text has nothing to reuse.
      await tester.pumpWidget(page(300, Key('fresh $index')));
      await tester.pumpAndSettle();
      expect(typed, numbers(), reason: 'edit $index');
    }

    // Narrower: everything wraps anew.
    controller.text = edits.first;
    await tester.pumpAndSettle();
    final wide = '\n'.allMatches(numbers()).length;
    await tester.pumpWidget(page(200, const Key('fresh 6')));
    await tester.pumpAndSettle();
    expect('\n'.allMatches(numbers()).length, greaterThan(wide));
  });
}
