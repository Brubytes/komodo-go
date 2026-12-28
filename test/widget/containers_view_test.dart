import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/containers/containers_provider.dart';
import 'package:komodo_go/composition/containers/containers_view.dart';
import 'package:komodo_go/features/containers/data/models/container.dart';
import 'package:komodo_go/features/containers/presentation/providers/containers_filters_provider.dart';
import 'package:komodo_go/features/containers/presentation/widgets/container_card_parts.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/shared/docker/container_health.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Servers extends Servers {
  @override
  Future<List<Server>> build() async => const [
    Server(id: 'a', name: 'Alpha'),
    Server(id: 'b', name: 'Beta'),
  ];
}

class _Containers extends Containers {
  _Containers(this.result);
  final ContainersResult result;

  @override
  Future<ContainersResult> build() async => result;
}

const _web = ContainerOverviewItem(
  serverId: 'a',
  serverName: 'Alpha',
  container: ContainerListItem(name: 'web', state: ContainerState.running),
);
const _db = ContainerOverviewItem(
  serverId: 'b',
  serverName: 'Beta',
  container: ContainerListItem(
    name: 'db',
    image: 'postgres:17',
    stats: ContainerStats(cpuPerc: '5%', netIo: '1kB / 2kB'),
    state: ContainerState.running,
    health: ContainerHealth.unhealthy,
  ),
);
const _error = ContainerFetchError(
  serverId: 'b',
  serverName: 'Beta',
  message: 'Offline',
);
const _noMatches = 'No matching containers on responding servers';

Future<ProviderContainer> _pump(
  WidgetTester tester,
  ContainersResult result,
) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        serversProvider.overrideWith(_Servers.new),
        containersProvider.overrideWith(() => _Containers(result)),
      ],
      child: const MaterialApp(home: ContainersView()),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(ContainersView)));
}

Future<void> _showFilters(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Search'));
  await tester.pumpAndSettle();
}

/// Picks an entry of the view and sort menu.
Future<void> _choose(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const ValueKey('containers_view_menu')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last, warnIfMissed: false);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('lists containers by server, with the image and usage', (
    tester,
  ) async {
    await _pump(tester, const ContainersResult(items: [_db, _web], errors: []));

    double top(Finder finder) => tester.getTopLeft(finder).dy;
    final alpha = find.text('Alpha');
    final beta = find.text('Beta');
    expect(top(alpha), lessThan(top(find.text('web'))));
    expect(top(find.text('web')), lessThan(top(beta)));
    expect(top(beta), lessThan(top(find.text('db'))));
    expect(find.text('postgres:17'), findsOneWidget);
    expect(find.text('5%'), findsOneWidget);

    // Comparing across servers needs one list, which then names the server.
    await _choose(tester, 'CPU');
    expect(
      find.byKey(const ValueKey('containers_group_a')),
      findsNothing,
    );
    expect(find.text('Beta'), findsOneWidget);
    expect(top(find.text('db')), lessThan(top(find.text('web'))));
  });

  testWidgets('layout survives reopening and keeps filters and metrics', (
    tester,
  ) async {
    const result = ContainersResult(items: [_web, _db], errors: []);
    await _pump(tester, result);
    await _showFilters(tester);
    await tester.tap(find.text('Problems'));
    await tester.pumpAndSettle();
    await _choose(tester, 'Detailed');
    expect(find.text('web'), findsNothing);
    expect(
      tester
          .widget<ContainerMetricsGrid>(find.byType(ContainerMetricsGrid))
          .showIo,
      isTrue,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, result);
    expect(find.byType(ContainerMetricsGrid), findsOneWidget);
    await _choose(tester, 'Compact');
    expect(find.byType(ContainerMetricsGrid), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, result);
    expect(find.byType(ContainerMetricsGrid), findsNothing);
  });

  testWidgets('clear restores the selected server and keeps the sort order', (
    tester,
  ) async {
    final scope = await _pump(
      tester,
      const ContainersResult(items: [_web, _db], errors: []),
    );
    await _showFilters(tester);
    await tester.tap(find.text('Problems'));
    await tester.pumpAndSettle();
    expect(find.text('db'), findsOneWidget);
    expect(find.text('web'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('containers_server_filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alpha').last);
    await tester.pumpAndSettle();
    expect(find.text(_noMatches), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    await _choose(tester, 'CPU');
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(scope.read(containersServerFilterProvider), 'a');
    expect(scope.read(containersSortProvider).field, ContainersSortField.cpu);
    expect(find.text('web'), findsOneWidget);
    expect(find.text('db'), findsNothing);
  });
  testWidgets('partial failures remain visible when search has no matches', (
    tester,
  ) async {
    await _pump(
      tester,
      const ContainersResult(items: [_web], errors: [_error]),
    );
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pumpAndSettle();
    expect(find.text('Unavailable servers: Beta'), findsOneWidget);
    expect(find.text(_noMatches), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('web'), findsOneWidget);
    expect(find.text('Unavailable servers: Beta'), findsOneWidget);
  });
  testWidgets('failed scope offers retry even with an active filter', (
    tester,
  ) async {
    final scope = await _pump(
      tester,
      const ContainersResult(items: [_web], errors: [_error]),
    );
    scope.read(containersServerFilterProvider.notifier).serverId = 'b';
    await tester.pumpAndSettle();
    await _showFilters(tester);
    await tester.tap(find.text('Problems'));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Clear filters'), findsNothing);
    expect(find.text('No containers found'), findsNothing);
  });
  testWidgets('a partial read cannot establish an empty inventory', (
    tester,
  ) async {
    await _pump(tester, const ContainersResult(items: [], errors: [_error]));
    expect(find.text('No containers on responding servers'), findsOneWidget);
    expect(find.text('Unavailable servers: Beta'), findsOneWidget);
    expect(find.text('Deploy a container to see it here.'), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });
  testWidgets('retry is available when every server fails', (tester) async {
    await _pump(
      tester,
      const ContainersResult(
        items: [],
        errors: [
          ContainerFetchError(
            serverId: 'a',
            serverName: 'Alpha',
            message: 'Offline',
          ),
          _error,
        ],
      ),
    );
    expect(find.text('Unavailable servers: Alpha, Beta'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('No containers found'), findsNothing);
  });
  testWidgets('empty inventory shows setup guidance', (tester) async {
    await _pump(tester, const ContainersResult(items: [], errors: []));
    expect(find.text('No containers found'), findsOneWidget);
    expect(find.text('Clear filters'), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });
}
