import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/home/home_attention_provider.dart';
import 'package:komodo_go/composition/home/widgets/home_attention_card.dart';
import 'package:komodo_go/composition/resources/resource_status_tile.dart';
import 'package:komodo_go/core/theme/app_theme.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/filters/template_filter.dart';
import 'package:komodo_go/core/widgets/surfaces/summary_tile.dart';
import 'package:komodo_go/features/notifications/presentation/providers/alerts_provider.dart';
import 'package:komodo_go/features/notifications/presentation/providers/notification_filters_provider.dart';
import 'package:komodo_go/features/notifications/presentation/providers/updates_provider.dart';
import 'package:komodo_go/features/notifications/presentation/views/notifications_view.dart';
import 'package:komodo_go/features/schedules/data/models/schedule.dart';
import 'package:komodo_go/features/schedules/presentation/providers/schedules_provider.dart';
import 'package:komodo_go/features/schedules/presentation/views/schedules_view.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_filters_provider.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/stacks/presentation/views/stack_detail/stack_service_card.dart';
import 'package:komodo_go/shared/docker/container_health.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/providers/resource_filters_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_view_prefs_provider.dart';
import 'package:komodo_go/shared/resources/providers/resources_target_provider.dart';
import 'package:material_ui/material_ui.dart';

class _FakeStacks extends Stacks {
  _FakeStacks(this._items);
  final List<StackListItem> _items;

  @override
  Future<List<StackListItem>> build() async => _items;
}

class _FakeSchedules extends Schedules {
  _FakeSchedules(this._items);
  final List<ScheduleItem> _items;

  @override
  Future<List<ScheduleItem>> build() async => _items;
}

class _FakeAlerts extends Alerts {
  @override
  Future<AlertsState> build() async =>
      const AlertsState(items: [], nextPage: null);
}

class _FakeFilteredAlerts extends FilteredAlerts {
  @override
  Future<AlertsState> build(AlertFilters filters) async =>
      const AlertsState(items: [], nextPage: null);
}

class _FakeUpdates extends Updates {
  @override
  Future<UpdatesState> build() async =>
      const UpdatesState(items: [], nextPage: null);
}

StackListItem _stack(String id, StackState state, {bool update = false}) =>
    StackListItem(
      id: id,
      name: id,
      info: StackListItemInfo(
        state: state,
        services: [
          StackServiceWithUpdate(service: 'web', updateAvailable: update),
        ],
      ),
    );

Widget _app(Widget child) => MaterialApp(
  theme: AppTheme.lightTheme,
  home: Scaffold(body: child),
);

class _FailingAlerts extends Alerts {
  @override
  Future<AlertsState> build() async => throw Exception('offline');
}

