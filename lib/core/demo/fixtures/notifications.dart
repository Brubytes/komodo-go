// Demo fixtures mirror nested, dynamically typed API responses.
// ignore_for_file: avoid_dynamic_calls

part of '../demo_backend.dart';

final List<Map<String, dynamic>> _alerters = [
  _alerterListItem(
    id: 'alerter-1',
    name: 'Ops Slack',
    enabled: true,
    endpointType: 'Slack',
    tags: ['Production'],
    config: <String, dynamic>{
      'enabled': true,
      'endpoint': <String, dynamic>{
        'type': 'Slack',
        'params': <String, dynamic>{
          'url': 'https://hooks.slack.com/services/demo/demo/demo',
        },
      },
      'alert_types': <String>['ServerUnreachable', 'BuildFailed'],
      'resources': <Map<String, dynamic>>[_targetVariant('Server', 'server-2')],
      'except_resources': <Map<String, dynamic>>[],
      'maintenance_windows': <Map<String, dynamic>>[],
    },
  ),
  _alerterListItem(
    id: 'alerter-2',
    name: 'Email Fallback',
    enabled: false,
    endpointType: 'Email',
    tags: ['Staging'],
    config: <String, dynamic>{
      'enabled': false,
      'endpoint': <String, dynamic>{
        'type': 'Email',
        'params': <String, dynamic>{'email': 'ops@example.com'},
      },
      'alert_types': <String>['DeploymentAutoUpdated'],
      'resources': <Map<String, dynamic>>[
        _targetVariant('Deployment', 'deployment-2'),
      ],
      'except_resources': <Map<String, dynamic>>[],
      'maintenance_windows': <Map<String, dynamic>>[],
    },
  ),
  _alerterListItem(
    id: 'alerter-3',
    name: 'Ntfy Alerts',
    enabled: true,
    endpointType: 'Ntfy',
    tags: ['Incident'],
    config: <String, dynamic>{
      'enabled': true,
      'endpoint': <String, dynamic>{
        'type': 'Ntfy',
        'params': <String, dynamic>{
          'url': 'https://ntfy.sh/example',
          'email': 'demo@example.com',
        },
      },
      'alert_types': <String>['ServerUnreachable', 'BuildFailed'],
      'resources': <Map<String, dynamic>>[
        _targetVariant('Server', 'server-2'),
        _targetVariant('Build', 'build-3'),
      ],
      'except_resources': <Map<String, dynamic>>[
        _targetVariant('Server', 'server-4'),
      ],
      'maintenance_windows': <Map<String, dynamic>>[
        <String, dynamic>{
          'name': 'Nightly Maintenance',
          'description': 'No alerts during nightly maintenance',
          'schedule_type': 'Daily',
          'hour': 2,
          'minute': 0,
          'duration_minutes': 90,
          'timezone': 'UTC',
          'enabled': true,
        },
      ],
    },
  ),
];

final List<Map<String, dynamic>> _alerts = [
  _alertItem(
    id: 'alert-1',
    level: 'Critical',
    timestamp: DateTime.now().millisecondsSinceEpoch - 900000,
    resolved: false,
    target: _targetVariant('Server', 'server-3'),
    variant: 'ServerUnreachable',
    data: <String, dynamic>{'server_name': 'Staging Node'},
  ),
  _alertItem(
    id: 'alert-2',
    level: 'Ok',
    timestamp: DateTime.now().millisecondsSinceEpoch - 5400000,
    resolved: true,
    resolvedTs: DateTime.now().millisecondsSinceEpoch - 3600000,
    target: _targetVariant('Deployment', 'deployment-2'),
    variant: 'DeploymentAutoUpdated',
    data: <String, dynamic>{'name': 'API'},
  ),
  if (_latestRun('build-3') case final run when run.success == false)
    _alertItem(
      id: 'alert-3',
      level: 'Warning',
      timestamp: run.endTs,
      resolved: false,
      target: _targetVariant('Build', run.buildId),
      variant: 'BuildFailed',
      data: <String, dynamic>{'name': run.name},
    ),
  _alertItem(
    id: 'alert-4',
    level: 'Ok',
    timestamp: DateTime.now().millisecondsSinceEpoch - 300000,
    resolved: true,
    resolvedTs: DateTime.now().millisecondsSinceEpoch - 240000,
    target: _targetVariant('Server', 'server-1'),
    variant: 'ServerRecovered',
    data: <String, dynamic>{'server_name': 'Primary Node'},
  ),
  _alertItem(
    id: 'alert-5',
    level: 'Warning',
    timestamp: DateTime.now().millisecondsSinceEpoch - 4200000,
    resolved: true,
    resolvedTs: DateTime.now().millisecondsSinceEpoch - 3900000,
    target: _targetVariant('Deployment', 'deployment-6'),
    variant: 'DeploymentRestarting',
    data: <String, dynamic>{'name': 'Metrics'},
  ),
  _alertItem(
    id: 'alert-6',
    level: 'Critical',
    timestamp: DateTime.now().millisecondsSinceEpoch - 2400000,
    resolved: true,
    resolvedTs: DateTime.now().millisecondsSinceEpoch - 1800000,
    target: _targetVariant('ResourceSync', 'sync-3'),
    variant: 'ResourceSyncFailed',
    data: <String, dynamic>{'name': 'Edge Config'},
  ),
  _alertItem(
    id: 'alert-7',
    level: 'Warning',
    timestamp: DateTime.now().millisecondsSinceEpoch - 10800000,
    resolved: true,
    resolvedTs: DateTime.now().millisecondsSinceEpoch - 10200000,
    target: _targetVariant('Repo', 'repo-3'),
    variant: 'RepoPullFailed',
    data: <String, dynamic>{'name': 'Ops Config'},
  ),
  _alertItem(
    id: 'alert-8',
    level: 'Ok',
    timestamp: DateTime.now().millisecondsSinceEpoch - 420000,
    resolved: true,
    resolvedTs: DateTime.now().millisecondsSinceEpoch - 360000,
    target: _targetVariant('Build', 'build-2'),
    variant: 'BuildRecovered',
    data: <String, dynamic>{'name': 'Web Image'},
  ),
];

