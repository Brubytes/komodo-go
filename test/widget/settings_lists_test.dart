import 'package:flutter_test/flutter_test.dart' hide Tags;
import 'package:fpdart/fpdart.dart' hide State;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/settings/connections_view.dart';
import 'package:komodo_go/composition/settings/settings_view.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/connections/connection_profile.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/core/providers/connections_provider.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/storage/secure_storage_service.dart';
import 'package:komodo_go/core/theme/app_theme.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/core/widgets/surfaces/summary_tile.dart';
import 'package:komodo_go/features/admin/data/models/admin_models.dart';
import 'package:komodo_go/features/admin/data/repositories/admin_repository.dart';
import 'package:komodo_go/features/admin/presentation/providers/admin_provider.dart';
import 'package:komodo_go/features/admin/presentation/views/core_maintenance_view.dart';
import 'package:komodo_go/features/admin/presentation/views/onboarding_keys_view.dart';
import 'package:komodo_go/features/admin/presentation/views/users_groups_view.dart';
import 'package:komodo_go/features/alerters/data/models/alerter_list_item.dart';
import 'package:komodo_go/features/alerters/data/repositories/alerter_repository.dart';
import 'package:komodo_go/features/alerters/presentation/providers/alerters_provider.dart';
import 'package:komodo_go/features/alerters/presentation/views/alerters_view.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/builders/data/models/builder_list_item.dart';
import 'package:komodo_go/features/builders/presentation/providers/builders_provider.dart';
import 'package:komodo_go/features/builders/presentation/views/builders_view.dart';
import 'package:komodo_go/features/providers/data/models/docker_registry_account.dart';
import 'package:komodo_go/features/providers/data/models/git_provider_account.dart';
import 'package:komodo_go/features/providers/presentation/providers/docker_registry_provider.dart';
import 'package:komodo_go/features/providers/presentation/providers/git_providers_provider.dart';
import 'package:komodo_go/features/providers/presentation/views/providers_view.dart';
import 'package:komodo_go/features/tags/data/models/tag.dart';
import 'package:komodo_go/features/tags/presentation/providers/tags_provider.dart';
import 'package:komodo_go/features/tags/presentation/views/tags_view.dart';
import 'package:komodo_go/features/variables/data/models/variable.dart';
import 'package:komodo_go/features/variables/presentation/providers/variables_provider.dart';
import 'package:komodo_go/features/variables/presentation/views/variables_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/text_layout.dart';

class _MockAlerterRepository extends Mock implements AlerterRepository;

class _MockAdminRepository extends Mock implements AdminRepository;

final _production = ConnectionProfile(
  id: 'c1',
  name: 'Production Europe',
  baseUrl: 'https://komodo.production.example.com',
  createdAt: DateTime(2026),
  lastUsedAt: DateTime(2026),
);
final ConnectionProfile _homelab = _production.copyWith(
  id: 'c2',
  name: 'Homelab',
  baseUrl: 'https://komodo.home.example.com:9120',
);
const _credentials = ApiCredentials(
  baseUrl: 'https://komodo.production.example.com',
  apiKey: 'key',
  apiSecret: 'secret',
);

class _Auth extends Auth {
  @override
  Future<AuthState> build() async => AuthState.authenticated(
    connection: _production,
    credentials: _credentials,
  );
}

class _ActiveConnection extends ActiveConnection {
  @override
  ActiveConnectionData? build() => ActiveConnectionData(
    connectionId: 'c1',
    name: 'Production Europe',
    credentials: _credentials,
    coreVersion: KomodoCoreVersion.parse('2.2.0'),
  );
}

class _Connections extends Connections {
  @override
  Future<ConnectionsState> build() async => ConnectionsState(
    connections: [_production, _homelab],
    activeConnectionId: 'c1',
  );
}

class _Alerters extends Alerters {
  @override
  Future<List<AlerterListItem>> build() async => const [
    AlerterListItem(
      id: 'a1',
      name: 'Discord',
      info: AlerterListItemInfo(enabled: true, endpointType: 'Discord'),
      tags: ['production'],
    ),
    AlerterListItem(
      id: 'a2',
      name: 'Pushover',
      info: AlerterListItemInfo(endpointType: 'Pushover'),
    ),
  ];
}

class _Variables extends Variables {
  @override
  Future<List<KomodoVariable>> build() async => const [
    KomodoVariable(name: 'DOMAIN', value: 'example.com'),
    KomodoVariable(name: 'DB_PASS', value: 'demo', isSecret: true),
  ];
}

