import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_action_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';
import 'package:komodo_go/shared/resources/linked_repo_label.dart';
import 'package:material_ui/material_ui.dart';

/// Card widget displaying sync information.
class SyncCard extends StatelessWidget {
  const SyncCard({
    required this.sync,
    required this.displayTags,
    this.onTap,
    this.onRun,
    super.key,
  });

  final ResourceSyncListItem sync;
  final List<String> displayTags;
  final VoidCallback? onTap;
  final VoidCallback? onRun;

  @override
  Widget build(BuildContext context) {
    final branch = sync.info.branch;
    final repoLabel = linkedRepoLabel(
      linkedRepo: sync.info.linkedRepo,
      linkedRepoName: sync.info.linkedRepoName,
      repo: sync.info.repo,
    );
    final resourcePath = sync.info.resourcePath.join('/');
    final onRun = this.onRun;

    return ResourceCard(
      key: ValueKey('sync_card_${sync.id}'),
      menuKey: ValueKey('sync_card_menu_${sync.id}'),
      title: sync.name,
      icon: AppIcons.syncs,
      subtitle: repoLabel.isEmpty && resourcePath.isEmpty ? 'No repo' : null,
      status: _status(sync.info.state),
      meta: [
        if (repoLabel.isNotEmpty)
          ResourceIconLabel(icon: AppIcons.repos, label: repoLabel),
        if (branch.isNotEmpty)
          ResourceIconLabel(icon: AppIcons.branch, label: branch),
        if (resourcePath.isNotEmpty)
          ResourceIconLabel(icon: AppIcons.log, label: resourcePath),
      ],
      pills: [
        if (sync.template) const TextPill(label: 'Template'),
        ...resourceTagPills(displayTags),
      ],
      menuBuilder: onRun == null
          ? null
          : () => [
              DetailActionGroup(
                items: [
                  DetailActionItem(
                    label: 'Run sync',
                    icon: AppIcons.play,
                    onSelected: onRun,
                  ),
                ],
              ),
            ],
      onTap: onTap,
    );
  }

  ResourceStatusSpec _status(ResourceSyncState state) {
    final icon = switch (state) {
      ResourceSyncState.ok => AppIcons.ok,
      ResourceSyncState.failed => AppIcons.error,
      ResourceSyncState.syncing => AppIcons.loading,
      ResourceSyncState.pending => AppIcons.pending,
      ResourceSyncState.unknown => AppIcons.unknown,
    };
    return ResourceStatusSpec(
      label: state.displayName,
      icon: icon,
      tone: syncStateTone(state),
    );
  }
}

/// State color as in the web UI.
PillTone syncStateTone(ResourceSyncState state) => switch (state) {
  ResourceSyncState.ok => PillTone.success,
  ResourceSyncState.syncing || ResourceSyncState.pending => PillTone.warning,
  ResourceSyncState.failed => PillTone.alert,
  ResourceSyncState.unknown => PillTone.unknown,
};
