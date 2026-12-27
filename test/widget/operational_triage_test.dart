import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/builds/build_detail_view.dart';
import 'package:komodo_go/composition/builds/build_updates_provider.dart';
import 'package:komodo_go/composition/stacks/stack_updates_provider.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/notifications/data/models/update_detail.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/views/stack_detail/stack_action_bar.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:material_ui/material_ui.dart';

class _Builds extends Builds {
  @override
  Future<List<BuildListItem>> build() async => [
    const BuildListItem(
      id: 'b',
      name: 'Billing',
      info: BuildListItemInfo(state: BuildState.failed),
    ),
  ];
}

class _Detail extends BuildDetail {
  @override
  Future<KomodoBuild?> build(String buildIdOrName) async => const KomodoBuild(
    id: 'b',
    name: 'Billing',
    config: BuildConfig(),
    info: BuildInfo(),
  );
}

void main() {
  setUpAll(AppSyntaxHighlight.ensureInitialized);

  testWidgets('deploying stacks offer progress without starts', (tester) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StackActionBar(
            state: StackState.deploying,
            needsDeploy: true,
            onViewProgress: () => opened = true,
            onAction: (_) => fail('unexpected action'),
          ),
        ),
      ),
    );
    expect(stackMenuGroups(StackState.deploying, (_) {}), isEmpty);
    expect(find.text('Deploy'), findsNothing);
    expect(find.text('Redeploy'), findsNothing);
    expect(find.text('Cancel deploy'), findsNothing);
    await tester.tap(find.text('View progress'));
    expect(opened, isTrue);
  });

  test('progress prefers a unique active deploy of this stack', () {
    UpdateListItem deploy(String id, String status, {String target = 's'}) =>
        UpdateListItem.fromJson({
          'id': id,
          'status': status,
          'operation': 'DeployStack',
          'target': {'Stack': target},
        });
    final items = [
      deploy('old', 'Complete'),
      deploy('other', 'InProgress', target: 'other'),
      deploy('next', 'Queued'),
    ];
    expect(activeStackDeployId('s', items), 'next');
    items.add(deploy('current', 'InProgress'));
    expect(activeStackDeployId('s', items), 'current');
    items.add(deploy('ambiguous', 'InProgress'));
    expect(activeStackDeployId('s', items), isNull);
  });

  Future<List<String>> openBuild(
    WidgetTester tester, {
    bool newerSuccess = false,
  }) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final requested = <String>[];
    final run = <String, dynamic>{
      'id': 'failed',
      'start_ts': 100,
      'status': 'Complete',
      'success': false,
      'operation': 'RunBuild',
      'target': {'Build': 'b'},
    };
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          buildsProvider.overrideWith(_Builds.new),
          buildDetailProvider('b').overrideWith(_Detail.new),
          buildUpdatesProvider('b').overrideWith(
            (_) async => [
              UpdateListItem.fromJson({
                ...run,
                'id': 'other',
                'target': {'Build': 'other'},
                'start_ts': 500,
              }),
              UpdateListItem.fromJson(run),
              if (newerSuccess)
                UpdateListItem.fromJson({
                  ...run,
                  'id': 'new',
                  'start_ts': 300,
                  'success': true,
                }),
            ],
          ),
          buildUpdateDetailProvider.overrideWith((_, id) async {
            requested.add(id);
            return UpdateDetail.fromJson({
              ...run,
              'end_ts': 142,
              'logs': [
                {
                  'stage': 'Install',
                  'stderr': 'starting\nerror: package missing\ncleanup\n',
                  'success': false,
                },
                {'stage': 'Cleanup', 'success': true},
              ],
            });
          }),
        ],
        child: const MaterialApp(
          home: BuildDetailView(buildId: 'b', buildName: 'Billing'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return requested;
  }

  testWidgets(
    'failed build opens execution with error, stage and elapsed time',
    (tester) async {
      expect(await openBuild(tester), ['failed']);
      expect(find.text('Failed at Install · 42s'), findsOneWidget);
      expect(find.text('error: package missing').hitTestable(), findsOneWidget);
      expect(find.text('Run again'), findsOneWidget);
      expect(find.text('Build'), findsNothing);
      expect(find.text('Run build'), findsNothing);
      expect(find.text('Config'), findsOneWidget);
    },
  );

  testWidgets('conflicting history stays scoped without guessing a failure', (
    tester,
  ) async {
    expect(await openBuild(tester, newerSuccess: true), isEmpty);
    expect(find.textContaining('Could not identify'), findsOneWidget);
    expect(find.text('RunBuild'), findsNWidgets(2));
  });
}
