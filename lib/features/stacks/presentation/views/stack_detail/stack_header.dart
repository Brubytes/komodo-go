import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_confirm.dart';
import 'package:material_ui/material_ui.dart';

/// App bar status for a stack: its state, and whether an update is waiting.
MainAppBarStatus? stackAppBarStatus({
  required StackListItem? listItem,
  int? updateCount,
}) {
  if (listItem == null) return null;
  final state = listItem.info.state;
  final hasUpdate =
      state == StackState.running &&
      (updateCount == null ? listItem.hasPendingUpdate : updateCount > 0);
  return MainAppBarStatus(
    label: state.displayName,
    detail: hasUpdate ? 'Update available' : null,
    tone: stackStateTone(state, hasUpdate: hasUpdate),
  );
}

/// Whether a deploy would change something (new commits, missing project or
/// updatable images). Drives the primary action in the stack action bar.
bool stackNeedsDeploy({
  required KomodoStack stack,
  required StackListItem? listItem,
  required int? updateCount,
}) {
  return _gitOutOfDate(stack, listItem) ||
      (listItem?.info.projectMissing ?? false) ||
      (updateCount ?? 0) > 0;
}

bool _gitOutOfDate(KomodoStack stack, StackListItem? listItem) {
  final config = stack.config;
  return stackGitOutOfDate(
    state: listItem?.info.state,
    fromRepo:
        !config.filesOnHost &&
        (config.linkedRepo.trim().isNotEmpty || config.repo.trim().isNotEmpty),
    deployedHash: stack.info.deployedHash,
    latestHash: stack.info.latestHash,
  );
}

class StackHeader extends StatelessWidget {
  const StackHeader({
    required this.stack,
    required this.listItem,
    required this.serviceCount,
    required this.serverName,
    required this.sourceLabel,
    required this.sourceIcon,
    required this.displayTags,
    required this.onAction,
    this.serverTone,
    this.onServerTap,
    this.onSourceTap,
    super.key,
  });

  final KomodoStack stack;
  final StackListItem? listItem;
  final int? serviceCount;
  final String? serverName;
  final PillTone? serverTone;
  final String sourceLabel;
  final IconData sourceIcon;
  final List<String> displayTags;
  final ValueChanged<StackAction> onAction;
  final VoidCallback? onServerTap;
  final VoidCallback? onSourceTap;

  @override
  Widget build(BuildContext context) {
    final config = stack.config;
    final info = stack.info;

    final projectMissing = listItem?.info.projectMissing ?? false;
    final missingCount = info.missingFiles.length;
    final runDirectory = config.runDirectory.trim();

    return DetailResourceHeader(
      banner: _banner(
        state: listItem?.info.state,
        projectMissing: projectMissing,
        missingCount: missingCount,
        gitOutOfDate: _gitOutOfDate(stack, listItem),
        onSwarm: listItem?.info.swarmId.isNotEmpty ?? false,
      ),
      facts: [
        if (config.serverId.isNotEmpty)
          DetailFact(
            icon: AppIcons.server,
            label: 'Server',
            value: serverName ?? config.serverId,
            tone: serverTone,
            onTap: onServerTap,
          ),
        DetailFact(
          icon: sourceIcon,
          label: 'Source',
          value: sourceLabel,
          onTap: onSourceTap,
        ),
        if (runDirectory.isNotEmpty)
          DetailFact(
            icon: AppIcons.folder,
            label: 'Directory',
            value: _formatDirectory(runDirectory),
            fullValue: runDirectory,
          ),
        if (serviceCount != null)
          DetailFact(
            icon: AppIcons.services,
            label: 'Services',
            value: '$serviceCount Service${serviceCount == 1 ? '' : 's'}',
          ),
      ],
      tags: displayTags,
      description: stack.description,
    );
  }

  Widget? _banner({
    required StackState? state,
    required bool projectMissing,
    required int missingCount,
    required bool gitOutOfDate,
    required bool onSwarm,
  }) {
    if (state == StackState.deploying) return null;
    if (state == StackState.unhealthy) {
      return DetailAttentionBanner(
        icon: AppIcons.error,
        message: 'Stack is unhealthy',
        tone: PillTone.alert,
        actionLabel: onSwarm ? null : 'Restart',
        onAction: onSwarm ? null : () => onAction(StackAction.restart),
      );
    }
    if (projectMissing) {
      return DetailAttentionBanner(
        icon: AppIcons.warning,
        message: 'Compose project is missing',
        actionLabel: 'Deploy',
        onAction: () => onAction(StackAction.redeploy),
      );
    }
    if (missingCount > 0) {
      return DetailAttentionBanner(
        icon: AppIcons.warning,
        message:
            '$missingCount compose file${missingCount == 1 ? '' : 's'} '
            'missing',
      );
    }
    if (gitOutOfDate) {
      return DetailAttentionBanner(
        icon: AppIcons.warning,
        message: 'Repo has new commits',
        actionLabel: 'Deploy',
        onAction: () => onAction(StackAction.deployIfChanged),
      );
    }
    return null;
  }

  String _formatDirectory(String path) {
    final normalized = path.replaceAll(r'\', '/');
    final parts = normalized
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .toList();
    if (parts.length <= 2) return normalized;
    return '…/${parts.sublist(parts.length - 2).join('/')}';
  }
}
