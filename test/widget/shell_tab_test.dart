import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:komodo_go/core/router/shell_tab.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a pushed detail page belongs to the tab it was opened from', (
    tester,
  ) async {
    late BuildContext root;
    int? hosted;
    Widget tab(String name) => Builder(
      builder: (context) {
        root = context;
        return Text(name);
      },
    );
    final router = GoRouter(
      initialLocation: '/alerts',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => shell,
          branches: [
            StatefulShellBranch(
              routes: [GoRoute(path: '/home', builder: (_, _) => tab('home'))],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/stacks',
                  builder: (_, _) => tab('stacks'),
                  routes: [
                    GoRoute(
                      path: ':id',
                      builder: (_, _) => Builder(
                        builder: (context) {
                          hosted = hostShellTab(context, fallback: 9);
                          return const Text('detail');
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(path: '/alerts', builder: (_, _) => tab('alerts')),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    root.push('/stacks/s1').ignore();
    await tester.pumpAndSettle();
    expect(hosted, 2);

    router.go('/stacks/s1');
    await tester.pumpAndSettle();
    expect(hosted, 1);
  });

  testWidgets('uses the fallback outside the shell', (tester) async {
    int? hosted;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          hosted = hostShellTab(context, fallback: 1);
          return const SizedBox();
        },
      ),
    );
    expect(hosted, 1);
  });
}
