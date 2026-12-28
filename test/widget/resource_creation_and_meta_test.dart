import 'package:flutter_test/flutter_test.dart' hide Tags;
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/alerters/alerter_detail_view.dart';
import 'package:komodo_go/composition/builders/builders_list_view.dart';
import 'package:komodo_go/composition/resources/resource_creation_view.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/theme/app_theme.dart';
import 'package:komodo_go/features/alerters/data/models/alerter.dart';
import 'package:komodo_go/features/alerters/data/models/alerter_list_item.dart';
import 'package:komodo_go/features/alerters/presentation/providers/alerters_provider.dart';
import 'package:komodo_go/features/builders/data/models/builder_list_item.dart';
import 'package:komodo_go/features/builders/presentation/providers/builders_provider.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/providers/data/models/docker_registry_account.dart';
import 'package:komodo_go/features/providers/data/models/git_provider_account.dart';
import 'package:komodo_go/features/providers/presentation/providers/docker_registry_provider.dart';
import 'package:komodo_go/features/providers/presentation/providers/git_providers_provider.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';
import 'package:komodo_go/features/syncs/presentation/providers/syncs_provider.dart';
import 'package:komodo_go/features/tags/data/models/tag.dart';
import 'package:komodo_go/features/tags/presentation/providers/tags_provider.dart';
import 'package:komodo_go/shared/resources/data/resource_management_repository.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements KomodoApiClient;

class _RecordingResourceManagementRepository
    extends ResourceManagementRepository {
  _RecordingResourceManagementRepository() : super(_MockApiClient());

  ResourceKind? lastKind;
  String? lastName;
  Map<String, dynamic>? lastConfig;
  String? lastCopyId;

  @override
  Future<Either<Failure, CreatedResource>> create({
    required ResourceKind kind,
    required String name,
    required Map<String, dynamic> config,
  }) async {
    lastKind = kind;
    lastName = name;
    lastConfig = config;
    return Right(CreatedResource(id: 'created-1', name: name));
  }

  @override
  Future<Either<Failure, CreatedResource>> copyAndReturn({
    required ResourceKind kind,
    required String id,
    required String name,
  }) async {
    lastKind = kind;
    lastCopyId = id;
    lastName = name;
    return Right(CreatedResource(id: 'copied-1', name: name));
  }
}

