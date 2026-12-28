import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/app.dart';
import 'package:komodo_go/composition/home/home_view.dart';
import 'package:komodo_go/composition/settings/add_connection_sheet.dart';
import 'package:komodo_go/core/connections/connection_profile.dart';
import 'package:komodo_go/core/storage/secure_storage_service.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/auth/presentation/views/auth_loading_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _authenticated = AuthState.authenticated(
  connection: ConnectionProfile(
    id: 'c1',
    name: 'Homelab',
    baseUrl: 'https://komodo.example.com',
    createdAt: DateTime(2025),
    lastUsedAt: DateTime(2025),
  ),
  credentials: const ApiCredentials(
    baseUrl: 'https://komodo.example.com',
    apiKey: 'key',
    apiSecret: 'secret',
  ),
);

class _Auth extends Auth {
  @override
  Future<AuthState> build() async => _authenticated;

  AuthState get auth => state.requireValue;
  set auth(AuthState value) => state = AsyncValue.data(value);
}

void main() {
  testWidgets('switching connections leaves nothing of the old one on screen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final auth = _Auth();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(() => auth)],
        child: const KomodoApp(),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    expect(find.byType(HomeView), findsOneWidget);
    AddConnectionSheet.show(tester.element(find.byType(HomeView))).ignore();
    await settle();
    expect(find.byType(AddConnectionSheet), findsOneWidget);

    auth.auth = const AuthState.loading();
    await settle();
    expect(find.byKey(AuthLoadingView.loadingKey), findsOneWidget);
    expect(find.byType(AddConnectionSheet), findsNothing);
    expect(find.byType(HomeView, skipOffstage: false), findsNothing);

    auth.auth = _authenticated;
    await settle();
    expect(find.byType(HomeView), findsOneWidget);
  });

  testWidgets('a server that answers at once does not break the switch', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final auth = _Auth();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(() => auth)],
        child: const KomodoApp(),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // The answer arrives within a few frames, so the old shell must already be
    // gone when the new one is built.
    for (final frames in [0, 1, 2, 5]) {
      auth.auth = const AuthState.loading();
      for (var i = 0; i < frames; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      auth.auth = _authenticated;
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull, reason: '$frames frames');
      }
      expect(find.byType(HomeView), findsOneWidget);
    }
  });
}
