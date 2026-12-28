import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/api/custom_header.dart';
import 'package:komodo_go/core/connections/connection_profile.dart';
import 'package:komodo_go/core/demo/demo_config.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/connections_provider.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/auth/presentation/views/login_view.dart';
import 'package:komodo_go/features/auth/presentation/widgets/advanced_connection_settings_card.dart';
import 'package:material_ui/material_ui.dart';

class _TestAuth extends Auth {
  _TestAuth(this._initialState, {this.failureOnSelect});

  final AuthState _initialState;
  final Failure? failureOnSelect;
  String? selectedConnectionId;
  final attempts = <(String, String, String, String?)>[];

  @override
  Future<void> login({
    required String baseUrl,
    required String apiKey,
    required String apiSecret,
    String? name,
    bool proxyAuthEnabled = false,
    String? proxyAuthUsername,
    String? proxyAuthPassword,
    List<CustomHeader> customHeaders = const [],
  }) async {
    attempts.add((baseUrl, apiKey, apiSecret, name));
    state = const AsyncValue.data(
      AuthState.error(
        failure: Failure.auth(message: 'Invalid API credentials'),
      ),
    );
  }

  @override
  Future<AuthState> build() async => _initialState;

  @override
  Future<void> selectConnection(String connectionId) async {
    selectedConnectionId = connectionId;
    if (failureOnSelect case final failure?) {
      state = AsyncValue.data(AuthState.error(failure: failure));
    }
  }
}

class _TestConnections extends Connections {
  _TestConnections(this._state);

  final ConnectionsState _state;

  @override
  Future<ConnectionsState> build() async => _state;
}

