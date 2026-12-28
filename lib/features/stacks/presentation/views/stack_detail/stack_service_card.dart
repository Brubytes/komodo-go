import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_usage_line.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/shared/docker/container_health.dart';
import 'package:material_ui/material_ui.dart';

/// Actions available for an individual service inside a stack.
enum StackServiceAction {
  deploy,
  pull,
  start,
  restart,
  pause,
  unpause,
  stop,
  run,
  destroy,
}

/// Row for one service of a stack. Tapping it opens the service's container.
class StackServiceCard extends StatelessWidget {
  const StackServiceCard({
    required this.service,
    this.onAction,
    this.onOpenContainer,
    super.key,
  });

  final StackService service;
  final ValueChanged<StackServiceAction>? onAction;
  final VoidCallback? onOpenContainer;

  @override
  Widget build(BuildContext context) {
    final container = service.container;
    final state = container?.state.trim() ?? '';
    final containerImage = container?.image?.trim() ?? '';
    final image = containerImage.isNotEmpty ? containerImage : service.image;
    final onAction = this.onAction;
    final running = state.toLowerCase() == 'running';
    // Docker's own words, e.g. "Up 3 days" or "Exited (137) 2 hours ago".
    final dockerStatus = container?.status?.trim() ?? '';

    return ResourceCard(
      key: ValueKey('stack_service_open_container_${service.service}'),
      menuKey: ValueKey('stack_service_menu_${service.service}'),
      icon: AppIcons.services,
      title: service.service,
      status: _serviceStatus(service),
      details: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 3,
        children: [
          ResourceUsageLine(
            leading: image.isEmpty ? null : ResourceImageLabel(image: image),
            cpu: running ? container?.cpuPerc ?? '' : '',
            memory: running ? container?.memUsage ?? '' : '',
          ),
          if (dockerStatus.isNotEmpty)
            ResourceIconLabel(icon: AppIcons.clock, label: dockerStatus),
        ],
      ),
      onTap: onOpenContainer,
      menuBuilder: onAction == null
          ? null
          : () => _serviceMenuGroups(
              state.toLowerCase(),
              onAction,
              notDeployed: service.notDeployed,
            ),
    );
  }
}

/// State of the service's container in the web UI's colors; a pending image
/// update turns a running service yellow.
ResourceStatusSpec _serviceStatus(StackService service) {
  final container = service.container;
  final state = container?.state.trim().toLowerCase() ?? '';
  if (service.notDeployed || state.isEmpty) {
    return const ResourceStatusSpec(
      label: 'Not deployed',
      icon: AppIcons.pending,
      tone: PillTone.info,
    );
  }
  if (container?.health == ContainerHealth.unhealthy) {
    return const ResourceStatusSpec(
      label: 'Unhealthy',
      icon: AppIcons.error,
      tone: PillTone.alert,
    );
  }
  final hasUpdate = service.updateAvailable;
  if (state == 'running' && container?.health == ContainerHealth.starting) {
    return ResourceStatusSpec(
      label: 'Starting',
      icon: AppIcons.loading,
      tone: PillTone.warning,
      note: hasUpdate ? 'Update available' : null,
    );
  }
  return ResourceStatusSpec(
    label: '${state[0].toUpperCase()}${state.substring(1)}',
    icon: state == 'running' ? AppIcons.ok : AppIcons.stopped,
    tone: switch (state) {
      'running' => hasUpdate ? PillTone.warning : PillTone.success,
      'paused' => PillTone.warning,
      'unknown' || 'empty' => PillTone.unknown,
      _ => PillTone.alert,
    },
    note: hasUpdate ? 'Update available' : null,
  );
}

List<DetailActionGroup> _serviceMenuGroups(
  String normalizedState,
  ValueChanged<StackServiceAction> onAction, {
  bool notDeployed = false,
}) {
  VoidCallback call(StackServiceAction action) =>
      () => onAction(action);

  final running = normalizedState == 'running';
  final paused = normalizedState == 'paused';
  final restarting = normalizedState == 'restarting';

  return resourceMenuGroups(
    lifecycle: [
      if (paused) ResourceMenuItems.unpause(call(StackServiceAction.unpause)),
      // A service never deployed has no container to start: Deploy it.
      if (!running && !paused && !restarting && !notDeployed)
        ResourceMenuItems.start(call(StackServiceAction.start)),
      if (running || restarting)
        ResourceMenuItems.restart(call(StackServiceAction.restart)),
      if (running) ResourceMenuItems.pause(call(StackServiceAction.pause)),
      if (running || paused || restarting)
        ResourceMenuItems.stop(call(StackServiceAction.stop)),
    ],
    maintenance: [
      ResourceMenuItems.pullImages(call(StackServiceAction.pull)),
      ResourceMenuItems.redeploy(
        call(StackServiceAction.deploy),
        label: running ? 'Redeploy' : 'Deploy',
      ),
      DetailActionItem(
        label: 'Run command…',
        icon: AppIcons.terminal,
        onSelected: call(StackServiceAction.run),
      ),
    ],
    danger: [ResourceMenuItems.destroy(call(StackServiceAction.destroy))],
  );
}
