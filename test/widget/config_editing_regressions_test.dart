import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' hide Tags;
import 'package:fpdart/fpdart.dart' hide State;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/builds/build_detail_sections.dart';
import 'package:komodo_go/composition/builds/build_dockerfile_editor_sheet.dart';
import 'package:komodo_go/composition/syncs/advanced_sync_section.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_dirty_snack_bar_mixin.dart';
import 'package:komodo_go/features/actions/data/models/action.dart';
import 'package:komodo_go/features/actions/data/repositories/action_repository.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/actions/presentation/views/action_detail_view.dart';
import 'package:komodo_go/features/alerters/presentation/views/alerter_detail/alert_types_picker_sheet.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';
import 'package:komodo_go/features/syncs/data/repositories/sync_repository.dart';
import 'package:komodo_go/features/syncs/presentation/providers/syncs_provider.dart';
import 'package:komodo_go/features/syncs/presentation/views/syncs_list_view.dart';
import 'package:komodo_go/features/tags/data/models/tag.dart';
import 'package:komodo_go/features/tags/presentation/providers/tags_provider.dart';
import 'package:komodo_go/features/variables/data/models/variable.dart';
import 'package:komodo_go/features/variables/data/repositories/variable_repository.dart';
import 'package:komodo_go/features/variables/presentation/providers/variables_provider.dart';
import 'package:komodo_go/features/variables/presentation/views/variables_view.dart';
import 'package:komodo_go/shared/resources/linked_repo_label.dart';
import 'package:komodo_go/shared/widgets/active_state_poller.dart';
import 'package:komodo_go/shared/widgets/maintenance_windows_editor.dart';
import 'package:material_ui/material_ui.dart' hide Actions;
import 'package:mocktail/mocktail.dart';

class _MockSyncRepository extends Mock implements SyncRepository;

class _MockActionRepository extends Mock implements ActionRepository;

class _MockVariableRepository extends Mock implements VariableRepository;

class _StubSyncs extends Syncs {
  @override
  Future<List<ResourceSyncListItem>> build() async => const [
    ResourceSyncListItem(
      id: 's1',
      name: 'ops',
      info: ResourceSyncListItemInfo(),
    ),
  ];
}

class _StubTags extends Tags {
  @override
  Future<List<KomodoTag>> build() async => const [];
}

class _StubVariables extends Variables {
  _StubVariables(this.items);
  final List<KomodoVariable> items;

  @override
  Future<List<KomodoVariable>> build() async => items;
}

class _StubActions extends Actions {
  _StubActions(this.actionState);
  final ActionState actionState;

  @override
  Future<List<ActionListItem>> build() async => [
    ActionListItem(
      id: 'a1',
      name: 'job',
      info: ActionListItemInfo(state: actionState),
    ),
  ];
}

class _DirtyHost extends StatefulWidget {
  const _DirtyHost();

  @override
  State<_DirtyHost> createState() => _DirtyHostState();
}

class _DirtyHostState extends State<_DirtyHost>
    with DetailDirtySnackBarMixin<_DirtyHost> {
  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextButton(
        onPressed: () => showDirtySnackBar(onDiscard: () {}, onSave: () {}),
        child: const Text('Edit'),
      ),
      TextButton(
        onPressed: () => AppSnackBar.show(context, 'Pull started'),
        child: const Text('Pull'),
      ),
      TextButton(onPressed: hideDirtySnackBar, child: const Text('Saved')),
    ],
  );
}

