import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/home/home_attention_provider.dart';
import 'package:komodo_go/composition/review/app_review_coordinator.dart';
import 'package:komodo_go/core/connections/connection_profile.dart';
import 'package:komodo_go/core/demo/demo_config.dart';
import 'package:komodo_go/core/review/app_review_driver.dart';
import 'package:komodo_go/core/review/app_review_policy.dart';
import 'package:komodo_go/core/review/app_review_provider.dart';
import 'package:komodo_go/core/review/app_review_service.dart';
import 'package:komodo_go/core/review/app_review_storage.dart';
import 'package:komodo_go/core/storage/secure_storage_service.dart';
import 'package:komodo_go/features/actions/data/models/action.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_provider.dart';
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/procedures/presentation/providers/procedures_provider.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';
import 'package:komodo_go/features/syncs/presentation/providers/syncs_provider.dart';

class _InMemoryStorage implements AppReviewStorage {
  _InMemoryStorage(this.metrics);

  AppReviewMetrics metrics;

  @override
  Future<AppReviewMetrics> load() async => metrics;

  @override
  Future<void> save(AppReviewMetrics value) async {
    metrics = value;
  }
}

class _FakeDriver implements AppReviewDriver {
  int requestReviewCalls = 0;

  @override
  bool get isSupportedPlatform => true;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<void> requestReview() async {
    requestReviewCalls++;
  }

  @override
  Future<bool> openStoreListing({required String appStoreId}) async => true;
}

class _FixedAuth extends Auth {
  _FixedAuth(this._state);

  final AuthState _state;

  @override
  Future<AuthState> build() async => _state;
}

class _FixedServers extends Servers {
  _FixedServers(this._servers);

  final List<Server> _servers;

  @override
  Future<List<Server>> build() async => _servers;
}

class _EmptyStacks extends Stacks {
  @override
  Future<List<StackListItem>> build() async => const [];
}

class _EmptyDeployments extends Deployments {
  @override
  Future<List<Deployment>> build() async => const [];
}

class _EmptyBuilds extends Builds {
  @override
  Future<List<BuildListItem>> build() async => const [];
}

class _EmptyRepos extends Repos {
  @override
  Future<List<RepoListItem>> build() async => const [];
}

class _EmptyProcedures extends Procedures {
  @override
  Future<List<ProcedureListItem>> build() async => const [];
}

class _EmptyActions extends Actions {
  @override
  Future<List<ActionListItem>> build() async => const [];
}

class _EmptySyncs extends Syncs {
  @override
  Future<List<ResourceSyncListItem>> build() async => const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final day0 = DateTime.utc(2026, 5, 1, 9);
  final day8 = day0.add(const Duration(days: 8));
  const creds = ApiCredentials(
    baseUrl: 'https://komodo.example.com',
    apiKey: 'key',
    apiSecret: 'secret',
  );
  final realProfile = ConnectionProfile(
    id: 'conn-prod',
    name: 'Production',
    baseUrl: 'https://komodo.example.com',
    createdAt: day0,
    lastUsedAt: day8,
  );
  final demoProfile = ConnectionProfile(
    id: demoConnectionId,
    name: demoConnectionName,
    baseUrl: 'http://127.0.0.1:9120',
    createdAt: day0,
    lastUsedAt: day8,
  );
  const healthyServer = Server(id: 'srv-1', name: 'prod-1');

  AppReviewMetrics eligibleMetrics() => AppReviewMetrics(
    firstRealUseAt: day0,
    realSessionCount: 5,
    activeDays: const {'2026-05-01', '2026-05-04', '2026-05-08'},
    positiveActionCount: 3,
  );

