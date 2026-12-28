import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/shared/logs/server_log.dart';
import 'package:komodo_go/shared/logs/server_log_controller.dart';
import 'package:komodo_go/shared/logs/server_log_explorer.dart';
import 'package:komodo_go/shared/logs/widgets/log_line_row.dart';
import 'package:komodo_go/shared/logs/widgets/server_log_viewer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<List<ServerLogRequest>> pumpExplorer(WidgetTester tester) async {
    final requests = <ServerLogRequest>[];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ServerLogExplorer(
                autoRefresh: false,
                loader: (request) async {
                  requests.add(request);
                  return ServerLogSnapshot(
                    stdout: request.isSearch
                        ? 'an error line\nanother error'
                        : 'recent line',
                    success: true,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return requests;
  }

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(
      find.byKey(const ValueKey('server_log_search')),
      text,
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
  }

  Future<void> openFilters(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('server_log_filters')));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'separates drafts, in-flight searches, zero matches and the plain stream',
    (tester) async {
      final results = Completer<ServerLogSnapshot>();
      final requests = <ServerLogRequest>[];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ServerLogExplorer(
                fillHeight: true,
                loader: (request) async {
                  requests.add(request);
                  if (request.isSearch) return results.future;
                  return const ServerLogSnapshot(stdout: 'recent output');
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Unfiltered'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('server_log_search')),
        'absent',
      );
      await tester.pump(const Duration(seconds: 6));
      expect(requests, hasLength(1));
      expect(find.text('Press Search to run this query.'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(find.text('Searching…'), findsOneWidget);
      expect(find.text('No matching log lines.'), findsNothing);
      results.complete(const ServerLogSnapshot());
      await tester.pumpAndSettle();
      expect(find.text('No matching log lines.'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Unfiltered'), findsOneWidget);
      expect(
        find.textContaining('recent output', findRichText: true),
        findsOneWidget,
      );
    },
  );

  testWidgets('searches on submit and highlights matches', (tester) async {
    final requests = await pumpExplorer(tester);
    expect(find.textContaining('recent line', findRichText: true), findsOne);
    expect(find.text('1 line', findRichText: true), findsNothing);

    await search(tester, 'error, timeout');

    expect(requests.last.terms, ['error', 'timeout']);
    expect(requests.last.combinator, LogSearchCombinator.and);
    expect(find.textContaining('an error line', findRichText: true), findsOne);
    expect(find.textContaining('2 lines'), findsOneWidget);
  });

  testWidgets('filter sheet changes apply and show as resettable chips', (
    tester,
  ) async {
    final requests = await pumpExplorer(tester);
    await search(tester, 'error');

    await openFilters(tester);
    await tester.tap(find.text('Any term'));
    await tester.pumpAndSettle();
    expect(requests.last.combinator, LogSearchCombinator.or);
    await tester.tap(find.text('500'));
    await tester.pumpAndSettle();
    expect(requests.last.tail, 500);

    Navigator.of(tester.element(find.text('Log filters'))).pop();
    await tester.pumpAndSettle();

    expect(find.widgetWithText(InputChip, 'Any term'), findsOneWidget);
    expect(find.widgetWithText(InputChip, '500 lines'), findsOneWidget);

    await tester.tap(find.widgetWithText(InputChip, '500 lines'));
    await tester.pumpAndSettle();
    expect(requests.last.tail, ServerLogController.defaultTail);
    expect(find.widgetWithText(InputChip, '500 lines'), findsNothing);
  });

  testWidgets('saves, applies and deletes saved filters', (tester) async {
    final requests = await pumpExplorer(tester);
    await search(tester, 'error');

    await openFilters(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('server_log_save_filter')),
    );
    await tester.tap(find.byKey(const ValueKey('server_log_save_filter')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('saved_log_filter_name')),
      'Failures',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('komodo.saved_log_filters.v1'),
      contains('Failures'),
    );

    Navigator.of(tester.element(find.text('Log filters'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(requests.last.isSearch, isFalse);

    await openFilters(tester);
    await tester.ensureVisible(find.text('Failures'));
    await tester.tap(find.text('Failures'));
    await tester.pumpAndSettle();
    expect(requests.last.terms, ['error']);

    await openFilters(tester);
    await tester.ensureVisible(find.text('Failures'));
    await tester.drag(find.text('Failures'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Failures'), findsNothing);
    expect(
      prefs.getString('komodo.saved_log_filters.v1'),
      isNot(contains('Failures')),
    );
  });

  testWidgets('opens full screen with shared state', (tester) async {
    await pumpExplorer(tester);
    await search(tester, 'error');

    await tester.ensureVisible(find.byKey(const ValueKey('server_log_expand')));
    await tester.tap(find.byKey(const ValueKey('server_log_expand')));
    await tester.pumpAndSettle();

    final fields = find.byKey(const ValueKey('server_log_search'));
    // The inline explorer is offstage behind the route; only one is visible.
    expect(find.byType(BackButton), findsNothing);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(tester.widget<TextField>(fields).controller?.text, 'error');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(fields, findsOneWidget);
  });

  testWidgets('fits phone width without overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpExplorer(tester);
    await search(tester, 'error');
    await openFilters(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'logs open compact and preserve service, query and held tail across routes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(402, 874));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final requests = <ServerLogRequest>[];
      final lines = [for (var i = 0; i < 80; i++) 'event $i'];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              appBar: AppBar(title: const Text('Staging Stack')),
              body: SafeArea(
                minimum: const EdgeInsets.only(top: 58, bottom: 34),
                child: DetailTabScaffold(
                  headerSlivers: const [
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: 310,
                        child: Text('Stack summary'),
                      ),
                    ),
                  ],
                  tabs: [
                    const DetailTabSpec(
                      id: 'services',
                      label: 'Services',
                      body: SizedBox(),
                    ),
                    DetailTabSpec(
                      id: 'logs',
                      label: 'Logs',
                      collapseHeaderOnSelect: true,
                      body: DetailTabFillBody(
                        child: ServerLogExplorer(
                          fillHeight: true,
                          title: 'Staging Stack · Logs',
                          services: const ['api', 'worker'],
                          loader: (request) async {
                            requests.add(request);
                            return ServerLogSnapshot(stdout: lines.join('\n'));
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Logs'));
      await tester.pumpAndSettle();
      final list = find.byKey(const ValueKey('server_log_lines'));
      final bounds = tester.getRect(list);
      final rows = find.byType(LogLineRow);
      final visible = [
        for (var i = 0; i < rows.evaluate().length; i++)
          tester.getRect(rows.at(i)),
      ].where((row) => row.top >= bounds.top && row.bottom <= bounds.bottom);
      expect(visible.length, greaterThanOrEqualTo(10));
      expect(find.text('Stack summary').hitTestable(), findsNothing);
      expect(find.text('Live'), findsOneWidget);
      await tester.tap(find.text('Summary'));
      await tester.pumpAndSettle();
      expect(find.text('Stack summary').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Summary'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Live'));
      await tester.pumpAndSettle();
      expect(find.text('Paused'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('server_log_service')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('worker').last);
      await tester.pumpAndSettle();
      expect(requests.last.services, ['worker']);
      expect(requests.last.isSearch, isFalse);
      await search(tester, 'event');
      expect(requests.last.services, ['worker']);
      expect(requests.last.terms, ['event']);
      double offset() => tester.widget<ListView>(list).controller!.offset;
      await tester.drag(list, const Offset(0, 250));
      await tester.pumpAndSettle();
      final before = offset();
      expect(before, greaterThan(0));
      lines.add('event 80');
      await tester.tap(find.byTooltip('Refresh logs'));
      await tester.pumpAndSettle();
      expect(offset(), before);
      await tester.tap(find.text('Full screen'));
      await tester.pumpAndSettle();
      expect(find.text('Staging Stack · Logs'), findsOneWidget);
      expect(find.text('worker'), findsOneWidget);
      expect(find.text('event'), findsOneWidget);
      expect(find.text('Jump to latest · 1 new line'), findsOneWidget);
      expect(offset(), before);
      await tester.drag(list, const Offset(0, 180));
      await tester.pumpAndSettle();
      final after = offset();
      expect(after, greaterThan(before));
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(offset(), after);
      await tester.tap(find.text('Jump to latest · 1 new line'));
      await tester.pumpAndSettle();
      expect(offset(), 0);
    },
  );

  group('scrolling', () {
    late List<String> lines;
    late ServerLogController controller;

    Future<void> pumpViewer(WidgetTester tester) async {
      lines = [
        for (var i = 0; i < 80; i++)
          '2026-10-10T09:${40 + i ~/ 60}:${_two(i % 60)}Z line $i',
      ];
      controller = ServerLogController(
        autoRefresh: false,
        loader: (_) async => ServerLogSnapshot(stdout: lines.join('\n')),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ServerLogViewer(controller: controller, height: 400),
          ),
        ),
      );
      await controller.load();
      await tester.pumpAndSettle();
    }

    testWidgets('opens at the newest line and follows new output', (
      tester,
    ) async {
      await pumpViewer(tester);
      expect(find.textContaining('line 79', findRichText: true), findsOne);
      expect(find.textContaining('line 0', findRichText: true), findsNothing);
      expect(
        find.byKey(const ValueKey('server_log_jump_latest')),
        findsNothing,
      );

      lines.add('2026-10-10T09:42:00Z line 80');
      await controller.load();
      await tester.pumpAndSettle();
      expect(find.textContaining('line 80', findRichText: true), findsOne);
    });

    testWidgets('pauses while scrolled up and offers new lines', (
      tester,
    ) async {
      await pumpViewer(tester);
      await tester.drag(
        find.byKey(const ValueKey('server_log_lines')),
        const Offset(0, 300),
      );
      await tester.pumpAndSettle();
      expect(find.text('Jump to latest'), findsOneWidget);
      expect(find.text('Top'), findsOneWidget);

      lines
        ..add('2026-10-10T09:42:00Z line 80')
        ..add('2026-10-10T09:42:01Z line 81');
      await controller.load();
      await tester.pumpAndSettle();
      expect(find.text('Jump to latest · 2 new lines'), findsOneWidget);

      await tester.tap(find.text('Jump to latest · 2 new lines'));
      await tester.pumpAndSettle();
      expect(find.textContaining('line 81', findRichText: true), findsOne);
      expect(
        find.byKey(const ValueKey('server_log_jump_latest')),
        findsNothing,
      );
    });

    testWidgets('counts repeated lines while reading older entries', (
      tester,
    ) async {
      await pumpViewer(tester);
      await tester.drag(
        find.byKey(const ValueKey('server_log_lines')),
        const Offset(0, 250),
      );
      await tester.pumpAndSettle();
      lines.add(lines.last);
      await controller.load();
      await tester.pumpAndSettle();
      expect(find.text('Jump to latest · 1 new line'), findsOneWidget);
    });

    testWidgets('raw text shows one selectable block and holds new output', (
      tester,
    ) async {
      await pumpViewer(tester);
      await tester.tap(find.byKey(const ValueKey('server_log_raw_toggle')));
      await tester.pumpAndSettle();

      final raw = tester.widget<SelectableText>(
        find.byKey(const ValueKey('server_log_raw_text')),
      );
      expect(raw.data, lines.join('\n'));
      expect(find.byKey(const ValueKey('server_log_lines')), findsNothing);

      lines.add('2026-10-10T09:42:00Z line 80');
      await controller.load();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SelectableText>(
              find.byKey(const ValueKey('server_log_raw_text')),
            )
            .data,
        isNot(contains('line 80')),
      );
      await tester.tap(find.text('Jump to latest · 1 new line'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SelectableText>(
              find.byKey(const ValueKey('server_log_raw_text')),
            )
            .data,
        contains('line 80'),
      );

      await tester.tap(find.byKey(const ValueKey('server_log_raw_toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('server_log_lines')), findsOneWidget);
      expect(find.textContaining('line 80', findRichText: true), findsOne);
    });

    testWidgets('jumps to the first line', (tester) async {
      await pumpViewer(tester);
      await tester.drag(
        find.byKey(const ValueKey('server_log_lines')),
        const Offset(0, 300),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Top'));
      await tester.pumpAndSettle();
      expect(find.textContaining('line 0', findRichText: true), findsOne);
      expect(find.text('Top'), findsNothing);
    });

    testWidgets('shows a tapped line in full with a short timestamp', (
      tester,
    ) async {
      final local = DateTime.utc(2026, 10, 10, 9, 41, 19).toLocal();
      final date = local.toIso8601String().substring(0, 10);
      final time = local.toIso8601String().substring(11, 19);
      await pumpViewer(tester);
      expect(find.text(time), findsOneWidget);
      await tester.tap(find.textContaining('line 79', findRichText: true));
      await tester.pumpAndSettle();
      expect(find.text('$date $time'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('line 79'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('log_line_copy')), findsOneWidget);
    });
  });

  testWidgets('remembers the wrap setting', (tester) async {
    await pumpExplorer(tester);
    await tester.tap(find.byKey(const ValueKey('server_log_filters')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('server_log_wrap')));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(ServerLogController.wrapLinesKey), isFalse);

    final restored = ServerLogController(
      autoRefresh: false,
      loader: (_) async => const ServerLogSnapshot(),
    );
    addTearDown(restored.dispose);
    await restored.start();
    await tester.pump();
    expect(restored.wrapLines, isFalse);
  });

  test('highlightLogTerms marks case-insensitive matches', () {
    const style = TextStyle(fontWeight: FontWeight.bold);
    final spans = highlightLogTerms('Error: timeout ERROR', [
      'error',
      'timeout',
    ], style);
    expect(spans.map((span) => span.text), [
      'Error',
      ': ',
      'timeout',
      ' ',
      'ERROR',
    ]);
    expect(spans.where((span) => span.style == style), hasLength(3));
    expect(highlightLogTerms('plain', const [], style), hasLength(1));
  });

  testWidgets('says so when a refresh fails while old lines are shown', (
    tester,
  ) async {
    var fail = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ServerLogExplorer(
                loader: (_) async {
                  if (fail) throw Exception('offline');
                  return const ServerLogSnapshot(
                    stdout: 'recent line',
                    success: true,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Refresh failed'), findsNothing);

    fail = true;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.textContaining('Refresh failed'), findsOneWidget);
    expect(find.textContaining('recent line'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });
}

String _two(int value) => value.toString().padLeft(2, '0');
