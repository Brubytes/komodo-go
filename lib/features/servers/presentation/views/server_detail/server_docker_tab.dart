import 'dart:async';
import 'dart:convert';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/utils/byte_format.dart';
import 'package:komodo_go/core/utils/relative_time.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/segmented/app_segmented_control.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/servers/data/models/server_docker.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:material_ui/material_ui.dart';

enum ServerDockerSection { images, volumes, networks }

/// Docker resources browser tab for server details: Images, Volumes, and
/// Networks with tap-to-inspect sheets, image layer history, network creation,
/// and delete/prune shortcuts.
class ServerDockerTab extends ConsumerStatefulWidget {
  const ServerDockerTab({
    required this.serverId,
    required this.serverName,
    required this.showProgress,
    required this.onPrune,
    required this.onCreateNetwork,
    required this.onDeleteImage,
    required this.onDeleteVolume,
    required this.onDeleteNetwork,
    super.key,
  });

  final String serverId;
  final String serverName;
  final bool showProgress;
  final Future<void> Function(ServerPruneKind kind) onPrune;
  final Future<void> Function() onCreateNetwork;
  final Future<void> Function(DockerImageListItem image) onDeleteImage;
  final Future<void> Function(DockerVolumeListItem volume) onDeleteVolume;
  final Future<void> Function(DockerNetworkListItem network) onDeleteNetwork;

  @override
  ConsumerState<ServerDockerTab> createState() => _ServerDockerTabState();
}

class _ServerDockerTabState extends ConsumerState<ServerDockerTab> {
  ServerDockerSection _section = ServerDockerSection.images;

  @override
  Widget build(BuildContext context) {
    final imagesAsync = ref.watch(serverImagesProvider(widget.serverId));
    final volumesAsync = ref.watch(serverVolumesProvider(widget.serverId));
    final networksAsync = ref.watch(serverNetworksProvider(widget.serverId));
    final actionBusy = ref.watch(serverActionsProvider).isLoading;

    String segmentLabel(String title, int? count) =>
        count == null ? title : '$title ($count)';

    return DetailSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSegmentedControl<ServerDockerSection>(
            segments: [
              AppSegmentOption(
                value: ServerDockerSection.images,
                label: segmentLabel('Images', imagesAsync.value?.length),
              ),
              AppSegmentOption(
                value: ServerDockerSection.volumes,
                label: segmentLabel('Volumes', volumesAsync.value?.length),
              ),
              AppSegmentOption(
                value: ServerDockerSection.networks,
                label: segmentLabel('Networks', networksAsync.value?.length),
              ),
            ],
            value: _section,
            onChanged: (section) => setState(() => _section = section),
          ),
          const Gap(AppSpacing.md),
          switch (_section) {
            ServerDockerSection.images => _ImagesSection(
              serverId: widget.serverId,
              actionBusy: actionBusy,
              imagesAsync: imagesAsync,
              showProgress: widget.showProgress,
              onRetry: () =>
                  ref.invalidate(serverImagesProvider(widget.serverId)),
              onPrune: () => widget.onPrune(ServerPruneKind.images),
              onDelete: widget.onDeleteImage,
            ),
            ServerDockerSection.volumes => _VolumesSection(
              serverId: widget.serverId,
              actionBusy: actionBusy,
              volumesAsync: volumesAsync,
              showProgress: widget.showProgress,
              onRetry: () =>
                  ref.invalidate(serverVolumesProvider(widget.serverId)),
              onPrune: () => widget.onPrune(ServerPruneKind.volumes),
              onDelete: widget.onDeleteVolume,
            ),
            ServerDockerSection.networks => _NetworksSection(
              serverId: widget.serverId,
              actionBusy: actionBusy,
              networksAsync: networksAsync,
              showProgress: widget.showProgress,
              onRetry: () =>
                  ref.invalidate(serverNetworksProvider(widget.serverId)),
              onCreateNetwork: widget.onCreateNetwork,
              onPrune: () => widget.onPrune(ServerPruneKind.networks),
              onDelete: widget.onDeleteNetwork,
            ),
          },
        ],
      ),
    );
  }
}

class _ImagesSection extends StatelessWidget {
  const _ImagesSection({
    required this.serverId,
    required this.actionBusy,
    required this.imagesAsync,
    required this.showProgress,
    required this.onRetry,
    required this.onPrune,
    required this.onDelete,
  });