  ProviderContainer createContainer({
    required AuthState authState,
    required List<Server> servers,
    required HomeAttentionSnapshot attention,
    required AppReviewService service,
  }) {
    return ProviderContainer(
      overrides: [
        authProvider.overrideWith(() => _FixedAuth(authState)),
        serversProvider.overrideWith(() => _FixedServers(servers)),
        stacksProvider.overrideWith(_EmptyStacks.new),
        deploymentsProvider.overrideWith(_EmptyDeployments.new),
        buildsProvider.overrideWith(_EmptyBuilds.new),
        reposProvider.overrideWith(_EmptyRepos.new),
        proceduresProvider.overrideWith(_EmptyProcedures.new),
        actionsProvider.overrideWith(_EmptyActions.new),
        syncsProvider.overrideWith(_EmptySyncs.new),
        homeAttentionProvider.overrideWithValue(AsyncData(attention)),
        appReviewServiceProvider.overrideWithValue(service),
      ],
    );
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  group('appReviewCoordinatorProvider', () {
    test(
      'prompts on All clear dashboard for a populated real connection',
      () async {
        final storage = _InMemoryStorage(eligibleMetrics());
        final driver = _FakeDriver();
        final service = AppReviewService(
          storage: storage,
          driver: driver,
          now: () => day8,
          isKeyboardVisible: () => false,
          actionSettleDelay: const Duration(milliseconds: 10),
          dashboardSettleDelay: const Duration(milliseconds: 10),
        );
        addTearDown(service.dispose);

        final container = createContainer(
          authState: AuthState.authenticated(
            connection: realProfile,
            credentials: creds,
          ),
          servers: const [healthyServer],
          attention: const HomeAttentionSnapshot([]),
          service: service,
        );
        addTearDown(container.dispose);

        await container.read(authProvider.future);
        await container.read(serversProvider.future);
        container.read(appReviewCoordinatorProvider);

        await settle();
        expect(driver.requestReviewCalls, 1);
      },
    );

    test('never prompts in Demo Mode even when All clear', () async {
      final storage = _InMemoryStorage(eligibleMetrics());
      final driver = _FakeDriver();
      final service = AppReviewService(
        storage: storage,
        driver: driver,
        now: () => day8,
        isKeyboardVisible: () => false,
        actionSettleDelay: const Duration(milliseconds: 10),
        dashboardSettleDelay: const Duration(milliseconds: 10),
      );
      addTearDown(service.dispose);

      final container = createContainer(
        authState: AuthState.authenticated(
          connection: demoProfile,
          credentials: creds,
        ),
        servers: const [healthyServer],
        attention: const HomeAttentionSnapshot([]),
        service: service,
      );
      addTearDown(container.dispose);

      await container.read(authProvider.future);
      await container.read(serversProvider.future);
      container.read(appReviewCoordinatorProvider);

      await settle();
      expect(driver.requestReviewCalls, 0);
    });

    test('does not treat an empty Komodo instance as All clear', () async {
      final storage = _InMemoryStorage(eligibleMetrics());
      final driver = _FakeDriver();
      final service = AppReviewService(
        storage: storage,
        driver: driver,
        now: () => day8,
        isKeyboardVisible: () => false,
        actionSettleDelay: const Duration(milliseconds: 10),
        dashboardSettleDelay: const Duration(milliseconds: 10),
      );
      addTearDown(service.dispose);

      final container = createContainer(
        authState: AuthState.authenticated(
          connection: realProfile,
          credentials: creds,
        ),
        servers: const [],
        attention: const HomeAttentionSnapshot([]),
        service: service,
      );
      addTearDown(container.dispose);

      await container.read(authProvider.future);
      await container.read(serversProvider.future);
      container.read(appReviewCoordinatorProvider);

      await settle();
      expect(driver.requestReviewCalls, 0);
    });

    test('suppresses prompt when attention has a critical item', () async {
      final storage = _InMemoryStorage(eligibleMetrics());
      final driver = _FakeDriver();
      final service = AppReviewService(
        storage: storage,
        driver: driver,
        now: () => day8,
        isKeyboardVisible: () => false,
        actionSettleDelay: const Duration(milliseconds: 10),
        dashboardSettleDelay: const Duration(milliseconds: 10),
      );
      addTearDown(service.dispose);

      final container = createContainer(
        authState: AuthState.authenticated(
          connection: realProfile,
          credentials: creds,
        ),
        servers: const [healthyServer],
        attention: const HomeAttentionSnapshot([
          HomeAttentionItem(
            kind: HomeAttentionKind.server,
            title: 'prod-1',
            reason: 'Server unreachable',
            route: '/resources/servers/srv-1',
          ),
        ]),
        service: service,
      );
      addTearDown(container.dispose);

      await container.read(authProvider.future);
      await container.read(serversProvider.future);
      container.read(appReviewCoordinatorProvider);

      await service.recordPositiveAction();
      await settle();
      expect(driver.requestReviewCalls, 0);
    });
  });
}
