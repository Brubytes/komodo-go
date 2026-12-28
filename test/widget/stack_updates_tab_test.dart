import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/stacks/stack_updates_provider.dart';
import 'package:komodo_go/composition/stacks/stack_updates_tab.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/notifications/presentation/providers/updates_provider.dart';
import 'package:komodo_go/features/notifications/presentation/views/notifications/notifications_sections.dart'
    show UpdateTile;
import 'package:material_ui/material_ui.dart';

class _LoadingStackUpdates extends StackUpdates {
  final _pending = Completer<UpdatesState>();

  @override
  Future<UpdatesState> build(String stackId) => _pending.future;
}

class _EmptyStackUpdates extends StackUpdates {
  @override
  Future<UpdatesState> build(String stackId) async => const UpdatesState(
    items: <UpdateListItem>[],
    nextPage: null,
  );
}

class _ErrorStackUpdates extends StackUpdates {
  @override
  Future<UpdatesState> build(String stackId) async {
    throw Exception('updates unavailable');
  }
}

class _StackUpdates extends StackUpdates {
  @override
  Future<UpdatesState> build(String stackId) async => UpdatesState(
    items: [
      _update('u1', 'PullStack', username: 'jan'),
      _update('u2', 'DeployStack', username: '000000000000000000000004'),
      _update('u3', 'StopStack', username: '68b0c2f4a1d3e5f60718293a'),
    ],
    nextPage: null,
  );
}

UpdateListItem _update(
  String id,
  String operation, {
  required String username,
}) => UpdateListItem.fromJson({
  'id': id,
  'operation': operation,
  'start_ts': 1700000000000,
  'success': true,
  'status': 'Complete',
  'username': username,
  'operator': '68b0c2f4a1d3e5f60718293a',
  'target': {'type': 'Stack', 'id': 'stack-1'},
});

void main() {
  Widget nestedTab(StackUpdates Function(String stackId) create) {
    return ProviderScope(
      overrides: [stackUpdatesProvider.overrideWith2(create)],
      child: MaterialApp(
        home: Scaffold(
          body: NestedScrollView(
            headerSliverBuilder: (context, innerBoxIsScrolled) => [
              SliverOverlapAbsorber(
                handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                  context,
                ),
                sliver: const SliverAppBar(
                  pinned: true,
                  title: Text('Stack'),
                ),
              ),
            ],
            body: const StackUpdatesTab(stackId: 'stack-1'),
          ),
        ),
      ),
    );
  }

  testWidgets('loading state has one bounded vertical viewport', (
    tester,
  ) async {
    await tester.pumpWidget(
      nestedTab((stackId) => _LoadingStackUpdates()),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty state has one bounded vertical viewport', (tester) async {
    await tester.pumpWidget(
      nestedTab((stackId) => _EmptyStackUpdates()),
    );
    await tester.pumpAndSettle();

    expect(find.text('No updates'), findsOneWidget);
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('error state has one bounded vertical viewport', (tester) async {
    await tester.pumpWidget(
      nestedTab((stackId) => _ErrorStackUpdates()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Failed to load updates'), findsOneWidget);
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rows say who ran an update', (tester) async {
    await tester.pumpWidget(nestedTab((stackId) => _StackUpdates()));
    await tester.pumpAndSettle();

    expect(find.text('jan'), findsOneWidget);
    expect(find.text('Auto Redeploy'), findsOneWidget);
    expect(find.textContaining('68b0c2'), findsNothing);
  });

  testWidgets('the title is centered when nobody is named', (tester) async {
    await tester.pumpWidget(nestedTab((stackId) => _StackUpdates()));
    await tester.pumpAndSettle();

    Finder row(String id) =>
        find.byWidgetPredicate((w) => w is UpdateTile && w.update.id == id);
    Finder pill(String id) =>
        find.descendant(of: row(id), matching: find.byType(StatePill));

    final title = tester.getCenter(find.text('Stop Stack'));
    expect(title.dy, closeTo(tester.getCenter(row('u3')).dy, 1));
    // Same badge column and row height as the rows with a name.
    expect(
      tester.getTopRight(pill('u3')).dx,
      closeTo(tester.getTopRight(pill('u1')).dx, 0.5),
    );
    expect(
      tester.getSize(row('u3')).height,
      closeTo(tester.getSize(row('u1')).height, 4),
    );
  });

  for (final scale in [1.3, 2.0]) {
    testWidgets('rows fit 320pt at text scale $scale', (tester) async {
      tester.view.physicalSize = const Size(320, 1600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(nestedTab((stackId) => _StackUpdates()));
      await tester.pumpAndSettle();
      expect(find.text('Stop Stack'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
