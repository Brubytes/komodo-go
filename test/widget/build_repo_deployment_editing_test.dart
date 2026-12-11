import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/builds/build_detail_sections.dart';
import 'package:komodo_go/composition/builds/build_observability_section.dart';
import 'package:komodo_go/composition/deployments/deployment_detail_sections.dart';
import 'package:komodo_go/composition/repos/repo_detail_sections.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/theme/app_theme.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppSyntaxHighlight.ensureInitialized();
  });

  Widget wrap(Widget child, {List<dynamic> overrides = const []}) {
    return ProviderScope(
      overrides: [
        komodoApiCapabilitiesProvider.overrideWithValue(
          KomodoApiCapabilities.v23AndNewer,
        ),
        ...overrides.cast(),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ),
      ),
    );
  }

  group('C3: Deployment <-> Build linking', () {
    testWidgets(
      'switches Deployment image source to Build and serializes build id + version',
      (tester) async {
        final key = GlobalKey<DeploymentConfigEditorContentState>();
        const buildItem = BuildListItem(
          id: 'build-1',
          name: 'API Image',
          info: BuildListItemInfo(),
        );
        const versions = [
          BuildVersionEntry(
            version: BuildVersion(major: 1, minor: 2, patch: 3),
            ts: 1700000000000,
          ),
        ];

        await tester.pumpWidget(
          wrap(
            DeploymentConfigEditorContent(
              key: key,
              initialConfig: const DeploymentConfig(
                image: {
                  'type': 'Image',
                  'params': {'image': 'nginx:latest'},
                },
              ),
              imageLabel: 'nginx:latest',
            ),
            overrides: [
              buildsProvider.overrideWith(() => _StubBuilds([buildItem])),
              buildVersionsProvider(
                'build-1',
              ).overrideWith((_) async => versions),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('deployment_image_mode')),
          findsOneWidget,
        );

        // Switch to Build mode
        await tester.tap(find.text('Build'));
        await tester.pumpAndSettle();

        // Pick API Image
        await tester.tap(find.text('Select build…'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('API Image').last);
        await tester.pumpAndSettle();

        // Pick v1.2.3
        await tester.tap(find.text('Latest (0.0.0)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('v1.2.3').last);
        await tester.pumpAndSettle();

        final partial = key.currentState!.buildPartialConfigParams();
        expect(partial['image'], {
          'type': 'Build',
          'params': {
            'build_id': 'build-1',
            'version': {'major': 1, 'minor': 2, 'patch': 3},
          },
        });
      },
    );
  });

  group('C4: Build & Repo config editing and observability', () {
    testWidgets(
      'BuildConfigEditorContent edits args, pre_build, dockerfile, and git creds',
      (tester) async {
        final key = GlobalKey<BuildConfigEditorContentState>();
        tester.view
          ..physicalSize = const Size(800, 2400)
          ..devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          wrap(
            BuildConfigEditorContent(
              key: key,
              initialConfig: const BuildConfig(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('build_git_provider_field')),
          'gitlab.com',
        );

        await tester.ensureVisible(
          find.byKey(const ValueKey('build_args_labels_card')),
        );
        await tester.tap(find.byKey(const ValueKey('build_args_labels_card')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('build_args_field')),
          'ENV=prod',
        );
        await tester.enterText(
          find.byKey(const ValueKey('build_labels_field')),
          'app=api',
        );

        await tester.ensureVisible(
          find.byKey(const ValueKey('build_pre_build_card')),
        );
        await tester.tap(find.byKey(const ValueKey('build_pre_build_card')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('build_pre_build_command')),
          'npm ci',
        );

        await tester.ensureVisible(
          find.byKey(const ValueKey('build_dockerfile_card')),
        );
        await tester.tap(find.byKey(const ValueKey('build_dockerfile_card')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('build_dockerfile_field')),
          'FROM alpine:latest',
        );

        final partial = key.currentState!.buildPartialConfigParams();
        expect(partial['git_provider'], 'gitlab.com');
        expect(partial['build_args'], 'ENV=prod');
        expect(partial['labels'], 'app=api');
        expect(partial['pre_build'], {'path': '', 'command': 'npm ci'});
        expect(partial['dockerfile'], 'FROM alpine:latest');
      },
    );

    testWidgets('BuildObservabilityCard renders versions and monthly stats', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const BuildObservabilityCard(buildId: 'build-1'),
          overrides: [
            buildVersionsProvider('build-1').overrideWith(
              (_) async => const [
                BuildVersionEntry(
                  version: BuildVersion(major: 2, patch: 1),
                  ts: 1700000000000,
                ),
              ],
            ),
            buildMonthlyStatsProvider.overrideWith(
              (_) async => const BuildMonthlyStats(
                totalTime: 125,
                totalCount: 9,
                days: [
                  BuildMonthlyStatsDay(time: 40, count: 3, ts: 1),
                  BuildMonthlyStatsDay(time: 85, count: 6, ts: 2),
                ],
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('v2.0.1'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
      expect(find.text('2m 5s'), findsOneWidget);
    });

    testWidgets('RepoConfigEditorContent edits hooks and environment', (
      tester,
    ) async {
      final key = GlobalKey<RepoConfigEditorContentState>();
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        wrap(
          RepoConfigEditorContent(key: key, initialConfig: const RepoConfig()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const ValueKey('repo_hooks_card')));
      await tester.tap(find.byKey(const ValueKey('repo_hooks_card')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('repo_on_clone_command')),
        'echo cloned',
      );
      await tester.enterText(
        find.byKey(const ValueKey('repo_on_pull_command')),
        'echo pulled',
      );

      await tester.ensureVisible(
        find.byKey(const ValueKey('repo_environment_card')),
      );
      await tester.tap(find.byKey(const ValueKey('repo_environment_card')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('repo_env_file_path')),
        '.env.prod',
      );
      await tester.enterText(
        find.byKey(const ValueKey('repo_environment_field')),
        'NODE_ENV=production',
      );

      final partial = key.currentState!.buildPartialConfigParams();
      expect(partial['on_clone'], {'path': '', 'command': 'echo cloned'});
      expect(partial['on_pull'], {'path': '', 'command': 'echo pulled'});
      expect(partial['env_file_path'], '.env.prod');
      expect(partial['environment'], 'NODE_ENV=production');
    });
  });
}

class _StubBuilds extends Builds {
  _StubBuilds(this._items);
  final List<BuildListItem> _items;
  @override
  Future<List<BuildListItem>> build() async => _items;
}
