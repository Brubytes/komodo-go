import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/shared/logs/server_log.dart';
import 'package:komodo_go/shared/logs/server_log_explorer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syntax_highlight/syntax_highlight.dart';

class _DirtyHost extends StatefulWidget {
  const _DirtyHost({required this.onReady});

  final void Function(_DirtyHostState state) onReady;

  @override
  State<_DirtyHost> createState() => _DirtyHostState();
}

class _DirtyHostState extends State<_DirtyHost>
    with DetailDirtySnackBarMixin<_DirtyHost> {
  @override
  void initState() {
    super.initState();
    widget.onReady(this);
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('Editor'));
}

class _MountCounter extends StatefulWidget {
  const _MountCounter({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_MountCounter> createState() => _MountCounterState();
}

class _MountCounterState extends State<_MountCounter> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  setUpAll(AppSyntaxHighlight.ensureInitialized);

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets(
    'ServerLogExplorer collapses DetailTabScaffold header on search focus and never overflows',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 620));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DetailTabScaffold(
              headerSlivers: [
                SliverToBoxAdapter(
                  child: Container(
                    height: 360,
                    color: Colors.green,
                    alignment: Alignment.center,
                    child: const Text('Big Header'),
                  ),
                ),
              ],
              tabs: [
                DetailTabSpec(
                  id: 'logs',
                  label: 'Logs',
                  body: DetailTabFillBody(
                    child: ServerLogExplorer(
                      fillHeight: true,
                      autoRefresh: false,
                      loader: (_) async => const ServerLogSnapshot(
                        stdout: 'line 1\nline 2\nline 3',
                        success: true,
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
      expect(tester.takeException(), isNull);

      // Focus Search logs -> header collapses so logs stay visible even when
      // the keyboard shrinks the viewport.
      await tester.tap(find.byKey(const ValueKey('server_log_search')));
      await tester.binding.setSurfaceSize(const Size(390, 440));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('line 3', findRichText: true), findsOneWidget);
      // The search field must keep focus (a remount would drop the keyboard).
      final search = tester.widget<TextField>(
        find.byKey(const ValueKey('server_log_search')),
      );
      expect(search.focusNode?.hasFocus, isTrue);
    },
  );

  testWidgets(
    'DetailDirtySnackBarMixin updates in place and hides on TickerMode pause',
    (tester) async {
      late _DirtyHostState host;
      final tickerActive = ValueNotifier<bool>(true);
      addTearDown(tickerActive.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: tickerActive,
            builder: (_, active, _) => TickerMode(
              enabled: active,
              child: _DirtyHost(onReady: (s) => host = s),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      host.showDirtySnackBar(
        onDiscard: () {},
        onSave: () {},
        changeCount: 1,
      );
      await tester.pumpAndSettle();
      expect(find.text('1 change'), findsOneWidget);

      // Updating changeCount refreshes in place without tearing down the bar.
      host.showDirtySnackBar(
        onDiscard: () {},
        onSave: () {},
        changeCount: 2,
      );
      await tester.pump();
      expect(find.text('2 changes'), findsOneWidget);

      // Switching away to another shell branch (TickerMode disabled) hides it.
      tickerActive.value = false;
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('detail_unsaved_changes_bar')),
        findsNothing,
      );

      // Returning restores the dirty bar.
      tickerActive.value = true;
      await tester.pumpAndSettle();
      expect(find.text('2 changes'), findsOneWidget);
    },
  );

  testWidgets(
    'UnsavedChangesGuard intercepts left-edge swipe when dirty and shows discard dialog',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const UnsavedChangesGuard(
                      dirty: true,
                      child: Scaffold(body: Center(child: Text('Detail'))),
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Detail'), findsOneWidget);

      // Left-edge swipe right should trigger discard confirmation.
      await tester.dragFrom(const Offset(6, 300), const Offset(160, 0));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      expect(find.text('Your unsaved edits will be lost.'), findsOneWidget);
    },
  );

  testWidgets(
    'unfocused inline DetailCodeEditor lets parent ListView scroll freely',
    (tester) async {
      final controller = CodeEditorController(
        text: List.generate(40, (i) => 'line_$i: value_$i').join('\n'),
        lightHighlighter: Highlighter(
          language: 'yaml',
          theme: AppSyntaxHighlight.lightTheme,
        ),
        darkHighlighter: Highlighter(
          language: 'yaml',
          theme: AppSyntaxHighlight.darkTheme,
        ),
      );
      final scrollController = ScrollController();
      addTearDown(controller.dispose);
      addTearDown(scrollController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              controller: scrollController,
              children: [
                DetailCodeEditor(controller: controller),
                const SizedBox(height: 800, child: Text('Below Editor')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(scrollController.offset, 0);

      // Drag upward starting inside the unfocused code editor.
      await tester.drag(find.byType(DetailCodeEditor), const Offset(0, -240));
      await tester.pumpAndSettle();
      expect(scrollController.offset, greaterThan(100));
    },
  );

  testWidgets('ShellTabScrollToTop scrolls back to top on active tab re-tap', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShellTabScrollToTop(
            branchIndex: 0,
            controller: controller,
            child: ListView.builder(
              controller: controller,
              itemCount: 40,
              itemBuilder: (_, i) =>
                  SizedBox(height: 60, child: Text('Row $i')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    controller.jumpTo(400);
    await tester.pump();
    expect(controller.offset, 400);

    shellTabReselectNotifier.notifyReselected(0);
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
  });

  testWidgets('UnsavedChangesGuard keeps child state when dirty toggles', (
    tester,
  ) async {
    var inits = 0;
    final dirty = ValueNotifier<bool>(false);
    addTearDown(dirty.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ValueListenableBuilder<bool>(
                  valueListenable: dirty,
                  builder: (context, value, _) => UnsavedChangesGuard(
                    dirty: value,
                    child: _MountCounter(onInit: () => inits++),
                  ),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(inits, 1);

    dirty.value = true;
    await tester.pump();
    dirty.value = false;
    await tester.pump();
    expect(inits, 1);
  });

  testWidgets('Detail tab re-tap scrolls header to top only on reselect', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DetailTabScaffold(
            headerSlivers: [
              SliverToBoxAdapter(
                child: Container(height: 400, color: Colors.green),
              ),
            ],
            tabs: [
              for (final id in ['a', 'b'])
                DetailTabSpec(
                  id: id,
                  label: id.toUpperCase(),
                  icon: Icons.list,
                  body: Builder(
                    builder: (context) => DetailTabScrollView.box(
                      scrollKey: PageStorageKey('tab_$id'),
                      child: const SizedBox(height: 2000),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final outer = tester
        .state<NestedScrollViewState>(find.byType(NestedScrollView))
        .outerController;

    // Switch to B, then scroll the header partially away.
    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();
    outer.jumpTo(150);
    await tester.pump();
    expect(outer.offset, 150);

    // Re-tapping the active tab (after a previous switch) scrolls to top.
    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();
    expect(outer.offset, 0);

    // Switching tabs does not move the header.
    outer.jumpTo(150);
    await tester.pump();
    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();
    expect(outer.offset, 150);
  });
}
