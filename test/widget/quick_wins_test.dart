import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/alerters/alerter_detail_view.dart';
import 'package:komodo_go/composition/repos/repo_detail_view.dart';
import 'package:komodo_go/composition/settings/add_connection_sheet.dart';
import 'package:komodo_go/composition/syncs/sync_detail_sections.dart';
import 'package:komodo_go/core/api/custom_header.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/platform/app_version.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/widgets/filters/app_filter_chip.dart';
import 'package:komodo_go/features/actions/data/models/action.dart';
import 'package:komodo_go/features/actions/data/repositories/action_repository.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/actions/presentation/views/action_detail_view.dart';
import 'package:komodo_go/features/alerters/data/models/alerter.dart';
import 'package:komodo_go/features/alerters/data/repositories/alerter_repository.dart';
import 'package:komodo_go/features/alerters/presentation/providers/alerters_provider.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/builders/data/models/builder_list_item.dart';
import 'package:komodo_go/features/builders/presentation/providers/builders_provider.dart';
import 'package:komodo_go/features/notifications/data/models/alert.dart';
import 'package:komodo_go/features/notifications/data/models/resource_target.dart';
import 'package:komodo_go/features/notifications/data/models/semantic_version.dart';
import 'package:komodo_go/features/notifications/data/models/update_detail.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/notifications/data/repositories/notifications_repository.dart';
import 'package:komodo_go/features/notifications/presentation/providers/alerts_provider.dart';
import 'package:komodo_go/features/notifications/presentation/providers/updates_provider.dart';
import 'package:komodo_go/features/notifications/presentation/views/alert_detail_view.dart';
import 'package:komodo_go/features/notifications/presentation/views/notifications_view.dart';
import 'package:komodo_go/features/notifications/presentation/views/update_detail_view.dart';
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/procedures/data/repositories/procedure_repository.dart';
import 'package:komodo_go/features/procedures/presentation/providers/procedures_provider.dart';
import 'package:komodo_go/features/procedures/presentation/views/procedure_detail_view.dart';
import 'package:komodo_go/features/providers/data/models/git_provider_account.dart';
import 'package:komodo_go/features/providers/presentation/providers/git_providers_provider.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/repos/data/repositories/repo_repository.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/settings/presentation/views/credits_view.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/views/stack_detail/stack_action_bar.dart';
import 'package:komodo_go/features/stacks/presentation/views/stack_detail/stack_service_card.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';
import 'package:material_ui/material_ui.dart' hide Actions;
import 'package:mocktail/mocktail.dart';

class _MockActionRepository extends Mock implements ActionRepository;

class _MockProcedureRepository extends Mock implements ProcedureRepository;

class _MockRepoRepository extends Mock implements RepoRepository;

class _MockNotificationsRepository extends Mock
    implements NotificationsRepository;

class _MockAlerterRepository extends Mock implements AlerterRepository;

class _StubActions extends Actions {
  _StubActions(this._items);
  final List<ActionListItem> _items;
  @override
  Future<List<ActionListItem>> build() async => _items;
}

class _StubProcedures extends Procedures {
  _StubProcedures(this._items);
  final List<ProcedureListItem> _items;
  @override
  Future<List<ProcedureListItem>> build() async => _items;
}

class _StubRepos extends Repos {
  _StubRepos(this._items);
  final List<RepoListItem> _items;
  @override
  Future<List<RepoListItem>> build() async => _items;
}

class _StubServers extends Servers {
  @override
  Future<List<Server>> build() async => const [];
}

class _StubBuilders extends Builders {
  @override
  Future<List<BuilderListItem>> build() async => const [];
}

class _StubGitProviders extends GitProviders {
  @override
  Future<List<GitProviderAccount>> build() async => const [];
}

class _StubAlerts extends Alerts {
  _StubAlerts(this._state);
  final AlertsState _state;
  @override
  Future<AlertsState> build() async => _state;
}

