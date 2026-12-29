import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resource_tag_options_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_list_view.dart';
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/procedures/presentation/providers/procedures_provider.dart';
import 'package:komodo_go/features/procedures/presentation/widgets/procedure_card.dart';
import 'package:komodo_go/shared/resources/models/resource_batch.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_list_config.dart';
import 'package:komodo_go/shared/resources/resource_sorting.dart';
import 'package:material_ui/material_ui.dart';

/// View displaying the list of all procedures.
class ProceduresListView extends StatelessWidget {
  const ProceduresListView({this.selectedId, super.key});

  /// Id of the item open in the detail pane, highlighted in the list.
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    return ResourceListView<ProcedureListItem>(
      config: _proceduresListConfig,
      selectedId: selectedId,
    );
  }
}

final _proceduresListConfig = ResourceListConfig<ProcedureListItem>(
  kind: ResourceKind.procedures,
  title: 'Procedures',
  resourceName: 'procedures',
  icon: AppIcons.procedures,
  searchFieldKey: const ValueKey('procedures_search'),
  skeletonTitle: 'Procedure name',
  skeletonSubtitle: 'Owner - Last run - Duration',
  skeletonChipLeft: 'Idle',
  skeletonChipRight: 'Steps 5',
  watchList: (ref) => ref.watch(proceduresProvider),
  watchTagOptions: (ref) => ref.watch(resourceTagOptionsProvider),
  refreshList: (ref) => ref.read(proceduresProvider.notifier).refresh(),
  quietRefreshList: (ref) =>
      ref.read(proceduresProvider.notifier).quietRefresh(),
  invalidateList: (ref) => ref.invalidate(proceduresProvider),
  watchActionsState: (ref) => ref.watch(procedureActionsProvider),
  isTemplate: (item) => item.template,
  tagsOf: (item) => item.tags,
  searchFieldsOf: (item) => [
    item.name,
    item.info.state.name,
    item.info.stages.toString(),
  ],
  batchItemOf: (item) => ResourceBatchItem(id: item.id, name: item.name),
  onCreate: (context) => context.openDetail('${AppRoutes.procedures}/new'),
  nameOf: (item) => item.name,
  idOf: (item) => item.id,
  severityOf: _severityOf,
  stateLabelOf: (item) => resourceStateLabel(item.info.state),
  updatedAtOf: (item) => item.info.lastRunAt ?? 0,
  cardBuilder: (context, ref, item, displayTags) => ProcedureCard(
    procedure: item,
    displayTags: displayTags,
    onTap: () => context.openDetail(
      '${AppRoutes.procedures}/${item.id}?name=${Uri.encodeComponent(item.name)}',
    ),
    onRun: () => _runProcedure(context, ref, item),
  ),
);

Future<void> _runProcedure(
  BuildContext context,
  WidgetRef ref,
  ProcedureListItem procedure,
) async {
  final confirmed = await confirmDestructive(
    context,
    title: 'Run ${procedure.name}?',
    message: 'Executes all stages in order.',
    confirmLabel: 'Run',
    destructive: false,
  );
  if (!confirmed || !context.mounted) return;

  final actions = ref.read(procedureActionsProvider.notifier);
  final success = await actions.run(procedure.id);

  if (context.mounted) {
    AppSnackBar.show(
      context,
      success ? 'Procedure started' : 'Action failed. Please try again.',
      tone: success ? AppSnackBarTone.success : AppSnackBarTone.error,
    );
  }
}

int _severityOf(ProcedureListItem item) => switch (item.info.state) {
  ProcedureState.failed => ResourceSeverity.attention,
  ProcedureState.running => ResourceSeverity.warning,
  ProcedureState.ok => ResourceSeverity.healthy,
  ProcedureState.unknown => ResourceSeverity.inactive,
};
