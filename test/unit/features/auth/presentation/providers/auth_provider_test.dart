import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/demo/demo_config.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/onboarding/onboarding_storage.dart';
import 'package:komodo_go/core/providers/connections_provider.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/providers/shared_preferences_provider.dart';
import 'package:komodo_go/core/providers/storage_provider.dart';
import 'package:komodo_go/core/storage/secure_storage_service.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/data/repositories/auth_repository.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAuthRepository extends Mock implements AuthRepository;

class _MockFlutterSecureStorage extends Mock implements FlutterSecureStorage;

const _credentials = ApiCredentials(
  baseUrl: 'https://komodo.example',
  apiKey: 'key',
  apiSecret: 'secret',
);
final _coreVersion = KomodoCoreVersion.parse('2.3.0');

void main() {
  setUpAll(() {
    registerFallbackValue(_credentials);
  });

  late Map<String, String> secureValues;
  late bool throwOnSecureRead;
  late bool throwOnSecureWrite;
  late _MockAuthRepository authRepository;
  late ProviderContainer container;

  ProviderContainer createContainer() {
    final storage = _MockFlutterSecureStorage();
    when(
      () => storage.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
      ),
    ).thenAnswer((invocation) async {
      if (throwOnSecureWrite) {
        throw Exception('Secure storage write unavailable');
      }
      final key = invocation.namedArguments[#key] as String;
      final value = invocation.namedArguments[#value] as String?;
      if (value == null) {
        secureValues.remove(key);
      } else {
        secureValues[key] = value;
      }
    });
    when(() => storage.read(key: any(named: 'key'))).thenAnswer((invocation) {
      if (throwOnSecureRead) {
        throw Exception('Secure storage unavailable');
      }
      return Future<String?>.syncValue(
        secureValues[invocation.namedArguments[#key] as String],
      );
    });
    when(() => storage.delete(key: any(named: 'key'))).thenAnswer(
      (invocation) async {
        secureValues.remove(invocation.namedArguments[#key] as String);
      },
    );

    return ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWith(
          (ref) => SharedPreferences.getInstance(),
        ),
        flutterSecureStorageProvider.overrideWith((ref) => storage),
        authRepositoryProvider.overrideWith((ref) => authRepository),
      ],
    );
  }

  setUp(() {
    secureValues = <String, String>{};
    throwOnSecureRead = false;
    throwOnSecureWrite = false;
    authRepository = _MockAuthRepository();
    SharedPreferences.setMockInitialValues({onboardingSeenKey: true});
    container = createContainer();
    addTearDown(() => container.dispose());
  });

  Future<String> seedConnection() async {
    final store = await container.read(connectionsStoreProvider.future);
    final profile = await store.addConnection(
      name: 'Homelab',
      credentials: _credentials,
    );
    await store.setActiveConnectionId(profile.id);
    return profile.id;
  }

  group('Auth', () {
    test('restores and validates stored credentials on startup', () async {
      when(
        () => authRepository.validateCredentials(any()),
      ).thenAnswer((_) async => Right(_coreVersion));
      final connectionId = await seedConnection();

      final state = await container.read(authProvider.future);

      expect(state.isAuthenticated, isTrue);
      expect(state.connection?.id, connectionId);
      expect(state.credentials?.apiKey, 'key');
      expect(container.read(komodoCoreVersionProvider)?.display, 'v2.3.0');
    });

    test(
      'failed validation surfaces an error state, not authenticated',
      () async {
        when(
          () => authRepository.validateCredentials(any()),
        ).thenAnswer((_) async => const Left(Failure.auth()));
        await seedConnection();

        final state = await container.read(authProvider.future);

        expect(state.isAuthenticated, isFalse);
        expect(state, isA<AuthStateError>());
        expect(
          (state as AuthStateError).failure.displayMessage,
          contains('Could not connect to "Homelab"'),
        );
      },
    );

    test('missing saved credentials surface recovery instructions', () async {
      final connectionId = await seedConnection();
      final store = await container.read(connectionsStoreProvider.future);
      await store.deleteCredentials(connectionId);

      final state = await container.read(authProvider.future);

      expect(state, isA<AuthStateError>());
      expect(
        (state as AuthStateError).failure.displayMessage,
        allOf(
          contains('saved credentials for "Homelab" are unavailable'),
          contains('choose Edit'),
          contains('API key and secret'),
        ),
      );
      verifyNever(() => authRepository.validateCredentials(any()));
    });

    test(
      'selecting a connection with missing credentials surfaces feedback',
      () async {
        when(
          () => authRepository.validateCredentials(any()),
        ).thenAnswer((_) async => Right(_coreVersion));
        await seedConnection();
        await container.read(authProvider.future);

        final store = await container.read(connectionsStoreProvider.future);
        final unavailable = await store.addConnection(
          name: 'Production VPS',
          credentials: _credentials,
        );
        await store.deleteCredentials(unavailable.id);
        await container.read(connectionsProvider.notifier).reload();
        await container.read(authProvider.future);
        clearInteractions(authRepository);

        await container
            .read(authProvider.notifier)
            .selectConnection(unavailable.id);
        await container.pump();

        final state = container.read(authProvider).value;
        expect(state, isA<AuthStateError>());
        expect(
          (state! as AuthStateError).failure.displayMessage,
          allOf(
            contains('saved credentials for "Production VPS" are unavailable'),
            contains('choose Edit'),
          ),
        );
        verifyNever(() => authRepository.validateCredentials(any()));
      },
    );

    test('secure storage errors surface recovery instructions', () async {
      await seedConnection();
      throwOnSecureRead = true;

      final state = await container.read(authProvider.future);

      expect(state, isA<AuthStateError>());
      expect(
        (state as AuthStateError).failure.displayMessage,
        allOf(
          contains('Could not read the saved credentials for "Homelab"'),
          contains('secure storage'),
          contains('choose Edit'),
        ),
      );
      verifyNever(() => authRepository.validateCredentials(any()));
    });

    test('login persists the connection and credentials', () async {
      when(
        () => authRepository.validateCredentials(any()),
      ).thenAnswer((_) async => Right(_coreVersion));
      when(
        () => authRepository.authenticate(
          baseUrl: any(named: 'baseUrl'),
          apiKey: any(named: 'apiKey'),
          apiSecret: any(named: 'apiSecret'),
          proxyAuthEnabled: any(named: 'proxyAuthEnabled'),
          proxyAuthUsername: any(named: 'proxyAuthUsername'),
          proxyAuthPassword: any(named: 'proxyAuthPassword'),
          customHeaders: any(named: 'customHeaders'),
        ),
      ).thenAnswer((_) async => const Right(_credentials));

      // No stored connections yet: starts unauthenticated.
      SharedPreferences.setMockInitialValues({onboardingSeenKey: false});
      container.dispose();
      container = createContainer();

      expect(
        (await container.read(authProvider.future)).isAuthenticated,
        isFalse,
      );

      final attempt = container
          .read(authProvider.notifier)
          .login(
            baseUrl: 'https://komodo.example',
            apiKey: 'key',
            apiSecret: 'secret',
            name: 'Homelab',
          );
      // The router would discard setup for a loading state without a value.
      expect(container.read(authProvider).isLoading, isTrue);
      expect(container.read(authProvider).hasValue, isTrue);
      await attempt;

      final state = container.read(authProvider).value;
      expect(state?.isAuthenticated, isTrue);
      expect(state?.connection?.name, 'Homelab');

      final store = await container.read(connectionsStoreProvider.future);
      final stored = await store.getCredentials(state!.connection!.id);
      expect(stored?.apiKey, 'key');
      expect(stored?.apiSecret, 'secret');
    });

    test(
      'login reports secure storage failures without adding a profile',
      () async {
        when(
          () => authRepository.authenticate(
            baseUrl: any(named: 'baseUrl'),
            apiKey: any(named: 'apiKey'),
            apiSecret: any(named: 'apiSecret'),
            proxyAuthEnabled: any(named: 'proxyAuthEnabled'),
            proxyAuthUsername: any(named: 'proxyAuthUsername'),
            proxyAuthPassword: any(named: 'proxyAuthPassword'),
            customHeaders: any(named: 'customHeaders'),
          ),
        ).thenAnswer((_) async => const Right(_credentials));

        SharedPreferences.setMockInitialValues({onboardingSeenKey: false});
        container.dispose();
        container = createContainer();
        expect(
          (await container.read(authProvider.future)).isAuthenticated,
          isFalse,
        );
        throwOnSecureWrite = true;

        await container
            .read(authProvider.notifier)
            .login(
              baseUrl: 'https://komodo.example',
              apiKey: 'key',
              apiSecret: 'secret',
              name: 'Homelab',
            );

        final state = container.read(authProvider).value;
        expect(state, isA<AuthStateError>());
        expect(
          (state! as AuthStateError).failure.displayMessage,
          contains('could not be saved securely'),
        );
        final store = await container.read(connectionsStoreProvider.future);
        expect(await store.listConnections(), isEmpty);
      },
    );

    test('logout clears the active connection and authentication', () async {
      when(
        () => authRepository.validateCredentials(any()),
      ).thenAnswer((_) async => Right(_coreVersion));
      await seedConnection();
      await container.read(authProvider.future);

      await container.read(authProvider.notifier).logout();
      await container.pump();

      expect(
        container.read(authProvider).value,
        const AuthState.unauthenticated(),
      );
      final store = await container.read(connectionsStoreProvider.future);
      expect(await store.getActiveConnectionId(), isNull);
    });

    test('selectConnection validates the credentials exactly once', () async {
      when(
        () => authRepository.validateCredentials(any()),
      ).thenAnswer((_) async => Right(_coreVersion));
      await seedConnection();
      await container.read(authProvider.future);

      final second = await container
          .read(connectionsProvider.notifier)
          .addConnection(name: 'Second', credentials: _credentials);
      await container.read(authProvider.future);
      await container.pump();
      clearInteractions(authRepository);

      await container.read(authProvider.notifier).selectConnection(second.id);
      await container.read(authProvider.future);
      await container.pump();

      final state = container.read(authProvider).value;
      expect(state?.isAuthenticated, isTrue);
      expect(state?.connection?.id, second.id);
      verify(() => authRepository.validateCredentials(any())).called(1);
    });

    group('with a live connection', () {
      late String connectionId;

      void whenAuthenticate(Either<Failure, ApiCredentials> result) {
        when(
          () => authRepository.authenticate(
            baseUrl: any(named: 'baseUrl'),
            apiKey: any(named: 'apiKey'),
            apiSecret: any(named: 'apiSecret'),
            proxyAuthEnabled: any(named: 'proxyAuthEnabled'),
            proxyAuthUsername: any(named: 'proxyAuthUsername'),
            proxyAuthPassword: any(named: 'proxyAuthPassword'),
            customHeaders: any(named: 'customHeaders'),
          ),
        ).thenAnswer((_) async => result);
      }

      Future<Failure?> addSecond() => container
          .read(authProvider.notifier)
          .addConnection(
            baseUrl: 'https://second.example',
            apiKey: 'key',
            apiSecret: 'secret',
            name: 'Second',
          );

      setUp(() async {
        when(
          () => authRepository.validateCredentials(any()),
        ).thenAnswer((_) async => Right(_coreVersion));
        connectionId = await seedConnection();
        container.listen(authProvider, (_, _) {});
        await container.read(authProvider.future);
        clearInteractions(authRepository);
      });

      test('a failed addConnection keeps the session', () async {
        whenAuthenticate(const Left(Failure.auth(message: 'Wrong key')));
        final states = <AuthState?>[];
        container.listen(authProvider, (_, next) => states.add(next.value));

        final failure = await addSecond();

        expect(failure?.displayMessage, 'Wrong key');
        expect(states, isEmpty);
        expect(
          container.read(activeConnectionProvider)?.connectionId,
          connectionId,
        );
      });

      test('addConnection that cannot be saved keeps the session', () async {
        whenAuthenticate(const Right(_credentials));
        throwOnSecureWrite = true;

        expect(
          (await addSecond())?.displayMessage,
          contains('could not be saved securely'),
        );
        expect(
          container.read(authProvider).value?.connection?.id,
          connectionId,
        );
      });

      test('addConnection switches through the splash state', () async {
        whenAuthenticate(const Right(_credentials));
        final states = <AuthState?>[];
        container.listen(authProvider, (_, next) => states.add(next.value));

        expect(await addSecond(), isNull);
        await container.read(authProvider.future);

        expect(states.first, const AuthState.loading());
        expect(
          container.read(authProvider).value?.connection?.name,
          'Second',
        );
      });

      test(
        'renaming neither validates again nor replaces the client',
        () async {
          final dio = container.read(dioProvider);

          await container
              .read(connectionsProvider.notifier)
              .updateConnectionDetails(
                connectionId: connectionId,
                name: 'Rack',
              );
          await container.pump();

          expect(
            container.read(authProvider).value?.connection?.name,
            'Rack',
          );
          expect(container.read(activeConnectionProvider)?.name, 'Rack');
          expect(container.read(dioProvider), same(dio));
          verifyNever(() => authRepository.validateCredentials(any()));
        },
      );

      test('new credentials of the active connection are validated', () async {
        await container
            .read(connectionsProvider.notifier)
            .updateConnectionDetails(
              connectionId: connectionId,
              apiKey: 'new-key',
            );
        await container.read(authProvider.future);

        final validated =
            verify(
                  () => authRepository.validateCredentials(captureAny()),
                ).captured.single
                as ApiCredentials;
        expect(validated.apiKey, 'new-key');
      });

      test('logging out while connecting wins over a late answer', () async {
        final answer = Completer<Either<Failure, KomodoCoreVersion>>();
        when(
          () => authRepository.validateCredentials(any()),
        ).thenAnswer((_) => answer.future);
        unawaited(
          container.read(authProvider.notifier).selectConnection(connectionId),
        );
        await untilCalled(() => authRepository.validateCredentials(any()));

        await container.read(authProvider.notifier).logout();
        answer.complete(Right(_coreVersion));
        await container.pump();
        await Future<void>.delayed(Duration.zero);

        expect(
          container.read(authProvider).value,
          const AuthState.unauthenticated(),
        );
        expect(container.read(activeConnectionProvider), isNull);
      });

      test('an explicit logout survives an app restart', () async {
        await container.read(authProvider.notifier).logout();
        container.dispose();
        container = createContainer();

        expect(
          await container.read(authProvider.future),
          const AuthState.unauthenticated(),
        );
      });
    });

    test('the demo is never activated on its own', () async {
      final store = await container.read(connectionsStoreProvider.future);
      await store.addConnection(
        id: demoConnectionId,
        name: demoConnectionName,
        credentials: _credentials,
      );

      final state = await container.read(connectionsProvider.future);

      expect(state.activeConnectionId, isNull);
    });
  });
}