class _Tags extends Tags {
  @override
  Future<List<KomodoTag>> build() async => [
    KomodoTag.fromJson(const {
      'id': 't1',
      'name': 'media',
      'color': 'Green',
      'owner': '',
    }),
    KomodoTag.fromJson(const {
      'id': 't2',
      'name': 'infra',
      'color': 'Red',
      'owner': '',
    }),
  ];
}

class _GitProviders extends GitProviders {
  @override
  Future<List<GitProviderAccount>> build() async => const [
    GitProviderAccount(id: 'p1', domain: 'github.com', username: 'demo'),
  ];
}

class _Registries extends DockerRegistryAccounts {
  @override
  Future<List<DockerRegistryAccount>> build() async => const [
    DockerRegistryAccount(id: 'r1', domain: 'ghcr.io', username: 'demo'),
  ];
}

class _Builders extends Builders {
  @override
  Future<List<BuilderListItem>> build() async => const [
    BuilderListItem(
      id: 'b1',
      name: 'local',
      info: BuilderListItemInfo(builderType: 'Server'),
    ),
    BuilderListItem(
      id: 'b2',
      name: 'aws',
      info: BuilderListItemInfo(builderType: 'Aws', instanceType: 'c5.large'),
    ),
  ];
}

const _keys = [
  OnboardingKey(publicKey: 'MCowNodeKey123', name: 'eu-nodes'),
];

