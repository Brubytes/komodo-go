import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:material_ui/material_ui.dart';

/// State-aware action bar for the stack detail screen.
///
/// Primary: Deploy when the stack is not running, Redeploy when it has
/// pending changes, Resume when paused, otherwise Restart. Only actions valid for [state] appear in the "More" menu.
class StackActionBar extends StatelessWidget {
  const StackActionBar({
    required this.state,
    required this.needsDeploy,
    required this.onAction,
    this.manageGroup,
    this.onViewProgress,
    this.busy = false,
    this.canCancelDeploy = false,
    super.key,
  });

  /// Whether Core supports canceling a deploy (Komodo 2.4+). The Cancel
  /// button only shows while a deploy is in progress.
  final bool canCancelDeploy;
  final VoidCallback? onViewProgress;

  final StackState? state;

  /// True when the repo has new commits or images can be updated.
  final bool needsDeploy;
  final ValueChanged<StackAction> onAction;

  /// Metadata/copy/rename/delete group, collapsed into a "Manage…" sheet.
  final DetailActionGroup? manageGroup;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final state = this.state ?? StackState.unknown;
    if (state == StackState.deploying) {
      return DetailActionBar(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        primary: DetailActionButton(
          label: 'View progress',
          icon: AppIcons.history,
          loading: busy,
          onPressed: onViewProgress,
        ),
        secondary: canCancelDeploy
            ? DetailActionButton(
                label: 'Cancel deploy',
                icon: AppIcons.canceled,
                onPressed: () => onAction(StackAction.cancelDeploy),
              )
            : null,
        moreGroups: [?manageGroup],
      );
    }
    final running =
        state.isRunning ||
        state == StackState.unhealthy ||
        state == StackState.restarting;
    final paused = state == StackState.paused;

    final DetailActionButton primary;
    StackAction? primaryAction;
    if (!running && !paused) {
      primaryAction = StackAction.redeploy;
      primary = DetailActionButton(
        label: 'Deploy',
        icon: AppIcons.deployments,
        loading: busy,
        onPressed: () => onAction(StackAction.redeploy),
      );
    } else if (needsDeploy) {
      primaryAction = StackAction.redeploy;
      primary = DetailActionButton(
        label: 'Redeploy',
        icon: AppIcons.deployments,
        loading: busy,
        onPressed: () => onAction(StackAction.redeploy),
      );
    } else if (paused) {
      primaryAction = StackAction.unpause;
      primary = DetailActionButton(
        label: 'Resume',
        icon: AppIcons.play,
        loading: busy,
        onPressed: () => onAction(StackAction.unpause),
      );
    } else {
      primaryAction = StackAction.restart;
      primary = DetailActionButton(
        label: 'Restart',
        icon: AppIcons.refresh,
        loading: busy,
        onPressed: () => onAction(StackAction.restart),
      );
    }

    VoidCallback call(StackAction action) =>
        () => onAction(action);

    final lifecycle = <DetailActionItem>[
      if (!running && !paused) ResourceMenuItems.start(call(StackAction.start)),
      // The primary button already covers Restart / Resume.
      if (running && primaryAction != StackAction.restart)
        ResourceMenuItems.restart(call(StackAction.restart)),
      if (running) ResourceMenuItems.pause(call(StackAction.pause)),
      if (running || paused) ResourceMenuItems.stop(call(StackAction.stop)),
    ];

    return DetailActionBar(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      primary: primary,
      moreGroups: [
        ...resourceMenuGroups(
          lifecycle: lifecycle,
          maintenance: [
            ResourceMenuItems.pullImages(call(StackAction.pullImages)),
            ResourceMenuItems.checkUpdates(call(StackAction.checkUpdates)),
            DetailActionItem(
              label: 'Refresh cache',
              icon: AppIcons.refresh,
              onSelected: call(StackAction.refreshCache),
            ),
            ResourceMenuItems.deployIfChanged(
              call(StackAction.deployIfChanged),
            ),
            if (running && primaryAction != StackAction.redeploy)
              ResourceMenuItems.redeploy(call(StackAction.redeploy)),
          ],
          danger: [ResourceMenuItems.destroy(call(StackAction.destroy))],
        ),
        ?manageGroup,
      ],
    );
  }
}
