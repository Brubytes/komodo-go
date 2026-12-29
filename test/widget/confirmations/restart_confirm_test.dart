import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/presentation/widgets/deployment_card.dart';
import 'package:komodo_go/features/deployments/presentation/widgets/deployment_confirm.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_confirm.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final cases = <String, Future<bool> Function(BuildContext)>{
    'stack': (context) => confirmStackAction(
      context,
      action: StackAction.restart,
      name: 'web',
      state: StackState.running,
      needsDeploy: false,
    ),
    'deployment': (context) => confirmDeploymentAction(
      context,
      action: DeploymentAction.restart,
      name: 'web',
      state: DeploymentState.running,
    ),
  };

  for (final MapEntry(key: kind, value: confirm) in cases.entries) {
    testWidgets('$kind restart only runs after confirming', (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const Scaffold();
            },
          ),
        ),
      );

      var result = confirm(context);
      await tester.pumpAndSettle();
      expect(find.text('Restart web?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await result, isFalse);

      result = confirm(context);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restart'));
      await tester.pumpAndSettle();
      expect(await result, isTrue);
    });
  }
}