void main() {
  setUpAll(AppSyntaxHighlight.ensureInitialized);

  final bar = find.byKey(const ValueKey('detail_unsaved_changes_bar'));

  Widget app(Widget child, {List<dynamic> overrides = const []}) =>
      ProviderScope(
        overrides: overrides.cast(),
        child: MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      );

  Future<void> letMessagePass(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  group('unsaved changes bar', () {
    testWidgets('returns after messages have replaced it', (tester) async {
      await tester.pumpWidget(app(const _DirtyHost()));
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(bar, findsOneWidget);

      await tester.tap(find.text('Pull'));
      await tester.pumpAndSettle();
      expect(find.text('Pull started'), findsOneWidget);
      expect(bar, findsNothing);

      // A second message while waiting must still show and go away.
      await tester.tap(find.text('Pull'));
      await tester.pumpAndSettle();
      expect(find.text('Pull started'), findsOneWidget);

      await letMessagePass(tester);
      expect(find.text('Pull started'), findsNothing);
      expect(bar, findsOneWidget);
    });

    testWidgets('stays away when saved while a message shows', (tester) async {
      await tester.pumpWidget(app(const _DirtyHost()));
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pull'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saved'));
      await letMessagePass(tester);
      expect(bar, findsNothing);
    });
  });

  group('build config', () {
    const repos = [
      RepoListItem(
        id: 'r1',
        name: 'api-repo',
        info: RepoListItemInfo(repo: 'acme/api', branch: 'main'),
      ),
    ];

    testWidgets('extra args keep their commas', (tester) async {
      final key = GlobalKey<BuildConfigEditorContentState>();
      await tester.pumpWidget(
        app(
          BuildConfigEditorContent(
            key: key,
            initialConfig: const BuildConfig(
              extraArgs: ['--platform=linux/amd64,linux/arm64'],
            ),
          ),
        ),
      );
      expect(key.currentState!.buildPartialConfigParams(), isEmpty);
    });

    testWidgets('pickers offer None and Custom, and follow a reset', (
      tester,
    ) async {
      final key = GlobalKey<BuildConfigEditorContentState>();
      const config = BuildConfig(
        linkedRepo: 'r1',
        repo: 'acme/api',
        branch: 'main',
      );
      await tester.pumpWidget(
        app(
          BuildConfigEditorContent(
            key: key,
            initialConfig: config,
            repos: repos,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('api-repo'));
      await tester.tap(find.text('api-repo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('None').last);
      await tester.pumpAndSettle();
      expect(
        key.currentState!.buildPartialConfigParams(),
        <String, dynamic>{'linked_repo': ''},
      );

      await tester.ensureVisible(find.text('main'));
      await tester.tap(find.text('main'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Custom…'));
      await tester.pumpAndSettle();
      final branch = find.widgetWithText(TextField, 'Branch');
      // Passing through a listed value must not swap the field away.
      await tester.enterText(branch, 'main');
      await tester.pump();
      await tester.enterText(branch, 'maintenance');
      await tester.pump();
      expect(
        key.currentState!.buildPartialConfigParams()['branch'],
        'maintenance',
      );

      key.currentState!.resetTo(config);
      await tester.pumpAndSettle();
      expect(find.text('api-repo'), findsOneWidget);
      expect(find.text('main'), findsOneWidget);
    });

    testWidgets('code fields turn off smart punctuation', (tester) async {
      await tester.pumpWidget(
        app(const BuildConfigEditorContent(initialConfig: BuildConfig())),
      );
      final field = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Extra args (one per line)'),
      );
      expect(field.smartQuotesType, SmartQuotesType.disabled);
      expect(field.smartDashesType, SmartDashesType.disabled);
      expect(field.autocorrect, isFalse);
    });

    testWidgets('a failed Dockerfile save keeps the editor open', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => BuildDockerfileEditorSheet.show(
                context,
                initialContents: 'FROM a',
                isRemoteFile: true,
                onSubmit: (_) async => 'push rejected',
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Save');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('build_dockerfile_editor_field')),
        'FROM b',
      );
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('push rejected'), findsOneWidget);
      expect(find.text('FROM b'), findsOneWidget);
    });
  });

  group('syncs', () {
    testWidgets('Run sync in the list asks first', (tester) async {
      final repository = _MockSyncRepository();
      when(
        () => repository.runSync('s1'),
      ).thenAnswer((_) async => const Right(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            syncRepositoryProvider.overrideWithValue(repository),
            syncsProvider.overrideWith(_StubSyncs.new),
            tagsProvider.overrideWith(_StubTags.new),
          ],
          child: const MaterialApp(home: SyncsListView()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sync_card_menu_s1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Run sync'));
      await tester.pumpAndSettle();
      expect(find.text('Execute ops?'), findsOneWidget);
      verifyNever(() => repository.runSync(any()));

      await tester.tap(find.text('Execute'));
      await tester.pump();
      verify(() => repository.runSync('s1')).called(1);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });

    KomodoResourceSync sync(String contents) => KomodoResourceSync(
      id: 's1',
      name: 'ops',
      config: const ResourceSyncConfig(),
      info: ResourceSyncInfo(
        remoteContents: [
          SyncFileContents(
            resourcePath: 'resources',
            path: 'a.toml',
            contents: contents,
          ),
        ],
      ),
    );

    testWidgets('file editor opens refreshed contents and keeps failed edits', (
      tester,
    ) async {
      final repository = _MockSyncRepository();
      when(
        () => repository.writeFileContents(
          syncIdOrName: any(named: 'syncIdOrName'),
          resourcePath: any(named: 'resourcePath'),
          filePath: any(named: 'filePath'),
          contents: any(named: 'contents'),
        ),
      ).thenAnswer(
        (_) async => const Left(Failure.server(message: 'push rejected')),
      );
      Widget section(String contents) => app(
        // The detail screen keeps the actions provider, and its error, alive.
        Consumer(
          builder: (context, ref, _) {
            ref.watch(syncActionsProvider);
            return AdvancedSyncSection(
              syncResource: sync(contents),
              onUpdated: (_) {},
            );
          },
        ),
        overrides: [syncRepositoryProvider.overrideWithValue(repository)],
      );
      await tester.pumpWidget(section('old'));
      await tester.pumpWidget(section('new'));
      await tester.tap(find.byKey(const ValueKey('edit_sync_file')));
      await tester.pumpAndSettle();
      expect(find.text('new'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('sync_file_contents')),
        'mine',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save_sync_file')));
      await tester.pumpAndSettle();
      expect(find.textContaining('push rejected'), findsOneWidget);
      expect(find.text('mine'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
    });
  });

  group('variables', () {
    Future<_MockVariableRepository> openEditor(
      WidgetTester tester,
      String value,
    ) async {
      final repository = _MockVariableRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            variableRepositoryProvider.overrideWithValue(repository),
            variablesProvider.overrideWith(
              () => _StubVariables([
                KomodoVariable.fromJson(<String, dynamic>{
                  'name': 'KEY',
                  'description': '',
                  'value': value,
                  'is_secret': true,
                }),
              ]),
            ),
          ],
          child: const MaterialApp(home: VariablesView()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate((widget) => widget is PopupMenuButton).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit').last);
      await tester.pumpAndSettle();
      return repository;
    }

    EditableText value(WidgetTester tester) => tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const ValueKey('variable_value_field')),
        matching: find.byType(EditableText),
      ),
    );

    testWidgets('a hidden multi-line secret is read-only until shown', (
      tester,
    ) async {
      await openEditor(tester, 'line 1\nline 2');
      expect(value(tester).readOnly, isTrue);

      await tester.tap(find.byTooltip('Show').last);
      await tester.pumpAndSettle();
      expect(value(tester).readOnly, isFalse);
      expect(value(tester).controller.text, 'line 1\nline 2');
    });

    testWidgets('a failed save keeps the input and says why', (tester) async {
      final repository = await openEditor(tester, 'one');
      when(
        () => repository.updateVariableValue(name: 'KEY', value: 'two'),
      ).thenAnswer((_) async => const Left(Failure.server(message: 'denied')));

      await tester.enterText(
        find.byKey(const ValueKey('variable_value_field')),
        'two',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.textContaining('denied'), findsOneWidget);
      expect(value(tester).controller.text, 'two');
    });
  });

  testWidgets('maintenance window keeps the Core timezone and checks numbers', (
    tester,
  ) async {
    MaintenanceWindowDraft? result;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await MaintenanceWindowEditorSheet.show(
                  context,
                  initial: const MaintenanceWindowDraft(name: 'night'),
                ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Core timezone'), findsOneWidget);

    final save = find.byType(FilledButton);
    await tester.enterText(find.widgetWithText(TextField, 'Hour'), '24');
    await tester.pump();
    expect(find.text('0 to 23'), findsOneWidget);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.enterText(find.widgetWithText(TextField, 'Hour'), '3');
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(result?.hour, 3);
    expect(result?.timezone, isEmpty);
  });

  testWidgets('a new maintenance window starts in the device timezone', (
    tester,
  ) async {
    const channel = MethodChannel('app.komodo_go/device_timezone');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, (_) async => 'Europe/Berlin');
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    List<MaintenanceWindowDraft>? result;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showMaintenanceWindowsEditor(
              context,
              initial: const <MaintenanceWindowDraft>[],
              toDraft: (w) => w,
              fromDraft: (w) => w,
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add maintenance window'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'night');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(result?.single.timezone, 'Europe/Berlin');
  });

  group('ActiveStatePoller', () {
    testWidgets('polls only while active and visible', (tester) async {
      var polls = 0;
      var settled = 0;
      Widget host({required bool active, bool visible = true}) => ProviderScope(
        child: MaterialApp(
          home: TickerMode(
            enabled: visible,
            child: ActiveStatePoller(
              active: active,
              onPoll: () async => polls++,
              onSettled: () => settled++,
              child: const SizedBox(),
            ),
          ),
        ),
      );

      await tester.pumpWidget(host(active: false));
      await tester.pump(const Duration(seconds: 10));
      expect(polls, 0);

      await tester.pumpWidget(host(active: true));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 3));
      expect(polls, 2);

      await tester.pumpWidget(host(active: true, visible: false));
      await tester.pump(const Duration(seconds: 10));
      expect(polls, 2);
      expect(settled, 0);

      await tester.pumpWidget(host(active: false));
      await tester.pump(const Duration(seconds: 10));
      expect(polls, 2);
      expect(settled, 1);
    });

    testWidgets('an action that ends elsewhere stops showing as running', (
      tester,
    ) async {
      final repository = _MockActionRepository();
      when(repository.listActions).thenAnswer(
        (_) async => const Right([
          ActionListItem(
            id: 'a1',
            name: 'job',
            info: ActionListItemInfo(state: ActionState.ok),
          ),
        ]),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            actionRepositoryProvider.overrideWithValue(repository),
            actionsProvider.overrideWith(
              () => _StubActions(ActionState.running),
            ),
            actionDetailProvider('a1').overrideWith(
              (ref) async => const KomodoAction(
                id: 'a1',
                name: 'job',
                config: ActionConfig(),
              ),
            ),
          ],
          child: const MaterialApp(
            home: ActionDetailView(actionId: 'a1', actionName: 'job'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Running…'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Running…'), findsNothing);
      expect(find.text('Run'), findsOneWidget);
    });
  });

  testWidgets('a picker with changes asks before it closes', (tester) async {
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                AlertTypesPickerSheet.show(context, selected: const {}),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    expect(find.byType(AlertTypesPickerSheet), findsOneWidget);
  });

  testWidgets('leaving an edited action asks first', (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          actionsProvider.overrideWith(() => _StubActions(ActionState.ok)),
          actionDetailProvider('a1').overrideWith(
            (ref) async => const KomodoAction(
              id: 'a1',
              name: 'job',
              config: ActionConfig(),
            ),
          ),
        ],
        child: MaterialApp(navigatorKey: navigator, home: const SizedBox()),
      ),
    );
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const ActionDetailView(
          actionId: 'a1',
          actionName: 'job',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Config'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(bar, findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    expect(find.byType(ActionDetailView), findsOneWidget);
  });

  test('linkedRepoLabel never shows a raw id', () {
    const id = '65f0c0a1b2c3d4e5f6a7b8c9';
    String label({String linked = id, String name = '', String repo = ''}) =>
        linkedRepoLabel(linkedRepo: linked, linkedRepoName: name, repo: repo);

    expect(label(name: 'infra'), 'infra');
    expect(label(), 'Linked repo');
    expect(label(linked: 'infra'), 'infra');
    expect(label(linked: '', repo: 'acme/api'), 'acme/api');
  });
}
