import 'package:flutter/foundation.dart';
import 'package:komodo_go/features/actions/data/models/action.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';
import 'package:komodo_go/shared/resources/providers/resources_target_provider.dart';

enum HomeOpsTone { healthy, active, attention, failed, unknown }

@immutable
class HomeOpsStatusCount {
  const HomeOpsStatusCount({
    required this.label,
    required this.count,
    required this.tone,
  });

  final String label;
  final int count;
  final HomeOpsTone tone;

  @override
  bool operator ==(Object other) =>
      other is HomeOpsStatusCount &&
      other.label == label &&
      other.count == count &&
      other.tone == tone;

  @override
  int get hashCode => Object.hash(label, count, tone);
}

@immutable
class HomeOpsRowData {
  const HomeOpsRowData({
    required this.title,
    required this.type,
    required this.statuses,
  });

  final String title;
  final ResourceType type;
  final List<HomeOpsStatusCount> statuses;

  int get total {
    var sum = 0;
    for (final status in statuses) {
      sum += status.count;
    }
    return sum;
  }

  @override
  bool operator ==(Object other) =>
      other is HomeOpsRowData &&
      other.title == title &&
      other.type == type &&
      listEquals(other.statuses, statuses);

  @override
  int get hashCode => Object.hash(title, type, Object.hashAll(statuses));
}

@immutable
class HomeOpsSnapshot {
  const HomeOpsSnapshot(this.rows);

  final List<HomeOpsRowData> rows;

  int count(HomeOpsTone tone) {
    var sum = 0;
    for (final row in rows) {
      for (final status in row.statuses) {
        if (status.tone == tone) sum += status.count;
      }
    }
    return sum;
  }

  int get totalResources {
    var sum = 0;
    for (final row in rows) {
      sum += row.total;
    }
    return sum;
  }

  @override
  bool operator ==(Object other) =>
      other is HomeOpsSnapshot && listEquals(other.rows, rows);

  @override
  int get hashCode => Object.hashAll(rows);
}