void main() {
  late _MockAlerterRepository alerters;
  late _MockAdminRepository admin;

  setUpAll(loadRoboto);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    alerters = _MockAlerterRepository();
    admin = _MockAdminRepository();
  });

  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    double scale = 1,
    double width = 320,
    Future<List<KomodoUser>> Function(Ref ref)? users,
  }) async {
    tester.view.physicalSize = Size(width, 3200);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final theme = AppTheme.lightTheme;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_Auth.new),
          activeConnectionProvider.overrideWith(_ActiveConnection.new),
          connectionsProvider.overrideWith(_Connections.new),
          alertersProvider.overrideWith(_Alerters.new),
          alerterRepositoryProvider.overrideWithValue(alerters),
          variablesProvider.overrideWith(_Variables.new),
          tagsProvider.overrideWith(_Tags.new),
          gitProvidersProvider.overrideWith(_GitProviders.new),
          dockerRegistryAccountsProvider.overrideWith(_Registries.new),
          buildersProvider.overrideWith(_Builders.new),
          adminRepositoryProvider.overrideWithValue(admin),
          adminUsersProvider.overrideWith(
            users ??
                (_) async => const [
                  KomodoUser(id: 'u1', username: 'demo', admin: true),
                  KomodoUser(
                    id: 'u2',
                    username: 'ci-bot',
                    configType: 'Service',
                  ),
                ],
          ),
          adminUserGroupsProvider.overrideWith(
            (_) async => const [
              KomodoUserGroup(id: 'g1', name: 'Operators', users: ['u1']),
            ],
          ),
          onboardingKeysProvider.overrideWith((_) async => _keys),
          komodoCoreInfoProvider.overrideWith(
            (_) async => const KomodoCoreInfo(title: 'Core'),
          ),
        ],
        child: MaterialApp(
          theme: theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: robotoFamily),
          ),
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final screens = <String, Widget>{
    'settings': const SettingsView(),
    'connections': const ConnectionsView(),
    'alerters': const AlertersView(),
    'variables': const VariablesView(),
    'tags': const TagsView(),
    'providers': const ProvidersView(),
    'builders': const BuildersView(),
    'users': const UsersGroupsView(),
    'onboarding keys': const OnboardingKeysView(),
    'maintenance': const CoreMaintenanceView(),
  };

  for (final MapEntry(key: name, value: screen) in screens.entries) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('$name rows fit 320pt at text scale $scale', (tester) async {
        await pump(tester, screen, scale: scale);
        final groups = find.byType(RowGroupItem);
        expect(groups, findsWidgets);
        for (var i = 0; i < groups.evaluate().length; i++) {
          expectNothingClipped(
            tester,
            groups.at(i),
            mayShorten: {'••••••••', 'MCowNodeKey123'},
          );
        }
      });
    }
  }

  testWidgets('settings rows of a section share one card', (tester) async {
    await pump(
      tester,
      const SettingsView(activeRoute: AppRoutes.komodoTags),
    );
    expect(find.byType(GroupHeader), findsNWidgets(5));
    expect(find.byType(RowGroup), findsNWidgets(5));
    expect(find.byType(SummaryTile), findsNWidgets(6));

    final selected = tester
        .widgetList<SelectionHighlight>(find.byType(SelectionHighlight))
        .where((highlight) => highlight.selected);
    expect(selected, hasLength(1));

    final scheme = Theme.of(tester.element(find.text('Logout'))).colorScheme;
    expect(
      tester.widget<Icon>(find.byIcon(AppIcons.logout)).color,
      scheme.error,
    );
    expect(
      tester.widget<Icon>(find.byIcon(AppIcons.tag)).color,
      scheme.primary,
    );
  });

  testWidgets('settings tiles summarize what is set up', (tester) async {
    await pump(tester, const SettingsView(), width: 402);
    List<String?> texts(String tile) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(ValueKey('settings_komodo_$tile')),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data)
        .toList();

    expect(texts('komodoVariables'), [
      'Variables',
      '1',
      'Plain',
      '1',
      'Secret',
    ]);
    expect(texts('komodoTags'), ['Tags', 'media', 'infra']);
    expect(texts('komodoProviders'), [
      'Providers',
      '1',
      'Git',
      '1',
      'Registry',
    ]);
    expect(texts('komodoBuilders'), ['Builders', '1', 'Server', '1', 'Aws']);
    expect(
      texts('komodoAlerters'),
      ['Alerters', '1', 'Enabled', '1', 'Disabled'],
    );
    expect(texts('komodoUsers'), ['Users', '1', 'Admin', '1', 'Service']);
  });

  testWidgets('a settings tile without admin rights says so', (tester) async {
    await pump(
      tester,
      const SettingsView(),
      users: (_) async => throw const FailureException(
        Failure.server(statusCode: 403, message: 'admin only'),
      ),
    );
    expect(find.text('Admins only'), findsOneWidget);
    expect(find.text('Could not load'), findsNothing);
  });

  for (final (name, tooltip) in [
    ('connections', 'Add connection'),
    ('variables', 'Add variable'),
    ('tags', 'Add tag'),
    ('providers', 'Add provider'),
    ('builders', 'Create builder'),
    ('alerters', 'Create alerter'),
  ]) {
    testWidgets('$name are added from the app bar', (tester) async {
      await pump(tester, screens[name]!);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip(tooltip),
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('tags keep their color', (tester) async {
    await pump(tester, const TagsView());
    final icons = tester
        .widgetList<ResourceCard>(find.byType(ResourceCard))
        .map((card) => card.iconColor);
    expect(icons, [TagColor.green.swatch, TagColor.red.swatch]);
  });

  testWidgets('alerter icons follow the state', (tester) async {
    await pump(tester, const AlertersView());
    final scheme = Theme.of(
      tester.element(find.byType(ResourceCard).first),
    ).colorScheme;
    final colors = tester
        .widgetList<Icon>(
          find.descendant(
            of: find.byType(ResourceCard),
            matching: find.byIcon(AppIcons.notifications),
          ),
        )
        .map((icon) => icon.color);
    expect(colors, [
      pillToneAccent(scheme, PillTone.success),
      pillToneAccent(scheme, PillTone.info),
    ]);
    expect(find.byType(StatePill), findsNWidgets(2));
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('an alerter is switched on and off from its menu', (
    tester,
  ) async {
    when(
      () => alerters.setEnabled(
        id: any(named: 'id'),
        enabled: any(named: 'enabled'),
      ),
    ).thenAnswer((_) async => const Right(null));
    await pump(tester, const AlertersView());

    await tester.tap(find.byTooltip('Actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disable'));
    await tester.pumpAndSettle();
    verify(() => alerters.setEnabled(id: 'a1', enabled: false)).called(1);

    await tester.tap(find.byTooltip('Actions').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enable'));
    await tester.pumpAndSettle();
    verify(() => alerters.setEnabled(id: 'a2', enabled: true)).called(1);
    expect(find.text('Alerter updated'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('an onboarding key is disabled from its menu', (tester) async {
    when(
      () => admin.updateOnboardingKey(
        publicKey: 'MCowNodeKey123',
        enabled: false,
      ),
    ).thenAnswer((_) async => Right(_keys.single));
    await pump(tester, const OnboardingKeysView());
    await tester.tap(find.byTooltip('Actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disable'));
    await tester.pumpAndSettle();
    verify(
      () => admin.updateOnboardingKey(
        publicKey: 'MCowNodeKey123',
        enabled: false,
      ),
    ).called(1);
  });
}
