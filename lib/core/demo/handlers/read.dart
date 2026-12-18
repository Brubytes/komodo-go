part of '../demo_backend.dart';

Object _handleRead(String type, Map<String, dynamic> params) {
  switch (type) {
    case 'GetVersion':
      return <String, dynamic>{'version': '2.4.0-demo'};
    case 'GetUsername':
      return <String, dynamic>{'username': 'Demo User'};

    case 'ListServers':
      return List<Map<String, dynamic>>.from(_servers);
    case 'GetServer':
      return _serverDetail(id: params['server']?.toString());
    case 'GetSystemStats':
      return _systemStats(params['server']?.toString());
    case 'GetHistoricalServerStats':
      return _historicalServerStats(params);
    case 'GetSystemInformation':
      return _systemInformation(params['server']?.toString());
    case 'ListImages':
    case 'ListDockerImages':
      return List<Map<String, dynamic>>.from(_demoDockerImages);
    case 'InspectImage':
    case 'InspectDockerImage':
      return _demoInspectImage(params['image']?.toString());
    case 'ListImageHistory':
    case 'ListDockerImageHistory':
      return _demoImageHistory(params['image']?.toString());
    case 'ListVolumes':
    case 'ListDockerVolumes':
      return List<Map<String, dynamic>>.from(_demoDockerVolumes);
    case 'InspectVolume':
    case 'InspectDockerVolume':
      return _demoInspectVolume(params['volume']?.toString());
    case 'ListNetworks':
    case 'ListDockerNetworks':
      return List<Map<String, dynamic>>.from(_demoDockerNetworks);
    case 'InspectNetwork':
    case 'InspectDockerNetwork':
      return _demoInspectNetwork(params['network']?.toString());

    case 'ListDeployments':
      return _filterUpdateAvailable(_deployments, params);
    case 'GetDeployment':
      return _deploymentDetail(id: params['deployment']?.toString());

    case 'ListStacks':
      return _filterUpdateAvailable(_stacks, params);
    case 'GetStack':
      return _stackDetail(id: params['stack']?.toString());
    case 'ListStackServices':
      return _stackServices();
    case 'GetStackLog':
    case 'SearchStackLog':
      return _stackLog();
    case 'GetDeploymentLog':
    case 'SearchDeploymentLog':
      return _containerLog();

    case 'ListRepos':
      return List<Map<String, dynamic>>.from(_repos);
    case 'GetRepo':
      return _repoDetail(id: params['repo']?.toString());

    case 'ListBuilds':
      return List<Map<String, dynamic>>.from(_builds);
    case 'GetBuild':
      return _buildDetail(id: params['build']?.toString());
    case 'ListBuildVersions':
      final now = DateTime.now().millisecondsSinceEpoch;
      return <Map<String, dynamic>>[
        <String, dynamic>{
          'version': <String, dynamic>{'major': 1, 'minor': 2, 'patch': 3},
          'ts': now - 7200000,
        },
        <String, dynamic>{
          'version': <String, dynamic>{'major': 1, 'minor': 2, 'patch': 2},
          'ts': now - 86400000,
        },
        <String, dynamic>{
          'version': <String, dynamic>{'major': 1, 'minor': 1, 'patch': 0},
          'ts': now - 259200000,
        },
      ];
    case 'GetBuildMonthlyStats':
      final baseTs = DateTime.now().millisecondsSinceEpoch;
      const counts = [1, 0, 2, 1, 3, 2, 0, 1, 2, 4, 2, 1, 3, 2];
      return <String, dynamic>{
        'total_time': 1845.0,
        'total_count': 24.0,
        'days': <Map<String, dynamic>>[
          for (var i = 0; i < counts.length; i++)
            <String, dynamic>{
              'time': counts[i] * 76.0,
              'count': counts[i].toDouble(),
              'ts': (baseTs - (counts.length - i) * 86400000).toDouble(),
            },
        ],
      };
    case 'GetBuilder':
      return _builderDetail(id: params['builder']?.toString());

    case 'ListResourceSyncs':
      return List<Map<String, dynamic>>.from(_syncs);
    case 'GetResourceSync':
      return _syncDetail(id: params['sync']?.toString());

    case 'ListProcedures':
      return List<Map<String, dynamic>>.from(_procedures);
    case 'GetProcedure':
      return _procedureDetail(id: params['procedure']?.toString());

    case 'ListActions':
      return List<Map<String, dynamic>>.from(_actions);
    case 'GetAction':
      return _actionDetail(id: params['action']?.toString());

    case 'ListContainers':
    case 'ListDockerContainers':
      final serverParam = params['server']?.toString();
      final server = serverParam == null
          ? null
          : _serverById(serverParam) ?? _serverByName(serverParam);
      return [
        for (final container in _containers)
          if (server == null || container['server_id'] == server['id'])
            container,
      ];
    case 'GetContainerLog':
    case 'SearchContainerLog':
      return _containerLog();

    case 'ListTags':
      return List<Map<String, dynamic>>.from(_tags);
    case 'ListVariables':
      return List<Map<String, dynamic>>.from(_variables);
    case 'ListAlerts':
      return _alertsPage(params);
    case 'GetAlert':
      return _alertDetail(params['id']?.toString());
    case 'ListUpdates':
      return _updatesPage(params);
    case 'GetUpdate':
      return _updateDetail(params['id']?.toString());
    case 'ListGitProviderAccounts':
      return List<Map<String, dynamic>>.from(_gitProviderAccounts);
    case 'ListImageRegistryAccounts':
    case 'ListDockerRegistryAccounts':
      return List<Map<String, dynamic>>.from(_dockerRegistryAccounts);
    case 'ListBuilders':
      return List<Map<String, dynamic>>.from(_builders);
    case 'ListAlerters':
      return List<Map<String, dynamic>>.from(_alerters);
    case 'GetAlerter':
      return _alerterDetail(id: params['alerter']?.toString());
    case 'ListSchedules':
      return List<Map<String, dynamic>>.from(_demoSchedules);
    case 'ListUsers':
      return List<Map<String, dynamic>>.from(_demoUsers);
    case 'ListUserGroups':
      return List<Map<String, dynamic>>.from(_demoUserGroups);
    case 'ListApiKeysForServiceUser':
      final userId = params['user']?.toString() ?? '';
      return [
        for (final key in _demoServiceApiKeys)
          if (key['user_id'] == userId) key,
      ];
    case 'ListOnboardingKeys':
      return List<Map<String, dynamic>>.from(_demoOnboardingKeys);
    case 'GetCoreInfo':
      return _demoCoreInfo;
    case 'ExportAllResourcesToToml':
      return <String, dynamic>{'toml': _demoResourcesToml};
    case 'ListSwarms':
      return List<Map<String, dynamic>>.from(_demoSwarms);
    case 'GetSwarm':
      return _demoSwarmDetail(params['swarm']?.toString());
    case 'ListSwarmNodes':
      return List<Map<String, dynamic>>.from(_demoSwarmNodes);
    case 'ListSwarmServices':
      return List<Map<String, dynamic>>.from(_demoSwarmServices);
    case 'InspectSwarmService':
      return _demoInspectSwarmService(params['service']?.toString());
    case 'GetSwarmServiceLog':
      return _demoSwarmServiceLog(params['service']?.toString());
    case 'ListSwarmTasks':
      return List<Map<String, dynamic>>.from(_demoSwarmTasks);
    case 'ListSwarmConfigs':
      return List<Map<String, dynamic>>.from(_demoSwarmConfigs);
    case 'ListSwarmSecrets':
      return List<Map<String, dynamic>>.from(_demoSwarmSecrets);
    case 'ListTerminals':
      return List<Map<String, dynamic>>.from(_demoTerminals);

    default:
      if (type.startsWith('List')) {
        return <Object>[];
      }
      return <String, dynamic>{};
  }
}

List<Map<String, dynamic>> _filterUpdateAvailable(
  List<Map<String, dynamic>> items,
  Map<String, dynamic> params,
) {
  final query = params['query'];
  if (query is! Map) return List<Map<String, dynamic>>.from(items);
  final specific = query['specific'];
  if (specific is! Map || specific['update_available'] != true) {
    return List<Map<String, dynamic>>.from(items);
  }
  return items.where((item) {
    final info = item['info'];
    if (info is! Map) return false;
    if (info['update_available'] == true) return true;
    final services = info['services'];
    return services is List &&
        services.any(
          (service) => service is Map && service['update_available'] == true,
        );
  }).toList();
}
