import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/router/auto_refresh_state.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:material_ui/material_ui.dart';

class _Page extends ConsumerStatefulWidget {
  const _Page();

  @override
  ConsumerState<_Page> createState() => _PageState();
}

class _PageState extends AutoRefreshState<_Page> {
  int refreshes = 0;

  @override
  int get shellTabIndex => 0;

  @override
  Future<void> autoRefresh() async => refreshes++;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void main() {
  late DateTime now;

  setUp(() {
    now = DateTime(2026);
    AutoRefreshState.now = () => now;
  });
  tearDown(() => AutoRefreshState.now = DateTime.now);

  Future<_PageState> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: _Page())),
    );
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    return tester.state(find.byType(_Page));
  }

  Future<void> background(WidgetTester tester, Duration duration) async {
    const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    now = now.add(duration);
    await tester.pump(duration);
    const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pump();
  }

  testWidgets('refreshes every minute while visible', (tester) async {
    final page = await pumpPage(tester);
    expect(page.refreshes, 0);

    await tester.pump(AutoRefreshState.refreshInterval);
    await tester.pump(AutoRefreshState.refreshInterval);

    expect(page.refreshes, 2);
  });

  testWidgets('refreshes on resume only after a while in the background', (
    tester,
  ) async {
    final page = await pumpPage(tester);

    await background(tester, const Duration(seconds: 10));
    expect(page.refreshes, 0);

    // Long enough for several polls, none of which may run in the background.
    await background(tester, const Duration(minutes: 5));
    expect(page.refreshes, 1);
  });

  testWidgets('pauses while another tab is shown', (tester) async {
    final page = await pumpPage(tester);
    final container = ProviderScope.containerOf(page.context);
    final index = container.listen(mainShellIndexProvider.notifier, (_, _) {});

    index.read().index = 3;
    await tester.pump(AutoRefreshState.refreshInterval * 2);
    expect(page.refreshes, 0);

    now = now.add(AutoRefreshState.staleAfter);
    index.read().index = 0;
    await tester.pump();
    expect(page.refreshes, 1);
  });
}
