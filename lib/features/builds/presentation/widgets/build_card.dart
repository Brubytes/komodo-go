import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_action_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/shared/resources/linked_repo_label.dart';
import 'package:material_ui/material_ui.dart';

/// Card widget displaying build information.
class BuildCard extends StatelessWidget {
  const BuildCard({
    required this.buildItem,
    required this.displayTags,
    this.onTap,
    this.onAction,
    super.key,
  });

  final BuildListItem buildItem;
  final List<String> displayTags;
  final VoidCallback? onTap;
  final void Function(BuildAction action)? onAction;

  @override
  Widget build(BuildContext context) {
    final state = buildItem.info.state;
    final repo = linkedRepoLabel(
      linkedRepo: buildItem.info.linkedRepo,
      linkedRepoName: buildItem.info.linkedRepoName,
      repo: buildItem.info.repo,
    );
    final branch = buildItem.info.branch;
    final version = buildItem.info.version.label;
    final onAction = this.onAction;

    return ResourceCard(
      key: ValueKey('build_card_${buildItem.id}'),
      menuKey: ValueKey('build_card_menu_${buildItem.id}'),
      title: buildItem.name,
      icon: AppIcons.builds,
      status: _status(state),
      meta: [
        if (repo.isNotEmpty)
          ResourceIconLabel(icon: AppIcons.repos, label: repo),
        if (branch.isNotEmpty)
          ResourceIconLabel(icon: AppIcons.branch, label: branch),
        if (version != '0.0.0')
          ResourceIconLabel(icon: AppIcons.package, label: 'v$version'),
      ],
      pills: [
        if (buildItem.template) const TextPill(label: 'Template'),
        ...resourceTagPills(displayTags),
      ],
      menuBuilder: onAction == null
          ? null
          : () => [
              DetailActionGroup(
                items: [
                  DetailActionItem(
                    label: 'Run build',
                    icon: AppIcons.play,
                    onSelected: () => onAction(BuildAction.run),
                  ),
                  if (state == BuildState.building)
                    DetailActionItem(
                      label: 'Cancel build',
                      icon: AppIcons.stop,
                      destructive: true,
                      onSelected: () => onAction(BuildAction.cancel),
                    ),
                ],
              ),
            ],
      onTap: onTap,
    );
  }

  ResourceStatusSpec _status(BuildState state) {
    final icon = switch (state) {
      BuildState.building => AppIcons.loading,
      BuildState.ok => AppIcons.ok,
      BuildState.failed => AppIcons.error,
      BuildState.unknown => AppIcons.unknown,
    };
    return ResourceStatusSpec(
      label: state.displayName,
      icon: icon,
      tone: buildStateTone(state),
    );
  }
}

/// Actions available for a build.
enum BuildAction { run, cancel }

/// State color as in the web UI.
PillTone buildStateTone(BuildState state) => switch (state) {
  BuildState.ok => PillTone.success,
  BuildState.building => PillTone.warning,
  BuildState.failed => PillTone.alert,
  BuildState.unknown => PillTone.unknown,
};
