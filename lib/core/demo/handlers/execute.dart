part of '../demo_backend.dart';

Object _handleExecute(String type, Map<String, dynamic> params) {
  switch (type) {
    case 'DestroyDeployment':
      final deploymentId = params['deployment']?.toString();
      if (deploymentId != null) {
        _deployments.removeWhere(
          (d) => d['id'] == deploymentId || d['name'] == deploymentId,
        );
      }
      return <String, dynamic>{};
    case 'DestroyStack':
      final stackId = params['stack']?.toString();
      if (stackId != null) {
        _stacks.removeWhere(
          (s) => s['id'] == stackId || s['name'] == stackId,
        );
      }
      return <String, dynamic>{};
    case 'StopContainer':
    case 'RestartContainer':
      return <String, dynamic>{};
    case 'SendAlert':
      final level = params['level']?.toString() ?? 'WARNING';
      final message = params['message']?.toString() ?? 'Custom alert';
      final details = params['details']?.toString() ?? '';
      _alerts.insert(
        0,
        _alertItem(
          id: 'alert-custom-${DateTime.now().millisecondsSinceEpoch}',
          level: level,
          timestamp: DateTime.now().millisecondsSinceEpoch,
          resolved: false,
          target: _targetVariant('System', 'system'),
          variant: 'Custom',
          data: <String, dynamic>{
            'message': message,
            if (details.isNotEmpty) 'details': details,
          },
        ),
      );
      return <String, dynamic>{};
    case 'BackupCoreDatabase':
    case 'ClearRepoCache':
    case 'RotateAllServerKeys':
    case 'UpdateSwarmNode':
      final nodeId = params['node']?.toString() ?? '';
      final avail = params['availability']?.toString();
      final idx = _demoSwarmNodes.indexWhere((n) => n['ID'] == nodeId);
      if (idx != -1 && avail != null) {
        _demoSwarmNodes[idx] = {
          ..._demoSwarmNodes[idx],
          'Availability': avail,
        };
      }
      return <String, dynamic>{};
    case 'RemoveSwarmServices':
      final names =
          (params['services'] as List?)?.map((e) => e.toString()).toSet() ??
          const <String>{};
      _demoSwarmServices.removeWhere(
        (s) => names.contains(s['Name']) || names.contains(s['ID']),
      );
      return <String, dynamic>{};
    case 'CreateSwarmConfig':
      final name = params['name']?.toString() ?? 'config';
      _demoSwarmConfigs.add(<String, dynamic>{
        'ID': 'cfg-${DateTime.now().millisecondsSinceEpoch}',
        'Name': name,
        'InUse': false,
        'CreatedAt': 'just now',
        'UpdatedAt': 'just now',
        'Labels': '',
      });
      return <String, dynamic>{};
    case 'RemoveSwarmConfigs':
      final names =
          (params['configs'] as List?)?.map((e) => e.toString()).toSet() ??
          const <String>{};
      _demoSwarmConfigs.removeWhere(
        (c) => names.contains(c['Name']) || names.contains(c['ID']),
      );
      return <String, dynamic>{};
    case 'CreateSwarmSecret':
      final name = params['name']?.toString() ?? 'secret';
      _demoSwarmSecrets.add(<String, dynamic>{
        'ID': 'sec-${DateTime.now().millisecondsSinceEpoch}',
        'Name': name,
        'Driver': null,
        'InUse': false,
        'CreatedAt': DateTime.now().toUtc().toIso8601String(),
        'UpdatedAt': DateTime.now().toUtc().toIso8601String(),
      });
      return <String, dynamic>{};
    case 'RemoveSwarmSecrets':
      final names =
          (params['secrets'] as List?)?.map((e) => e.toString()).toSet() ??
          const <String>{};
      _demoSwarmSecrets.removeWhere(
        (s) => names.contains(s['Name']) || names.contains(s['ID']),
      );
      return <String, dynamic>{};
    case 'DeleteImage':
      final name = params['name']?.toString() ?? '';
      _demoDockerImages.removeWhere(
        (img) => img['id'] == name || img['name'] == name,
      );
      return <String, dynamic>{};
    case 'DeleteVolume':
      final name = params['name']?.toString() ?? '';
      _demoDockerVolumes.removeWhere((v) => v['name'] == name);
      return <String, dynamic>{};
    case 'DeleteNetwork':
      final name = params['name']?.toString() ?? '';
      _demoDockerNetworks.removeWhere(
        (n) => n['name'] == name || n['id'] == name,
      );
      return <String, dynamic>{};
    case 'PruneImages':
      _demoDockerImages.removeWhere((img) => img['in_use'] != true);
      return <String, dynamic>{};
    case 'PruneVolumes':
      _demoDockerVolumes.removeWhere((v) => v['in_use'] != true);
      return <String, dynamic>{};
    case 'PruneNetworks':
      _demoDockerNetworks.removeWhere(
        (n) =>
            n['in_use'] != true &&
            n['name'] != 'bridge' &&
            n['name'] != 'host' &&
            n['name'] != 'none',
      );
      return <String, dynamic>{};
    case 'PruneSystem':
      _demoDockerImages.removeWhere((img) => img['in_use'] != true);
      _demoDockerNetworks.removeWhere(
        (n) =>
            n['in_use'] != true &&
            n['name'] != 'bridge' &&
            n['name'] != 'host' &&
            n['name'] != 'none',
      );
      return <String, dynamic>{};
    case 'PruneContainers':
    case 'PruneBuildx':
    case 'PruneDockerBuilders':
    case 'StartAllContainers':
    case 'RestartAllContainers':
    case 'PauseAllContainers':
    case 'UnpauseAllContainers':
    case 'StopAllContainers':
    case 'UnpauseStack':
    case 'RunStackService':
    case 'CancelRepoBuild':
    case 'CancelAction':
    case 'CancelProcedure':
    case 'CancelDeploy':
    case 'CancelStackDeploy':
    case 'TestAlerter':
    case 'DeployStackIfChanged':
    case 'BatchDeployStackIfChanged':
    case 'GlobalAutoUpdate':
      return <String, dynamic>{};
    default:
      return <String, dynamic>{};
  }
}