  final String serverId;
  final bool actionBusy;
  final AsyncValue<List<DockerImageListItem>> imagesAsync;
  final bool showProgress;
  final VoidCallback onRetry;
  final Future<void> Function() onPrune;
  final Future<void> Function(DockerImageListItem image) onDelete;

  @override
  Widget build(BuildContext context) {
    return AsyncContent<List<DockerImageListItem>>(
      value: imagesAsync,
      errorTitle: 'Docker images unavailable',
      onRetry: onRetry,
      showProgress: showProgress,
      skeletonBuilder: (_) => const DetailTabSkeleton(count: 2),
      builder: (context, images) {
        final totalBytes = images.fold<int>(
          0,
          (sum, img) => sum + (img.size ?? 0),
        );
        final unusedCount = images.where((img) => !img.inUse).length;
        final sorted = [...images]
          ..sort((a, b) => (b.size ?? 0).compareTo(a.size ?? 0));

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionToolbar(
              pills: [
                ValuePill(label: 'Total', value: formatBytes(totalBytes)),
                if (unusedCount > 0)
                  TextPill(
                    label: '$unusedCount unused',
                    tone: PillTone.warning,
                  ),
              ],
              actions: [
                OutlinedButton.icon(
                  style: _compactToolbarButtonStyle(),
                  onPressed: actionBusy ? null : () => unawaited(onPrune()),
                  icon: const Icon(AppIcons.maintenance, size: 15),
                  label: const Text('Prune'),
                ),
              ],
            ),
            const Gap(AppSpacing.sm),
            if (sorted.isEmpty)
              const _EmptyDockerNotice(
                icon: AppIcons.package,
                message: 'No Docker images found on this server.',
              )
            else
              for (final image in sorted) ...[
                _ImageTile(
                  image: image,
                  onInspect: () => _showImageInspectSheet(
                    context,
                    serverId: serverId,
                    image: image,
                    onDelete: onDelete,
                  ),
                  onDelete: actionBusy
                      ? null
                      : () => unawaited(onDelete(image)),
                ),
                const Gap(AppSpacing.sm),
              ],
          ],
        );
      },
    );
  }
}

class _VolumesSection extends StatelessWidget {
  const _VolumesSection({
    required this.serverId,
    required this.actionBusy,
    required this.volumesAsync,
    required this.showProgress,
    required this.onRetry,
    required this.onPrune,
    required this.onDelete,
  });

  final String serverId;
  final bool actionBusy;
  final AsyncValue<List<DockerVolumeListItem>> volumesAsync;
  final bool showProgress;
  final VoidCallback onRetry;
  final Future<void> Function() onPrune;
  final Future<void> Function(DockerVolumeListItem volume) onDelete;

  @override
  Widget build(BuildContext context) {
    return AsyncContent<List<DockerVolumeListItem>>(
      value: volumesAsync,
      errorTitle: 'Docker volumes unavailable',
      onRetry: onRetry,
      showProgress: showProgress,
      skeletonBuilder: (_) => const DetailTabSkeleton(count: 2),
      builder: (context, volumes) {
        final unusedCount = volumes.where((v) => !v.inUse).length;
        final sorted = [...volumes]
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionToolbar(
              pills: [
                ValuePill(label: 'Volumes', value: '${volumes.length}'),
                if (unusedCount > 0)
                  TextPill(
                    label: '$unusedCount unused',
                    tone: PillTone.warning,
                  ),
              ],
              actions: [
                OutlinedButton.icon(
                  style: _compactToolbarButtonStyle(),
                  onPressed: actionBusy ? null : () => unawaited(onPrune()),
                  icon: const Icon(AppIcons.maintenance, size: 15),
                  label: const Text('Prune'),
                ),
              ],
            ),
            const Gap(AppSpacing.sm),
            if (sorted.isEmpty)
              const _EmptyDockerNotice(
                icon: AppIcons.hardDrive,
                message: 'No Docker volumes found on this server.',
              )
            else
              for (final volume in sorted) ...[
                _VolumeTile(
                  volume: volume,
                  onInspect: () => _showVolumeInspectSheet(
                    context,
                    serverId: serverId,
                    volume: volume,
                    onDelete: onDelete,
                  ),
                  onDelete: actionBusy
                      ? null
                      : () => unawaited(onDelete(volume)),
                ),
                const Gap(AppSpacing.sm),
              ],
          ],
        );
      },
    );
  }
}

