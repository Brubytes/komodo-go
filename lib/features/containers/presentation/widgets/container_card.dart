import 'dart:async';

import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:komodo_go/composition/containers/containers_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/detail/detail_action_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/containers/data/models/container.dart';
import 'package:komodo_go/features/containers/presentation/widgets/container_card_parts.dart';
import 'package:komodo_go/shared/docker/container_health.dart';
import 'package:material_ui/material_ui.dart';

/// Compact rows disclose secondary facts individually. Detailed cards show them inline.
class ContainerCard extends StatefulWidget {
  const ContainerCard({
    required this.item,
    this.detailed = false,
    this.onTap,
    this.onAction,
    super.key,
  });

  final ContainerOverviewItem item;
  final bool detailed;
  final VoidCallback? onTap;
  final void Function(ContainerAction action)? onAction;

  @override
  State<ContainerCard> createState() => _ContainerCardState();
}

class _ContainerCardState extends State<ContainerCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final detailed = widget.detailed;
    final item = widget.item;
    final onTap = widget.onTap;
    final container = item.container;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final name = container.name.isEmpty ? 'Unnamed' : container.name;
    final image = container.image ?? '';
    final stats = container.stats;
    final keyId = (container.id?.trim().isNotEmpty ?? false)
        ? container.id!.trim()
        : (container.name.trim().isNotEmpty
              ? container.name.trim()
              : 'unknown');
    final onAction = widget.onAction;
    final menu = onAction == null || container.state == ContainerState.removing
        ? const <DetailActionGroup>[]
        : containerMenuGroups(container.state, onAction);
    final hasMenu = menu.any((g) => g.items.isNotEmpty);
    final status = containerStatusSpec(container);

    final showMetrics =
        container.state == ContainerState.running &&
        stats != null &&
        ContainerMetricsGrid.hasData(stats);
    final exitInfo = container.state == ContainerState.exited
        ? container.status?.trim()
        : null;

    final networks = container.networks;
    final hasDetails =
        image.isNotEmpty ||
        networks.isNotEmpty ||
        container.ports.isNotEmpty ||
        (showMetrics &&
            (stats.netIo.trim().isNotEmpty || stats.blockIo.trim().isNotEmpty));

    final ports = detailed || _expanded
        ? container.ports.map(formatContainerPort).toSet().toList()
        : const <String>[];
    final radius = BorderRadius.circular(AppTokens.radiusLg);

    return RepaintBoundary(
      child: AppPressable(
        enabled: onTap != null,
        child: AppCardSurface(
          key: ValueKey('container_card_$keyId'),
          padding: EdgeInsets.zero,
          child: GestureDetector(
            onLongPressStart: hasMenu
                ? (details) {
                    unawaited(HapticFeedback.selectionClick());
                    unawaited(
                      showDetailActionMenu(
                        context,
                        groups: menu,
                        position: details.globalPosition,
                      ),
                    );
                  }
                : null,
            child: Material(
              color: Colors.transparent,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                borderRadius: radius,
                child: Padding(
                  padding: detailed
                      ? const EdgeInsets.all(AppSpacing.lg)
                      : const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: detailed
                            ? CrossAxisAlignment.start
                            : CrossAxisAlignment.center,
                        children: [
                          if (detailed) ...[
                            ContainerIconTile(tone: status.tone),
                            const Gap(AppSpacing.md),
                          ],
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                top: detailed ? AppSpacing.sm : 0,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: detailed ? 2 : 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (!detailed)
                                    Text(
                                      item.serverName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          Gap(detailed ? AppSpacing.md : 8),
                          ContainerStatusPill(
                            status: status,
                            menu: menu,
                            menuKey: ValueKey('container_card_menu_$keyId'),
                          ),
                          if (!detailed && hasDetails)
                            IconButton(
                              tooltip: _expanded
                                  ? 'Collapse details'
                                  : 'Expand details',
                              onPressed: () =>
                                  setState(() => _expanded = !_expanded),
                              icon: Icon(
                                _expanded
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                              ),
                            ),
                        ],
                      ),
                      if (detailed ||
                          (_expanded &&
                              (image.isNotEmpty ||
                                  networks.isNotEmpty ||
                                  ports.isNotEmpty))) ...[
                        Gap(detailed ? AppSpacing.md : AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            if (detailed && item.serverName.isNotEmpty)
                              ContainerInfoChip(
                                icon: AppIcons.server,
                                label: item.serverName,
                              ),
                            if (image.isNotEmpty)
                              ContainerInfoChip(
                                icon: AppIcons.package,
                                label: formatContainerImage(image),
                                tooltip: image,
                              ),
                            if (detailed && networks.isNotEmpty)
                              ContainerInfoChip(
                                icon: AppIcons.network,
                                label:
                                    "${networks.take(2).join(', ')}${networks.length > 2 ? '…' : ''}",
                                tooltip: networks.join(', '),
                              )
                            else
                              for (final network in networks)
                                ContainerInfoChip(
                                  icon: AppIcons.network,
                                  label: network,
                                ),
                            for (final port in detailed ? ports.take(3) : ports)
                              ContainerInfoChip(label: port),
                            if (detailed && ports.length > 3)
                              ContainerInfoChip(
                                label: '+${ports.length - 3}',
                                tooltip: ports.skip(3).join(', '),
                              ),
                          ],
                        ),
                      ],
                      if (showMetrics) ...[
                        Gap(detailed ? AppSpacing.md : 6),
                        ContainerMetricsGrid(
                          stats: stats,
                          showIo: detailed || _expanded,
                        ),
                      ] else if (exitInfo != null && exitInfo.isNotEmpty) ...[
                        if (detailed) const Gap(AppSpacing.sm),
                        Text(
                          exitInfo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Status pill/accent for a container.
///
/// An exited container with a non-zero exit code is treated as failed.
ResourceStatusSpec containerStatusSpec(ContainerListItem container) {
  final state = container.state;
  final (label, tone, icon) = switch (state) {
    ContainerState.running => switch (container.health) {
      ContainerHealth.unhealthy => (
        'Unhealthy',
        PillTone.alert,
        AppIcons.error,
      ),
      ContainerHealth.starting => (
        'Starting',
        PillTone.warning,
        AppIcons.loading,
      ),
      _ => ('Running', PillTone.success, AppIcons.ok),
    },
    ContainerState.dead => ('Dead', PillTone.alert, AppIcons.canceled),
    ContainerState.restarting => (
      'Restarting',
      PillTone.warning,
      AppIcons.loading,
    ),
    ContainerState.removing => ('Removing', PillTone.warning, AppIcons.waiting),
    ContainerState.exited =>
      _exitedWithError(container.status)
          ? ('Exited', PillTone.alert, AppIcons.error)
          : ('Exited', PillTone.neutral, AppIcons.stopped),
    ContainerState.paused => ('Paused', PillTone.neutral, AppIcons.paused),
    ContainerState.created => ('Created', PillTone.neutral, AppIcons.pending),
    ContainerState.unknown => ('Unknown', PillTone.neutral, AppIcons.unknown),
  };
  return ResourceStatusSpec(label: label, icon: icon, tone: tone);
}

final _exitedCodePattern = RegExp(r'Exited \((\d+)\)');

bool _exitedWithError(String? status) {
  if (status == null || status.isEmpty) return false;
  final match = _exitedCodePattern.firstMatch(status);
  return match != null && match.group(1) != '0';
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
