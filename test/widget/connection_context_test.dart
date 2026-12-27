import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/widgets/connection_scope.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('shows connection and target before a destructive action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const name = 'Staging cluster with a long display name';
    bool? confirmed;
    await tester.pumpWidget(
      ConnectionScope(
        name: name,
        child: MaterialApp(
          home: Scaffold(
            appBar: const MainAppBar(
              title: 'Billing',
              status: MainAppBarStatus(label: 'Running'),
            ),
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  confirmed = await confirmDestructive(
                    context,
                    title: 'Stop Billing?',
                    message: 'This will stop Billing.',
                    confirmLabel: 'Stop',
                  );
                },
                child: const Text('Review'),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text(name), findsOneWidget);
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('Connection · $name'), findsOneWidget);
    expect(find.text('Stop Billing?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(confirmed, isFalse);
  });
}
