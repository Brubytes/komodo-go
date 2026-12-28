import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/resource_routes.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/empty_state_view.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_provider.dart';
import 'package:komodo_go/features/deployments/presentation/widgets/deployment_card.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/repos/presentation/widgets/repo_card.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:material_ui/material_ui.dart';

/// Stacks, deployments and repos that live on one server. For a server that
/// can't be reached these are the last known states.
class ServerResourcesSection extends ConsumerWidget {
  const ServerResourcesSection({required this.serverId, super.key});

  final String serverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stacksAsync = ref.watch(stacksProvider);
    final deploymentsAsync = ref.watch(deploymentsProvider);
    final reposAsync = ref.watch(reposProvider);
    final stacks = [
      for (final stack in stacksAsync.value ?? const <StackListItem>[])
        if (stack.info.serverId == serverId && !stack.template) stack,
    ];
    final deployments = [
      for (final item in deploymentsAsync.value ?? const <Deployment>[])
        if (item.info?.serverId == serverId && !item.template) item,
    ];
    final repos = [
      for (final repo in reposAsync.value ?? const <RepoListItem>[])
        if (repo.info.serverId == serverId && !repo.template) repo,
    ];

    if (stacks.isEmpty && deployments.isEmpty && repos.isEmpty) {
      final loading = [
        stacksAsync,
        deploymentsAsync,
        reposAsync,
      ].any((value) => value.isLoading && !value.hasValue);
      if (loading) return const DetailTabSkeleton(count: 1);
      return const EmptyStateView.inline(
        icon: AppIcons.resources,
        title: 'Nothing runs on this server yet',
      );
    }

    void open(String base, String id, String name) =>
        context.push(resourceDetailRoute(base, id, name: name));

    final groups = [
      [
        for (final stack in stacks)
          StackCard(
            stack: stack,
            serverName: '',
            displayTags: const [],
            onTap: () => open(AppRoutes.stacks, stack.id, stack.name),
          ),
      ],
      [
        for (final item in deployments)
          DeploymentCard(
            deployment: item,
            serverName: '',
            displayTags: const [],
            onTap: () => open(AppRoutes.deployments, item.id, item.name),
          ),
      ],
      [
        for (final repo in repos)
          RepoCard(
            repo: repo,
            displayTags: const [],
            onTap: () => open(AppRoutes.repos, repo.id, repo.name),
          ),
      ],
    ].where((group) => group.isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, group) in groups.indexed) ...[
          if (i > 0) const Gap(12),
          RowGroup(children: group),
        ],
      ],
    );
  }
}