void main() {
  test('usageTone needs both thresholds to replace the defaults', () {
    expect(usageTone(92), PillTone.alert);
    expect(usageTone(80), PillTone.warning);
    expect(usageTone(92, warning: 95, critical: 98), PillTone.success);
    expect(usageTone(96, warning: 95, critical: 98), PillTone.warning);
    expect(usageTone(92, warning: 0, critical: 0), PillTone.alert);
    expect(usageTone(92, warning: 95), PillTone.alert);
  });

  testWidgets('service row shows a starting health check and Docker status', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const StackServiceCard(
          service: StackService(
            service: 'web',
            container: StackContainerListItem(
              name: 'web-1',
              state: 'running',
              status: 'Up 5 seconds (health: starting)',
              health: ContainerHealth.starting,
            ),
          ),
        ),
      ),
    );
    final pill = tester.widget<StatePill>(find.byType(StatePill));
    expect(pill.label, 'Starting');
    expect(pill.tone, PillTone.warning);
    expect(find.text('Up 5 seconds (health: starting)'), findsOneWidget);
  });

  testWidgets('schedule errors are shown in full', (tester) async {
    final error = 'Failed to parse schedule: ${'unexpected token ' * 12}';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          schedulesProvider.overrideWith(
            () => _FakeSchedules([
              ScheduleItem(
                targetType: ScheduleTargetType.action,
                targetId: 'a',
                name: 'Broken',
                schedule: 'x',
                enabled: true,
                scheduleError: error,
              ),
            ]),
          ),
        ],
        child: const MaterialApp(home: SchedulesView()),
      ),
    );
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(find.text(error));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNull);
  });

  testWidgets('facts are at least 44pt high', (tester) async {
    await tester.pumpWidget(
      _app(
        DetailResourceHeader(
          facts: [
            DetailFact(
              icon: AppIcons.server,
              label: 'Server',
              value: 'nas',
              onTap: () {},
            ),
          ],
        ),
      ),
    );
    final link = find.ancestor(
      of: find.text('nas'),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(link).height, greaterThanOrEqualTo(44));
  });

  testWidgets('quiet dashboard does not claim everything is clear', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeAttentionProvider.overrideWithValue(
            const AsyncData(HomeAttentionSnapshot([])),
          ),
        ],
        child: _app(const HomeAttentionCard()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No open alerts or failures'), findsOneWidget);
    expect(find.text('All clear'), findsNothing);
  });

  testWidgets('failed alerts do not look like no alerts', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [alertsProvider.overrideWith(_FailingAlerts.new)],
        child: _app(const HomeAttentionCard()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not check alerts and updates'), findsOneWidget);
    expect(find.text('No open alerts or failures'), findsNothing);
  });

  group('resource tiles', () {
    test('count updates within their state', () {
      final counts = countResourceStates(
        [('a', true), ('b', false)],
        (_) => ('Running', PillTone.success),
        hasUpdate: (item) => item.$2,
      );
      expect(counts, const [
        ResourceStatusCount('Running', PillTone.success, 2, updates: 1),
      ]);
    });

    Future<void> pumpTile(
      WidgetTester tester,
      List<StackListItem> stacks,
      void Function([String?]) onOpen,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [stacksProvider.overrideWith(() => _FakeStacks(stacks))],
          child: _app(
            Center(
              child: Builder(
                builder: (context) => SizedBox(
                  width: 170,
                  height: SummaryTile.heightOf(context),
                  child: ResourceStatusTile(
                    type: ResourceType.stacks,
                    onOpen: onOpen,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('mark running stacks with an update', (tester) async {
      await pumpTile(tester, [
        _stack('a', StackState.running, update: true),
        _stack('b', StackState.running),
      ], ([_]) {});
      expect(find.byIcon(AppIcons.updateAvailable), findsOneWidget);
      expect(find.text('Running'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('1 update available')), findsWidgets);
    });

    testWidgets('"+N more" has a 44pt target and opens the states', (
      tester,
    ) async {
      final opened = <String?>[];
      await pumpTile(tester, [
        _stack('a', StackState.running),
        _stack('b', StackState.stopped),
        _stack('c', StackState.deploying),
        _stack('d', StackState.down),
      ], ([state]) => opened.add(state));
      final menu = find.byType(PopupMenuButton<String>);
      expect(tester.getSize(menu).height, 44);

      // The bottom edge is padding of the tile, not the text itself.
      await tester.tapAt(tester.getRect(menu).bottomCenter.translate(0, -2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 Down'));
      await tester.pumpAndSettle();
      expect(opened, ['Down']);

      await tester.tap(find.text('Stacks'));
      expect(opened, ['Down', null]);
    });
  });

  testWidgets('opening a tile clears search, tags, templates and updates', (
    tester,
  ) async {
    const kind = ResourceKind.stacks;
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (context, widgetRef, _) {
            // Like a list that stays mounted in the Resources tab.
            ref = widgetRef
              ..watch(resourceSearchQueryProvider(kind))
              ..watch(resourceTagFilterProvider(kind))
              ..watch(resourceTemplateFilterStateProvider(kind))
              ..watch(resourceStateFilterProvider(kind.name))
              ..watch(stacksPendingUpdateFilterProvider);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    ref
      ..read(resourceSearchQueryProvider(kind).notifier).query = 'web'
      ..read(resourceTagFilterProvider(kind).notifier).toggle('prod')
      ..read(resourceTemplateFilterStateProvider(kind).notifier).value =
          TemplateFilter.only
      ..read(stacksPendingUpdateFilterProvider.notifier).enabled = true;

    setResourceListFilter(ref, ResourceType.stacks, 'Running');

    expect(ref.read(resourceSearchQueryProvider(kind)), '');
    expect(ref.read(resourceTagFilterProvider(kind)), isEmpty);
    expect(
      ref.read(resourceTemplateFilterStateProvider(kind)),
      TemplateFilter.exclude,
    );
    expect(ref.read(stacksPendingUpdateFilterProvider), isFalse);
    expect(ref.read(resourceStateFilterProvider(kind.name)), {'Running'});
    await tester.pump();
  });

  testWidgets('active alert filters can be folded away and are counted', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          alertsProvider.overrideWith(_FakeAlerts.new),
          filteredAlertsProvider.overrideWith2((_) => _FakeFilteredAlerts()),
          updatesProvider.overrideWith(_FakeUpdates.new),
        ],
        child: const MaterialApp(home: NotificationsView()),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('notifications_filter_button'));
    final chip = find.byKey(const ValueKey('alerts_filter_critical'));
    final badge = find.descendant(of: button, matching: find.text('1'));

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(chip.hitTestable(), findsOneWidget);
    expect(badge, findsNothing);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(chip.hitTestable(), findsNothing);
    expect(badge, findsOneWidget);
  });
}
