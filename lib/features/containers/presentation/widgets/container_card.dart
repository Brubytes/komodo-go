import 'package:gap/gap.dart';
import 'package:komodo_go/composition/containers/containers_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_action_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_usage_line.dart';
import 'package:komodo_go/features/containers/data/models/container.dart';
import 'package:komodo_go/features/containers/presentation/widgets/container_card_parts.dart';
import 'package:komodo_go/shared/docker/container_health.dart';
import 'package:material_ui/material_ui.dart';

/// List row for a container. [detailed] adds networks, ports and I/O.
class ContainerCard extends StatelessWidget {
  const ContainerCard({
    required this.item,
    this.detailed = false,
    this.showServer = true,
    this.onTap,
    this.onAction,
    super.key,
  });

  final ContainerOverviewItem item;
  final bool detailed;

  /// Off when the row sits under a header naming the server.
  final bool showServer;
  final VoidCallback? onTap;
  final void Function(ContainerAction action)? onAction;

  @override
  Widget build(BuildContext context) {
    final container = item.container;
    final image = container.image ?? '';
    final stats = container.stats;
    final keyId = (container.id?.trim().isNotEmpty ?? false)
        ? container.id!.trim()
        : (container.name.trim().isNotEmpty
              ? container.name.trim()
              : 'unknown');
    final onAction = this.onAction;
    final running = container.state == ContainerState.running;
    final showMetrics =
        running && stats != null && ContainerMetricsGrid.hasData(stats);
    final status = container.status?.trim() ?? '';
    final server = showServer ? item.serverName.trim() : '';

    return ResourceCard(
      key: ValueKey('container_card_$keyId'),
      menuKey: ValueKey('container_card_menu_$keyId'),
      icon: AppIcons.containers,
      title: container.name.isEmpty ? 'Unnamed' : container.name,
      status: containerStatusSpec(container),
      details: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (server.isNotEmpty) ...[
            ResourceIconLabel(icon: AppIcons.server, label: server),
            const Gap(3),
          ],
          ResourceUsageLine(
            leading: image.isEmpty
                ? null
                : Tooltip(
                    message: image,
                    child: ResourceImageLabel(
                      image: formatContainerImage(image),
                    ),
                  ),
            cpu: showMetrics && !detailed ? stats.cpuPerc : '',
            memory: showMetrics && !detailed ? stats.memUsage : '',
          ),
          if (!running && status.isNotEmpty) ...[
            const Gap(3),
            ResourceIconLabel(icon: AppIcons.clock, label: status),
          ],
        ],
      ),
      bottom: detailed
          ? _ContainerDetails(
              container: container,
              stats: showMetrics ? stats : null,
            )
          : null,
      menuBuilder:
          onAction == null || container.state == ContainerState.removing
          ? null
          : () => containerMenuGroups(container.state, onAction),
      onTap: onTap,
    );
  }
}

class _ContainerDetails extends StatelessWidget {
  const _ContainerDetails({required this.container, required this.stats});

  final ContainerListItem container;
  final ContainerStats? stats;

  @override
  Widget build(BuildContext context) {
    final networks = container.networks;
    final ports = container.ports.map(formatContainerPort).toSet().toList();
    final stats = this.stats;
    final hasFacts = networks.isNotEmpty || ports.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasFacts)
          Wrap(
            spacing: 14,
            runSpacing: 3,
            children: [
              if (networks.isNotEmpty)
                ResourceIconLabel(
                  icon: AppIcons.network,
                  label:
                      "${networks.take(2).join(', ')}${networks.length > 2 ? '…' : ''}",
                ),
              if (ports.isNotEmpty)
                ResourceIconLabel(
                  icon: AppIcons.plug,
                  label:
                      "${ports.take(3).join(', ')}${ports.length > 3 ? ' +${ports.length - 3}' : ''}",
                ),
            ],
          ),
        if (stats != null) ...[
          if (hasFacts) const Gap(AppSpacing.md),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: ContainerMetricsGrid(stats: stats, showIo: true),
          ),
        ],
      ],
    );
  }
}

/// State of a container in the web UI's colors.
ResourceStatusSpec containerStatusSpec(ContainerListItem container) {
  final state = container.state;
  final health = state == ContainerState.running
      ? container.health
      : ContainerHealth.none;
  final (label, icon) = switch (state) {
    ContainerState.running => switch (health) {
      ContainerHealth.unhealthy => ('Unhealthy', AppIcons.error),
      ContainerHealth.starting => ('Starting', AppIcons.loading),
      _ => ('Running', AppIcons.ok),
    },
    ContainerState.dead => ('Dead', AppIcons.canceled),
    ContainerState.restarting => ('Restarting', AppIcons.loading),
    ContainerState.removing => ('Removing', AppIcons.waiting),
    ContainerState.exited => ('Exited', AppIcons.stopped),
    ContainerState.paused => ('Paused', AppIcons.paused),
    ContainerState.created => ('Created', AppIcons.pending),
    ContainerState.unknown => ('Unknown', AppIcons.unknown),
  };
  return ResourceStatusSpec(
    label: label,
    icon: icon,
    tone: switch (state) {
      ContainerState.running => switch (health) {
        ContainerHealth.unhealthy => PillTone.alert,
        ContainerHealth.starting => PillTone.warning,
        _ => PillTone.success,
      },
      ContainerState.paused => PillTone.warning,
      ContainerState.unknown => PillTone.unknown,
      ContainerState.dead ||
      ContainerState.restarting ||
      ContainerState.removing ||
      ContainerState.exited ||
      ContainerState.created => PillTone.alert,
    },
  );
}

/// Menu groups (Lifecycle, Danger) valid for [state].
List<DetailActionGroup> containerMenuGroups(
  ContainerState state,
  void Function(ContainerAction action) onAction,
) {
  VoidCallback call(ContainerAction a) =>
      () => onAction(a);

  final canStop =
      state == ContainerState.running ||
      state == ContainerState.paused ||
      state == ContainerState.restarting;
  final canRestart =
      state == ContainerState.running ||
      state == ContainerState.paused ||
      state == ContainerState.restarting ||
      state == ContainerState.exited ||
      state == ContainerState.created;
  final canStart =
      state == ContainerState.exited ||
      state == ContainerState.created ||
      state == ContainerState.dead;

  return resourceMenuGroups(
    lifecycle: [
      if (canStart) ResourceMenuItems.start(call(ContainerAction.start)),
      if (state == ContainerState.paused)
        ResourceMenuItems.unpause(call(ContainerAction.unpause)),
      if (state == ContainerState.running)
        ResourceMenuItems.pause(call(ContainerAction.pause)),
      if (canRestart) ResourceMenuItems.restart(call(ContainerAction.restart)),
      if (canStop) ResourceMenuItems.stop(call(ContainerAction.stop)),
    ],
    danger: [
      ResourceMenuItems.destroy(call(ContainerAction.remove), label: 'Remove'),
    ],
  );
}

/// Actions available for a container.
enum ContainerAction { start, restart, pause, unpause, stop, remove }
