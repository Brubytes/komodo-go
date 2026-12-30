import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resource_tag_options_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_list_view.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/repos/presentation/widgets/repo_card.dart';
import 'package:komodo_go/shared/resources/models/resource_batch.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_list_config.dart';
import 'package:komodo_go/shared/resources/resource_sorting.dart';
import 'package:material_ui/material_ui.dart';

/// View displaying the list of all repos.
class ReposListView extends StatelessWidget {
  const ReposListView({this.selectedId, super.key});

  /// Id of the item open in the detail pane, highlighted in the list.
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    return ResourceListView<RepoListItem>(
      config: _reposListConfig,
      selectedId: selectedId,
    );
  }
}

final _reposListConfig = ResourceListConfig<RepoListItem>(
  kind: ResourceKind.repos,
  title: 'Repos',
  resourceName: 'repos',
  icon: AppIcons.repos,
  searchFieldKey: const ValueKey('repos_search'),
  skeletonTitle: 'Repo name',
  skeletonSubtitle: 'Provider - Branch - Server',
  skeletonChipLeft: 'Synced',
  skeletonChipRight: 'Builds 12',
  watchList: (ref) => ref.watch(reposProvider),
  watchTagOptions: (ref) => ref.watch(resourceTagOptionsProvider),
  refreshList: (ref) => ref.read(reposProvider.notifier).refresh(),
  quietRefreshList: (ref) => ref.read(reposProvider.notifier).quietRefresh(),
  invalidateList: (ref) => ref.invalidate(reposProvider),
  watchActionsState: (ref) => ref.watch(repoActionsProvider),
  isTemplate: (item) => item.template,
  tagsOf: (item) => item.tags,
  searchFieldsOf: (item) => [
    item.name,
    item.info.repo,
    item.info.branch,
    item.info.gitProvider,
    item.info.repoLink,
    item.info.state.displayName,
  ],
  nameOf: (item) => item.name,
  idOf: (item) => item.id,
  severityOf: _severityOf,
  stateLabelOf: (item) => resourceStateLabel(item.info.state),
  updatedAtOf: (item) => item.info.lastPulledAt,
  batchItemOf: (item) => ResourceBatchItem(id: item.id, name: item.name),
  onCreate: (context) => context.openDetail('${AppRoutes.repos}/new'),
  cardBuilder: (context, ref, item, displayTags) => RepoCard(
    repo: item,
    displayTags: displayTags,
    onTap: () => context.openDetail(
      '${AppRoutes.repos}/${item.id}?name=${Uri.encodeComponent(item.name)}',
    ),
    onAction: (action) => _handleAction(context, ref, item, action),
  ),
);

Future<void> _handleAction(
  BuildContext context,
  WidgetRef ref,
  RepoListItem repo,
  RepoAction action,
) async {
  if (action == RepoAction.cancelBuild) {
    final confirmed = await confirmDestructive(
      context,
      title: 'Cancel build?',
      message: 'Cancel the running build for "${repo.name}"?',
      confirmLabel: 'Cancel build',
    );
    if (!confirmed || !context.mounted) return;
  }

  final actions = ref.read(repoActionsProvider.notifier);
  final success = await switch (action) {
    RepoAction.clone => actions.clone(repo.id),
    RepoAction.pull => actions.pull(repo.id),
    RepoAction.build => actions.buildRepo(repo.id),
    RepoAction.cancelBuild => actions.cancelBuild(repo.id),
  };

  if (context.mounted) {
    AppSnackBar.show(
      context,
      success
          ? 'Action submitted. Check updates for the result.'
          : 'Action failed. Please try again.',
      tone: success ? AppSnackBarTone.success : AppSnackBarTone.error,
    );
  }
}

int _severityOf(RepoListItem item) => switch (item.info.state) {
  RepoState.failed => ResourceSeverity.attention,
  RepoState.cloning ||
  RepoState.pulling ||
  RepoState.building => ResourceSeverity.warning,
  RepoState.ok => ResourceSeverity.healthy,
  RepoState.unknown => ResourceSeverity.inactive,
};
