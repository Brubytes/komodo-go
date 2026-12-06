import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resource_tag_options_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/resource_routes.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/filters/tag_filter_sheet.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/segmented/app_segmented_control.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/swarms/data/models/swarm.dart';
import 'package:komodo_go/features/swarms/presentation/providers/swarms_provider.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_ref.dart';
import 'package:komodo_go/shared/resources/providers/resource_name_resolver_provider.dart';
import 'package:komodo_go/shared/resources/resource_list_filtering.dart';

/// Resolves a Komodo server name for a swarm's server id via the
/// composition-provided name resolver.
// ignore: specify_nonobvious_property_types
final _swarmServerNameProvider = FutureProvider.autoDispose
    .family<String?, String>((ref, serverId) {
      return ref.watch(resourceNameResolverProvider)(
        ResourceRef(kind: ResourceKind.servers, id: serverId),
      );
    });

enum _ConfigSecretSection { configs, secrets }

class SwarmDetailView extends ConsumerStatefulWidget {
  const SwarmDetailView({
    required this.swarmId,
    required this.swarmName,
    super.key,
  });

  final String swarmId;
  final String swarmName;

  @override
  ConsumerState<SwarmDetailView> createState() => _SwarmDetailViewState();
}

class _SwarmDetailViewState extends ConsumerState<SwarmDetailView> {
  static const _tabServices = 'services';
  static const _tabNodes = 'nodes';
  static const _tabTasks = 'tasks';
  static const _tabConfigs = 'configs';

  _ConfigSecretSection _configSection = _ConfigSecretSection.configs;
  var _pulling = false;

