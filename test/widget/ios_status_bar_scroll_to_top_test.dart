import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' hide Tags;
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/containers/containers_provider.dart';
import 'package:komodo_go/composition/containers/containers_view.dart';
import 'package:komodo_go/composition/stacks/stacks_list_view.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/widgets/detail/detail_tab_scaffold.dart';
import 'package:komodo_go/core/widgets/detail/detail_tab_scroll_view.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/features/alerters/data/models/alerter_list_item.dart';
import 'package:komodo_go/features/alerters/presentation/providers/alerters_provider.dart';
import 'package:komodo_go/features/alerters/presentation/views/alerters_view.dart';
import 'package:komodo_go/features/containers/data/models/container.dart';
import 'package:komodo_go/features/containers/presentation/widgets/container_card.dart';
import 'package:komodo_go/features/notifications/presentation/providers/alerts_provider.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_filters_provider.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/tags/data/models/tag.dart';
import 'package:komodo_go/features/tags/presentation/providers/tags_provider.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/providers/resource_filters_provider.dart';
import 'package:material_ui/material_ui.dart';

class _TestStacks extends Stacks {
  _TestStacks(this._stacks);

  final List<StackListItem> _stacks;

  @override
  Future<List<StackListItem>> build() async => _stacks;
}

class _TestServers extends Servers {
  _TestServers(this._servers);

  final List<Server> _servers;

  @override
  Future<List<Server>> build() async => _servers;
}

class _TestTags extends Tags {
  @override
  Future<List<KomodoTag>> build() async => const [];
}

class _TestAlerts extends Alerts {
  @override
  Future<AlertsState> build() => Completer<AlertsState>().future;
}

class _TestContainers extends Containers {
  _TestContainers(this._result);

  final ContainersResult _result;

  @override
  Future<ContainersResult> build() async => _result;
}

class _TestAlerters extends Alerters {
  _TestAlerters(this._items);

  final List<AlerterListItem> _items;

  @override
  Future<List<AlerterListItem>> build() async => _items;
}

Future<void> _simulateIosStatusBarTap(WidgetTester tester) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.statusBar.name,
    const JSONMethodCodec().encodeMethodCall(
      const MethodCall('handleScrollToTop'),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

void _configureIphoneViewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(430, 932);
  tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
  tester.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
  addTearDown(tester.view.reset);
}

List<StackListItem> _buildStacks(int count) => [
  for (var i = 0; i < count; i++)
    StackListItem.fromJson(<String, dynamic>{
      'id': 'stack-$i',
      'name': 'alpha-stack-${i.toString().padLeft(2, '0')}',
      'info': <String, dynamic>{
        'server_id': 'srv-1',
        'state': 'running',
        'services': [
          <String, dynamic>{
            'service': 'web',
            'image': 'nginx:latest',
            'update_available': i.isEven,
          },
        ],
      },
    }),
];

