import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resource_tag_options_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_list_view.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/builds/presentation/widgets/build_card.dart';
import 'package:komodo_go/shared/resources/models/resource_batch.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_list_config.dart';
import 'package:komodo_go/shared/resources/resource_sorting.dart';
import 'package:material_ui/material_ui.dart';

/// View displaying the list of all builds.
class BuildsListView extends StatelessWidget {
  const BuildsListView({this.selectedId, super.key});

  /// Id of the item open in the detail pane, highlighted in the list.
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    return ResourceListView<BuildListItem>(
      config: _buildsListConfig,
      selectedId: selectedId,
    );
  }
}

final _buildsListConfig = ResourceListConfig<BuildListItem>(
  kind: ResourceKind.builds,
  title: 'Builds',
  resourceName: 'builds',
  icon: AppIcons.builds,
  markColor: AppTokens.resourceBuilds,
  searchFieldKey: const ValueKey('builds_search'),
  skeletonTitle: 'Build name',
  skeletonSubtitle: 'Repo • Commit • Builder',
  skeletonChipLeft: 'Queued',
  skeletonChipRight: 'Duration 3m',
  watchList: (ref) => ref.watch(buildsProvider),
  watchTagOptions: (ref) => ref.watch(resourceTagOptionsProvider),
  refreshList: (ref) => ref.read(buildsProvider.notifier).refresh(),
  invalidateList: (ref) => ref.invalidate(buildsProvider),
  watchActionsState: (ref) => ref.watch(buildActionsProvider),
  isTemplate: (item) => item.template,
  tagsOf: (item) => item.tags,
  searchFieldsOf: (item) => [item.name],
  nameOf: (item) => item.name,
  idOf: (item) => item.id,
  severityOf: _severityOf,
  stateLabelOf: (item) => resourceStateLabel(item.info.state),
  updatedAtOf: (item) => item.info.lastBuiltAt,
  batchItemOf: (item) => ResourceBatchItem(id: item.id, name: item.name),
  onCreate: (context) => context.openDetail('${AppRoutes.builds}/new'),
  cardBuilder: (context, ref, item, displayTags) => BuildCard(
    buildItem: item,
    displayTags: displayTags,
    onTap: () => context.openDetail(
      '${AppRoutes.builds}/${item.id}?name=${Uri.encodeComponent(item.name)}',
    ),
    onAction: (action) => _handleAction(context, ref, item.id, action),
  ),
);

Future<void> _handleAction(
  BuildContext context,
  WidgetRef ref,
  String buildId,
  BuildAction action,
) async {
  if (action == BuildAction.cancel) {
    final ok = await confirmDestructive(
      context,
      title: 'Cancel build?',
      message: 'The running build will be cancelled.',
      confirmLabel: 'Cancel build',
    );
    if (!ok || !context.mounted) return;
  }
  final actions = ref.read(buildActionsProvider.notifier);
  final success = await switch (action) {
    BuildAction.run => actions.run(buildId),
    BuildAction.cancel => actions.cancel(buildId),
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

int _severityOf(BuildListItem item) => switch (item.info.state) {
  BuildState.failed => ResourceSeverity.attention,
  BuildState.building => ResourceSeverity.warning,
  BuildState.ok => ResourceSeverity.healthy,
  BuildState.unknown => ResourceSeverity.inactive,
};
