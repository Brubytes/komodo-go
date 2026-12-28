import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/filters/template_filter.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_view_controls.dart';
import 'package:komodo_go/core/widgets/surfaces/summary_tile.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/actions/presentation/widgets/action_card.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/builds/presentation/widgets/build_card.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_filters_provider.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_provider.dart';
import 'package:komodo_go/features/deployments/presentation/widgets/deployment_card.dart';
import 'package:komodo_go/features/procedures/presentation/providers/procedures_provider.dart';
import 'package:komodo_go/features/procedures/presentation/widgets/procedure_card.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/repos/presentation/widgets/repo_card.dart';
import 'package:komodo_go/features/schedules/presentation/providers/schedules_provider.dart';
import 'package:komodo_go/features/schedules/presentation/views/schedules_view.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/servers/presentation/widgets/server_card.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_filters_provider.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/stacks/presentation/widgets/stack_card.dart';
import 'package:komodo_go/features/swarms/presentation/providers/swarms_provider.dart';
import 'package:komodo_go/features/swarms/presentation/views/swarms_list_view.dart';
import 'package:komodo_go/features/syncs/presentation/providers/syncs_provider.dart';
import 'package:komodo_go/features/syncs/presentation/widgets/sync_card.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/providers/resource_filters_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_view_prefs_provider.dart';
import 'package:komodo_go/shared/resources/providers/resources_target_provider.dart';
import 'package:komodo_go/shared/resources/resource_sorting.dart';
import 'package:material_ui/material_ui.dart';

/// List screen of a resource type.
String resourceListRoute(ResourceType type) => switch (type) {
  ResourceType.servers => AppRoutes.servers,
  ResourceType.swarms => AppRoutes.swarms,
  ResourceType.deployments => AppRoutes.deployments,
  ResourceType.stacks => AppRoutes.stacks,
  ResourceType.repos => AppRoutes.repos,
  ResourceType.syncs => AppRoutes.syncs,
  ResourceType.builds => AppRoutes.builds,
  ResourceType.procedures => AppRoutes.procedures,
  ResourceType.actions => AppRoutes.actions,
  ResourceType.schedules => AppRoutes.schedules,
};

/// Prepares the filters of a list: everything, or only [state]. The list may
/// still be open with a search or filters, which would contradict the counts.
void setResourceListFilter(WidgetRef ref, ResourceType type, [String? state]) {
  clearResourceViewFilters(ref, type.name);
  final kind = ResourceKind.values.asNameMap()[type.name];
  if (kind != null) {
    ref.read(resourceSearchQueryProvider(kind).notifier).query = '';
    ref.read(resourceTagFilterProvider(kind).notifier).clear();
    ref.read(resourceTemplateFilterStateProvider(kind).notifier).value =
        TemplateFilter.exclude;
  }
  if (type == ResourceType.stacks) {
    ref.read(stacksPendingUpdateFilterProvider.notifier).enabled = false;
  } else if (type == ResourceType.deployments) {
    ref.read(deploymentsPendingUpdateFilterProvider.notifier).enabled = false;
  }
  if (state != null) {
    ref.read(resourceStateFilterProvider(type.name).notifier).selected = {
      state,
    };
  }
}

/// How many resources are in one state. [label] is the exact label the list
/// filters by, so each state can be opened on its own.
@immutable
class ResourceStatusCount {
  const ResourceStatusCount(
    this.label,
    this.tone,
    this.count, {
    this.updates = 0,
  });

  final String label;
  final PillTone tone;
  final int count;

  /// How many of [count] are running with an update available.
  final int updates;

  @override
  bool operator ==(Object other) =>
      other is ResourceStatusCount &&
      other.label == label &&
      other.tone == tone &&
      other.count == count &&
      other.updates == updates;

  @override
  int get hashCode => Object.hash(label, tone, count, updates);
}

const List<PillTone> _toneOrder = [
  PillTone.alert,
  PillTone.warning,
  PillTone.unknown,
  PillTone.info,
  PillTone.neutral,
  PillTone.success,
];