  @override
  Widget build(BuildContext context) {
    final swarmsList = ref.watch(swarmsProvider).value;
    SwarmListItem? listItem;
    if (swarmsList != null) {
      for (final item in swarmsList) {
        if (item.id == widget.swarmId) {
          listItem = item;
          break;
        }
      }
    }

    final detailAsync = ref.watch(swarmDetailProvider(widget.swarmId));
    final servicesAsync = ref.watch(swarmServicesProvider(widget.swarmId));
    final nodesAsync = ref.watch(swarmNodesProvider(widget.swarmId));
    final tasksAsync = ref.watch(swarmTasksProvider(widget.swarmId));
    final configsAsync = ref.watch(swarmConfigsProvider(widget.swarmId));
    final secretsAsync = ref.watch(swarmSecretsProvider(widget.swarmId));
    final busy = ref.watch(swarmActionsProvider).isLoading;

    final state = listItem?.state ?? SwarmState.unknown;
    final appBarStatus = MainAppBarStatus(
      label: state.label,
      tone: switch (state) {
        SwarmState.healthy => PillTone.success,
        SwarmState.unhealthy => PillTone.warning,
        SwarmState.down => PillTone.alert,
        SwarmState.unknown => PillTone.neutral,
      },
    );

    final nodes = nodesAsync.value;
    final services = servicesAsync.value;
    final tasks = tasksAsync.value;
    final detail = detailAsync.value;
    final detailFailed = detailAsync.hasError && !detailAsync.isLoading;

    final serverIds =
        detail?.serverIds ?? listItem?.serverIds ?? const <String>[];
    final tagOptions =
        ref.watch(resourceTagOptionsProvider).value ?? const <TagOption>[];
    final tagNameById = <String, String>{
      for (final tag in tagOptions) tag.id: tag.name,
    };
    final displayTags = resourceDisplayTags(
      detail?.tags ?? listItem?.tags ?? const [],
      tagNameById,
    );

    return Scaffold(
      appBar: MainAppBar(
        title: detail?.name.isNotEmpty == true
            ? detail!.name
            : widget.swarmName,
        icon: AppIcons.swarms,
        markColor: AppTokens.resourceSwarms,
        markUseGradient: true,
        centerTitle: true,
        status: appBarStatus,
      ),
      body: DetailTabScaffold(
        initialTabId: _tabServices,
        headerSlivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DetailResourceHeader(
                    banner: _banner(
                      state: state,
                      error: listItem?.error,
                      detailFailed: detailFailed,
                    ),
                    description: detail?.description,
                    facts: [
                      for (final serverId in serverIds)
                        _serverFact(
                          serverId,
                          ref.watch(_swarmServerNameProvider(serverId)).value,
                        ),
                    ],
                    stats: [
                      DetailStat(
                        label: 'Nodes',
                        value: nodes == null ? '—' : '${nodes.length}',
                      ),
                      DetailStat(
                        label: 'Services',
                        value: services == null ? '—' : '${services.length}',
                      ),
                      DetailStat(
                        label: 'Tasks',
                        value: tasks == null ? '—' : '${tasks.length}',
                      ),
                    ],
                    tags: displayTags,
                  ),
                  const Gap(AppSpacing.md),
                  DetailActionBar(
                    primary: DetailActionButton(
                      label: 'Refresh',
                      icon: AppIcons.refresh,
                      loading: _pulling,
                      onPressed: () => unawaited(_refreshAll()),
                    ),
                    secondary: DetailActionButton(
                      label: 'New config',
                      icon: AppIcons.add,
                      loading: busy,
                      onPressed: busy
                          ? null
                          : () => unawaited(
                              _createConfigOrSecret(isSecret: false),
                            ),
                    ),
                    moreGroups: [
                      DetailActionGroup(
                        label: 'Swarm',
                        items: [
                          DetailActionItem(
                            label: 'New secret',
                            icon: AppIcons.lock,
                            enabled: !busy,
                            onSelected: () => unawaited(
                              _createConfigOrSecret(isSecret: true),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        tabs: [
          DetailTabSpec(
            id: _tabServices,
            label: 'Services',
            icon: AppIcons.containers,
            body: RefreshIndicator(
              onRefresh: _refreshAll,
              child: DetailTabScrollView.box(
                scrollKey: PageStorageKey('swarm_${widget.swarmId}_services'),
                child: DetailSurface(
                  child: AsyncContent<List<SwarmServiceItem>>(
                    value: servicesAsync,
                    errorTitle: 'Swarm services unavailable',
                    onRetry: () =>
                        ref.invalidate(swarmServicesProvider(widget.swarmId)),
                    showProgress: !_pulling,
                    skeletonBuilder: (_) => const DetailTabSkeleton(count: 2),
                    builder: (context, items) {
                      if (items.isEmpty) {
                        return const _SwarmEmptyNotice(
                          icon: AppIcons.containers,
                          message: 'No Swarm services deployed.',
                        );
                      }
                      return Column(
                        children: [
                          for (final service in items) ...[
                            _ServiceCard(
                              service: service,
                              onTap: () => _openServiceSheet(service),
                            ),
                            const Gap(AppSpacing.sm),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          DetailTabSpec(
            id: _tabNodes,
            label: 'Nodes',
            icon: AppIcons.server,
            body: RefreshIndicator(
              onRefresh: _refreshAll,
              child: DetailTabScrollView.box(
                scrollKey: PageStorageKey('swarm_${widget.swarmId}_nodes'),
                child: DetailSurface(
                  child: AsyncContent<List<SwarmNodeItem>>(
                    value: nodesAsync,
                    errorTitle: 'Swarm nodes unavailable',
                    onRetry: () =>
                        ref.invalidate(swarmNodesProvider(widget.swarmId)),
                    showProgress: !_pulling,
                    skeletonBuilder: (_) => const DetailTabSkeleton(count: 2),
                    builder: (context, items) {
                      if (items.isEmpty) {
                        return const _SwarmEmptyNotice(
                          icon: AppIcons.server,
                          message: 'No Swarm nodes reported.',
                        );
                      }
                      return Column(
                        children: [
                          for (final node in items) ...[
                            _NodeCard(
                              node: node,
                              busy: busy,
                              onChangeAvailability: (avail) => unawaited(
                                _changeNodeAvailability(node, avail),
                              ),
                            ),
                            const Gap(AppSpacing.sm),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          DetailTabSpec(
            id: _tabTasks,
            label: 'Tasks',
            icon: AppIcons.activity,
            body: RefreshIndicator(
              onRefresh: _refreshAll,
              child: DetailTabScrollView.box(
                scrollKey: PageStorageKey('swarm_${widget.swarmId}_tasks'),
                child: DetailSurface(
                  child: AsyncContent<List<SwarmTaskItem>>(
                    value: tasksAsync,
                    errorTitle: 'Swarm tasks unavailable',
                    onRetry: () =>
                        ref.invalidate(swarmTasksProvider(widget.swarmId)),
                    showProgress: !_pulling,
                    skeletonBuilder: (_) => const DetailTabSkeleton(count: 2),
                    builder: (context, items) {
                      if (items.isEmpty) {
                        return const _SwarmEmptyNotice(
                          icon: AppIcons.activity,
                          message: 'No Swarm tasks found.',
                        );
                      }
                      final serviceNames = {
                        for (final s in services ?? const <SwarmServiceItem>[])
                          s.id: s.name,
                      };
                      final nodeNames = {
                        for (final n in nodes ?? const <SwarmNodeItem>[])
                          n.id: n.displayName,
                      };
                      return Column(
                        children: [
                          for (final task in items) ...[
                            _TaskCard(
                              task: task,
                              serviceName:
                                  serviceNames[task.serviceId] ??
                                  task.serviceId,
                              nodeName: nodeNames[task.nodeId] ?? task.nodeId,
                            ),
                            const Gap(AppSpacing.sm),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          DetailTabSpec(
            id: _tabConfigs,
            label: 'Configs',
            icon: AppIcons.lock,
            body: RefreshIndicator(
              onRefresh: _refreshAll,
              child: DetailTabScrollView.box(
                scrollKey: PageStorageKey('swarm_${widget.swarmId}_configs'),
                child: DetailSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppSegmentedControl<_ConfigSecretSection>(
                        segments: [
                          AppSegmentOption(
                            value: _ConfigSecretSection.configs,
                            label:
                                'Configs${configsAsync.value == null ? '' : ' (${configsAsync.value!.length})'}',
                          ),
                          AppSegmentOption(
                            value: _ConfigSecretSection.secrets,
                            label:
                                'Secrets${secretsAsync.value == null ? '' : ' (${secretsAsync.value!.length})'}',
                          ),
                        ],
                        value: _configSection,
                        onChanged: (v) => setState(() => _configSection = v),
                      ),
                      const Gap(AppSpacing.md),
                      if (_configSection == _ConfigSecretSection.configs)
                        AsyncContent<List<SwarmConfigItem>>(
                          value: configsAsync,
                          errorTitle: 'Swarm configs unavailable',
                          onRetry: () => ref.invalidate(
                            swarmConfigsProvider(widget.swarmId),
                          ),
                          showProgress: !_pulling,
                          skeletonBuilder: (_) =>
                              const DetailTabSkeleton(count: 2),
                          builder: (context, items) {
                            if (items.isEmpty) {
                              return const _SwarmEmptyNotice(
                                icon: AppIcons.code,
                                message: 'No Swarm configs created.',
                              );
                            }
                            return Column(
                              children: [
                                for (final cfg in items) ...[
                                  _ConfigSecretCard(
                                    icon: AppIcons.code,
                                    name: cfg.name,
                                    inUse: cfg.inUse,
                                    subtitle: cfg.createdAt ?? cfg.id,
                                    onDelete: () => unawaited(
                                      _removeConfig(cfg.name),
                                    ),
                                  ),
                                  const Gap(AppSpacing.sm),
                                ],
                              ],
                            );
                          },
                        )
                      else
                        AsyncContent<List<SwarmSecretItem>>(
                          value: secretsAsync,
                          errorTitle: 'Swarm secrets unavailable',
                          onRetry: () => ref.invalidate(
                            swarmSecretsProvider(widget.swarmId),
                          ),
                          showProgress: !_pulling,
                          skeletonBuilder: (_) =>
                              const DetailTabSkeleton(count: 2),
                          builder: (context, items) {
                            if (items.isEmpty) {
                              return const _SwarmEmptyNotice(
                                icon: AppIcons.lock,
                                message: 'No Swarm secrets created.',
                              );
                            }
                            return Column(
                              children: [
                                for (final sec in items) ...[
                                  _ConfigSecretCard(
                                    icon: AppIcons.lock,
                                    name: sec.name,
                                    inUse: sec.inUse,
                                    subtitle: sec.driver ?? sec.id,
                                    onDelete: () => unawaited(
                                      _removeSecret(sec.name),
                                    ),
                                  ),
                                  const Gap(AppSpacing.sm),
                                ],
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  DetailFact _serverFact(String serverId, String? serverName) {
    final name = serverName?.trim();
    final hasName = name != null && name.isNotEmpty;
    return DetailFact(
      icon: AppIcons.server,
      label: 'Server',
      value: hasName ? name : serverId,
      fullValue: hasName ? '$name ($serverId)' : null,
      onTap: () => unawaited(
        context.push(
          resourceDetailRoute(AppRoutes.servers, serverId, name: name),
        ),
      ),
    );
  }

  Widget? _banner({
    required SwarmState state,
    required String? error,
    required bool detailFailed,
  }) {
    final err = error?.trim();
    final hasError = err != null && err.isNotEmpty;
    if (state == SwarmState.down) {
      return DetailAttentionBanner(
        icon: AppIcons.error,
        message: hasError ? 'Swarm is down: $err' : 'Swarm is down',
        tone: PillTone.alert,
        actionLabel: 'Refresh',
        onAction: () => unawaited(_refreshAll()),
      );
    }
    if (state == SwarmState.unhealthy) {
      return DetailAttentionBanner(
        icon: AppIcons.warning,
        message: hasError ? 'Swarm is unhealthy: $err' : 'Swarm is unhealthy',
        actionLabel: 'Refresh',
        onAction: () => unawaited(_refreshAll()),
      );
    }
    if (hasError) {
      return DetailAttentionBanner(
        icon: AppIcons.error,
        message: err,
        tone: PillTone.alert,
        actionLabel: 'Refresh',
        onAction: () => unawaited(_refreshAll()),
      );
    }
    if (detailFailed) {
      return DetailAttentionBanner(
        icon: AppIcons.warning,
        message: 'Swarm details could not be loaded',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(swarmDetailProvider(widget.swarmId)),
      );
    }
    return null;
  }

  Future<void> _refreshAll() async {
    setState(() => _pulling = true);
    try {
      await refreshProviders(ref, [
        swarmsProvider.future,
        swarmDetailProvider(widget.swarmId).future,
        swarmNodesProvider(widget.swarmId).future,
        swarmServicesProvider(widget.swarmId).future,
        swarmTasksProvider(widget.swarmId).future,
        swarmConfigsProvider(widget.swarmId).future,
        swarmSecretsProvider(widget.swarmId).future,
      ]);
    } finally {
      if (mounted) setState(() => _pulling = false);
    }
  }

  Future<void> _changeNodeAvailability(
    SwarmNodeItem node,
    String availability,
  ) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Set node to $availability?',
      message:
          'Update node "${node.displayName}" availability to "$availability"?',
      confirmLabel: 'Update',
      destructive: availability == 'drain',
    );
    if (!confirmed || !mounted) return;
    final ok = await ref
        .read(swarmActionsProvider.notifier)
        .updateNodeAvailability(
          swarmId: widget.swarmId,
          node: node.id,
          availability: availability,
        );
    if (!mounted) return;
    _feedback(
      ok,
      'Updated "${node.displayName}" to $availability',
      'Failed to update node',
    );
  }

  Future<void> _createConfigOrSecret({required bool isSecret}) async {
    final result = await showDialog<({String name, String data})>(
      context: context,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (_) => _CreateSwarmValueDialog(isSecret: isSecret),
    );
    if (result == null || !mounted) return;
    final ok = isSecret
        ? await ref
              .read(swarmActionsProvider.notifier)
              .createSecret(
                swarmId: widget.swarmId,
                name: result.name,
                data: result.data,
              )
        : await ref
              .read(swarmActionsProvider.notifier)
              .createConfig(
                swarmId: widget.swarmId,
                name: result.name,
                data: result.data,
              );
    if (!mounted) return;
    _feedback(
      ok,
      'Created ${isSecret ? 'secret' : 'config'} "${result.name}"',
      'Failed to create ${isSecret ? 'secret' : 'config'}',
    );
  }

  Future<void> _removeConfig(String name) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Remove config?',
      message: 'Remove Swarm config "$name"?',
      confirmLabel: 'Remove',
    );
    if (!confirmed || !mounted) return;
    final ok = await ref
        .read(swarmActionsProvider.notifier)
        .removeConfig(swarmId: widget.swarmId, name: name);
    if (!mounted) return;
    _feedback(ok, 'Removed config "$name"', 'Failed to remove config');
  }

  Future<void> _removeSecret(String name) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Remove secret?',
      message: 'Remove Swarm secret "$name"?',
      confirmLabel: 'Remove',
    );
    if (!confirmed || !mounted) return;
    final ok = await ref
        .read(swarmActionsProvider.notifier)
        .removeSecret(swarmId: widget.swarmId, name: name);
    if (!mounted) return;
    _feedback(ok, 'Removed secret "$name"', 'Failed to remove secret');
  }

  void _openServiceSheet(SwarmServiceItem service) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        sheetAnimationStyle: AppMotion.sheetStyle(context),
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _SwarmServiceSheet(
          swarmId: widget.swarmId,
          service: service,
          onRemove: () async {
            final confirmed = await confirmDestructive(
              context,
              title: 'Remove service?',
              message:
                  'Remove Swarm service "${service.name}" and stop all of its tasks?',
              confirmLabel: 'Remove',
            );
            if (!confirmed || !mounted) return;
            final ok = await ref
                .read(swarmActionsProvider.notifier)
                .removeService(swarmId: widget.swarmId, service: service.name);
            if (!mounted) return;
            _feedback(
              ok,
              'Removed service "${service.name}"',
              'Failed to remove service',
            );
          },
        ),
      ),
    );
  }

  void _feedback(bool ok, String success, String fallbackError) {
    if (ok) {
      AppSnackBar.show(context, success, tone: AppSnackBarTone.success);
      return;
    }
    final err = ref.read(swarmActionsProvider).asError?.error;
    AppSnackBar.show(
      context,
      err != null ? 'Failed: $err' : fallbackError,
      tone: AppSnackBarTone.error,
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.service, required this.onTap});

  final SwarmServiceItem service;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final tone = switch (service.state) {
      SwarmState.healthy => PillTone.success,
      SwarmState.unhealthy => PillTone.warning,
      SwarmState.down => PillTone.alert,
      SwarmState.unknown => PillTone.neutral,
    };

    return AppCardSurface(
      radius: 18,
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppTokens.resourceSwarms.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  AppIcons.containers,
                  size: 18,
                  color: AppTokens.resourceSwarms,
                ),
              ),
              const Gap(AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      service.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Gap(2),
                    Text(
                      service.shortImage,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const Gap(6),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        TextPill(label: service.state.label, tone: tone),
                        ValuePill(
                          label: 'Replicas',
                          value:
                              '${service.runningTasks}/${service.desiredTasks}',
                        ),
                        if (service.mode.isNotEmpty)
                          TextPill(label: service.mode),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(AppIcons.chevron, size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _NodeCard extends StatelessWidget {
  const _NodeCard({
    required this.node,
    required this.busy,
    required this.onChangeAvailability,
  });

  final SwarmNodeItem node;
  final bool busy;
  final ValueChanged<String> onChangeAvailability;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AppCardSurface(
      radius: 18,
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
            child: Icon(AppIcons.server, size: 18, color: scheme.primary),
          ),
          const Gap(AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  node.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (node.managerAddr != null) ...[
                  const Gap(2),
                  Text(
                    node.managerAddr!,
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const Gap(6),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    TextPill(
                      label: node.state.isNotEmpty ? node.state : 'unknown',
                      tone: node.isReady ? PillTone.success : PillTone.alert,
                    ),
                    TextPill(
                      label: node.isManager ? 'Manager' : 'Worker',
                      tone: node.isManager
                          ? PillTone.warning
                          : PillTone.neutral,
                    ),
                    if (node.availability.isNotEmpty)
                      ValuePill(label: 'Avail', value: node.availability),
                  ],
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Change availability',
            enabled: !busy,
            onSelected: onChangeAvailability,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'active', child: Text('Set Active')),
              PopupMenuItem(value: 'pause', child: Text('Set Pause')),
              PopupMenuItem(value: 'drain', child: Text('Drain node')),
            ],
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.serviceName,
    required this.nodeName,
  });

  final SwarmTaskItem task;
  final String serviceName;
  final String nodeName;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final running = task.state.toLowerCase() == 'running';

    return AppCardSurface(
      radius: 18,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  serviceName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextPill(
                label: task.state.isNotEmpty ? task.state : 'unknown',
                tone: running ? PillTone.success : PillTone.neutral,
              ),
            ],
          ),
          const Gap(6),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              ValuePill(label: 'Node', value: nodeName),
              if (task.desiredState.isNotEmpty)
                ValuePill(label: 'Desired', value: task.desiredState),
              if (task.shortContainerId.isNotEmpty)
                ValuePill(label: 'Container', value: task.shortContainerId),
            ],
          ),
          if (task.updatedAt != null) ...[
            const Gap(4),
            Text(
              'ID: ${task.id}',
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
    );
  }
}

class _ConfigSecretCard extends StatelessWidget {
  const _ConfigSecretCard({
    required this.icon,
    required this.name,
    required this.inUse,
    required this.subtitle,
    required this.onDelete,
  });

  final IconData icon;
  final String name;
  final bool inUse;
  final String subtitle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AppCardSurface(
      radius: 18,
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
            child: Icon(icon, size: 18, color: scheme.primary),
          ),
          const Gap(AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Gap(4),
                Wrap(
                  spacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextPill(
                      label: inUse ? 'In use' : 'Unused',
                      tone: inUse ? PillTone.success : PillTone.neutral,
                    ),
                    Text(
                      subtitle,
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
            tooltip: 'Remove',
            icon: Icon(
              AppIcons.delete,
              size: 18,
              color: inUse
                  ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
                  : scheme.error,
            ),
            onPressed: inUse ? null : onDelete,
          ),
        ],
      ),
    );
  }
}

class _SwarmServiceSheet extends ConsumerWidget {
  const _SwarmServiceSheet({
    required this.swarmId,
    required this.service,
    required this.onRemove,
  });

  final String swarmId;
  final SwarmServiceItem service;
  final Future<void> Function() onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logAsync = ref.watch(
      swarmServiceLogProvider(swarmId: swarmId, service: service.name),
    );
    final inspectAsync = ref.watch(
      swarmServiceInspectionProvider(swarmId: swarmId, service: service.name),
    );
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) => Column(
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
                    color: AppTokens.resourceSwarms.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    AppIcons.containers,
                    size: 20,
                    color: AppTokens.resourceSwarms,
                  ),
                ),
                const Gap(AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        service.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        service.shortImage,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh logs',
                  icon: const Icon(AppIcons.refresh),
                  onPressed: () => ref.invalidate(
                    swarmServiceLogProvider(
                      swarmId: swarmId,
                      service: service.name,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove service',
                  icon: Icon(AppIcons.delete, color: scheme.error),
                  onPressed: () {
                    Navigator.of(context).pop();
                    unawaited(onRemove());
                  },
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              controller: scrollController,
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                DetailSubCard(
                  title: 'Service logs',
                  icon: AppIcons.logs,
                  trailing: logAsync.value?.combinedOutput.isNotEmpty == true
                      ? IconButton(
                          tooltip: 'Copy logs',
                          icon: const Icon(AppIcons.copy, size: 18),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(
                                text: logAsync.value!.combinedOutput,
                              ),
                            );
                            if (context.mounted) {
                              AppSnackBar.show(
                                context,
                                'Copied service logs',
                                tone: AppSnackBarTone.success,
                              );
                            }
                          },
                        )
                      : null,
                  child: AsyncContent<SwarmServiceLog?>(
                    value: logAsync,
                    errorTitle: 'Service logs unavailable',
                    onRetry: () => ref.invalidate(
                      swarmServiceLogProvider(
                        swarmId: swarmId,
                        service: service.name,
                      ),
                    ),
                    showProgress: false,
                    skeletonBuilder: (_) => const DetailTabSkeleton(count: 1),
                    builder: (context, log) {
                      final text = log?.combinedOutput ?? '';
                      return DetailCodeBlock(
                        code: text.isEmpty ? '(No log output yet)' : text,
                        tabletMaxHeight: 360,
                      );
                    },
                  ),
                ),
                const Gap(AppSpacing.sm),
                if (inspectAsync.value != null)
                  AppCardSurface(
                    radius: 18,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: IsolatedExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Raw Swarm service inspection'),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: DetailCodeBlock(
                            code: const JsonEncoder.withIndent(
                              '  ',
                            ).convert(inspectAsync.value),
                            tabletMaxHeight: 420,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SwarmEmptyNotice extends StatelessWidget {
  const _SwarmEmptyNotice({required this.icon, required this.message});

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
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateSwarmValueDialog extends StatefulWidget {
  const _CreateSwarmValueDialog({required this.isSecret});

  final bool isSecret;

  @override
  State<_CreateSwarmValueDialog> createState() =>
      _CreateSwarmValueDialogState();
}

class _CreateSwarmValueDialogState extends State<_CreateSwarmValueDialog> {
  final _nameController = TextEditingController();
  final _dataController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _dataController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name');
      return;
    }
    Navigator.of(context).pop((name: name, data: _dataController.text));
  }

  @override
  Widget build(BuildContext context) {
    final noun = widget.isSecret ? 'secret' : 'config';
    return AlertDialog(
      title: Text('Create Swarm $noun'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Name',
              hintText: widget.isSecret ? 'e.g. db_password' : 'e.g. app_cfg',
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const Gap(AppSpacing.sm),
          TextField(
            controller: _dataController,
            obscureText: widget.isSecret,
            maxLines: widget.isSecret ? 1 : 4,
            decoration: InputDecoration(
              labelText: widget.isSecret ? 'Secret value' : 'Config contents',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Create')),
      ],
    );
  }
}
