import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_action_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:material_ui/material_ui.dart';

/// Card widget displaying deployment information.
class DeploymentCard extends StatelessWidget {
  const DeploymentCard({
    required this.deployment,
    required this.displayTags,
    this.serverName,
    this.serverTone,
    this.onTap,
    this.onAction,
    super.key,
  });

  final Deployment deployment;
  final List<String> displayTags;
  final String? serverName;

  /// State of the server; colors its icon.
  final PillTone? serverTone;
  final VoidCallback? onTap;
  final void Function(DeploymentAction action)? onAction;

  @override
  Widget build(BuildContext context) {
    final state = deployment.info?.state ?? DeploymentState.unknown;
    final serverLabel =
        (serverName ??
                deployment.info?.serverId ??
                deployment.config?.serverId ??
                '')
            .trim();
    final image = stripHashes(deployment.imageLabel);
    final onAction = this.onAction;

    return ResourceCard(
      key: ValueKey('deployment_card_${deployment.id}'),
      menuKey: ValueKey('deployment_card_menu_${deployment.id}'),
      title: deployment.name,
      icon: AppIcons.deployments,
      status: deploymentStatusSpec(
        state,
        updateAvailable: deployment.info?.updateAvailable ?? false,
      ),
      meta: [
        if (serverLabel.isNotEmpty)
          ResourceIconLabel(
            icon: AppIcons.server,
            label: serverLabel,
            tone: serverTone,
          ),
        if (image.isNotEmpty)
          ResourceIconLabel(icon: AppIcons.image, label: image),
      ],
      pills: [
        if (deployment.template) const TextPill(label: 'Template'),
        ...resourceTagPills(displayTags),
      ],
      menuBuilder: onAction == null
          ? null
          : () => deploymentMenuGroups(
              state,
              onAction,
              hasImage: deployment.info?.image.isNotEmpty ?? false,
              onSwarm: deployment.info?.swarmId.isNotEmpty ?? false,
            ),
      onTap: onTap,
    );
  }
}

/// State of a deployment in the web UI's colors. A newer image turns a
/// running deployment yellow and is spelled out in the note.
ResourceStatusSpec deploymentStatusSpec(
  DeploymentState state, {
  bool updateAvailable = false,
}) {
  final hasUpdate = state == DeploymentState.running && updateAvailable;
  return ResourceStatusSpec(
    label: state.displayName,
    icon: hasUpdate ? AppIcons.updateAvailable : _stateIcon(state),
    tone: deploymentStateTone(state, hasUpdate: hasUpdate),
    note: hasUpdate ? 'Update available' : null,
  );
}

/// Same mapping as the web UI.
PillTone deploymentStateTone(DeploymentState state, {bool hasUpdate = false}) =>
    switch (state) {
      DeploymentState.running =>
        hasUpdate ? PillTone.warning : PillTone.success,
      DeploymentState.deploying => PillTone.warning,
      DeploymentState.notDeployed => PillTone.info,
      DeploymentState.unknown => PillTone.unknown,
      DeploymentState.restarting ||
      DeploymentState.stopping ||
      DeploymentState.unhealthy ||
      DeploymentState.removing ||
      DeploymentState.dead ||
      DeploymentState.created ||
      DeploymentState.exited ||
      DeploymentState.paused => PillTone.alert,
    };

IconData _stateIcon(DeploymentState state) => switch (state) {
  DeploymentState.running => AppIcons.ok,
  DeploymentState.deploying ||
  DeploymentState.restarting ||
  DeploymentState.stopping => AppIcons.loading,
  DeploymentState.unhealthy => AppIcons.error,
  DeploymentState.removing => AppIcons.waiting,
  DeploymentState.dead => AppIcons.canceled,
  DeploymentState.exited => AppIcons.stopped,
  DeploymentState.paused => AppIcons.paused,
  DeploymentState.created || DeploymentState.notDeployed => AppIcons.pending,
  DeploymentState.unknown => AppIcons.unknown,
};

/// Menu groups (Lifecycle, Maintenance, Danger) valid for [state].
List<DetailActionGroup> deploymentMenuGroups(
  DeploymentState state,
  void Function(DeploymentAction action) onAction, {
  bool hasImage = true,
  bool onSwarm = false,
}) {
  if (state == DeploymentState.deploying) return const [];

  VoidCallback call(DeploymentAction a) =>
      () => onAction(a);

  final notDeployed =
      state == DeploymentState.notDeployed || state == DeploymentState.unknown;
  final up =
      state.isRunning || state.isPaused || state == DeploymentState.restarting;

  return resourceMenuGroups(
    lifecycle: [
      // Core refuses the container actions for a deployment in Swarm mode.
      if (!onSwarm) ...[
        if (state == DeploymentState.created || state == DeploymentState.exited)
          ResourceMenuItems.start(call(DeploymentAction.start)),
        if (up) ResourceMenuItems.restart(call(DeploymentAction.restart)),
        if (state.isRunning)
          ResourceMenuItems.pause(call(DeploymentAction.pause)),
        if (state.isPaused)
          ResourceMenuItems.unpause(call(DeploymentAction.unpause)),
        if (up) ResourceMenuItems.stop(call(DeploymentAction.stop)),
      ],
    ],
    maintenance: [
      if (hasImage && !onSwarm)
        ResourceMenuItems.pullImages(call(DeploymentAction.pullImages)),
      ResourceMenuItems.checkUpdates(call(DeploymentAction.checkUpdates)),
      ResourceMenuItems.redeploy(
        call(DeploymentAction.deploy),
        label: notDeployed ? 'Deploy' : 'Redeploy',
      ),
    ],
    danger: [
      if (state != DeploymentState.notDeployed)
        ResourceMenuItems.destroy(call(DeploymentAction.destroy)),
    ],
  );
}

/// Actions available for a deployment.
enum DeploymentAction {
  checkUpdates,
  deploy,

  /// Cancels the deploy in progress (Komodo 2.4+).
  cancelDeploy,
  pullImages,
  restart,
  pause,
  unpause,
  start,
  stop,
  destroy,
}
