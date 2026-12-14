import 'package:gap/gap.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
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
    final status = container?.status?.trim() ?? '';
    final state = container?.state.trim() ?? '';
    final normalizedState = state.toLowerCase();
    final hasUpdate = service.updateAvailable;
    final health = container?.health ?? ContainerHealth.none;
    final notDeployed = service.notDeployed;
    final containerName = container?.name.trim() ?? '';
    final imageName = container?.image?.trim() ?? '';
    final onAction = this.onAction;
    final onOpenContainer = this.onOpenContainer;
    final scheme = Theme.of(context).colorScheme;

    return DetailSubCard(
      title: service.service,
      icon: hasUpdate ? AppIcons.updateAvailable : AppIcons.widgets,
      trailing: onAction == null
          ? null
          : DetailActionMenuButton(
              key: ValueKey('stack_service_menu_${service.service}'),
              tooltip: 'Service actions',
              groups: _serviceMenuGroups(
                normalizedState,
                onAction,
                notDeployed: notDeployed,
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (notDeployed)
                const StatusPill(
                  label: 'Not deployed',
                  icon: AppIcons.pending,
                  tone: PillTone.neutral,
                )
              else if (hasUpdate)
                const StatusPill(
                  label: 'Update available',
                  icon: AppIcons.updateAvailable,
                  tone: PillTone.warning,
                )
              else
                const StatusPill(
                  label: 'Up to date',
                  icon: AppIcons.ok,
                  tone: PillTone.success,
                ),
              if (state.isNotEmpty) ValuePill(label: 'State', value: state),
              if (health == ContainerHealth.unhealthy)
                const StatusPill(
                  label: 'Unhealthy',
                  icon: AppIcons.error,
                  tone: PillTone.alert,
                )
              else if (health.isReported)
                ValuePill(label: 'Health', value: health.name),
              if (status.isNotEmpty) ValuePill(label: 'Status', value: status),
            ],
          ),
          if (imageName.isNotEmpty || containerName.isNotEmpty) ...[
            const Gap(12),
            if (containerName.isNotEmpty)
              if (onOpenContainer == null)
                DetailKeyValueRow(
                  label: 'Container',
                  value: containerName,
                  bottomPadding: imageName.isEmpty ? 0 : 8,
                )
              else
                Padding(
                  padding: EdgeInsets.only(bottom: imageName.isEmpty ? 0 : 8),
                  child: InkWell(
                    key: ValueKey(
                      'stack_service_open_container_${service.service}',
                    ),
                    onTap: onOpenContainer,
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Container',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Flexible(
                                  child: Text(
                                    containerName,
                                    textAlign: TextAlign.end,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: scheme.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                                const Gap(4),
                                Icon(
                                  AppIcons.externalLink,
                                  size: 14,
                                  color: scheme.primary,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            if (imageName.isNotEmpty)
              DetailKeyValueRow(
                label: 'Image',
                value: imageName,
                bottomPadding: 0,
              ),
          ],
        ],
      ),
    );
  }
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
