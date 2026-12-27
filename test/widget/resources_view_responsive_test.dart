import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resources_view.dart';
import 'package:komodo_go/composition/stacks/stacks_list_view.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/theme/app_theme.dart';
import 'package:komodo_go/features/actions/data/repositories/action_repository.dart';
import 'package:komodo_go/features/builds/data/repositories/build_repository.dart';
import 'package:komodo_go/features/deployments/data/repositories/deployment_repository.dart';
import 'package:komodo_go/features/procedures/data/repositories/procedure_repository.dart';
import 'package:komodo_go/features/repos/data/repositories/repo_repository.dart';
import 'package:komodo_go/features/servers/data/repositories/server_repository.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/data/repositories/stack_repository.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/syncs/data/repositories/sync_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Stacks extends Stacks {
  @override
  Future<List<StackListItem>> build() async => const [
    StackListItem(
      id: 'a',
      name: 'Frontend',
      info: StackListItemInfo(state: StackState.running, serverName: 'North'),
    ),
    StackListItem(
      id: 'b',
      name: 'Database',
      info: StackListItemInfo(state: StackState.stopped, serverName: 'South'),
    ),
    StackListItem(
      id: 'c',
      name: 'Worker',
      info: StackListItemInfo(state: StackState.deploying, serverName: 'North'),
    ),
    StackListItem(
      id: 'd',
      name: 'Example',
      template: true,
      info: StackListItemInfo(state: StackState.running),
    ),
  ];
}

void main() {
  setUpAll(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets(
    'status opens only matching stacks, tile resets, search matches parents',
    (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(360, 900);
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const ResourcesView()),
          GoRoute(
            path: AppRoutes.stacks,
            builder: (_, _) => const StacksListView(),
          ),
          GoRoute(
            path: '${AppRoutes.stacks}/:id',
            builder: (_, state) =>
                Scaffold(body: Text('Selected ${state.pathParameters['id']}')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            stacksProvider.overrideWith(_Stacks.new),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('All healthy'), findsNothing);
      expect(find.text('1 running'), findsOneWidget);
      expect(find.text('1 deploying'), findsOneWidget);
      await tester.tap(find.text('1 stopped'));
      await tester.pumpAndSettle();
      expect(find.text('Database'), findsOneWidget);
      expect(find.text('Frontend'), findsNothing);
      router.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stacks'));
      await tester.pumpAndSettle();
      expect(find.text('Frontend'), findsOneWidget);
      expect(find.text('Database'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      final search = find.byKey(const ValueKey('resources_search'));
      await tester.enterText(search, 'nOrTh');
      await tester.pumpAndSettle();
      expect(find.text('Stack · North'), findsNWidgets(2));
      expect(find.text('Database'), findsNothing);
      await tester.enterText(search, 'front');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Frontend'));
      await tester.pumpAndSettle();
      expect(find.text('Selected a'), findsOneWidget);
    },
  );

  for (final scale in [1.0, 1.3]) {
    for (final width in [360.0, 466, 589, 660, 720, 790, 1100, 1300]) {
      testWidgets('lays out at local width $width, text scale $scale', (
        tester,
      ) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(width + 80, 900);
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              serverRepositoryProvider.overrideWithValue(null),
              deploymentRepositoryProvider.overrideWithValue(null),
              stackRepositoryProvider.overrideWithValue(null),
              repoRepositoryProvider.overrideWithValue(null),
              syncRepositoryProvider.overrideWithValue(null),
              buildRepositoryProvider.overrideWithValue(null),
              procedureRepositoryProvider.overrideWithValue(null),
              actionRepositoryProvider.overrideWithValue(null),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              // A 80pt "rail" beside the content, like the tablet shell.
              home: const Row(
                children: [
                  SizedBox(width: 80),
                  Expanded(child: ResourcesView()),
                ],
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 1));

        expect(tester.takeException(), isNull);
      });
    }
  }
}