final List<Map<String, dynamic>> _updates = [
  for (final run in _buildRuns) run.toUpdate(),
  _updateItem(
    id: 'update-1',
    operation: 'DeployStack',
    startTs: DateTime.now().millisecondsSinceEpoch - 7200000,
    success: true,
    username: 'demo',
    operatorName: 'Demo User',
    status: 'Complete',
    version: const <String, dynamic>{'major': 1, 'minor': 2, 'patch': 3},
    otherData: 'stack=Production Stack',
    target: _targetVariant('Stack', 'stack-1'),
  ),
  _updateItem(
    id: 'update-3',
    operation: 'SyncResources',
    startTs: DateTime.now().millisecondsSinceEpoch - 2400000,
    success: true,
    username: 'demo',
    operatorName: 'Demo User',
    status: 'Complete',
    version: const <String, dynamic>{'major': 1, 'minor': 2, 'patch': 8},
    otherData: 'sync=Edge Config',
    target: _targetVariant('ResourceSync', 'sync-3'),
  ),
  _updateItem(
    id: 'update-4',
    operation: 'PullRepo',
    startTs: DateTime.now().millisecondsSinceEpoch - 1200000,
    success: false,
    username: 'automation',
    operatorName: 'Scheduler',
    status: 'InProgress',
    version: const <String, dynamic>{'major': 1, 'minor': 4, 'patch': 1},
    otherData: 'repo=Komodo Web',
    target: _targetVariant('Repo', 'repo-2'),
  ),
  _updateItem(
    id: 'update-5',
    operation: 'DeployStack',
    startTs: DateTime.now().millisecondsSinceEpoch - 600000,
    success: false,
    username: 'demo',
    operatorName: 'Demo User',
    status: 'Queued',
    version: const <String, dynamic>{'major': 1, 'minor': 4, 'patch': 2},
    otherData: 'stack=Staging Stack',
    target: _targetVariant('Stack', 'stack-2'),
  ),
  _updateItem(
    id: 'update-6',
    operation: 'RestartDeployment',
    startTs: DateTime.now().millisecondsSinceEpoch - 540000,
    success: true,
    username: 'automation',
    operatorName: 'Scheduler',
    status: 'Complete',
    version: const <String, dynamic>{'major': 1, 'minor': 4, 'patch': 2},
    otherData: 'deployment=Metrics',
    target: _targetVariant('Deployment', 'deployment-6'),
  ),
  _updateItem(
    id: 'update-8',
    operation: 'SyncResources',
    startTs: DateTime.now().millisecondsSinceEpoch - 300000,
    success: true,
    username: 'demo',
    operatorName: 'Demo User',
    status: 'Complete',
    version: const <String, dynamic>{'major': 1, 'minor': 4, 'patch': 2},
    otherData: 'sync=Resource Sync',
    target: _targetVariant('ResourceSync', 'sync-1'),
  ),
  _updateItem(
    id: 'update-9',
    operation: 'PullRepo',
    startTs: DateTime.now().millisecondsSinceEpoch - 210000,
    success: true,
    username: 'automation',
    operatorName: 'Scheduler',
    status: 'Complete',
    version: const <String, dynamic>{'major': 1, 'minor': 4, 'patch': 3},
    otherData: 'repo=Komodo API',
    target: _targetVariant('Repo', 'repo-1'),
  ),
]..sort((a, b) => (b['start_ts'] as int).compareTo(a['start_ts'] as int));

