import 'dart:convert';

import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';

enum ProcedureExecutionCategory {
  stacks('Stacks'),
  deployments('Deployments'),
  builds('Builds'),
  repos('Repos'),
  procedures('Procedures'),
  actions('Actions'),
  syncs('Syncs'),
  servers('Servers'),
  alerters('Alerters'),
  system('System & Control');

  ProcedureExecutionCategory(this.label);

  final String label;
}

class ProcedureExecutionSpec {
  const ProcedureExecutionSpec({
    required this.type,
    required this.label,
    required this.category,
    this.targetKind,
    this.targetParamKey,
    this.isSleep = false,
  });

  final String type;
  final String label;
  final ProcedureExecutionCategory category;
  final ResourceKind? targetKind;
  final String? targetParamKey;
  final bool isSleep;
}

const List<ProcedureExecutionSpec> kProcedureExecutionSpecs = [
  // Stacks
  ProcedureExecutionSpec(
    type: 'DeployStack',
    label: 'Deploy Stack',
    category: ProcedureExecutionCategory.stacks,
    targetKind: ResourceKind.stacks,
    targetParamKey: 'stack',
  ),
  ProcedureExecutionSpec(
    type: 'DeployStackIfChanged',
    label: 'Deploy Stack If Changed',
    category: ProcedureExecutionCategory.stacks,
    targetKind: ResourceKind.stacks,
    targetParamKey: 'stack',
  ),
  ProcedureExecutionSpec(
    type: 'PullStack',
    label: 'Pull Stack',
    category: ProcedureExecutionCategory.stacks,
    targetKind: ResourceKind.stacks,
    targetParamKey: 'stack',
  ),
  ProcedureExecutionSpec(
    type: 'StartStack',
    label: 'Start Stack',
    category: ProcedureExecutionCategory.stacks,
    targetKind: ResourceKind.stacks,
    targetParamKey: 'stack',
  ),
  ProcedureExecutionSpec(
    type: 'RestartStack',
    label: 'Restart Stack',
    category: ProcedureExecutionCategory.stacks,
    targetKind: ResourceKind.stacks,
    targetParamKey: 'stack',
  ),
  ProcedureExecutionSpec(
    type: 'PauseStack',
    label: 'Pause Stack',
    category: ProcedureExecutionCategory.stacks,
    targetKind: ResourceKind.stacks,
    targetParamKey: 'stack',
  ),
  ProcedureExecutionSpec(
    type: 'UnpauseStack',
    label: 'Unpause Stack',
    category: ProcedureExecutionCategory.stacks,
    targetKind: ResourceKind.stacks,
    targetParamKey: 'stack',
  ),
  ProcedureExecutionSpec(
    type: 'StopStack',
    label: 'Stop Stack',
    category: ProcedureExecutionCategory.stacks,
    targetKind: ResourceKind.stacks,
    targetParamKey: 'stack',
  ),
  ProcedureExecutionSpec(
    type: 'DestroyStack',
    label: 'Destroy Stack',
    category: ProcedureExecutionCategory.stacks,
    targetKind: ResourceKind.stacks,
    targetParamKey: 'stack',
  ),

  // Deployments
  ProcedureExecutionSpec(
    type: 'Deploy',
    label: 'Deploy',
    category: ProcedureExecutionCategory.deployments,
    targetKind: ResourceKind.deployments,
    targetParamKey: 'deployment',
  ),
  ProcedureExecutionSpec(
    type: 'PullDeployment',
    label: 'Pull Deployment',
    category: ProcedureExecutionCategory.deployments,
    targetKind: ResourceKind.deployments,
    targetParamKey: 'deployment',
  ),
  ProcedureExecutionSpec(
    type: 'StartDeployment',
    label: 'Start Deployment',
    category: ProcedureExecutionCategory.deployments,
    targetKind: ResourceKind.deployments,
    targetParamKey: 'deployment',
  ),
  ProcedureExecutionSpec(
    type: 'RestartDeployment',
    label: 'Restart Deployment',
    category: ProcedureExecutionCategory.deployments,
    targetKind: ResourceKind.deployments,
    targetParamKey: 'deployment',
  ),
  ProcedureExecutionSpec(
    type: 'PauseDeployment',
    label: 'Pause Deployment',
    category: ProcedureExecutionCategory.deployments,
    targetKind: ResourceKind.deployments,
    targetParamKey: 'deployment',
  ),
  ProcedureExecutionSpec(
    type: 'UnpauseDeployment',
    label: 'Unpause Deployment',
    category: ProcedureExecutionCategory.deployments,
    targetKind: ResourceKind.deployments,
    targetParamKey: 'deployment',
  ),
  ProcedureExecutionSpec(
    type: 'StopDeployment',
    label: 'Stop Deployment',
    category: ProcedureExecutionCategory.deployments,
    targetKind: ResourceKind.deployments,
    targetParamKey: 'deployment',
  ),
  ProcedureExecutionSpec(
    type: 'DestroyDeployment',
    label: 'Destroy Deployment',
    category: ProcedureExecutionCategory.deployments,
    targetKind: ResourceKind.deployments,
    targetParamKey: 'deployment',
  ),

  // Builds
  ProcedureExecutionSpec(
    type: 'RunBuild',
    label: 'Run Build',
    category: ProcedureExecutionCategory.builds,
    targetKind: ResourceKind.builds,
    targetParamKey: 'build',
  ),
  ProcedureExecutionSpec(
    type: 'CancelBuild',
    label: 'Cancel Build',
    category: ProcedureExecutionCategory.builds,
    targetKind: ResourceKind.builds,
    targetParamKey: 'build',
  ),

  // Repos
  ProcedureExecutionSpec(
    type: 'CloneRepo',
    label: 'Clone Repo',
    category: ProcedureExecutionCategory.repos,
    targetKind: ResourceKind.repos,
    targetParamKey: 'repo',
  ),
  ProcedureExecutionSpec(
    type: 'PullRepo',
    label: 'Pull Repo',
    category: ProcedureExecutionCategory.repos,
    targetKind: ResourceKind.repos,
    targetParamKey: 'repo',
  ),
  ProcedureExecutionSpec(
    type: 'BuildRepo',
    label: 'Build Repo',
    category: ProcedureExecutionCategory.repos,
    targetKind: ResourceKind.repos,
    targetParamKey: 'repo',
  ),
  ProcedureExecutionSpec(
    type: 'CancelRepoBuild',
    label: 'Cancel Repo Build',
    category: ProcedureExecutionCategory.repos,
    targetKind: ResourceKind.repos,
    targetParamKey: 'repo',
  ),

  // Procedures & Actions
  ProcedureExecutionSpec(
    type: 'RunProcedure',
    label: 'Run Procedure',
    category: ProcedureExecutionCategory.procedures,
    targetKind: ResourceKind.procedures,
    targetParamKey: 'procedure',
  ),
  ProcedureExecutionSpec(
    type: 'RunAction',
    label: 'Run Action',
    category: ProcedureExecutionCategory.actions,
    targetKind: ResourceKind.actions,
    targetParamKey: 'action',
  ),

  // Syncs
  ProcedureExecutionSpec(
    type: 'RunSync',
    label: 'Run Sync',
    category: ProcedureExecutionCategory.syncs,
    targetKind: ResourceKind.syncs,
    targetParamKey: 'sync',
  ),

  // Servers
  ProcedureExecutionSpec(
    type: 'StartAllContainers',
    label: 'Start All Containers',
    category: ProcedureExecutionCategory.servers,
    targetKind: ResourceKind.servers,
    targetParamKey: 'server',
  ),
  ProcedureExecutionSpec(
    type: 'RestartAllContainers',
    label: 'Restart All Containers',
    category: ProcedureExecutionCategory.servers,
    targetKind: ResourceKind.servers,
    targetParamKey: 'server',
  ),
  ProcedureExecutionSpec(
    type: 'StopAllContainers',
    label: 'Stop All Containers',
    category: ProcedureExecutionCategory.servers,
    targetKind: ResourceKind.servers,
    targetParamKey: 'server',
  ),
  ProcedureExecutionSpec(
    type: 'PauseAllContainers',
    label: 'Pause All Containers',
    category: ProcedureExecutionCategory.servers,
    targetKind: ResourceKind.servers,
    targetParamKey: 'server',
  ),
  ProcedureExecutionSpec(
    type: 'UnpauseAllContainers',
    label: 'Unpause All Containers',
    category: ProcedureExecutionCategory.servers,
    targetKind: ResourceKind.servers,
    targetParamKey: 'server',
  ),
  ProcedureExecutionSpec(
    type: 'PruneContainers',
    label: 'Prune Containers',
    category: ProcedureExecutionCategory.servers,
    targetKind: ResourceKind.servers,
    targetParamKey: 'server',
  ),
  ProcedureExecutionSpec(
    type: 'PruneImages',
    label: 'Prune Images',
    category: ProcedureExecutionCategory.servers,
    targetKind: ResourceKind.servers,
    targetParamKey: 'server',
  ),
  ProcedureExecutionSpec(
    type: 'PruneVolumes',
    label: 'Prune Volumes',
    category: ProcedureExecutionCategory.servers,
    targetKind: ResourceKind.servers,
    targetParamKey: 'server',
  ),
  ProcedureExecutionSpec(
    type: 'PruneNetworks',
    label: 'Prune Networks',
    category: ProcedureExecutionCategory.servers,
    targetKind: ResourceKind.servers,
    targetParamKey: 'server',
  ),
  ProcedureExecutionSpec(
    type: 'PruneBuildx',
    label: 'Prune Buildx',
    category: ProcedureExecutionCategory.servers,
    targetKind: ResourceKind.servers,
    targetParamKey: 'server',
  ),
  ProcedureExecutionSpec(
    type: 'PruneSystem',
    label: 'Prune System',
    category: ProcedureExecutionCategory.servers,
    targetKind: ResourceKind.servers,
    targetParamKey: 'server',
  ),

  // Alerters
  ProcedureExecutionSpec(
    type: 'TestAlerter',
    label: 'Test Alerter',
    category: ProcedureExecutionCategory.alerters,
    targetKind: ResourceKind.alerters,
    targetParamKey: 'alerter',
  ),

  // System & Control
  ProcedureExecutionSpec(
    type: 'Sleep',
    label: 'Sleep (delay)',
    category: ProcedureExecutionCategory.system,
    isSleep: true,
  ),
  ProcedureExecutionSpec(
    type: 'BackupCoreDatabase',
    label: 'Backup Core Database',
    category: ProcedureExecutionCategory.system,
  ),
  ProcedureExecutionSpec(
    type: 'ClearRepoCache',
    label: 'Clear Repo Cache',
    category: ProcedureExecutionCategory.system,
  ),
  ProcedureExecutionSpec(
    type: 'GlobalAutoUpdate',
    label: 'Global Auto Update',
    category: ProcedureExecutionCategory.system,
  ),
  ProcedureExecutionSpec(
    type: 'None',
    label: 'None (no-op)',
    category: ProcedureExecutionCategory.system,
  ),
];

ProcedureExecutionSpec? specForExecutionType(String type) {
  for (final spec in kProcedureExecutionSpecs) {
    if (spec.type == type) return spec;
  }
  return null;
}

/// Serializes [stages] into Komodo Core's `UpdateProcedure` `stages` payload.
List<Map<String, dynamic>> serializeProcedureStages(
  List<ProcedureStage> stages,
) {
  return [
    for (final stage in stages)
      <String, dynamic>{
        'name': stage.name,
        'enabled': stage.enabled,
        'executions': [
          for (final exec in stage.executions)
            <String, dynamic>{
              'execution': exec.execution,
              'enabled': exec.enabled,
            },
        ],
      },
  ];
}

/// Deep equality comparison for two stage lists (handles arbitrary dynamic
/// execution payloads cleanly).
bool procedureStagesEqual(List<ProcedureStage> a, List<ProcedureStage> b) {
  return jsonEncode(serializeProcedureStages(a)) ==
      jsonEncode(serializeProcedureStages(b));
}