/// Counts [items] per state, most urgent first. Templates have no state.
List<ResourceStatusCount> countResourceStates<T>(
  Iterable<T> items,
  (String, PillTone)? Function(T item) stateOf, {
  bool Function(T item)? hasUpdate,
}) {
  final counts = <(String, PillTone), int>{};
  final updates = <(String, PillTone), int>{};
  for (final item in items) {
    final state = stateOf(item);
    if (state == null) continue;
    counts[state] = (counts[state] ?? 0) + 1;
    if (hasUpdate?.call(item) ?? false) {
      updates[state] = (updates[state] ?? 0) + 1;
    }
  }
  return [
    for (final MapEntry(:key, :value) in counts.entries)
      ResourceStatusCount(key.$1, key.$2, value, updates: updates[key] ?? 0),
  ]..sort((a, b) {
    final order = _toneOrder
        .indexOf(a.tone)
        .compareTo(_toneOrder.indexOf(b.tone));
    return order != 0 ? order : a.label.compareTo(b.label);
  });
}

AsyncValue<List<ResourceStatusCount>> _watchCounts(
  WidgetRef ref,
  ResourceType type,
) {
  AsyncValue<List<ResourceStatusCount>> count<T>(
    AsyncValue<List<T>> items,
    (String, PillTone)? Function(T item) stateOf, {
    bool Function(T item)? hasUpdate,
  }) {
    final list = items.value;
    if (list != null) {
      return AsyncData(
        countResourceStates(list, stateOf, hasUpdate: hasUpdate),
      );
    }
    if (items.hasError) {
      return AsyncError(items.error!, items.stackTrace ?? StackTrace.empty);
    }
    return const AsyncLoading();
  }

  return switch (type) {
    ResourceType.servers => count(
      ref.watch(serversProvider),
      (s) => s.template
          ? null
          : (resourceStateLabel(s.state), serverStateTone(s.state)),
    ),
    ResourceType.swarms => count(
      ref.watch(swarmsProvider),
      (s) => s.template ? null : (s.state.label, swarmStateTone(s.state)),
    ),
    ResourceType.stacks => count(
      ref.watch(stacksProvider),
      (s) => s.template
          ? null
          : (resourceStateLabel(s.info.state), stackStateTone(s.info.state)),
      hasUpdate: (s) =>
          s.info.state == StackState.running && s.hasPendingUpdate,
    ),
    ResourceType.deployments => count(
      ref.watch(deploymentsProvider),
      (d) {
        final state = d.info?.state ?? DeploymentState.unknown;
        return d.template
            ? null
            : (resourceStateLabel(state), deploymentStateTone(state));
      },
      hasUpdate: (d) =>
          d.info?.state == DeploymentState.running &&
          (d.info?.updateAvailable ?? false),
    ),
    ResourceType.builds => count(
      ref.watch(buildsProvider),
      (b) => b.template
          ? null
          : (resourceStateLabel(b.info.state), buildStateTone(b.info.state)),
    ),
    ResourceType.repos => count(
      ref.watch(reposProvider),
      (r) => r.template
          ? null
          : (resourceStateLabel(r.info.state), repoStateTone(r.info.state)),
    ),
    ResourceType.procedures => count(
      ref.watch(proceduresProvider),
      (p) => p.template
          ? null
          : (
              resourceStateLabel(p.info.state),
              procedureStateTone(p.info.state),
            ),
    ),
    ResourceType.actions => count(
      ref.watch(actionsProvider),
      (a) => a.template
          ? null
          : (resourceStateLabel(a.info.state), actionStateTone(a.info.state)),
    ),
    ResourceType.syncs => count(
      ref.watch(syncsProvider),
      (s) => s.template
          ? null
          : (resourceStateLabel(s.info.state), syncStateTone(s.info.state)),
    ),
    ResourceType.schedules => count(
      ref.watch(schedulesProvider),
      (s) => (
        s.statusLabel,
        s.hasError
            ? PillTone.alert
            : s.enabled
            ? PillTone.success
            : PillTone.info,
      ),
    ),
  };
}

String _stateText(ResourceType type, String state) => switch ((type, state)) {
  (ResourceType.servers, 'Ok') => 'Healthy',
  (ResourceType.servers, 'Not ok') => 'Unhealthy',
  _ => state,
};