HomeOpsSnapshot buildHomeOpsSnapshot({
  required List<Deployment> deployments,
  required List<StackListItem> stacks,
  required List<BuildListItem> builds,
  required List<RepoListItem> repos,
  required List<ProcedureListItem> procedures,
  required List<ActionListItem> actions,
  required List<ResourceSyncListItem> syncs,
}) {
  var stackRunning = 0;
  var stackInProgress = 0;
  var stackStopped = 0;
  var stackUnhealthy = 0;
  var stackUnknown = 0;
  for (final item in stacks) {
    if (item.template) continue;
    switch (item.info.state) {
      case StackState.running:
        stackRunning++;
      case StackState.deploying || StackState.restarting || StackState.removing:
        stackInProgress++;
      case StackState.paused ||
          StackState.stopped ||
          StackState.created ||
          StackState.down:
        stackStopped++;
      case StackState.unhealthy || StackState.dead:
        stackUnhealthy++;
      case StackState.unknown:
        stackUnknown++;
    }
  }

  var depRunning = 0;
  var depInProgress = 0;
  var depStopped = 0;
  var depFailed = 0;
  var depUnknown = 0;
  for (final item in deployments) {
    if (item.template) continue;
    switch (item.info?.state ?? DeploymentState.unknown) {
      case DeploymentState.running:
        depRunning++;
      case DeploymentState.deploying ||
          DeploymentState.restarting ||
          DeploymentState.stopping ||
          DeploymentState.removing:
        depInProgress++;
      case DeploymentState.created ||
          DeploymentState.paused ||
          DeploymentState.exited ||
          DeploymentState.notDeployed:
        depStopped++;
      case DeploymentState.unhealthy || DeploymentState.dead:
        depFailed++;
      case DeploymentState.unknown:
        depUnknown++;
    }
  }

  var buildOk = 0;
  var buildBuilding = 0;
  var buildFailed = 0;
  var buildUnknown = 0;
  for (final item in builds) {
    if (item.template) continue;
    switch (item.info.state) {
      case BuildState.ok:
        buildOk++;
      case BuildState.building:
        buildBuilding++;
      case BuildState.failed:
        buildFailed++;
      case BuildState.unknown:
        buildUnknown++;
    }
  }

  var repoOk = 0;
  var repoWorking = 0;
  var repoFailed = 0;
  var repoUnknown = 0;
  for (final item in repos) {
    if (item.template) continue;
    switch (item.info.state) {
      case RepoState.ok:
        repoOk++;
      case RepoState.cloning || RepoState.pulling || RepoState.building:
        repoWorking++;
      case RepoState.failed:
        repoFailed++;
      case RepoState.unknown:
        repoUnknown++;
    }
  }

  var procOk = 0;
  var procRunning = 0;
  var procFailed = 0;
  var procUnknown = 0;
  for (final item in procedures) {
    if (item.template) continue;
    switch (item.info.state) {
      case ProcedureState.ok:
        procOk++;
      case ProcedureState.running:
        procRunning++;
      case ProcedureState.failed:
        procFailed++;
      case ProcedureState.unknown:
        procUnknown++;
    }
  }

  var actionOk = 0;
  var actionRunning = 0;
  var actionFailed = 0;
  var actionUnknown = 0;
  for (final item in actions) {
    if (item.template) continue;
    switch (item.info.state) {
      case ActionState.ok:
        actionOk++;
      case ActionState.running:
        actionRunning++;
      case ActionState.failed:
        actionFailed++;
      case ActionState.unknown:
        actionUnknown++;
    }
  }

  var syncOk = 0;
  var syncSyncing = 0;
  var syncPending = 0;
  var syncFailed = 0;
  var syncUnknown = 0;
  for (final item in syncs) {
    if (item.template) continue;
    switch (item.info.state) {
      case ResourceSyncState.ok:
        syncOk++;
      case ResourceSyncState.syncing:
        syncSyncing++;
      case ResourceSyncState.pending:
        syncPending++;
      case ResourceSyncState.failed:
        syncFailed++;
      case ResourceSyncState.unknown:
        syncUnknown++;
    }
  }

  return HomeOpsSnapshot([
    HomeOpsRowData(
      title: 'Stacks',
      type: ResourceType.stacks,
      statuses: [
        HomeOpsStatusCount(
          label: 'Running',
          count: stackRunning,
          tone: HomeOpsTone.healthy,
        ),
        HomeOpsStatusCount(
          label: 'In progress',
          count: stackInProgress,
          tone: HomeOpsTone.active,
        ),
        HomeOpsStatusCount(
          label: 'Stopped',
          count: stackStopped,
          tone: HomeOpsTone.attention,
        ),
        HomeOpsStatusCount(
          label: 'Unhealthy',
          count: stackUnhealthy,
          tone: HomeOpsTone.failed,
        ),
        HomeOpsStatusCount(
          label: 'Unknown',
          count: stackUnknown,
          tone: HomeOpsTone.unknown,
        ),
      ],
    ),
    HomeOpsRowData(
      title: 'Deployments',
      type: ResourceType.deployments,
      statuses: [
        HomeOpsStatusCount(
          label: 'Running',
          count: depRunning,
          tone: HomeOpsTone.healthy,
        ),
        HomeOpsStatusCount(
          label: 'In progress',
          count: depInProgress,
          tone: HomeOpsTone.active,
        ),
        HomeOpsStatusCount(
          label: 'Stopped',
          count: depStopped,
          tone: HomeOpsTone.attention,
        ),
        HomeOpsStatusCount(
          label: 'Failed',
          count: depFailed,
          tone: HomeOpsTone.failed,
        ),
        HomeOpsStatusCount(
          label: 'Unknown',
          count: depUnknown,
          tone: HomeOpsTone.unknown,
        ),
      ],
    ),
    HomeOpsRowData(
      title: 'Builds',
      type: ResourceType.builds,
      statuses: [
        HomeOpsStatusCount(
          label: 'Ok',
          count: buildOk,
          tone: HomeOpsTone.healthy,
        ),
        HomeOpsStatusCount(
          label: 'Building',
          count: buildBuilding,
          tone: HomeOpsTone.active,
        ),
        HomeOpsStatusCount(
          label: 'Failed',
          count: buildFailed,
          tone: HomeOpsTone.failed,
        ),
        HomeOpsStatusCount(
          label: 'Unknown',
          count: buildUnknown,
          tone: HomeOpsTone.unknown,
        ),
      ],
    ),
    HomeOpsRowData(
      title: 'Repos',
      type: ResourceType.repos,
      statuses: [
        HomeOpsStatusCount(
          label: 'Ok',
          count: repoOk,
          tone: HomeOpsTone.healthy,
        ),
        HomeOpsStatusCount(
          label: 'Working',
          count: repoWorking,
          tone: HomeOpsTone.active,
        ),
        HomeOpsStatusCount(
          label: 'Failed',
          count: repoFailed,
          tone: HomeOpsTone.failed,
        ),
        HomeOpsStatusCount(
          label: 'Unknown',
          count: repoUnknown,
          tone: HomeOpsTone.unknown,
        ),
      ],
    ),
    HomeOpsRowData(
      title: 'Procedures',
      type: ResourceType.procedures,
      statuses: [
        HomeOpsStatusCount(
          label: 'Ok',
          count: procOk,
          tone: HomeOpsTone.healthy,
        ),
        HomeOpsStatusCount(
          label: 'Running',
          count: procRunning,
          tone: HomeOpsTone.active,
        ),
        HomeOpsStatusCount(
          label: 'Failed',
          count: procFailed,
          tone: HomeOpsTone.failed,
        ),
        HomeOpsStatusCount(
          label: 'Unknown',
          count: procUnknown,
          tone: HomeOpsTone.unknown,
        ),
      ],
    ),
    HomeOpsRowData(
      title: 'Actions',
      type: ResourceType.actions,
      statuses: [
        HomeOpsStatusCount(
          label: 'Ok',
          count: actionOk,
          tone: HomeOpsTone.healthy,
        ),
        HomeOpsStatusCount(
          label: 'Running',
          count: actionRunning,
          tone: HomeOpsTone.active,
        ),
        HomeOpsStatusCount(
          label: 'Failed',
          count: actionFailed,
          tone: HomeOpsTone.failed,
        ),
        HomeOpsStatusCount(
          label: 'Unknown',
          count: actionUnknown,
          tone: HomeOpsTone.unknown,
        ),
      ],
    ),
    HomeOpsRowData(
      title: 'Syncs',
      type: ResourceType.syncs,
      statuses: [
        HomeOpsStatusCount(
          label: 'Ok',
          count: syncOk,
          tone: HomeOpsTone.healthy,
        ),
        HomeOpsStatusCount(
          label: 'Syncing',
          count: syncSyncing,
          tone: HomeOpsTone.active,
        ),
        HomeOpsStatusCount(
          label: 'Pending',
          count: syncPending,
          tone: HomeOpsTone.attention,
        ),
        HomeOpsStatusCount(
          label: 'Failed',
          count: syncFailed,
          tone: HomeOpsTone.failed,
        ),
        HomeOpsStatusCount(
          label: 'Unknown',
          count: syncUnknown,
          tone: HomeOpsTone.unknown,
        ),
      ],
    ),
  ]);
}