void main() {
  setUp(ListScrollMemory.clear);
  tearDown(ListScrollMemory.clear);

  testWidgets(
    'Stacks list in MainShell scrolls to top on iOS status bar tap '
    'without resetting search or filters',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      _configureIphoneViewport(tester);

      final stacks = _buildStacks(40);
      final servers = [
        Server.fromJson(<String, dynamic>{
          'id': 'srv-1',
          'name': 'Prod Server',
          'info': <String, dynamic>{'state': 'ok', 'address': '10.0.0.1'},
        }),
      ];

      final router = GoRouter(
        initialLocation: '/resources/stacks',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, shell) =>
                MainShell(navigationShell: shell),
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/',
                    builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/resources',
                    builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
                    routes: [
                      GoRoute(
                        path: 'stacks',
                        builder: (_, _) =>
                            const ListDetailLayout(list: StacksListView()),
                      ),
                    ],
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/containers',
                    builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/notifications',
                    builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/settings',
                    builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            stacksProvider.overrideWith(() => _TestStacks(stacks)),
            serversProvider.overrideWith(() => _TestServers(servers)),
            tagsProvider.overrideWith(_TestTags.new),
            alertsProvider.overrideWith(_TestAlerts.new),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return MaterialApp.router(
                theme: ThemeData(platform: TargetPlatform.iOS),
                routerConfig: router,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Apply search query and update-available filter so 20 matching stacks
      // remain (still a long scrollable list).
      container
              .read(resourceSearchQueryProvider(ResourceKind.stacks).notifier)
              .query =
          'alpha-stack';
      container.read(stacksPendingUpdateFilterProvider.notifier).enabled = true;
      await tester.pumpAndSettle();

      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      // Scroll well down the list.
      final controller = scrollView.controller!..jumpTo(600);
      await tester.pump();
      expect(controller.offset, greaterThanOrEqualTo(500));

      await _simulateIosStatusBarTap(tester);

      expect(controller.offset, closeTo(0, 0.5));
      // Search and filter selections must remain intact.
      expect(
        container.read(resourceSearchQueryProvider(ResourceKind.stacks)),
        'alpha-stack',
      );
      expect(container.read(stacksPendingUpdateFilterProvider), isTrue);
    },
  );

  testWidgets(
    'Containers list scrolls to top on iOS status bar tap',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      _configureIphoneViewport(tester);

      final items = [
        for (var i = 0; i < 30; i++)
          ContainerOverviewItem(
            serverId: 'srv-1',
            serverName: 'Prod',
            container: ContainerListItem.fromJson(<String, dynamic>{
              'id': 'c-$i',
              'name': 'container-${i.toString().padLeft(2, '0')}',
              'image': 'nginx:latest',
              'state': 'running',
              'status': 'Up 2 hours',
            }),
          ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            containersProvider.overrideWith(
              () => _TestContainers(
                ContainersResult(items: items, errors: const []),
              ),
            ),
            serversProvider.overrideWith(() => _TestServers(const [])),
          ],
          child: MaterialApp(
            theme: ThemeData(platform: TargetPlatform.iOS),
            home: const ContainersView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Build the visible cards and scroll cache, not the entire list.
      expect(find.byType(ContainerCard), findsWidgets);
      expect(
        find.byType(ContainerCard).evaluate().length,
        lessThan(items.length),
      );

      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      final controller = scrollView.controller!..jumpTo(500);
      await tester.pump();
      expect(controller.offset, greaterThanOrEqualTo(400));

      await _simulateIosStatusBarTap(tester);

      expect(controller.offset, closeTo(0, 0.5));
    },
  );

  testWidgets(
    'Alerters list scrolls to top on iOS status bar tap',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      _configureIphoneViewport(tester);

      final items = [
        for (var i = 0; i < 30; i++)
          AlerterListItem.fromJson(<String, dynamic>{
            'id': 'a-$i',
            'name': 'Alerter ${i.toString().padLeft(2, '0')}',
            'info': <String, dynamic>{
              'enabled': true,
              'endpoint_type': 'Webhook',
            },
            'template': false,
            'tags': <String>[],
          }),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            alertersProvider.overrideWith(() => _TestAlerters(items)),
          ],
          child: MaterialApp(
            theme: ThemeData(platform: TargetPlatform.iOS),
            home: const AlertersView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      final controller = scrollView.controller!..jumpTo(500);
      await tester.pump();
      expect(controller.offset, greaterThanOrEqualTo(400));

      await _simulateIosStatusBarTap(tester);

      expect(controller.offset, closeTo(0, 0.5));
    },
  );

  testWidgets(
    'DetailTabScaffold scrolls to top on iOS status bar tap',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      _configureIphoneViewport(tester);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.iOS),
          home: Scaffold(
            appBar: AppBar(title: const Text('Detail')),
            body: DetailTabScaffold(
              headerSlivers: const [
                SliverToBoxAdapter(child: SizedBox(height: 220)),
              ],
              tabs: [
                DetailTabSpec(
                  id: 'info',
                  label: 'Info',
                  body: DetailTabScrollView(
                    sliver: SliverList.builder(
                      itemCount: 40,
                      itemBuilder: (_, index) => SizedBox(
                        height: 60,
                        child: Text('Row $index'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final nestedState = tester.state<NestedScrollViewState>(
        find.byType(NestedScrollView),
      );
      // Drag down through both the header and the inner list.
      await tester.drag(find.byType(NestedScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(
        nestedState.outerController.offset + nestedState.innerController.offset,
        greaterThan(200),
      );

      await _simulateIosStatusBarTap(tester);

      expect(nestedState.outerController.offset, closeTo(0, 0.5));
      expect(nestedState.innerController.offset, closeTo(0, 0.5));
    },
  );
}
