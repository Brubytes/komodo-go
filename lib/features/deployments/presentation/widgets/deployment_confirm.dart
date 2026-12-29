import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/presentation/widgets/deployment_card.dart';
import 'package:material_ui/material_ui.dart';

/// Asks before [action] when it interrupts or replaces something. Shared by
/// the list and the detail screen so both ask the same question.
///
/// A deploy recreates the container, so it asks whenever one is up.
Future<bool> confirmDeploymentAction(
  BuildContext context, {
  required DeploymentAction action,
  required String name,
  required DeploymentState state,
}) async {
  switch (action) {
    case DeploymentAction.deploy:
      final up =
          state.isRunning ||
          state.isPaused ||
          state == DeploymentState.restarting;
      if (!up) return true;
      return confirmDestructive(
        context,
        title: 'Redeploy $name?',
        message:
            'This replaces the current container of "$name" with a new one. '
            'Continue?',
        confirmLabel: 'Redeploy',
        destructive: false,
      );
    case DeploymentAction.restart:
      return confirmDestructive(
        context,
        title: 'Restart $name?',
        message:
            'This restarts the container of "$name". It is briefly unavailable.',
        confirmLabel: 'Restart',
        destructive: false,
      );
    case DeploymentAction.stop:
      return confirmDestructive(
        context,
        title: 'Stop $name?',
        message: 'This stops the container of "$name". Continue?',
        confirmLabel: 'Stop',
      );
    case DeploymentAction.cancelDeploy:
      return confirmDestructive(
        context,
        title: 'Cancel deploy of $name?',
        message:
            'The deploy stops where it is. If the old container was already '
            'removed, "$name" stays down until the next deploy. Continue?',
        dismissLabel: 'Keep deploying',
        confirmLabel: 'Cancel deploy',
      );
    case DeploymentAction.destroy:
      return confirmDestructive(
        context,
        title: 'Destroy $name?',
        message: 'This stops and removes the container of "$name". Continue?',
        confirmLabel: 'Destroy',
      );
    case DeploymentAction.checkUpdates ||
        DeploymentAction.pullImages ||
        DeploymentAction.start ||
        DeploymentAction.pause ||
        DeploymentAction.unpause:
      return true;
  }
}