void main() {
  final demo = ConnectionProfile(
    id: demoConnectionId,
    name: demoConnectionName,
    baseUrl: 'http://127.0.0.1:1234',
    createdAt: DateTime(2025),
    lastUsedAt: DateTime(2025),
  );

  Future<_TestAuth> openLogin(
    WidgetTester tester,
    List<ConnectionProfile> profiles,
  ) async {
    final auth = _TestAuth(const AuthState.unauthenticated());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(() => auth),
          connectionsProvider.overrideWith(
            () => _TestConnections(
              ConnectionsState(connections: profiles, activeConnectionId: null),
            ),
          ),
        ],
        child: const MaterialApp(home: LoginView()),
      ),
    );
    await tester.pumpAndSettle();
    return auth;
  }

  testWidgets('Bundled demo is an explicit choice without a saved URL', (
    tester,
  ) async {
    final auth = await openLogin(tester, [demo]);
    expect(find.text('Saved connections'), findsNothing);
    expect(find.text(demo.baseUrl), findsNothing);
    expect(
      find.text('Sample data on this device. No credentials needed.'),
      findsOneWidget,
    );
    expect(find.byType(TextFormField), findsNothing);
    await tester.tap(find.text('Explore demo'));
    await tester.pumpAndSettle();
    expect(auth.selectedConnectionId, demoConnectionId);
  });

  testWidgets(
    'A user-created loopback profile stays selectable without a bundled demo',
    (tester) async {
      final auth = await openLogin(tester, [demo.copyWith(id: 'real')]);
      expect(find.text('Saved connections'), findsOneWidget);
      expect(find.text('Explore demo'), findsNothing);
      await tester.tap(find.text(demo.baseUrl));
      expect(auth.selectedConnectionId, 'real');
    },
  );

  testWidgets(
    'Setup shows credentials first, splits paste and retains values on retry',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final auth = await openLogin(tester, [demo]);
      await tester.tap(find.text('Connect to Komodo'));
      await tester.pumpAndSettle();
      expect(find.text('Explore demo'), findsNothing);
      expect(find.text('Get your API key'), findsNothing);
      final url = find.byKey(const Key('login_serverUrl'));
      final key = find.byKey(const Key('login_apiKey'));
      final secret = find.byKey(const Key('login_apiSecret'));
      final name = find.widgetWithText(TextFormField, 'Name (optional)');
      expect(tester.getTopLeft(url).dy, lessThan(tester.getTopLeft(key).dy));
      expect(tester.getTopLeft(key).dy, lessThan(tester.getTopLeft(secret).dy));
      expect(tester.getBottomLeft(secret).dy, lessThan(568));
      expect(
        tester.getTopLeft(secret).dy,
        lessThan(tester.getTopLeft(name).dy),
      );
      await tester.tap(find.text('Where do I get a key?'));
      await tester.pumpAndSettle();
      expect(find.text('Get your API key'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.enterText(url, 'komodo.example.com/');
      await tester.enterText(key, 'mykey:mysecret');
      await tester.enterText(name, 'Home');
      final save = find.byKey(const Key('login_saveConnection'));
      for (var i = 0; i < 2; i++) {
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(find.text('Invalid API credentials'), findsOneWidget);
        expect(auth.attempts.length, i + 1);
        expect(auth.attempts.last, (
          'https://komodo.example.com',
          'mykey',
          'mysecret',
          'Home',
        ));
      }
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Explore demo'), findsOneWidget);
      expect(find.text('Invalid API credentials'), findsNothing);
    },
  );

  testWidgets('Field errors go away as the fields are filled', (tester) async {
    await openLogin(tester, const []);
    await tester.tap(find.text('Connect to Komodo'));
    await tester.pumpAndSettle();

    final url = find.byKey(const Key('login_serverUrl'));
    await tester.enterText(url, 'x');
    await tester.enterText(url, '');
    await tester.pumpAndSettle();
    expect(find.text('Please enter the server URL'), findsNothing);

    final save = find.byKey(const Key('login_saveConnection'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Please enter the server URL'), findsOneWidget);
    expect(find.text('Please enter your API key'), findsOneWidget);
    expect(find.text('Please enter your API secret'), findsOneWidget);

    await tester.enterText(url, 'https://komodo.example.com');
    await tester.pumpAndSettle();
    expect(find.text('Please enter the server URL'), findsNothing);
    expect(find.text('Please enter your API key'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('login_apiKey')), 'k:s');
    await tester.pumpAndSettle();
    expect(find.text('Please enter your API key'), findsNothing);
    expect(find.text('Please enter your API secret'), findsNothing);
  });

  testWidgets('Advanced config is as wide as the fields', (tester) async {
    await openLogin(tester, const []);
    await tester.tap(find.text('Connect to Komodo'));
    await tester.pumpAndSettle();

    final field = tester.getRect(find.byKey(const Key('login_serverUrl')));
    final card = tester.getRect(
      find
          .descendant(
            of: find.byType(AdvancedConnectionSettingsCard),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(card.left, field.left);
    expect(card.right, field.right);
  });

  testWidgets('Selects a saved connection from login view', (tester) async {
    final connection = ConnectionProfile(
      id: 'conn-1',
      name: 'Production',
      baseUrl: 'https://komodo.example.com',
      createdAt: DateTime(2025),
      lastUsedAt: DateTime(2025),
    );
    final testAuth = _TestAuth(const AuthState.unauthenticated());
    final testConnections = _TestConnections(
      ConnectionsState(connections: [connection], activeConnectionId: null),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(() => testAuth),
          connectionsProvider.overrideWith(() => testConnections),
        ],
        child: const MaterialApp(home: LoginView()),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Saved connections'), findsOneWidget);

    await tester.tap(find.text('Production'));
    await tester.pump();

    expect(testAuth.selectedConnectionId, 'conn-1');
  });

  testWidgets('Shows detailed feedback when a saved connection fails', (
    tester,
  ) async {
    final connection = ConnectionProfile(
      id: 'conn-1',
      name: 'Production VPS',
      baseUrl: 'https://komodo.example.com',
      createdAt: DateTime(2025),
      lastUsedAt: DateTime(2025),
    );
    final testAuth = _TestAuth(
      const AuthState.unauthenticated(),
      failureOnSelect: const Failure.auth(
        message: 'The saved credentials are unavailable. Enter the API key and secret again.',
      ),
    );
    final testConnections = _TestConnections(
      ConnectionsState(connections: [connection], activeConnectionId: null),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(() => testAuth),
          connectionsProvider.overrideWith(() => testConnections),
        ],
        child: const MaterialApp(home: LoginView()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Production VPS'));
    await tester.pump();

    expect(find.text('Could not connect to Production VPS'), findsOneWidget);
    expect(
      find.text(
        'The saved credentials are unavailable. Enter the API key and secret again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Edit credentials'), findsOneWidget);
  });
}
