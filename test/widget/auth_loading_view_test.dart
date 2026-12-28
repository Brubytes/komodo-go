import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/connections/connection_profile.dart';
import 'package:komodo_go/core/providers/connections_provider.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/auth/presentation/views/auth_loading_view.dart';
import 'package:material_ui/material_ui.dart';

class _Auth extends Auth {
  bool loggedOut = false;

  @override
  Future<AuthState> build() async => const AuthState.loading();

  @override
  Future<void> logout() async => loggedOut = true;
}

class _Connections extends Connections {
  @override
  Future<ConnectionsState> build() async => ConnectionsState(
    connections: [
      ConnectionProfile(
        id: 'c1',
        name: 'Homelab',
        baseUrl: 'https://komodo.example.com',
        createdAt: DateTime(2025),
        lastUsedAt: DateTime(2025),
      ),
    ],
    activeConnectionId: 'c1',
  );
}

void main() {
  testWidgets('a slow connect names the server and offers a way out', (
    tester,
  ) async {
    final auth = _Auth();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(() => auth),
          connectionsProvider.overrideWith(_Connections.new),
        ],
        child: const MaterialApp(home: AuthLoadingView()),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Homelab'), findsNothing);

    await tester.pump(AuthLoadingView.detailsDelay);
    await tester.pump();
    expect(find.text('Connecting to Homelab…'), findsOneWidget);

    await tester.tap(find.text('Switch connection'));
    expect(auth.loggedOut, isTrue);
  });
}
