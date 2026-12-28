import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_action_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:material_ui/material_ui.dart';

/// Card widget displaying stack information.
class StackCard extends StatelessWidget {
  const StackCard({
    required this.stack,
    required this.serverName,
    required this.displayTags,
    this.serverTone,
    this.onTap,
    this.onAction,
    this.selectionMode = false,
    this.selected = false,
    this.selectionEnabled = true,
    this.onSelectionChanged,
    this.onDisabledTap,
    super.key,
  });

  final StackListItem stack;
  final String? serverName;

  /// State of the server; colors its icon.
  final PillTone? serverTone;
  final List<String> displayTags;
  final VoidCallback? onTap;
  final void Function(StackAction action)? onAction;
  final bool selectionMode;
  final bool selected;
  final bool selectionEnabled;
  final ValueChanged<bool>? onSelectionChanged;
  final VoidCallback? onDisabledTap;

  @override
  Widget build(BuildContext context) {
    final serverLabel = (serverName ?? stack.info.serverId).trim();
    final onAction = this.onAction;

    return ResourceCard(
      key: ValueKey('stack_card_${stack.id}'),
      menuKey: ValueKey('stack_card_menu_${stack.id}'),
      title: stack.name,
      icon: AppIcons.stacks,
      status: stackStatusSpec(stack),
      meta: [
        if (serverLabel.isNotEmpty)
          ResourceIconLabel(
            icon: AppIcons.server,
            label: serverLabel,
            tone: serverTone,
          ),
        ResourceIconLabel(
          icon: stack.sourceLabel == 'Git'
              ? AppIcons.repos
              : AppIcons.notepadText,
          label: _source(stack),
        ),
      ],
      pills: [
        if (stack.template) const TextPill(label: 'Template'),
        ...resourceTagPills(displayTags),
      ],
      menuBuilder: onAction == null || stack.info.state == StackState.deploying
          ? null
          : () => stackMenuGroups(
              stack.info.state,
              onAction,
              onSwarm: stack.info.swarmId.isNotEmpty,
            ),
      onTap: onTap,
      selectionMode: selectionMode,
      selected: selected,
      selectionEnabled: selectionEnabled,
      onSelectionChanged: onSelectionChanged,
      onDisabledTap: onDisabledTap,
    );
  }
}

/// State of a stack in the web UI's colors. A pending image update turns a
/// running stack yellow and is spelled out in the note.
ResourceStatusSpec stackStatusSpec(StackListItem stack) {
  final state = stack.info.state;
  final hasUpdate = state == StackState.running && stack.hasPendingUpdate;
  return ResourceStatusSpec(
    label: state.displayName,
    icon: hasUpdate ? AppIcons.updateAvailable : _stateIcon(state),
    tone: stackStateTone(state, hasUpdate: hasUpdate),
    note: hasUpdate ? 'Update available' : null,
  );
}

/// Same mapping as the web UI: a stack that exists but isn't running is
/// critical, a stack that was never deployed or taken down is neutral.
PillTone stackStateTone(StackState state, {bool hasUpdate = false}) =>
    switch (state) {
      StackState.running => hasUpdate ? PillTone.warning : PillTone.success,
      StackState.deploying => PillTone.warning,
      StackState.down => PillTone.info,
      StackState.unknown => PillTone.unknown,
      StackState.restarting ||
      StackState.removing ||
      StackState.unhealthy ||
      StackState.dead ||
      StackState.paused ||
      StackState.stopped ||
      StackState.created => PillTone.alert,
    };

IconData _stateIcon(StackState state) => switch (state) {
  StackState.running => AppIcons.ok,
  StackState.deploying || StackState.restarting => AppIcons.loading,
  StackState.removing => AppIcons.waiting,
  StackState.unhealthy => AppIcons.error,
  StackState.dead => AppIcons.canceled,
  StackState.paused => AppIcons.paused,
  StackState.stopped => AppIcons.stopped,
  StackState.created || StackState.down => AppIcons.pending,
  StackState.unknown => AppIcons.unknown,
};

/// Menu groups (Lifecycle, Maintenance, Danger) valid for [state].
List<DetailActionGroup> stackMenuGroups(
  StackState state,
  void Function(StackAction action) onAction, {
  bool onSwarm = false,
}) {
  if (state == StackState.deploying) return const [];

  VoidCallback call(StackAction a) =>
      () => onAction(a);

  final transient =
      state == StackState.restarting || state == StackState.removing;
  final running = state == StackState.running;
  final unhealthy = state == StackState.unhealthy;
  final paused = state == StackState.paused;

  return resourceMenuGroups(
    lifecycle: [
      // Core refuses the container actions for a stack in Swarm mode.
      if (!onSwarm) ...[
        if (paused) ResourceMenuItems.unpause(call(StackAction.unpause)),
        if (!transient && !running && !unhealthy && !paused)
          ResourceMenuItems.start(call(StackAction.start)),
        if (running || unhealthy)
          ResourceMenuItems.restart(call(StackAction.restart)),
        if (running) ResourceMenuItems.pause(call(StackAction.pause)),
        if (running || unhealthy || paused)
          ResourceMenuItems.stop(call(StackAction.stop)),
      ],
    ],
    maintenance: [
      if (!onSwarm) ResourceMenuItems.pullImages(call(StackAction.pullImages)),
      ResourceMenuItems.checkUpdates(call(StackAction.checkUpdates)),
      ResourceMenuItems.deployIfChanged(call(StackAction.deployIfChanged)),
      ResourceMenuItems.redeploy(
        call(StackAction.redeploy),
        label: 'Deploy',
      ),
    ],
    danger: [ResourceMenuItems.destroy(call(StackAction.destroy))],
  );
}

String _source(StackListItem stack) {
  if (stack.sourceLabel == 'Git') {
    final repo = stack.info.linkedRepo.trim().isNotEmpty
        ? stack.info.linkedRepo.trim()
        : stack.info.repo.trim();
    final branch = stack.info.branch.trim();
    if (repo.isNotEmpty) {
      return branch.isEmpty || branch == 'main' ? repo : '$repo · $branch';
    }
    final provider = stack.info.gitProvider.trim();
    if (provider.isNotEmpty) return provider;
  }
  return stack.sourceLabel;
}

/// Actions available for a stack.
enum StackAction {
  checkUpdates,
  refreshCache,
  deployIfChanged,
  redeploy,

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
