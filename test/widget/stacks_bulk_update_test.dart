import 'dart:async';

import 'package:flutter_test/flutter_test.dart' hide Tags;
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/stacks/stacks_list_view.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/resource_list_read.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/data/repositories/stack_repository.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/tags/data/models/tag.dart';
import 'package:komodo_go/features/tags/presentation/providers/tags_provider.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/providers/resource_filters_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements KomodoApiClient;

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

class _FakeStackRepository extends StackRepository {
  _FakeStackRepository({
    this.liveStacks,
    this.onDeploy,
  }) : super(_MockApiClient());

  List<StackListItem>? liveStacks;
  Future<Either<Failure, UpdateOutcome>> Function(String stackId)? onDeploy;
  final List<String> deployedIds = <String>[];

  @override
  Future<Either<Failure, List<StackListItem>>> listStacks([
    ResourceListOptions options = const ResourceListOptions(),
  ]) async {
    return Right(liveStacks ?? const <StackListItem>[]);
  }

  @override
  Future<Either<Failure, UpdateOutcome>> deployStackAndWait(
    String stackIdOrName, {
    Duration timeout = const Duration(minutes: 3),
    Duration pollInterval = const Duration(seconds: 1),
  }) async {
    deployedIds.add(stackIdOrName);
    if (onDeploy != null) {
      return onDeploy!(stackIdOrName);
    }
    return const Right(UpdateOutcome.completed);
  }
}

StackListItem _stack({
  required String id,
  required String name,
  String state = 'running',
  String serverId = 'srv-1',
  int updateCount = 0,
  List<String> tags = const [],
}) {
  return StackListItem.fromJson(<String, dynamic>{
    'id': id,
    'name': name,
    'tags': tags,
    'info': <String, dynamic>{
      'server_id': serverId,
      'state': state,
      'services': <Map<String, dynamic>>[
        for (var i = 0; i < (updateCount == 0 ? 1 : updateCount); i++)
          <String, dynamic>{
            'service': 'svc-$i',
            'image': 'nginx:latest',
            'update_available': i < updateCount,
          },
      ],
    },
  });
}

Finder _sheetSummary(String text) => find.descendant(
  of: find.byKey(const ValueKey('bulk_redeploy_summary')),
  matching: find.text(text),
  matchRoot: true,
);

