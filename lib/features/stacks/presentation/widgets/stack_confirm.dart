import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:material_ui/material_ui.dart';

/// Whether the deployed commit is behind the repo. Like in the web UI there is
/// nothing to compare while the stack is down or its state is unknown.
bool stackGitOutOfDate({
  required StackState? state,
  required bool fromRepo,
  required String? deployedHash,
  required String? latestHash,
}) =>
    fromRepo &&
    latestHash != null &&
    deployedHash != latestHash &&
    state != null &&
    state != StackState.down &&
    state != StackState.unknown;

/// Asks before [action] when it interrupts or replaces something. Shared by
/// the list and the detail screen so both ask the same question.
///
/// Deploying asks when the stack is up (or its [state] is not loaded yet) and
/// [needsDeploy] says there is nothing new to deploy.
Future<bool> confirmStackAction(
  BuildContext context, {
  required StackAction action,
  required String name,
  required StackState? state,
  required bool needsDeploy,
}) async {
  switch (action) {
    case StackAction.redeploy:
      final up = switch (state) {
        null ||
        StackState.running ||
        StackState.unhealthy ||
        StackState.paused ||
        StackState.restarting => true,
        _ => false,
      };
      if (!up || needsDeploy) return true;
      return confirmDestructive(
        context,
        title: 'Deploy $name?',
        message: state == StackState.running
            ? 'The stack is running and has nothing new to deploy. Containers '
                  'may be recreated.'
            : 'Nothing new to deploy was found. Containers may be recreated.',
        confirmLabel: 'Deploy',
        destructive: false,
      );
    case StackAction.restart:
      return confirmDestructive(
        context,
        title: 'Restart $name?',
        message:
            'This restarts all containers of "$name". Its services are briefly unavailable.',
        confirmLabel: 'Restart',
        destructive: false,
      );
    case StackAction.stop:
      return confirmDestructive(
        context,
        title: 'Stop $name?',
        message: 'This stops all containers of "$name". Continue?',
        confirmLabel: 'Stop',
      );
    case StackAction.cancelDeploy:
      return confirmDestructive(
        context,
        title: 'Cancel deploy of $name?',
        message:
            'The deploy stops where it is: services it already replaced run '
            'the new version, others keep their old containers or stay '
            'down. Continue?',
        dismissLabel: 'Keep deploying',
        confirmLabel: 'Cancel deploy',
      );
    case StackAction.destroy:
      return confirmDestructive(
        context,
        title: 'Destroy $name?',
        message:
            'This runs docker compose down and removes the containers of '
            '"$name". Continue?',
        confirmLabel: 'Destroy',
      );
    case StackAction.checkUpdates ||
        StackAction.refreshCache ||
        StackAction.deployIfChanged ||
        StackAction.pullImages ||
        StackAction.pause ||
        StackAction.unpause ||
        StackAction.start:
      return true;
  }
}
