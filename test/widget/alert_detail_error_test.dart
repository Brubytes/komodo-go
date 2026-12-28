import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/features/notifications/presentation/providers/alerts_provider.dart';
import 'package:komodo_go/features/notifications/presentation/views/alert_detail_view.dart';
import 'package:material_ui/material_ui.dart';

class _NoAlerts extends Alerts {
  @override
  Future<AlertsState> build() async =>
      const AlertsState(items: [], nextPage: null);
}

void main() {
  testWidgets('a failed request is not shown as a missing alert', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          alertsProvider.overrideWith(_NoAlerts.new),
          alertDetailProvider('a1').overrideWith(
            (ref) async =>
                throw const FailureException(Failure.server(message: 'boom')),
          ),
        ],
        child: const MaterialApp(home: AlertDetailView(alertId: 'a1')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Failed to load alert'), findsOneWidget);
    expect(find.text('Alert not found'), findsNothing);
  });
}