class _NetworksSection extends StatelessWidget {
  const _NetworksSection({
    required this.serverId,
    required this.actionBusy,
    required this.networksAsync,
    required this.showProgress,
    required this.onRetry,
    required this.onCreateNetwork,
    required this.onPrune,
    required this.onDelete,
  });

  final String serverId;
  final bool actionBusy;
  final AsyncValue<List<DockerNetworkListItem>> networksAsync;
  final bool showProgress;
  final VoidCallback onRetry;
  final Future<void> Function() onCreateNetwork;
  final Future<void> Function() onPrune;
  final Future<void> Function(DockerNetworkListItem network) onDelete;

  @override
  Widget build(BuildContext context) {
    return AsyncContent<List<DockerNetworkListItem>>(
      value: networksAsync,
      errorTitle: 'Docker networks unavailable',
      onRetry: onRetry,
      showProgress: showProgress,
      skeletonBuilder: (_) => const DetailTabSkeleton(count: 2),
      builder: (context, networks) {
        final customCount = networks.where((n) => !n.isBuiltIn).length;
        final sorted = [...networks]
          ..sort((a, b) {
            if (a.isBuiltIn != b.isBuiltIn) return a.isBuiltIn ? 1 : -1;
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionToolbar(
              pills: [
                ValuePill(label: 'Custom', value: '$customCount'),
              ],
              actions: [
                FilledButton.tonalIcon(
                  style: _compactToolbarButtonStyle(),
                  onPressed: actionBusy
                      ? null
                      : () => unawaited(onCreateNetwork()),
                  icon: const Icon(AppIcons.add, size: 15),
                  label: const Text('New'),
                ),
                OutlinedButton.icon(
                  style: _compactToolbarButtonStyle(),
                  onPressed: actionBusy ? null : () => unawaited(onPrune()),
                  icon: const Icon(AppIcons.maintenance, size: 15),
                  label: const Text('Prune'),
                ),
              ],
            ),
            const Gap(AppSpacing.sm),
            if (sorted.isEmpty)
              const _EmptyDockerNotice(
                icon: AppIcons.network,
                message: 'No Docker networks found on this server.',
              )
            else
              for (final network in sorted) ...[
                _NetworkTile(
                  network: network,
                  onInspect: () => _showNetworkInspectSheet(
                    context,
                    serverId: serverId,
                    network: network,
                    onDelete: onDelete,
                  ),
                  deleteEnabled: !actionBusy,
                  onDelete: network.isBuiltIn
                      ? null
                      : () => unawaited(onDelete(network)),
                ),
                const Gap(AppSpacing.sm),
              ],
          ],
        );
      },
    );
  }
}

class _SectionToolbar extends StatelessWidget {
  const _SectionToolbar({required this.pills, required this.actions});

  final List<Widget> pills;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: pills,
        ),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: actions,
        ),
      ],
    );
  }
}