void main() {
  Widget wrap(
    Widget child, {
    List<BuilderListItem> builders = const [],
    List<dynamic> overrides = const [],
  }) {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => child),
        GoRoute(
          path: '/settings/komodo/builders',
          builder: (_, _) => const Scaffold(body: Text('Builders List')),
        ),
        GoRoute(
          path: '/settings/komodo/alerters/:id',
          builder: (_, _) => const Scaffold(body: Text('Alerter Detail')),
        ),
      ],
    );
    return ProviderScope(
      overrides: [
        serversProvider.overrideWith(() => _StubServers(const [])),
        reposProvider.overrideWith(() => _StubRepos(const [])),
        buildsProvider.overrideWith(() => _StubBuilds(const [])),
        syncsProvider.overrideWith(() => _StubSyncs(const [])),
        alertersProvider.overrideWith(() => _StubAlerters(const [])),
        buildersProvider.overrideWith(() => _StubBuilders(builders)),
        gitProvidersProvider.overrideWith(() => _StubGitProviders(const [])),
        dockerRegistryAccountsProvider.overrideWith(
          () => _StubDockerRegistries(const []),
        ),
        tagsProvider.overrideWith(() => _StubTags(const [])),
        komodoApiCapabilitiesProvider.overrideWithValue(
          KomodoApiCapabilities.v23,
        ),
        ...overrides.cast(),
      ],
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ),
    );
  }

  group('ResourceCreationView (Builds, Repos, Syncs, Alerters, Builders)', () {
    for (final kind in const [
      ResourceKind.builds,
      ResourceKind.repos,
      ResourceKind.syncs,
      ResourceKind.alerters,
    ]) {
      testWidgets('renders creation view with configure-now for $kind', (
        tester,
      ) async {
        await tester.pumpWidget(wrap(ResourceCreationView(kind: kind)));
        await tester.pumpAndSettle();

        expect(find.text('Create ${kind.singularLabel}'), findsOneWidget);
        expect(find.byKey(const ValueKey('resource_name')), findsOneWidget);
        expect(find.byKey(const ValueKey('configure_now')), findsOneWidget);
      });
    }

    testWidgets(
      'Builder creation shows builder type selector and sends tagged config',
      (tester) async {
        final recorder = _RecordingResourceManagementRepository();
        await tester.pumpWidget(
          wrap(
            const ResourceCreationView(kind: ResourceKind.builders),
            overrides: [
              resourceManagementRepositoryProvider.overrideWithValue(recorder),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Create Builder'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('builder_creation_type')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const ValueKey('resource_name')),
          'my-url-builder',
        );
        await tester.tap(find.text('URL'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('create_resource')));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 5));

        expect(recorder.lastKind, ResourceKind.builders);
        expect(recorder.lastName, 'my-url-builder');
        expect(recorder.lastConfig, {
          'type': 'Url',
          'params': <String, dynamic>{},
        });
      },
    );

    testWidgets('Alerter creation includes endpoint payload when configured', (
      tester,
    ) async {
      final recorder = _RecordingResourceManagementRepository();
      await tester.pumpWidget(
        wrap(
          const ResourceCreationView(kind: ResourceKind.alerters),
          overrides: [
            resourceManagementRepositoryProvider.overrideWithValue(recorder),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('resource_name')),
        'ops-slack',
      );
      await tester.tap(find.byKey(const ValueKey('configure_now')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('alerter_create_url')),
        'https://hooks.slack.com/services/T/B/X',
      );
      await tester.tap(find.byKey(const ValueKey('create_resource')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));

      expect(recorder.lastKind, ResourceKind.alerters);
      expect(recorder.lastName, 'ops-slack');
      expect(recorder.lastConfig?['endpoint'], {
        'type': 'Custom',
        'params': {'url': 'https://hooks.slack.com/services/T/B/X'},
      });
    });

    testWidgets('a collapsed config form still counts', (
      tester,
    ) async {
      final recorder = _RecordingResourceManagementRepository();
      await tester.pumpWidget(
        wrap(
          const ResourceCreationView(kind: ResourceKind.alerters),
          overrides: [
            resourceManagementRepositoryProvider.overrideWithValue(recorder),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('resource_name')),
        'ops-slack',
      );
      await tester.tap(find.byKey(const ValueKey('configure_now')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('alerter_create_url')),
        'https://hooks.slack.com/services/T/B/X',
      );
      await tester.tap(find.text('Configure now (advanced)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('create_resource')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));

      expect(recorder.lastKind, ResourceKind.alerters);
      expect(recorder.lastName, 'ops-slack');
      expect(recorder.lastConfig?['endpoint'], {
        'type': 'Custom',
        'params': {'url': 'https://hooks.slack.com/services/T/B/X'},
      });
    });
  });

  group('Alerters & Builders metadata/copy parity', () {
    testWidgets('AlerterDetailView renders ResourceAdvancedMenuButton', (
      tester,
    ) async {
      const detail = AlerterDetail(
        id: 'alerter-1',
        name: 'Slack Ops',
        updatedAt: '2026-01-01T00:00:00Z',
        description: 'Prod alerts',
        template: true,
        tags: ['tag-1'],
        config: AlerterConfig(enabled: true),
      );

      await tester.pumpWidget(
        wrap(
          const AlerterDetailView(alerterIdOrName: 'alerter-1'),
          overrides: [
            alerterDetailProvider('alerter-1')
                .overrideWith((_) async => detail),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('resource_advanced_menu')),
        findsOneWidget,
      );
    });

    testWidgets(
      'CompositionBuildersView renders create button and metadata/copy menu items',
      (tester) async {
        const builder = BuilderListItem(
          id: 'builder-1',
          name: 'Build Box',
          info: BuilderListItemInfo(builderType: 'Server'),
        );

        await tester.pumpWidget(
          wrap(const CompositionBuildersView(), builders: [builder]),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('builders_create_button')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('builder_card_menu_builder-1')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Edit metadata'), findsOneWidget);
        expect(find.text('Copy builder'), findsOneWidget);
      },
    );
  });
}

class _StubServers extends Servers {
  _StubServers(this._items);
  final List<Server> _items;
  @override
  Future<List<Server>> build() async => _items;
}

class _StubRepos extends Repos {
  _StubRepos(this._items);
  final List<RepoListItem> _items;
  @override
  Future<List<RepoListItem>> build() async => _items;
}

class _StubBuilds extends Builds {
  _StubBuilds(this._items);
  final List<BuildListItem> _items;
  @override
  Future<List<BuildListItem>> build() async => _items;
}

class _StubSyncs extends Syncs {
  _StubSyncs(this._items);
  final List<ResourceSyncListItem> _items;
  @override
  Future<List<ResourceSyncListItem>> build() async => _items;
}

class _StubAlerters extends Alerters {
  _StubAlerters(this._items);
  final List<AlerterListItem> _items;
  @override
  Future<List<AlerterListItem>> build() async => _items;
}

class _StubBuilders extends Builders {
  _StubBuilders(this._items);
  final List<BuilderListItem> _items;
  @override
  Future<List<BuilderListItem>> build() async => _items;
}

class _StubGitProviders extends GitProviders {
  _StubGitProviders(this._items);
  final List<GitProviderAccount> _items;
  @override
  Future<List<GitProviderAccount>> build() async => _items;
}

class _StubDockerRegistries extends DockerRegistryAccounts {
  _StubDockerRegistries(this._items);
  final List<DockerRegistryAccount> _items;
  @override
  Future<List<DockerRegistryAccount>> build() async => _items;
}

class _StubTags extends Tags {
  _StubTags(this._items);
  final List<KomodoTag> _items;
  @override
  Future<List<KomodoTag>> build() async => _items;
}