/// Summary of one resource type: counts per state and a donut, like the
/// dashboard of the web UI. Tapping anywhere opens the whole list; filtering
/// by a state takes a long press on it.
class ResourceStatusTile extends ConsumerWidget {
  const ResourceStatusTile({
    required this.type,
    required this.onOpen,
    super.key,
  });

  final ResourceType type;

  /// Opens the list, filtered by a state when one is given.
  final void Function([String? state]) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SummaryTile(
      icon: type.icon,
      title: type.label,
      onTap: onOpen,
      child: _watchCounts(ref, type).whenStale(
        data: (counts) => _breakdown(context, counts),
        loading: () => const Center(child: AppInlineSkeleton(size: 20)),
        error: (_, _) => const Center(child: Icon(AppIcons.formError)),
      ),
    );
  }

  Widget _breakdown(BuildContext context, List<ResourceStatusCount> counts) {
    if (counts.isEmpty) return const SummaryTileNote('None yet');
    final scheme = Theme.of(context).colorScheme;
    final muted = SummaryTile.lineStyle(context);

    Widget line(ResourceStatusCount entry) => Semantics(
      onLongPressHint: 'Filter by ${_stateText(type, entry.label)}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: () => onOpen(entry.label),
        child: Row(
          children: [
            Text(
              '${entry.count}',
              style: muted?.copyWith(
                fontWeight: FontWeight.w600,
                color: pillToneForeground(scheme, entry.tone),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const Gap(5),
            Flexible(
              child: Text(
                _stateText(type, entry.label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
            if (entry.updates > 0) ...[
              const Gap(4),
              Icon(
                AppIcons.updateAvailable,
                size: 14,
                color: pillToneForeground(scheme, PillTone.warning),
                semanticLabel: entry.updates == 1
                    ? '1 update available'
                    : '${entry.updates} updates available',
              ),
            ],
          ],
        ),
      ),
    );

    final tooMany = counts.length > 3;
    final content = SummaryTileBreakdown(
      lines: [
        for (final entry in counts.take(tooMany ? 2 : 3)) line(entry),
        if (tooMany)
          ExcludeSemantics(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    '+${counts.length - 2} more',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted?.copyWith(color: scheme.primary),
                  ),
                ),
                Icon(Icons.expand_more, size: 16, color: scheme.primary),
              ],
            ),
          ),
      ],
      slices: [
        for (final entry in counts) ...[
          (pillToneAccent(scheme, PillTone.warning), entry.updates),
          (pillToneAccent(scheme, entry.tone), entry.count - entry.updates),
        ],
      ],
    );
    if (!tooMany) return content;
    return Stack(
      children: [
        content,
        // A full-size touch target around the "+N more" line, reaching into
        // the padding of the tile.
        Positioned(
          left: 0,
          right: SummaryTileBreakdown.donutSize + 8,
          bottom: 0,
          height: 44,
          child: PopupMenuButton<String>(
            tooltip: 'All ${type.label.toLowerCase()} states',
            onSelected: onOpen,
            itemBuilder: (_) => [
              for (final entry in counts)
                PopupMenuItem(
                  value: entry.label,
                  child: Text(
                    '${entry.count} ${_stateText(type, entry.label)}',
                  ),
                ),
            ],
            child: const SizedBox.expand(),
          ),
        ),
      ],
    );
  }
}

/// Equal-height [ResourceStatusTile]s with as many columns as fit.
class ResourceStatusGrid extends StatelessWidget {
  const ResourceStatusGrid({
    required this.types,
    required this.onOpen,
    this.intro,
    this.maxColumns = 3,
    this.spacing = 10,
    super.key,
  });

  final List<ResourceType> types;
  final void Function(ResourceType type, [String? state]) onOpen;

  /// Staggers the tiles once per screen lifetime.
  final AppListIntro? intro;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return SummaryTileGrid(
      maxColumns: maxColumns,
      spacing: spacing,
      children: [for (final (index, type) in types.indexed) _tile(index, type)],
    );
  }

  Widget _tile(int index, ResourceType type) {
    final key = ValueKey('resources_stat_${type.name}');
    final child = ResourceStatusTile(
      key: key,
      type: type,
      onOpen: ([state]) => onOpen(type, state),
    );
    return intro?.wrap(index, child, id: key) ?? child;
  }
}
