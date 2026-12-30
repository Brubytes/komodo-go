import 'dart:async';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/home/widgets/home_attention_card.dart';
import 'package:komodo_go/composition/home/widgets/home_dashboard_layout.dart';
import 'package:komodo_go/composition/home/widgets/home_sections.dart';
import 'package:komodo_go/composition/home/widgets/home_server_stats.dart';
import 'package:komodo_go/composition/resources/resource_status_tile.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/auto_refresh_state.dart';
import 'package:komodo_go/core/router/shell_state_provider.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/connection_scope.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_provider.dart';
import 'package:komodo_go/features/notifications/presentation/providers/alerts_provider.dart';
import 'package:komodo_go/features/notifications/presentation/providers/updates_provider.dart';
import 'package:komodo_go/features/procedures/presentation/providers/procedures_provider.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/syncs/presentation/providers/syncs_provider.dart';
import 'package:komodo_go/shared/resources/providers/resources_target_provider.dart';
import 'package:material_ui/material_ui.dart';

/// Home dashboard view.
///
/// The page itself watches nothing: every section is its own
/// [ConsumerWidget] and only rebuilds when the data it shows changes.
class HomeView extends ConsumerStatefulWidget {
  const HomeView({super.key});

  @override
  ConsumerState<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends AutoRefreshState<HomeView> {
  // Plays the staggered section intro once per screen lifetime.
  late final _intro = AppListIntro();

  /// True while a refresh runs that must not show the thin bar: a
  /// pull-to-refresh has its own spinner, an automatic one stays silent.
  final _hideProgress = ValueNotifier<bool>(false);

  @override
  int get shellTabIndex => 0;

  @override
  Future<void> autoRefresh() async {
    if (!_hideProgress.value) await _withoutBar(_refreshQuietly);
  }

  @override
  void dispose() {
    _hideProgress.dispose();
    super.dispose();
  }

  /// Core 2.2 does not list the usage of its servers.
  List<Server> _serversWithOwnStats() =>
      ref.read(komodoApiCapabilitiesProvider).listsServerUsage
      ? const []
      : ref.read(serversProvider).value ?? const [];

  Future<void> _refreshAll() => refreshProviders(ref, [
    serversProvider.future,
    for (final server in _serversWithOwnStats())
      serverStatsProvider(server.id).future,
    deploymentsProvider.future,
    stacksProvider.future,
    reposProvider.future,
    syncsProvider.future,
    buildsProvider.future,
    proceduresProvider.future,
    actionsProvider.future,
    alertsProvider.future,
    updatesProvider.future,
  ]);

  /// Every minute: sections whose data did not change are not rebuilt, and
  /// Notifications keeps the pages it loaded.
  Future<void> _refreshQuietly() => Future.wait([
    ref.read(serversProvider.notifier).quietRefresh(),
    for (final server in _serversWithOwnStats())
      ref.read(serverStatsProvider(server.id).notifier).pollRefresh(),
    ref.read(deploymentsProvider.notifier).quietRefresh(),
    ref.read(stacksProvider.notifier).quietRefresh(),
    ref.read(reposProvider.notifier).quietRefresh(),
    ref.read(syncsProvider.notifier).quietRefresh(),
    ref.read(buildsProvider.notifier).quietRefresh(),
    ref.read(proceduresProvider.notifier).quietRefresh(),
    ref.read(actionsProvider.notifier).quietRefresh(),
    ref.read(alertsProvider.notifier).pollRefresh(),
    ref.read(updatesProvider.notifier).pollRefresh(),
  ]);

  Future<void> _withoutBar(Future<void> Function() refresh) async {
    _hideProgress.value = true;
    try {
      await refresh();
    } finally {
      if (mounted) _hideProgress.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    var sectionIndex = 0;

    Widget staggeredSection(Widget child) {
      final index = sectionIndex++;
      return _intro.wrap(index, child, id: index);
    }

    return Scaffold(
      appBar: MainAppBar(
        title: 'Dashboard',
        icon: AppIcons.home,
        actions: [
          if (ConnectionScope.nameOf(context) case final name?)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .4,
                ),
                child: TextButton.icon(
                  onPressed: () => context.push(AppRoutes.connections),
                  icon: const Icon(AppIcons.server, size: 16),
                  label: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: ShellTabScrollToTop(
        branchIndex: 0,
        child: Column(
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: _hideProgress,
              builder: (context, hideProgress, _) => Consumer(
                builder: (context, ref, _) => HomeRefreshStatus(
                  pulling: hideProgress,
                  onRetry: () => unawaited(_refreshAll()),
                  sources: [
                    ref.watch(serversProvider),
                    ref.watch(deploymentsProvider),
                    ref.watch(stacksProvider),
                    ref.watch(reposProvider),
                    ref.watch(syncsProvider),
                    ref.watch(buildsProvider),
                    ref.watch(proceduresProvider),
                    ref.watch(actionsProvider),
                    ref.watch(alertsProvider),
                    ref.watch(updatesProvider),
                  ],
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _withoutBar(_refreshAll),
                child: HomeDashboardLayout(
                  attention: staggeredSection(
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        HomeAttentionCard(),
                        Gap(20),
                      ],
                    ),
                  ),
                  resources: staggeredSection(const _ResourceTiles()),
                  serverStats: staggeredSection(const HomeServerStats()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResourceTiles extends ConsumerWidget {
  const _ResourceTiles();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: ResourceStatusGrid(
      maxColumns: 2,
      types: const [
        ResourceType.servers,
        ResourceType.stacks,
        ResourceType.deployments,
        ResourceType.builds,
      ],
      onOpen: (type, [state]) {
        setResourceListFilter(ref, type, state);
        context.go(resourceListRoute(type));
      },
    ),
  );
}