Map<String, dynamic> _alertItem({
  required String id,
  required String level,
  required int timestamp,
  required bool resolved,
  required Map<String, dynamic> target,
  required String variant,
  required Map<String, dynamic> data,
  int? resolvedTs,
}) {
  return <String, dynamic>{
    'id': id,
    'ts': timestamp,
    'resolved': resolved,
    'level': level,
    'target': target,
    'data': <String, dynamic>{variant: data},
    'resolved_ts': ?resolvedTs,
  };
}

Map<String, dynamic> _updateItem({
  required String id,
  required String operation,
  required int startTs,
  required bool success,
  required String username,
  required String operatorName,
  required String status,
  required Map<String, dynamic> version,
  required String otherData,
  required Map<String, dynamic> target,
}) {
  return <String, dynamic>{
    'id': id,
    'operation': operation,
    'start_ts': startTs,
    'success': success,
    'username': username,
    'operator': operatorName,
    'status': status,
    'version': version,
    'other_data': otherData,
    'target': target,
  };
}

Map<String, dynamic> _targetVariant(String variant, String id) {
  return <String, dynamic>{variant: id};
}

Map<String, dynamic> _alertsPage(Map<String, dynamic> params) {
  final page = _readPage(params['page']);
  if (page > 0) {
    return <String, dynamic>{'alerts': <Object>[], 'next_page': null};
  }
  final query = params['query'];
  final filtered = query is Map
      ? _alerts.where((alert) => _matchesAlertQuery(alert, query)).toList()
      : _alerts;
  return <String, dynamic>{'alerts': filtered, 'next_page': null};
}

Map<String, dynamic> _alertDetail(String? id) {
  return _alerts.firstWhere(
    (alert) => alert['id'] == id,
    orElse: () => _alerts.first,
  );
}

Map<String, dynamic> _updatesPage(Map<String, dynamic> params) {
  final page = _readPage(params['page']);
  if (page > 0) {
    return <String, dynamic>{'updates': <Object>[], 'next_page': null};
  }
  final query = params['query'];
  final filtered = query is Map
      ? _updates.where((update) => _matchesUpdateQuery(update, query)).toList()
      : _updates;
  return <String, dynamic>{'updates': filtered, 'next_page': null};
}

bool _matchesAlertQuery(
  Map<String, dynamic> alert,
  Map<dynamic, dynamic> query,
) {
  if (query.containsKey('resolved') && alert['resolved'] != query['resolved']) {
    return false;
  }
  final level = query['level']?.toString().toUpperCase();
  if (level != null && alert['level']?.toString().toUpperCase() != level) {
    return false;
  }
  final targetType = query['target.type']?.toString();
  if (targetType != null && !_targetMatchesType(alert['target'], targetType)) {
    return false;
  }
  return true;
}

bool _matchesUpdateQuery(
  Map<String, dynamic> update,
  Map<dynamic, dynamic> query,
) {
  final targetId = query['target.id']?.toString();
  if (targetId != null && !_targetMatchesId(update['target'], targetId)) {
    return false;
  }
  if (query['operation'] != null && query['operation'] != update['operation']) {
    return false;
  }
  final status = query['status']?.toString().toLowerCase();
  if (status != null && update['status']?.toString().toLowerCase() != status) {
    return false;
  }
  if (query.containsKey('success') && update['success'] != query['success']) {
    return false;
  }
  final targetType = query['target.type']?.toString();
  if (targetType != null && !_targetMatchesType(update['target'], targetType)) {
    return false;
  }
  final target = query['target'];
  if (target is Map) {
    final type = target['type']?.toString();
    final id = target['id']?.toString();
    if (type != null && !_targetMatchesType(update['target'], type)) {
      return false;
    }
    if (id != null && !_targetMatchesId(update['target'], id)) {
      return false;
    }
  }
  return true;
}

bool _targetMatchesType(Object? target, String expectedType) {
  if (target is! Map) return false;
  if (target.length == 1) {
    return target.keys.first.toString().toLowerCase() ==
        expectedType.toLowerCase();
  }
  return target['type']?.toString().toLowerCase() == expectedType.toLowerCase();
}

bool _targetMatchesId(Object? target, String expectedId) {
  if (target is! Map) return false;
  if (target.length == 1) {
    return target.values.first?.toString() == expectedId;
  }
  return target['id']?.toString() == expectedId;
}

