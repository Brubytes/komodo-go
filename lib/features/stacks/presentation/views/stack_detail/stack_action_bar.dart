import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:material_ui/material_ui.dart';

/// State-aware bottom bar for the stack detail screen.
///
/// Deploy is the primary action as in the web UI (Resume while paused), with
/// the lifecycle actions valid for [state] next to it. The rest is in "More".
class StackActionBar extends StatelessWidget {
  const StackActionBar({
    required this.state,
    required this.onAction,
    this.manageGroup,
    this.onViewProgress,
    this.busy = false,
    this.canCancelDeploy = false,
    this.onSwarm = false,
    super.key,
  });

  /// Core refuses the container actions for a stack in Swarm mode.
  final bool onSwarm;

  /// Whether Core supports canceling a deploy (Komodo 2.4+). The Cancel
  /// button only shows while a deploy is in progress.
  final bool canCancelDeploy;
  final VoidCallback? onViewProgress;

  final StackState? state;
  final ValueChanged<StackAction> onAction;

  /// Metadata/copy/rename/delete group, collapsed into a "Manage…" sheet.
  final DetailActionGroup? manageGroup;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final state = this.state ?? StackState.unknown;
    if (state == StackState.deploying) {
      return DetailActionBar(
        primary: DetailActionButton(
          label: 'View progress',
          icon: AppIcons.history,
          loading: busy,
          onPressed: onViewProgress,
        ),
        secondary: [
          if (canCancelDeploy)
            DetailActionButton(
              label: 'Cancel deploy',
              icon: AppIcons.canceled,
              onPressed: () => onAction(StackAction.cancelDeploy),
            ),
        ],
        moreGroups: [?manageGroup],
      );
    }

    VoidCallback call(StackAction action) =>
        () => onAction(action);

    final running =
        state.isRunning ||
        state == StackState.unhealthy ||
        state == StackState.restarting;
    final paused = state == StackState.paused;
    // Has containers that can be started again without a deploy.
    final stopped =
        state == StackState.stopped ||
        state == StackState.created ||
        state == StackState.dead;

    final deploy = DetailActionButton(
      label: 'Deploy',
      icon: AppIcons.deployments,
      loading: busy && !paused,
      onPressed: call(StackAction.redeploy),
    );

    return DetailActionBar(
      primary: paused && !onSwarm
          ? DetailActionButton(
              label: 'Resume',
              icon: AppIcons.play,
              loading: busy,
              onPressed: call(StackAction.unpause),
            )
          : deploy,
      secondary: [
        if (paused && !onSwarm) deploy,
        if (running && !onSwarm)
          DetailActionButton(
            label: 'Restart',
            icon: AppIcons.restart,
            onPressed: call(StackAction.restart),
          ),
        if (stopped && !onSwarm)
          DetailActionButton(
            label: 'Start',
            icon: AppIcons.play,
            onPressed: call(StackAction.start),
          ),
        if ((running || paused) && !onSwarm)
          DetailActionButton(
            label: 'Stop',
            icon: AppIcons.stop,
            onPressed: call(StackAction.stop),
          ),
      ],
      moreGroups: [
        ...resourceMenuGroups(
          lifecycle: [
            if (!running && !paused && !stopped && !onSwarm)
              ResourceMenuItems.start(call(StackAction.start)),
            if (running && !onSwarm)
              ResourceMenuItems.pause(call(StackAction.pause)),
          ],
          maintenance: [
            if (!onSwarm)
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
          ],
          danger: [ResourceMenuItems.destroy(call(StackAction.destroy))],
        ),
        ?manageGroup,
      ],
    );
  }
}