void main() {
  final servers = [
    Server.fromJson(<String, dynamic>{'id': 'srv-1', 'name': 'Server One'}),
  ];

  Widget buildApp({
    required List<StackListItem> stacks,
    StackRepository? repository,
  }) {
    return ProviderScope(
      overrides: [
        stacksProvider.overrideWith(() => _TestStacks(stacks)),
        serversProvider.overrideWith(() => _TestServers(servers)),
        tagsProvider.overrideWith(_TestTags.new),
        if (repository != null)
          stackRepositoryProvider.overrideWithValue(repository),
      ],
      child: const MaterialApp(home: StacksListView()),
    );
  }

  testWidgets('defers image prompts and menu while the only update deploys', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildApp(
        stacks: [
          _stack(id: 's1', name: 'Staging', state: 'deploying', updateCount: 1),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stack_card_s1')), findsOneWidget);
    expect(find.byKey(const ValueKey('stack_card_menu_s1')), findsNothing);
    expect(find.byKey(const ValueKey('stacks_updates_banner')), findsNothing);
  });

  testWidgets('hides updates banner when no stacks have available updates', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildApp(
        stacks: [_stack(id: 's1', name: 'Up To Date')],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('stacks_updates_banner')), findsNothing);
    expect(find.text('Up To Date'), findsOneWidget);
  });

  testWidgets(
    'Update available filter shows count and filters to stacks with updates',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final stacks = [
        _stack(id: 's1', name: 'Alpha', updateCount: 2),
        _stack(id: 's2', name: 'Beta', updateCount: 1),
        _stack(id: 's3', name: 'Gamma'),
      ];

      await tester.pumpWidget(buildApp(stacks: stacks));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('stacks_updates_banner')),
        findsOneWidget,
      );
      expect(find.text('2 stacks with updates available'), findsOneWidget);
      expect(find.byKey(const ValueKey('stack_card_s3')), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('stacks_update_available_chip')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('stack_card_s1')), findsOneWidget);
      expect(find.byKey(const ValueKey('stack_card_s2')), findsOneWidget);
      expect(find.byKey(const ValueKey('stack_card_s3')), findsNothing);

      // Tapping again clears the filter.
      await tester.tap(
        find.byKey(const ValueKey('stacks_update_available_chip')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stack_card_s3')), findsOneWidget);
    },
  );

  testWidgets(
    'Select all with updates selects only eligible updatable stacks, '
    'allows individual adjustments, confirms, and reports per-stack results',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final stacks = [
        _stack(id: 's1', name: 'Alpha', updateCount: 2),
        _stack(id: 's2', name: 'Beta', updateCount: 1),
        _stack(id: 's3', name: 'Gamma'),
        _stack(id: 's4', name: 'Delta', state: 'deploying', updateCount: 1),
      ];

      var betaAttempts = 0;
      final repository = _FakeStackRepository(
        liveStacks: stacks,
        onDeploy: (id) async {
          if (id == 's2') {
            betaAttempts++;
            if (betaAttempts == 1) {
              return const Left(
                Failure.server(message: 'Registry unavailable'),
              );
            }
          }
          return const Right(UpdateOutcome.completed);
        },
      );

      await tester.pumpWidget(buildApp(stacks: stacks, repository: repository));
      await tester.pumpAndSettle();

      expect(find.text('3 stacks with updates available'), findsOneWidget);
      expect(find.text('1 already deploying'), findsOneWidget);

      // Select all with updates should select s1 & s2 only (not s3 or s4).
      await tester.tap(
        find.byKey(const ValueKey('stacks_select_all_with_updates')),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 selected'), findsOneWidget);
      expect(find.text('Redeploy selected (2)'), findsOneWidget);

      // Attempting to tap the already-deploying stack does not select it.
      await tester.ensureVisible(find.byKey(const ValueKey('stack_card_s4')));
      await tester.tap(find.byKey(const ValueKey('stack_card_s4')));
      await tester.pump();
      expect(find.text('2 selected'), findsOneWidget);
      expect(find.text('Delta is already deploying.'), findsOneWidget);

      // Deselect Alpha, then re-select it to verify individual toggling.
      await tester.ensureVisible(find.byKey(const ValueKey('stack_card_s1')));
      await tester.tap(find.byKey(const ValueKey('stack_card_s1')));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('stack_card_s1')));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);

      // Open confirmation dialog.
      await tester.tap(find.byKey(const ValueKey('stacks_redeploy_selected')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('stack_bulk_redeploy_confirm_dialog')),
        findsOneWidget,
      );
      expect(find.text('Redeploy 2 stacks?'), findsOneWidget);
      expect(find.text('Redeploy 2'), findsOneWidget);

      // Confirm bulk redeploy.
      await tester.tap(find.byKey(const ValueKey('confirm_bulk_redeploy')));
      await tester.pumpAndSettle();

      // Only s1 and s2 were redeployed; s3 and s4 were untouched.
      expect(repository.deployedIds, ['s1', 's2']);
      expect(_sheetSummary('1 succeeded · 1 failed'), findsOneWidget);
      expect(find.text('Server One · Redeploy succeeded'), findsOneWidget);
      expect(find.text('Server One · Registry unavailable'), findsOneWidget);
      expect(find.text('Retry failed (1)'), findsOneWidget);

      // Retrying failed only retries s2.
      await tester.tap(
        find.byKey(const ValueKey('bulk_redeploy_retry_failed')),
      );
      await tester.pumpAndSettle();

      expect(repository.deployedIds, ['s1', 's2', 's2']);
      expect(_sheetSummary('2 succeeded'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('bulk_redeploy_done')));
      await tester.pumpAndSettle();

      // Exited selection mode cleanly.
      expect(
        find.byKey(const ValueKey('stacks_selection_bottom_bar')),
        findsNothing,
      );
      // Let the AppSnackBar 4s dismiss timer settle.
      await tester.pump(const Duration(seconds: 5));
    },
  );

  testWidgets(
    'skips stack that transitioned to deploying before execution starts',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final initialStacks = [
        _stack(id: 's1', name: 'Alpha', updateCount: 1),
        _stack(id: 's2', name: 'Beta', updateCount: 1),
      ];
      final liveStacks = [
        _stack(id: 's1', name: 'Alpha', updateCount: 1),
        _stack(id: 's2', name: 'Beta', state: 'deploying', updateCount: 1),
      ];
      final repository = _FakeStackRepository(liveStacks: liveStacks);

      await tester.pumpWidget(
        buildApp(stacks: initialStacks, repository: repository),
      );
      await tester.pumpAndSettle();

      // Enter via page-level overflow menu as well.
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      expect(find.text('Select all with updates (2)'), findsOneWidget);
      await tester.tap(find.text('Select all with updates (2)'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('stacks_redeploy_selected')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm_bulk_redeploy')));
      await tester.pumpAndSettle();

      // s2 was skipped because live state was deploying; only s1 was deployed.
      expect(repository.deployedIds, ['s1']);
      expect(_sheetSummary('1 succeeded · 1 skipped'), findsOneWidget);
      expect(
        find.text('Server One · Skipped · Already deploying'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'reports deploys still running after the wait as started, not succeeded',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final stacks = [
        _stack(id: 's1', name: 'Alpha', updateCount: 1),
        _stack(id: 's2', name: 'Beta', updateCount: 1),
      ];
      final repository = _FakeStackRepository(
        liveStacks: stacks,
        onDeploy: (id) async => Right(
          id == 's2' ? UpdateOutcome.started : UpdateOutcome.completed,
        ),
      );

      await tester.pumpWidget(buildApp(stacks: stacks, repository: repository));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('stacks_select_all_with_updates')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stacks_redeploy_selected')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm_bulk_redeploy')));
      await tester.pumpAndSettle();

      expect(repository.deployedIds, ['s1', 's2']);
      expect(_sheetSummary('1 succeeded · 1 still running'), findsOneWidget);
      expect(
        find.text('Server One · Deploy started · still running'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('bulk_redeploy_retry_failed')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'progress sheet can be hidden while the redeploy keeps running and '
    'reopened from the list banner',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final stacks = [
        _stack(id: 's1', name: 'Alpha', updateCount: 1),
        _stack(id: 's2', name: 'Beta', updateCount: 1),
      ];
      final gates = {
        's1': Completer<Either<Failure, UpdateOutcome>>(),
        's2': Completer<Either<Failure, UpdateOutcome>>(),
      };
      final repository = _FakeStackRepository(
        liveStacks: stacks,
        onDeploy: (id) => gates[id]!.future,
      );

      await tester.pumpWidget(buildApp(stacks: stacks, repository: repository));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('stacks_select_all_with_updates')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stacks_redeploy_selected')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm_bulk_redeploy')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(
        _sheetSummary('0 of 2 completed · Deploying Alpha…'),
        findsOneWidget,
      );
      expect(repository.deployedIds, ['s1']);

      // Hide the sheet while s1 is still deploying.
      await tester.tap(find.byKey(const ValueKey('bulk_redeploy_hide')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byKey(const ValueKey('bulk_redeploy_summary')), findsNothing);
      final banner = find.byKey(const ValueKey('stacks_bulk_redeploy_banner'));
      expect(banner, findsOneWidget);
      expect(
        find.descendant(of: banner, matching: find.text('Redeploying stacks')),
        findsOneWidget,
      );

      // The run continues in the background.
      gates['s1']!.complete(const Right(UpdateOutcome.completed));
      await tester.pump();
      await tester.pump();
      expect(repository.deployedIds, ['s1', 's2']);
      gates['s2']!.complete(const Right(UpdateOutcome.completed));
      await tester.pump();
      await tester.pump();

      expect(
        find.descendant(
          of: banner,
          matching: find.text('Bulk redeploy complete'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: banner, matching: find.text('2 succeeded')),
        findsOneWidget,
      );

      // Tapping the banner reopens the sheet with the results.
      await tester.tap(banner);
      await tester.pumpAndSettle();
      expect(_sheetSummary('2 succeeded'), findsOneWidget);

      // Done clears the finished run and its banner.
      await tester.tap(find.byKey(const ValueKey('bulk_redeploy_done')));
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
    },
  );

  testWidgets(
    'supports filtering by tag and search and adding all matching stacks '
    'across multiple filter passes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final stacks = [
        _stack(id: 's1', name: 'web-frontend', tags: ['prod']),
        _stack(id: 's2', name: 'web-docs', tags: ['prod']),
        _stack(id: 's3', name: 'api-worker', tags: ['staging']),
        _stack(
          id: 's4',
          name: 'api-busy',
          state: 'deploying',
          tags: ['staging'],
        ),
        _stack(id: 's5', name: 'db-primary', tags: ['prod']),
      ];
      final repository = _FakeStackRepository(liveStacks: stacks);

      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            stacksProvider.overrideWith(() => _TestStacks(stacks)),
            serversProvider.overrideWith(() => _TestServers(servers)),
            tagsProvider.overrideWith(_TestTags.new),
            stackRepositoryProvider.overrideWithValue(repository),
          ],
          child: Builder(
            builder: (context) {
              container = ProviderScope.containerOf(context);
              return const MaterialApp(home: StacksListView());
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Apply tag=prod + search="web" -> matches s1 and s2 only.
      container
          .read(resourceTagFilterProvider(ResourceKind.stacks).notifier)
          .selected = {
        'prod',
      };
      container
              .read(resourceSearchQueryProvider(ResourceKind.stacks).notifier)
              .query =
          'web';
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('stack_card_s1')), findsOneWidget);
      expect(find.byKey(const ValueKey('stack_card_s2')), findsOneWidget);
      expect(find.byKey(const ValueKey('stack_card_s5')), findsNothing);

      // Select all matching stacks directly from the overflow menu.
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      expect(find.text('Select matching (2)'), findsOneWidget);
      await tester.tap(find.text('Select matching (2)'));
      await tester.pumpAndSettle();

      expect(find.text('2 selected'), findsOneWidget);
      expect(find.text('All matching selected'), findsOneWidget);

      // Switch filter to tag=staging + search="api" -> matches s3 (eligible)
      // and s4 (deploying, excluded). Previous 2 selections stay preserved.
      container
          .read(resourceTagFilterProvider(ResourceKind.stacks).notifier)
          .selected = {
        'staging',
      };
      container
              .read(resourceSearchQueryProvider(ResourceKind.stacks).notifier)
              .query =
          'api';
      await tester.pumpAndSettle();

      expect(find.text('2 selected'), findsOneWidget);
      expect(
        find.text('2 stacks selected · 2 hidden by filter'),
        findsOneWidget,
      );
      expect(find.text('Add 1 matching'), findsOneWidget);

      // Add matching eligible stack (s3) to existing selection.
      await tester.tap(find.byKey(const ValueKey('stacks_add_matching')));
      await tester.pumpAndSettle();

      expect(find.text('3 selected'), findsOneWidget);
      expect(find.text('Redeploy selected (3)'), findsOneWidget);

      // Confirm and redeploy -> only s1, s2, s3 are deployed; s4 & s5 untouched.
      await tester.tap(find.byKey(const ValueKey('stacks_redeploy_selected')));
      await tester.pumpAndSettle();
      expect(find.text('Redeploy 3 stacks?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('confirm_bulk_redeploy')));
      await tester.pumpAndSettle();

      expect(repository.deployedIds, unorderedEquals(['s1', 's2', 's3']));
    },
  );
}