/// Detail for `GetUpdate` includes the execution log.
Map<String, dynamic> _updateDetail(String? id) {
  final item = _updates.firstWhere(
    (update) => update['id'] == id,
    orElse: () => _updates.first,
  );
  final start = item['start_ts'] as int;
  final running =
      item['status'] == 'InProgress' ||
      item['status'] == 'Running' ||
      item['status'] == 'Queued';
  final success = item['success'] == true;
  return <String, dynamic>{
    ...item,
    if (!running) 'end_ts': start + _demoRunDurationMs,
    'logs': <Map<String, dynamic>>[
      if (!running)
        <String, dynamic>{
          'stage': item['operation'],
          'command': 'komodo run ${item['operation']}',
          'stdout': 'Started ${item['operation']}${success ? "\nDone." : ""}',
          'stderr': success
              ? ''
              : 'Failed to build image: dependency installation failed.',
          'success': item['success'],
          'start_ts': start,
          'end_ts': start + _demoRunDurationMs,
        },
    ],
  };
}

int _readPage(Object? value) {
  if (value is int) return value;
  if (value is double) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

Map<String, dynamic> _alerterListItem({
  required String id,
  required String name,
  required bool enabled,
  required String endpointType,
  Map<String, dynamic>? config,
  List<String> tags = const <String>[],
  bool template = false,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'template': template,
    'tags': tags,
    'config': ?config,
    'updated_at': DateTime.now().toUtc().toIso8601String(),
    'info': <String, dynamic>{
      'enabled': enabled,
      'endpoint_type': endpointType,
    },
  };
}

Map<String, dynamic> _alerterDetail({required String? id}) {
  final match = id == null ? null : _alerterById(id) ?? _alerterByName(id);
  final alerter = match ?? _alerters.first;
  final now = DateTime.now().toUtc().toIso8601String();
  final endpointType = (alerter['info']?['endpoint_type'] ?? 'Slack')
      .toString();

  final storedConfig = alerter['config'];
  if (storedConfig is Map) {
    final configMap = storedConfig.map((k, v) => MapEntry(k.toString(), v));
    return <String, dynamic>{
      'alerter': <String, dynamic>{
        'id': alerter['id'],
        'name': alerter['name'],
        'description': alerter['description'] ?? '',
        'template': alerter['template'] ?? false,
        'tags': alerter['tags'] ?? <String>[],
        'updated_at': alerter['updated_at'] ?? now,
      },
      'updated_at': alerter['updated_at'] ?? now,
      'config': configMap,
    };
  }

  final endpoint = switch (endpointType) {
    'Email' => <String, dynamic>{
      'type': 'Email',
      'params': <String, dynamic>{'email': 'ops@example.com'},
    },
    'Ntfy' => <String, dynamic>{
      'type': 'Ntfy',
      'params': <String, dynamic>{
        'url': 'https://ntfy.sh/example',
        'email': 'demo@example.com',
      },
    },
    _ => <String, dynamic>{
      'type': 'Slack',
      'params': <String, dynamic>{
        'url': 'https://hooks.slack.com/services/demo/demo/demo',
      },
    },
  };

  return <String, dynamic>{
    'alerter': <String, dynamic>{
      'id': alerter['id'],
      'name': alerter['name'],
      'description': alerter['description'] ?? '',
      'template': alerter['template'] ?? false,
      'tags': alerter['tags'] ?? <String>[],
      'updated_at': now,
    },
    'updated_at': now,
    'config': <String, dynamic>{
      'enabled': alerter['info']?['enabled'] ?? false,
      'endpoint': endpoint,
      'alert_types': <String>[
        'ServerUnreachable',
        'BuildFailed',
        'DeploymentAutoUpdated',
      ],
      'resources': <Map<String, dynamic>>[
        _targetVariant('Server', 'server-2'),
        _targetVariant('Build', 'build-3'),
      ],
      'except_resources': <Map<String, dynamic>>[
        _targetVariant('Server', 'server-4'),
      ],
      'maintenance_windows': <Map<String, dynamic>>[
        <String, dynamic>{
          'name': 'Nightly Maintenance',
          'description': 'No alerts during nightly maintenance',
          'schedule_type': 'Daily',
          'hour': 2,
          'minute': 0,
          'duration_minutes': 90,
          'timezone': 'UTC',
          'enabled': true,
        },
      ],
    },
  };
}

Map<String, dynamic>? _alerterById(String id) {
  return _alerters.cast<Map<String, dynamic>?>().firstWhere(
    (a) => a?['id'] == id,
    orElse: () => null,
  );
}

Map<String, dynamic>? _alerterByName(String name) {
  return _alerters.cast<Map<String, dynamic>?>().firstWhere(
    (a) => a?['name'] == name,
    orElse: () => null,
  );
}
