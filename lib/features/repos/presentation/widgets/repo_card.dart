import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_action_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:material_ui/material_ui.dart';

/// Card widget displaying repo information.
class RepoCard extends StatelessWidget {
  const RepoCard({
    required this.repo,
    required this.displayTags,
    this.onTap,
    this.onAction,
    super.key,
  });

  final RepoListItem repo;
  final List<String> displayTags;
  final VoidCallback? onTap;
  final void Function(RepoAction action)? onAction;

  @override
  Widget build(BuildContext context) {
    final repoPath = repo.info.repo;
    final branch = repo.info.branch;
    final gitProvider = repo.info.gitProvider.trim();
    final onAction = this.onAction;

    return ResourceCard(
      key: ValueKey('repo_card_${repo.id}'),
      menuKey: ValueKey('repo_card_menu_${repo.id}'),
      title: repo.name,
      icon: AppIcons.repos,
      subtitle: repoPath.isEmpty ? 'No repo' : null,
      status: _status(repo.info.state),
      meta: [
        if (repoPath.isNotEmpty)
          ResourceIconLabel(
            icon: AppIcons.repos,
            // The provider only matters when it isn't the usual one.
            label: gitProvider.isEmpty || gitProvider == 'github.com'
                ? repoPath
                : '$gitProvider/$repoPath',
          ),
        if (branch.isNotEmpty)
          ResourceIconLabel(icon: AppIcons.branch, label: branch),
      ],
      pills: [
        if (repo.template) const TextPill(label: 'Template'),
        ...resourceTagPills(displayTags),
      ],
      menuBuilder: onAction == null
          ? null
          : () => [
              DetailActionGroup(
                items: [
                  DetailActionItem(
                    label: 'Pull',
                    icon: AppIcons.refresh,
                    onSelected: () => onAction(RepoAction.pull),
                  ),
                  DetailActionItem(
                    label: 'Clone',
                    icon: AppIcons.download,
                    onSelected: () => onAction(RepoAction.clone),
                  ),
                  DetailActionItem(
                    label: 'Build',
                    icon: AppIcons.builds,
                    onSelected: () => onAction(RepoAction.build),
                  ),
                  if (repo.info.state == RepoState.building)
                    DetailActionItem(
                      label: 'Cancel build',
                      icon: AppIcons.canceled,
                      destructive: true,
                      onSelected: () => onAction(RepoAction.cancelBuild),
                    ),
                ],
              ),
            ],
      onTap: onTap,
    );
  }

  ResourceStatusSpec _status(RepoState state) {
    final icon = switch (state) {
      RepoState.ok => AppIcons.ok,
      RepoState.failed => AppIcons.error,
      RepoState.cloning ||
      RepoState.pulling ||
      RepoState.building => AppIcons.loading,
      RepoState.unknown => AppIcons.unknown,
    };
    return ResourceStatusSpec(
      label: state.displayName,
      icon: icon,
      tone: repoStateTone(state),
    );
  }
}

/// Actions available for a repo.
enum RepoAction { clone, pull, build, cancelBuild }

/// State color as in the web UI.
PillTone repoStateTone(RepoState state) => switch (state) {
  RepoState.ok => PillTone.success,
  RepoState.cloning ||
  RepoState.pulling ||
  RepoState.building => PillTone.warning,
  RepoState.failed => PillTone.alert,
  RepoState.unknown => PillTone.unknown,
};