class _EmptyDockerNotice extends StatelessWidget {
  const _EmptyDockerNotice({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppCardSurface(
      child: Row(
        children: [
          Icon(icon, color: scheme.onSurfaceVariant, size: 20),
          const Gap(AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageTile extends StatelessWidget {
  const _ImageTile({
    required this.image,
    required this.onInspect,
    required this.onDelete,
  });

  final DockerImageListItem image;
  final VoidCallback onInspect;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final metaParts = <String>[
      if (image.size != null) formatBytes(image.size!),
      if (image.shortId.isNotEmpty) image.shortId,
      if (image.created != null && image.created! > 0)
        formatTimeAgo(image.created!),
    ];

    return AppCardSurface(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        onTap: onInspect,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(AppIcons.package, size: 18, color: scheme.primary),
              ),
              const Gap(AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      image.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Gap(4),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _MiniBadge(
                          label: image.inUse
                              ? 'In use'
                              : (image.isDangling ? 'Dangling' : 'Unused'),
                          tone: image.inUse
                              ? PillTone.success
                              : (image.isDangling
                                    ? PillTone.warning
                                    : PillTone.neutral),
                        ),
                        if (metaParts.isNotEmpty)
                          Text(
                            metaParts.join(' · '),
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Delete image',
                icon: Icon(
                  AppIcons.delete,
                  size: 18,
                  color: image.inUse || onDelete == null
                      ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
                      : scheme.error,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VolumeTile extends StatelessWidget {
  const _VolumeTile({
    required this.volume,
    required this.onInspect,
    required this.onDelete,
  });

  final DockerVolumeListItem volume;
  final VoidCallback onInspect;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final metaParts = <String>[
      if (volume.driver.isNotEmpty) volume.driver,
      if (volume.scope.isNotEmpty) volume.scope,
      if (volume.size != null) formatBytes(volume.size!),
    ];

    return AppCardSurface(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        onTap: onInspect,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  AppIcons.hardDrive,
                  size: 18,
                  color: scheme.primary,
                ),
              ),
              const Gap(AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      volume.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Gap(4),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _MiniBadge(
                          label: volume.inUse ? 'In use' : 'Unused',
                          tone: volume.inUse
                              ? PillTone.success
                              : PillTone.neutral,
                        ),
                        if (metaParts.isNotEmpty)
                          Text(
                            metaParts.join(' · '),
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                    if (volume.mountpoint.isNotEmpty) ...[
                      const Gap(2),
                      Text(
                        volume.mountpoint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Delete volume',
                icon: Icon(
                  AppIcons.delete,
                  size: 18,
                  color: volume.inUse || onDelete == null
                      ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
                      : scheme.error,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NetworkTile extends StatelessWidget {
  const _NetworkTile({
    required this.network,
    required this.onInspect,
    required this.onDelete,
    this.deleteEnabled = true,
  });

  final DockerNetworkListItem network;
  final VoidCallback onInspect;
  final VoidCallback? onDelete;
  final bool deleteEnabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final metaParts = <String>[
      if (network.driver.isNotEmpty) network.driver,
      if (network.scope.isNotEmpty) network.scope,
      if (network.ipamSubnet != null) network.ipamSubnet!,
    ];

    return AppCardSurface(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        onTap: onInspect,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(AppIcons.network, size: 18, color: scheme.primary),
              ),
              const Gap(AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      network.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Gap(4),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (network.inUse)
                          const _MiniBadge(
                            label: 'In use',
                            tone: PillTone.success,
                          ),
                        if (network.isBuiltIn)
                          const _MiniBadge(
                            label: 'Built-in',
                            tone: PillTone.neutral,
                          ),
                        if (network.internal)
                          const _MiniBadge(
                            label: 'Internal',
                            tone: PillTone.warning,
                          ),
                        if (network.enableIpv6)
                          const _MiniBadge(
                            label: 'IPv6',
                            tone: PillTone.neutral,
                          ),
                        if (metaParts.isNotEmpty)
                          Text(
                            metaParts.join(' · '),
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Delete network',
                  icon: Icon(
                    AppIcons.delete,
                    size: 18,
                    color: network.inUse || !deleteEnabled
                        ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
                        : scheme.error,
                  ),
                  onPressed: deleteEnabled ? onDelete : null,
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: Icon(
                    AppIcons.chevron,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({required this.label, required this.tone});

  final String label;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = pillToneForeground(scheme, tone);
    final bg = fg.withValues(alpha: 0.14);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

Future<void> _showImageInspectSheet(
  BuildContext context, {
  required String serverId,
  required DockerImageListItem image,
  required Future<void> Function(DockerImageListItem image) onDelete,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ImageInspectSheet(
      serverId: serverId,
      image: image,
      onDelete: onDelete,
    ),
  );
}

class _ImageInspectSheet extends ConsumerWidget {
  const _ImageInspectSheet({
    required this.serverId,
    required this.image,
    required this.onDelete,
  });

  final String serverId;
  final DockerImageListItem image;
  final Future<void> Function(DockerImageListItem image) onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actionBusy = ref.watch(serverActionsProvider).isLoading;
    final identifier = image.apiIdentifier;
    final inspectionAsync = ref.watch(
      serverImageInspectionProvider(serverId: serverId, image: identifier),
    );
    final historyAsync = ref.watch(
      serverImageHistoryProvider(serverId: serverId, image: identifier),
    );

    return _InspectSheetScaffold(
      deleteEnabled: !actionBusy,
      icon: AppIcons.package,
      title: image.displayName,
      subtitle: image.shortId.isNotEmpty ? 'sha256:${image.shortId}' : null,
      onDelete: () {
        Navigator.of(context).pop();
        unawaited(onDelete(image));
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AsyncContent<DockerImageInspection?>(
            value: inspectionAsync,
            errorTitle: 'Image inspection unavailable',
            onRetry: () => ref.invalidate(
              serverImageInspectionProvider(
                serverId: serverId,
                image: identifier,
              ),
            ),
            skeletonBuilder: (_) => const DetailTabSkeleton(count: 1),
            builder: (context, inspection) {
              if (inspection == null) {
                return const _EmptyDockerNotice(
                  icon: AppIcons.package,
                  message: 'Image details unavailable.',
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DetailSubCard(
                    title: 'Overview',
                    icon: AppIcons.info,
                    child: Column(
                      children: [
                        DetailKeyValueRow(
                          label: 'ID',
                          value: inspection.id.isNotEmpty ? inspection.id : '—',
                        ),
                        DetailKeyValueRow(
                          label: 'Platform',
                          value: inspection.platformDisplay,
                        ),
                        DetailKeyValueRow(
                          label: 'Size',
                          value: inspection.size != null
                              ? formatBytes(inspection.size!)
                              : '—',
                        ),
                        DetailKeyValueRow(
                          label: 'Created',
                          value: _formatIsoTimestamp(inspection.created),
                        ),
                        if (inspection.graphDriverName.isNotEmpty)
                          DetailKeyValueRow(
                            label: 'Graph driver',
                            value: inspection.graphDriverName,
                          ),
                        if (inspection.workingDir.isNotEmpty)
                          DetailKeyValueRow(
                            label: 'Workdir',
                            value: inspection.workingDir,
                          ),
                        if (inspection.user.isNotEmpty)
                          DetailKeyValueRow(
                            label: 'User',
                            value: inspection.user,
                          ),
                        if (inspection.entrypoint.isNotEmpty)
                          DetailKeyValueRow(
                            label: 'Entrypoint',
                            value: inspection.entrypoint.join(' '),
                          ),
                        if (inspection.cmd.isNotEmpty)
                          DetailKeyValueRow(
                            label: 'Command',
                            value: inspection.cmd.join(' '),
                          ),
                        if (inspection.exposedPorts.isNotEmpty)
                          DetailKeyValueRow(
                            label: 'Exposed ports',
                            value: inspection.exposedPorts.join(', '),
                          ),
                        if (inspection.volumes.isNotEmpty)
                          DetailKeyValueRow(
                            label: 'Volumes',
                            value: inspection.volumes.join(', '),
                          ),
                      ],
                    ),
                  ),
                  if (inspection.env.isNotEmpty) ...[
                    const Gap(AppSpacing.sm),
                    DetailSubCard(
                      title: 'Environment (${inspection.env.length})',
                      icon: AppIcons.code,
                      collapsible: true,
                      initiallyExpanded: false,
                      child: DetailCodeBlock(code: inspection.env.join('\n')),
                    ),
                  ],
                  if (inspection.labels.isNotEmpty) ...[
                    const Gap(AppSpacing.sm),
                    DetailSubCard(
                      title: 'Labels (${inspection.labels.length})',
                      icon: AppIcons.tag,
                      collapsible: true,
                      initiallyExpanded: false,
                      child: Column(
                        children: [
                          for (final entry in inspection.labels.entries)
                            DetailKeyValueRow(
                              label: entry.key,
                              value: entry.value,
                            ),
                        ],
                      ),
                    ),
                  ],
                  const Gap(AppSpacing.sm),
                  _ImageHistoryCard(
                    historyAsync: historyAsync,
                    onRetry: () => ref.invalidate(
                      serverImageHistoryProvider(
                        serverId: serverId,
                        image: identifier,
                      ),
                    ),
                  ),
                  const Gap(AppSpacing.sm),
                  _RawJsonExpansion(raw: inspection.raw),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ImageHistoryCard extends StatelessWidget {
  const _ImageHistoryCard({required this.historyAsync, required this.onRetry});

  final AsyncValue<List<DockerImageHistoryEntry>> historyAsync;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final count = historyAsync.value?.length;

    return DetailSubCard(
      title: count == null ? 'Layer history' : 'Layer history ($count)',
      icon: AppIcons.history,
      child: AsyncContent<List<DockerImageHistoryEntry>>(
        value: historyAsync,
        errorTitle: 'Layer history unavailable',
        onRetry: onRetry,
        showProgress: false,
        skeletonBuilder: (_) => const DetailTabSkeleton(count: 1),
        builder: (context, history) {
          if (history.isEmpty) {
            return Text(
              'No layer history reported.',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < history.length; i++) ...[
                if (i > 0) const Divider(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            history[i].createdBy.trim().isNotEmpty
                                ? history[i].createdBy.trim()
                                : history[i].id,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                            ),
                          ),
                          if (history[i].created != null &&
                              history[i].created! > 0) ...[
                            const Gap(2),
                            Text(
                              formatTimeAgo(history[i].created!),
                              style: textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Gap(AppSpacing.sm),
                    _MiniBadge(
                      label: formatBytes(history[i].size),
                      tone: history[i].size > 0
                          ? PillTone.warning
                          : PillTone.neutral,
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

Future<void> _showVolumeInspectSheet(
  BuildContext context, {
  required String serverId,
  required DockerVolumeListItem volume,
  required Future<void> Function(DockerVolumeListItem volume) onDelete,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _VolumeInspectSheet(
      serverId: serverId,
      volume: volume,
      onDelete: onDelete,
    ),
  );
}

class _VolumeInspectSheet extends ConsumerWidget {
  const _VolumeInspectSheet({
    required this.serverId,
    required this.volume,
    required this.onDelete,
  });

  final String serverId;
  final DockerVolumeListItem volume;
  final Future<void> Function(DockerVolumeListItem volume) onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actionBusy = ref.watch(serverActionsProvider).isLoading;
    final inspectionAsync = ref.watch(
      serverVolumeInspectionProvider(serverId: serverId, volume: volume.name),
    );

    return _InspectSheetScaffold(
      deleteEnabled: !actionBusy,
      icon: AppIcons.hardDrive,
      title: volume.name,
      subtitle: volume.driver.isNotEmpty ? '${volume.driver} driver' : null,
      onDelete: () {
        Navigator.of(context).pop();
        unawaited(onDelete(volume));
      },
      child: AsyncContent<DockerVolumeInspection?>(
        value: inspectionAsync,
        errorTitle: 'Volume inspection unavailable',
        onRetry: () => ref.invalidate(
          serverVolumeInspectionProvider(
            serverId: serverId,
            volume: volume.name,
          ),
        ),
        skeletonBuilder: (_) => const DetailTabSkeleton(count: 1),
        builder: (context, inspection) {
          if (inspection == null) {
            return const _EmptyDockerNotice(
              icon: AppIcons.hardDrive,
              message: 'Volume details unavailable.',
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DetailSubCard(
                title: 'Overview',
                icon: AppIcons.info,
                child: Column(
                  children: [
                    DetailKeyValueRow(label: 'Name', value: inspection.name),
                    DetailKeyValueRow(
                      label: 'Driver',
                      value: inspection.driver.isNotEmpty
                          ? inspection.driver
                          : '—',
                    ),
                    DetailKeyValueRow(
                      label: 'Scope',
                      value: inspection.scope.isNotEmpty
                          ? inspection.scope
                          : '—',
                    ),
                    DetailKeyValueRow(
                      label: 'Mountpoint',
                      value: inspection.mountpoint.isNotEmpty
                          ? inspection.mountpoint
                          : '—',
                    ),
                    DetailKeyValueRow(
                      label: 'Created',
                      value: _formatIsoTimestamp(inspection.createdAt),
                    ),
                    if (inspection.usageSize != null)
                      DetailKeyValueRow(
                        label: 'Usage size',
                        value: formatBytes(inspection.usageSize!),
                      ),
                    if (inspection.usageRefCount != null)
                      DetailKeyValueRow(
                        label: 'Container refs',
                        value: '${inspection.usageRefCount}',
                      ),
                  ],
                ),
              ),
              if (inspection.options.isNotEmpty) ...[
                const Gap(AppSpacing.sm),
                DetailSubCard(
                  title: 'Options (${inspection.options.length})',
                  icon: AppIcons.settings,
                  child: Column(
                    children: [
                      for (final entry in inspection.options.entries)
                        DetailKeyValueRow(
                          label: entry.key,
                          value: entry.value,
                        ),
                    ],
                  ),
                ),
              ],
              if (inspection.labels.isNotEmpty) ...[
                const Gap(AppSpacing.sm),
                DetailSubCard(
                  title: 'Labels (${inspection.labels.length})',
                  icon: AppIcons.tag,
                  collapsible: true,
                  initiallyExpanded: false,
                  child: Column(
                    children: [
                      for (final entry in inspection.labels.entries)
                        DetailKeyValueRow(
                          label: entry.key,
                          value: entry.value,
                        ),
                    ],
                  ),
                ),
              ],
              const Gap(AppSpacing.sm),
              _RawJsonExpansion(raw: inspection.raw),
            ],
          );
        },
      ),
    );
  }
}

Future<void> _showNetworkInspectSheet(
  BuildContext context, {
  required String serverId,
  required DockerNetworkListItem network,
  required Future<void> Function(DockerNetworkListItem network) onDelete,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _NetworkInspectSheet(
      serverId: serverId,
      network: network,
      onDelete: onDelete,
    ),
  );
}

class _NetworkInspectSheet extends ConsumerWidget {
  const _NetworkInspectSheet({
    required this.serverId,
    required this.network,
    required this.onDelete,
  });

  final String serverId;
  final DockerNetworkListItem network;
  final Future<void> Function(DockerNetworkListItem network) onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actionBusy = ref.watch(serverActionsProvider).isLoading;
    final inspectionAsync = ref.watch(
      serverNetworkInspectionProvider(
        serverId: serverId,
        network: network.name,
      ),
    );

    return _InspectSheetScaffold(
      deleteEnabled: !actionBusy,
      icon: AppIcons.network,
      title: network.name,
      subtitle: network.shortId.isNotEmpty ? network.shortId : null,
      onDelete: network.isBuiltIn
          ? null
          : () {
              Navigator.of(context).pop();
              unawaited(onDelete(network));
            },
      child: AsyncContent<DockerNetworkInspection?>(
        value: inspectionAsync,
        errorTitle: 'Network inspection unavailable',
        onRetry: () => ref.invalidate(
          serverNetworkInspectionProvider(
            serverId: serverId,
            network: network.name,
          ),
        ),
        skeletonBuilder: (_) => const DetailTabSkeleton(count: 1),
        builder: (context, inspection) {
          if (inspection == null) {
            return const _EmptyDockerNotice(
              icon: AppIcons.network,
              message: 'Network details unavailable.',
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DetailSubCard(
                title: 'Overview',
                icon: AppIcons.info,
                child: Column(
                  children: [
                    DetailKeyValueRow(label: 'Name', value: inspection.name),
                    DetailKeyValueRow(
                      label: 'ID',
                      value: inspection.id.isNotEmpty ? inspection.id : '—',
                    ),
                    DetailKeyValueRow(
                      label: 'Driver / scope',
                      value:
                          '${inspection.driver.isNotEmpty ? inspection.driver : '—'} / ${inspection.scope.isNotEmpty ? inspection.scope : '—'}',
                    ),
                    DetailKeyValueRow(
                      label: 'Created',
                      value: _formatIsoTimestamp(inspection.created),
                    ),
                    DetailKeyValueRow(
                      label: 'Flags',
                      value: _formatNetworkFlags(inspection),
                    ),
                  ],
                ),
              ),
              if (inspection.ipamDriver.isNotEmpty ||
                  inspection.ipamConfigs.isNotEmpty) ...[
                const Gap(AppSpacing.sm),
                DetailSubCard(
                  title: 'IPAM',
                  icon: AppIcons.globe,
                  child: Column(
                    children: [
                      if (inspection.ipamDriver.isNotEmpty)
                        DetailKeyValueRow(
                          label: 'Driver',
                          value: inspection.ipamDriver,
                        ),
                      for (final config in inspection.ipamConfigs) ...[
                        if (config.subnet != null)
                          DetailKeyValueRow(
                            label: 'Subnet',
                            value: config.subnet!,
                          ),
                        if (config.gateway != null)
                          DetailKeyValueRow(
                            label: 'Gateway',
                            value: config.gateway!,
                          ),
                        if (config.ipRange != null)
                          DetailKeyValueRow(
                            label: 'IP range',
                            value: config.ipRange!,
                          ),
                      ],
                    ],
                  ),
                ),
              ],
              if (inspection.containers.isNotEmpty) ...[
                const Gap(AppSpacing.sm),
                DetailSubCard(
                  title:
                      'Connected containers (${inspection.containers.length})',
                  icon: AppIcons.containers,
                  child: Column(
                    children: [
                      for (final endpoint in inspection.containers)
                        DetailKeyValueRow(
                          label: endpoint.name.isNotEmpty
                              ? endpoint.name
                              : endpoint.containerId,
                          value: [
                            if (endpoint.ipv4Address.isNotEmpty)
                              endpoint.ipv4Address,
                            if (endpoint.ipv6Address.isNotEmpty)
                              endpoint.ipv6Address,
                            if (endpoint.macAddress.isNotEmpty)
                              endpoint.macAddress,
                          ].join(' · '),
                        ),
                    ],
                  ),
                ),
              ],
              if (inspection.options.isNotEmpty) ...[
                const Gap(AppSpacing.sm),
                DetailSubCard(
                  title: 'Options (${inspection.options.length})',
                  icon: AppIcons.settings,
                  collapsible: true,
                  initiallyExpanded: false,
                  child: Column(
                    children: [
                      for (final entry in inspection.options.entries)
                        DetailKeyValueRow(
                          label: entry.key,
                          value: entry.value,
                        ),
                    ],
                  ),
                ),
              ],
              if (inspection.labels.isNotEmpty) ...[
                const Gap(AppSpacing.sm),
                DetailSubCard(
                  title: 'Labels (${inspection.labels.length})',
                  icon: AppIcons.tag,
                  collapsible: true,
                  initiallyExpanded: false,
                  child: Column(
                    children: [
                      for (final entry in inspection.labels.entries)
                        DetailKeyValueRow(
                          label: entry.key,
                          value: entry.value,
                        ),
                    ],
                  ),
                ),
              ],
              const Gap(AppSpacing.sm),
              _RawJsonExpansion(raw: inspection.raw),
            ],
          );
        },
      ),
    );
  }
}

class _InspectSheetScaffold extends StatelessWidget {
  const _InspectSheetScaffold({
    required this.icon,
    required this.title,
    required this.child,
    this.subtitle,
    this.onDelete,
    this.deleteEnabled = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onDelete;
  final bool deleteEnabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    ),
                    child: Icon(icon, size: 20, color: scheme.primary),
                  ),
                  const Gap(AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (onDelete != null)
                    IconButton(
                      tooltip: 'Delete',
                      icon: Icon(
                        AppIcons.delete,
                        color: deleteEnabled
                            ? scheme.error
                            : scheme.onSurface.withValues(alpha: 0.38),
                      ),
                      onPressed: deleteEnabled ? onDelete : null,
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [child],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RawJsonExpansion extends StatelessWidget {
  const _RawJsonExpansion({required this.raw});

  final Map<String, dynamic> raw;

  @override
  Widget build(BuildContext context) {
    return AppCardSurface(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: IsolatedExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Raw Docker inspection'),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: DetailCodeBlock(
              code: const JsonEncoder.withIndent('  ').convert(raw),
              tabletMaxHeight: 420,
            ),
          ),
        ],
      ),
    );
  }
}

ButtonStyle _compactToolbarButtonStyle() => const ButtonStyle(
  // Small pill, but with a full-size touch target around it.
  visualDensity: VisualDensity.standard,
  tapTargetSize: MaterialTapTargetSize.padded,
  minimumSize: WidgetStatePropertyAll(Size(0, 34)),
  padding: WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  ),
  shape: WidgetStatePropertyAll(StadiumBorder()),
);

String _formatIsoTimestamp(String? value) {
  if (value == null || value.trim().isEmpty) return '—';
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return value;
  return formatTimeAgo(parsed.millisecondsSinceEpoch);
}

String _formatNetworkFlags(DockerNetworkInspection inspection) {
  final flags = <String>[
    if (inspection.enableIpv6) 'IPv6',
    if (inspection.internal) 'Internal',
    if (inspection.attachable) 'Attachable',
    if (inspection.ingress) 'Ingress',
  ];
  return flags.isEmpty ? 'Default' : flags.join(', ');
}
