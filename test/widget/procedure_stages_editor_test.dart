import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/theme/app_theme.dart';
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/procedures/data/models/procedure_execution_catalog.dart';
import 'package:komodo_go/features/procedures/presentation/widgets/procedure_stages_timeline.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_option.dart';
import 'package:komodo_go/shared/resources/models/resource_ref.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('procedure_execution_catalog', () {
    test('serializes and compares procedure stages cleanly', () {
      const stagesA = [
        ProcedureStage(
          name: 'Stage 1',
          executions: [
            EnabledExecution(
              execution: {
                'type': 'BackupCoreDatabase',
                'params': <String, dynamic>{},
              },
            ),
          ],
        ),
      ];
      const stagesB = [
        ProcedureStage(
          name: 'Stage 1',
          enabled: false,
          executions: [
            EnabledExecution(
              execution: {
                'type': 'BackupCoreDatabase',
                'params': <String, dynamic>{},
              },
            ),
          ],
        ),
      ];

      expect(procedureStagesEqual(stagesA, List.from(stagesA)), isTrue);
      expect(procedureStagesEqual(stagesA, stagesB), isFalse);

      final serialized = serializeProcedureStages(stagesA);
      expect(serialized, [
        {
          'name': 'Stage 1',
          'enabled': true,
          'executions': [
            {
              'execution': {
                'type': 'BackupCoreDatabase',
                'params': <String, dynamic>{},
              },
              'enabled': true,
            },
          ],
        },
      ]);
    });
  });

  group('ProcedureStagesEditor widget', () {
    Widget wrap(Widget child) {
      return ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: child,
            ),
          ),
        ),
      );
    }

    testWidgets('adds a stage from empty state and marks dirty', (
      tester,
    ) async {
      final editorKey = GlobalKey<ProcedureStagesEditorState>();
      var dirty = false;

      await tester.pumpWidget(
        wrap(
          ProcedureStagesEditor(
            key: editorKey,
            initialStages: const [],
            onDirtyChanged: (v) => dirty = v,
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('procedure_add_stage_empty')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('procedure_add_stage_empty')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('stage_name_field')),
        'Preflight',
      );
      await tester.tap(find.byKey(const ValueKey('stage_name_confirm')));
      await tester.pumpAndSettle();

      expect(dirty, isTrue);
      expect(find.text('Preflight'), findsOneWidget);
      expect(editorKey.currentState?.buildStagesPayload(), [
        {'name': 'Preflight', 'enabled': true, 'executions': <Object?>[]},
      ]);
    });

    testWidgets('toggles, reorders, and adds executions to stages', (
      tester,
    ) async {
      final editorKey = GlobalKey<ProcedureStagesEditorState>();
      const initial = [
        ProcedureStage(name: 'First'),
        ProcedureStage(name: 'Second'),
      ];
      const options = [
        ResourceOption(
          ref: ResourceRef(kind: ResourceKind.stacks, id: 'stack-1'),
          name: 'Core Stack',
        ),
      ];

      await tester.pumpWidget(
        wrap(
          ProcedureStagesEditor(
            key: editorKey,
            initialStages: initial,
            resourceOptions: options,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Toggle Stage 1 disabled
      await tester.tap(find.byKey(const ValueKey('stage_enabled_switch_0')));
      await tester.pumpAndSettle();
      expect(editorKey.currentState?.buildStagesPayload()[0]['enabled'], false);

      // Move Stage 1 down (swap First and Second)
      await tester.tap(find.byKey(const ValueKey('stage_menu_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move down'));
      await tester.pumpAndSettle();

      final reordered = editorKey.currentState!.buildStagesPayload();
      expect(reordered[0]['name'], 'Second');
      expect(reordered[1]['name'], 'First');

      // Add an execution to Stage 1 ("Second")
      await tester.tap(find.byKey(const ValueKey('stage_add_execution_0')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('execution_target_field')),
        'stack-1',
      );
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      final withExec = editorKey.currentState!.buildStagesPayload();
      final execs = withExec[0]['executions'] as List;
      expect(execs, hasLength(1));
      expect(execs.first, {
        'execution': {
          'type': 'DeployStack',
          'params': {'stack': 'stack-1'},
        },
        'enabled': true,
      });
    });

    testWidgets('custom execution type keeps the guided target', (
      tester,
    ) async {
      final editorKey = GlobalKey<ProcedureStagesEditorState>();

      await tester.pumpWidget(
        wrap(
          ProcedureStagesEditor(
            key: editorKey,
            initialStages: const [ProcedureStage(name: 'Only')],
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('stage_add_execution_0')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('execution_target_field')),
        'stack-9',
      );
      await tester.tap(
        find.byKey(const ValueKey('execution_custom_type_switch')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      final execs =
          editorKey.currentState!.buildStagesPayload()[0]['executions'] as List;
      expect(execs.single, {
        'execution': {
          'type': 'DeployStack',
          'params': {'stack': 'stack-9'},
        },
        'enabled': true,
      });
    });
  });
}