class _StubUpdates extends Updates {
  _StubUpdates(this._state);
  final UpdatesState _state;
  @override
  Future<UpdatesState> build() async => _state;
}

class _SpyAuth extends Auth {
  String? capturedBaseUrl;
  String? capturedApiKey;
  String? capturedApiSecret;
  bool? capturedProxyAuthEnabled;
  String? capturedProxyUsername;
  String? capturedProxyPassword;
  List<CustomHeader>? capturedHeaders;

  @override
  Future<AuthState> build() async => const AuthState.unauthenticated();

  @override
  Future<Failure?> addConnection({
    required String baseUrl,
    required String apiKey,
    required String apiSecret,
    String? name,
    bool proxyAuthEnabled = false,
    String? proxyAuthUsername,
    String? proxyAuthPassword,
    List<CustomHeader> customHeaders = const <CustomHeader>[],
  }) async {
    capturedBaseUrl = baseUrl;
    capturedApiKey = apiKey;
    capturedApiSecret = apiSecret;
    capturedProxyAuthEnabled = proxyAuthEnabled;
    capturedProxyUsername = proxyAuthUsername;
    capturedProxyPassword = proxyAuthPassword;
    capturedHeaders = customHeaders;
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    registerFallbackValue(SeverityLevel.warning);
    await AppSyntaxHighlight.ensureInitialized();
  });

  group('Stack service actions and unpause', () {
    testWidgets('StackServiceCard exposes service actions and container jump', (
      tester,
    ) async {
      final actions = <StackServiceAction>[];
      var openedContainer = false;

      const service = StackService(
        service: 'web',
        image: 'nginx:latest',
        container: StackContainerListItem(
          name: 'prod-web-1',
          state: 'paused',
          status: 'Up 2 hours (Paused)',
          image: 'nginx:latest',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StackServiceCard(
              service: service,
              onAction: actions.add,
              onOpenContainer: () => openedContainer = true,
            ),
          ),
        ),
      );

      await tester.tap(
        find.byKey(const ValueKey('stack_service_open_container_web')),
      );
      expect(openedContainer, isTrue);

      await tester.tap(find.byKey(const ValueKey('stack_service_menu_web')));
      await tester.pumpAndSettle();

      expect(find.text('Unpause'), findsOneWidget);
      expect(find.text('Run command…'), findsOneWidget);
      await tester.tap(find.text('Unpause'));
      await tester.pumpAndSettle();

      expect(actions, [StackServiceAction.unpause]);
    });

    testWidgets('StackActionBar uses StackAction.unpause for paused stacks', (
      tester,
    ) async {
      final actions = <StackAction>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StackActionBar(
              state: StackState.paused,
              onAction: actions.add,
            ),
          ),
        ),
      );

      await tester.tap(find.text('Resume'));
      await tester.pump();
      expect(actions, [StackAction.unpause]);
    });
  });

  group('Single-resource cancel and action runtime args', () {
    testWidgets('ActionDetailView passes runtime args overrides on Run', (
      tester,
    ) async {
      final repo = _MockActionRepository();
      when(
        () => repo.runAction('act-1', args: any(named: 'args')),
      ).thenAnswer((_) async => const Right('upd-99'));

      const action = KomodoAction(
        id: 'act-1',
        name: 'Deploy script',
        config: ActionConfig(arguments: 'ENV=staging'),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            actionRepositoryProvider.overrideWithValue(repo),
            komodoApiCapabilitiesProvider.overrideWithValue(
              KomodoApiCapabilities.v23,
            ),
            actionDetailProvider('act-1').overrideWith((ref) async => action),
            actionsProvider.overrideWith(
              () => _StubActions(const [
                ActionListItem(
                  id: 'act-1',
                  name: 'Deploy script',
                  info: ActionListItemInfo(state: ActionState.ok),
                ),
              ]),
            ),
          ],
          child: const MaterialApp(
            home: ActionDetailView(
              actionId: 'act-1',
              actionName: 'Deploy script',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cancel'), findsNothing);

      await tester.tap(find.text('Run'));
      await tester.pumpAndSettle();

      // Invalid syntax shows inline error.
      await tester.enterText(
        find.byKey(const ValueKey('action_run_args_input')),
        'MISSING_EQUALS',
      );
      await tester.tap(find.byKey(const ValueKey('action_run_confirm')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Line 1 must be in KEY=value'),
        findsOneWidget,
      );

      // Valid KEY=value submits parsed args.
      await tester.enterText(
        find.byKey(const ValueKey('action_run_args_input')),
        'ENV=prod\nTAG=v2',
      );
      await tester.tap(find.byKey(const ValueKey('action_run_confirm')));
      await tester.pumpAndSettle();

      verify(
        () => repo.runAction(
          'act-1',
          args: <String, dynamic>{'ENV': 'prod', 'TAG': 'v2'},
        ),
      ).called(1);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('ActionDetailView shows Cancel when running on 2.3+', (
      tester,
    ) async {
      final repo = _MockActionRepository();
      when(
        () => repo.cancelAction('act-1', updateId: any(named: 'updateId')),
      ).thenAnswer((_) async => const Right(null));

      const action = KomodoAction(
        id: 'act-1',
        name: 'Deploy script',
        config: ActionConfig(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            actionRepositoryProvider.overrideWithValue(repo),
            komodoApiCapabilitiesProvider.overrideWithValue(
              KomodoApiCapabilities.v23,
            ),
            actionDetailProvider('act-1').overrideWith((ref) async => action),
            actionsProvider.overrideWith(
              () => _StubActions(const [
                ActionListItem(
                  id: 'act-1',
                  name: 'Deploy script',
                  info: ActionListItemInfo(state: ActionState.running),
                ),
              ]),
            ),
          ],
          child: const MaterialApp(
            home: ActionDetailView(
              actionId: 'act-1',
              actionName: 'Deploy script',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Cancel run'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      verify(() => repo.cancelAction('act-1')).called(1);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 500));
    });

    testWidgets('ProcedureDetailView shows Cancel when running on 2.3+', (
      tester,
    ) async {
      final repo = _MockProcedureRepository();
      when(
        () => repo.cancelProcedure('proc-1', updateId: any(named: 'updateId')),
      ).thenAnswer((_) async => const Right(null));

      const procedure = KomodoProcedure(
        id: 'proc-1',
        name: 'Nightly release',
        config: ProcedureConfig(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            procedureRepositoryProvider.overrideWithValue(repo),
            komodoApiCapabilitiesProvider.overrideWithValue(
              KomodoApiCapabilities.v23,
            ),
            procedureDetailProvider(
              'proc-1',
            ).overrideWith((ref) async => procedure),
            proceduresProvider.overrideWith(
              () => _StubProcedures(const [
                ProcedureListItem(
                  id: 'proc-1',
                  name: 'Nightly release',
                  info: ProcedureListItemInfo(state: ProcedureState.running),
                ),
              ]),
            ),
          ],
          child: const MaterialApp(
            home: ProcedureDetailView(
              procedureId: 'proc-1',
              procedureName: 'Nightly release',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Cancel run'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      verify(() => repo.cancelProcedure('proc-1')).called(1);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 500));
    });

    testWidgets('RepoDetailView shows Cancel build when building', (
      tester,
    ) async {
      final repo = _MockRepoRepository();
      when(
        () => repo.cancelRepoBuild('repo-1'),
      ).thenAnswer((_) async => const Right(null));

      const detail = KomodoRepo(
        id: 'repo-1',
        name: 'infra',
        config: RepoConfig(builderId: 'builder-1'),
        info: RepoInfo(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repoRepositoryProvider.overrideWithValue(repo),
            repoDetailProvider('repo-1').overrideWith((ref) async => detail),
            reposProvider.overrideWith(
              () => _StubRepos(const [
                RepoListItem(
                  id: 'repo-1',
                  name: 'infra',
                  info: RepoListItemInfo(state: RepoState.building),
                ),
              ]),
            ),
            serversProvider.overrideWith(_StubServers.new),
            buildersProvider.overrideWith(_StubBuilders.new),
            gitProvidersProvider.overrideWith(_StubGitProviders.new),
          ],
          child: const MaterialApp(
            home: RepoDetailView(repoId: 'repo-1', repoName: 'infra'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cancel build'), findsOneWidget);
      await tester.tap(find.text('Cancel build'));
      await tester.pumpAndSettle();

      // Confirm dialog button.
      await tester.tap(find.widgetWithText(FilledButton, 'Cancel build').last);
      await tester.pumpAndSettle();

      verify(() => repo.cancelRepoBuild('repo-1')).called(1);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('Notifications actions, server filters, and live update polling', () {
    testWidgets(
      'AlertDetailView falls back to GetAlert and closes unresolved alerts',
      (tester) async {
        final repo = _MockNotificationsRepository();
        const remoteAlert = Alert(
          id: 'alert-remote',
          ts: 1700000000000,
          resolved: false,
          level: SeverityLevel.critical,
          target: ResourceTarget(type: ResourceTargetType.server, id: 'srv-1'),
          payload: AlertPayload(
            variant: 'ServerUnreachable',
            data: <String, dynamic>{'name': 'prod-1'},
          ),
        );
        when(
          () => repo.getAlert('alert-remote'),
        ).thenAnswer((_) async => const Right(remoteAlert));
        when(
          () => repo.closeAlert('alert-remote'),
        ).thenAnswer((_) async => const Right(null));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              notificationsRepositoryProvider.overrideWithValue(repo),
              alertsProvider.overrideWith(
                () => _StubAlerts(
                  const AlertsState(items: <Alert>[], nextPage: null),
                ),
              ),
            ],
            child: const MaterialApp(
              home: AlertDetailView(alertId: 'alert-remote'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('This alert is critical and unresolved'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('alert_close_button')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('alert_close_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Close alert').last);
        await tester.pumpAndSettle();

        verify(() => repo.getAlert('alert-remote')).called(greaterThan(0));
        verify(() => repo.closeAlert('alert-remote')).called(1);
        await tester.pump(const Duration(seconds: 5));
      },
    );

    testWidgets(
      'Open and History scope severity counts and preserve resource actions',
      (tester) async {
        final repo = _MockNotificationsRepository();
        final alerts = [
          for (final id in ['one', 'two', 'past'])
            Alert.fromJson({
              'id': id,
              'level': id == 'past' ? 'Critical' : 'Warning',
              'resolved': id == 'past',
              'target': {'type': 'Server', 'id': 'server'},
              'data': {
                'type': 'ServerUnreachable',
                'data': {'name': id},
              },
            }),
        ];
        when(() => repo.listAlerts(page: 0, query: any(named: 'query')))
            .thenAnswer((invocation) async {
              final query =
                  invocation.namedArguments[#query] as Map<String, dynamic>;
              return Right(
                AlertsPage(
                  alerts: alerts
                      .where((alert) => alert.resolved == query['resolved'])
                      .toList(),
                  nextPage: null,
                ),
              );
            });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              notificationsRepositoryProvider.overrideWithValue(repo),
              updatesProvider.overrideWith(
                () => _StubUpdates(
                  UpdatesState(
                    items: [
                      UpdateListItem.fromJson({
                        'id': 'failed',
                        'status': 'Failed',
                      }),
                    ],
                    nextPage: null,
                  ),
                ),
              ),
            ],
            child: const MaterialApp(home: NotificationsView()),
          ),
        );
        await tester.pumpAndSettle();
        Finder chip(String name) => find.byKey(ValueKey('alerts_filter_$name'));
        int? count(String name) =>
            tester.widget<AppFilterChip>(chip(name)).count;
        await tester.tap(
          find.byKey(const ValueKey('notifications_filter_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Open (2)'), findsOneWidget);
        expect(find.text('1 failed'), findsOneWidget);
        expect(count('critical'), 0);
        expect(count('warning'), 2);
        expect(find.text('WARNING'), findsNWidgets(2));
        await tester.tap(find.text('History'));
        await tester.pumpAndSettle();
        expect(count('critical'), 1);
        expect(count('warning'), 0);
        await tester.tap(chip('critical'));
        await tester.pumpAndSettle();
        expect(find.text('CRITICAL'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('alert_open_resource_past')),
          findsOneWidget,
        );
        verify(
          () => repo.listAlerts(
            page: 0,
            query: <String, dynamic>{'resolved': true, 'level': 'CRITICAL'},
          ),
        ).called(1);
        await tester.tap(find.text('Open (2)'));
        await tester.pumpAndSettle();
        expect(find.text('WARNING'), findsNWidgets(2));
      },
    );

    testWidgets(
      'NotificationsView supports SendAlert sheet and server-side filters',
      (tester) async {
        final repo = _MockNotificationsRepository();
        when(
          () => repo.listAlerts(
            page: any(named: 'page'),
            query: any(named: 'query'),
          ),
        ).thenAnswer(
          (_) async =>
              const Right(AlertsPage(alerts: <Alert>[], nextPage: null)),
        );
        when(
          () => repo.sendAlert(
            level: any(named: 'level'),
            message: any(named: 'message'),
            details: any(named: 'details'),
            alerters: any(named: 'alerters'),
          ),
        ).thenAnswer((_) async => const Right(null));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              notificationsRepositoryProvider.overrideWithValue(repo),
              updatesProvider.overrideWith(
                () => _StubUpdates(
                  const UpdatesState(items: <UpdateListItem>[], nextPage: null),
                ),
              ),
            ],
            child: const MaterialApp(home: NotificationsView()),
          ),
        );
        await tester.pumpAndSettle();

        verify(
          () => repo.listAlerts(
            page: 0,
            query: <String, dynamic>{'resolved': false},
          ),
        ).called(1);

        // Open SendAlertSheet and submit.
        await tester.tap(
          find.byKey(const ValueKey('notifications_send_alert_button')),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('send_alert_message')),
          'Manual test alert',
        );
        await tester.enterText(
          find.byKey(const ValueKey('send_alert_details')),
          'Checking recipients',
        );
        await tester.tap(find.byKey(const ValueKey('send_alert_submit')));
        await tester.pumpAndSettle();

        verify(
          () => repo.sendAlert(
            level: SeverityLevel.warning,
            message: 'Manual test alert',
            details: 'Checking recipients',
          ),
        ).called(1);
        await tester.pump(const Duration(seconds: 5));
      },
    );

    testWidgets('UpdateDetailView polls running update until complete', (
      tester,
    ) async {
      var calls = 0;
      const running = UpdateDetail(
        id: 'upd-live',
        operation: 'DeployStack',
        startTs: 1700000000000,
        success: false,
        operatorName: 'jan',
        logs: <UpdateLog>[],
        status: UpdateStatus.running,
        version: SemanticVersion(major: 2, minor: 3, patch: 4),
        commitHash: '',
        otherData: '',
        previousToml: '',
        currentToml: '',
      );
      const finished = UpdateDetail(
        id: 'upd-live',
        operation: 'DeployStack',
        startTs: 1700000000000,
        endTs: 1700000003000,
        success: true,
        operatorName: 'jan',
        logs: <UpdateLog>[],
        status: UpdateStatus.success,
        version: SemanticVersion(major: 2, minor: 3, patch: 4),
        commitHash: '',
        otherData: '',
        previousToml: '',
        currentToml: '',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            updateDetailProvider('upd-live').overrideWith((ref) async {
              calls++;
              return calls == 1 ? running : finished;
            }),
          ],
          child: const MaterialApp(
            home: UpdateDetailView(updateId: 'upd-live'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(calls, 1);
      expect(find.textContaining('RUNNING'), findsWidgets);

      // Advance past the 3s polling interval.
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 50));

      expect(calls, 2);
      expect(find.textContaining('SUCCESS'), findsWidgets);

      // No further polls after completion.
      await tester.pump(const Duration(seconds: 6));
      expect(calls, 2);
    });
  });

  group('AddConnectionSheet parity & small polish fixes', () {
    testWidgets(
      'AddConnectionSheet splits pasted key:secret, normalizes URL, and passes advanced settings',
      (tester) async {
        final spyAuth = _SpyAuth();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [authProvider.overrideWith(() => spyAuth)],
            child: const MaterialApp(
              home: Scaffold(body: AddConnectionSheet()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Server URL'),
          'komodo.example.com',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'API Key'),
          'K-123:S-456',
        );
        await tester.pump();

        // Expand Advanced config and enable proxy auth.
        await tester.ensureVisible(find.text('Advanced config'));
        await tester.tap(find.text('Advanced config'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Enable proxy header auth'));
        await tester.tap(find.text('Enable proxy header auth'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Proxy Username'),
          'proxy-user',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Proxy Password'),
          'proxy-pass',
        );

        await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save'));
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(spyAuth.capturedBaseUrl, 'https://komodo.example.com');
        expect(spyAuth.capturedApiKey, 'K-123');
        expect(spyAuth.capturedApiSecret, 'S-456');
        expect(spyAuth.capturedProxyAuthEnabled, isTrue);
        expect(spyAuth.capturedProxyUsername, 'proxy-user');
        expect(spyAuth.capturedProxyPassword, 'proxy-pass');
      },
    );

    testWidgets(
      'SyncConfigEditorContent preserves nested slashes in resource_path',
      (tester) async {
        final key = GlobalKey<SyncConfigEditorContentState>();
        const initial = ResourceSyncConfig(
          resourcePath: ['dir/stacks.toml', 'dir/servers.toml'],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SyncConfigEditorContent(
                  key: key,
                  initialConfig: initial,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Unmodified nested paths should not produce a bogus diff.
        expect(key.currentState!.buildPartialConfigParams(), isEmpty);

        // Expand Path card and edit with a new nested path.
        await tester.ensureVisible(
          find.byKey(const ValueKey('sync_path_card')),
        );
        await tester.tap(find.byKey(const ValueKey('sync_path_card')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Resource paths (one per line)'),
          'env/prod/stacks.toml\nenv/prod/repos.toml',
        );
        await tester.pump();

        expect(key.currentState!.buildPartialConfigParams()['resource_path'], [
          'env/prod/stacks.toml',
          'env/prod/repos.toml',
        ]);
      },
    );

    testWidgets('AlerterDetailView exposes Test button and triggers test', (
      tester,
    ) async {
      final repo = _MockAlerterRepository();
      when(
        () => repo.testAlerter(idOrName: 'alerter-1'),
      ).thenAnswer((_) async => const Right(null));

      const detail = AlerterDetail(
        id: 'alerter-1',
        name: 'Slack Ops',
        updatedAt: '2026-12-06T00:00:00Z',
        config: AlerterConfig(
          enabled: true,
          endpoint: AlerterEndpoint(
            type: 'Slack',
            url: 'https://hooks.slack.com/services/test',
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            alerterRepositoryProvider.overrideWithValue(repo),
            alerterDetailProvider(
              'alerter-1',
            ).overrideWith((ref) async => detail),
          ],
          child: const MaterialApp(
            home: AlerterDetailView(alerterIdOrName: 'alerter-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('alerter_detail_test_button')),
      );
      await tester.pumpAndSettle();

      verify(() => repo.testAlerter(idOrName: 'alerter-1')).called(1);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('CreditsView displays app version pill', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appVersionProvider.overrideWith(
              (ref) async =>
                  const AppVersion(version: '0.8.1', buildNumber: '13'),
            ),
          ],
          child: const MaterialApp(home: CreditsView()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('credits_app_version')),
        findsOneWidget,
      );
      expect(find.text('v0.8.1 (13)'), findsOneWidget);
    });
  });
}
