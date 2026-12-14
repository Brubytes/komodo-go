import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/composition/stacks/stack_config_editor.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/views/stack_detail/stack_action_bar.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:material_ui/material_ui.dart';

/// UI for Komodo Core 2.4 features: shown only when Core supports them.
void main() {
  setUpAll(AppSyntaxHighlight.ensureInitialized);

  group('StackActionBar cancel deploy', () {
    Future<List<StackAction>> pump(
      WidgetTester tester, {
      required StackState state,
      required bool canCancelDeploy,
    }) async {
      final actions = <StackAction>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StackActionBar(
              state: state,
              needsDeploy: false,
              onAction: actions.add,
              canCancelDeploy: canCancelDeploy,
            ),
          ),
        ),
      );
      return actions;
    }

    testWidgets('shows while deploying on Komodo 2.4', (tester) async {
      final actions = await pump(
        tester,
        state: StackState.deploying,
        canCancelDeploy: true,
      );

      await tester.tap(find.text('Cancel deploy'));
      expect(actions, [StackAction.cancelDeploy]);
    });

    testWidgets('hidden when not deploying or on older Cores', (tester) async {
      await pump(tester, state: StackState.running, canCancelDeploy: true);
      expect(find.text('Cancel deploy'), findsNothing);

      await pump(tester, state: StackState.deploying, canCancelDeploy: false);
      expect(find.text('Cancel deploy'), findsNothing);
    });
  });

  group('StackConfigEditorContent 2.4 options', () {
    Future<StackConfigEditorContentState> pump(
      WidgetTester tester, {
      required bool showKomodo24Options,
    }) async {
      final key = GlobalKey<StackConfigEditorContentState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StackConfigEditorContent(
                key: key,
                stackIdOrName: 'qa',
                initialConfig: const StackConfig(),
                showKomodo24Options: showKomodo24Options,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return key.currentState!;
    }

    Future<void> expand(WidgetTester tester, String title) async {
      final header = find.text(title);
      await tester.ensureVisible(header);
      await tester.tap(header);
      await tester.pumpAndSettle();
    }

    testWidgets('toggles send force_recreate and send_unhealthy_alerts', (
      tester,
    ) async {
      final state = await pump(tester, showKomodo24Options: true);

      await expand(tester, 'Advanced');
      final recreate = find.byKey(const ValueKey('stack_cfg_force_recreate'));
      await tester.ensureVisible(recreate);
      await tester.tap(recreate);
      await expand(tester, 'Auto Update');
      final unhealthy = find.byKey(
        const ValueKey('stack_cfg_send_unhealthy_alerts'),
      );
      await tester.ensureVisible(unhealthy);
      await tester.tap(unhealthy);
      await tester.pumpAndSettle();

      final params = state.buildPartialConfigParams();
      expect(params['force_recreate'], isTrue);
      expect(params['send_unhealthy_alerts'], isFalse);
    });

    testWidgets('hidden for Cores before 2.4', (tester) async {
      await pump(tester, showKomodo24Options: false);
      await expand(tester, 'Advanced');
      await expand(tester, 'Auto Update');

      expect(
        find.byKey(const ValueKey('stack_cfg_force_recreate')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('stack_cfg_send_unhealthy_alerts')),
        findsNothing,
      );
    });
  });
}
