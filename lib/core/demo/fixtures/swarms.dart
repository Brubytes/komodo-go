// Demo fixtures mirror nested, dynamically typed API responses.
// ignore_for_file: avoid_dynamic_calls

part of '../demo_backend.dart';

final List<Map<String, dynamic>> _demoSwarms = [
  <String, dynamic>{
    'id': 'swarm-prod-1',
    'type': 'Swarm',
    'name': 'Production Swarm',
    'template': false,
    'tags': <String>['production'],
    'info': <String, dynamic>{
      'server_ids': <String>['server-1', 'server-2', 'server-4'],
      'state': 'Healthy',
      'err': null,
    },
  },
  <String, dynamic>{
    'id': 'swarm-edge-2',
    'type': 'Swarm',
    'name': 'EU Edge Cluster',
    'template': false,
    'tags': <String>['edge'],
    'info': <String, dynamic>{
      'server_ids': <String>['server-2'],
      'state': 'Healthy',
      'err': null,
    },
  },
];

Map<String, dynamic> _demoSwarmDetail(String? idOrName) {
  final found = _demoSwarms.firstWhere(
    (s) => s['id'] == idOrName || s['name'] == idOrName,
    orElse: () => _demoSwarms.first,
  );
  return <String, dynamic>{
    '_id': <String, dynamic>{r'$oid': found['id']},
    'name': found['name'],
    'description': 'High-availability Docker Swarm cluster managed by Komodo.',
    'template': false,
    'tags': found['tags'],
    'info': <String, dynamic>{},
    'config': <String, dynamic>{
      'server_ids': found['info']['server_ids'],
      'links': <String>[],
      'send_unhealthy_alerts': true,
    },
    'updated_at': DateTime.now().millisecondsSinceEpoch,
  };
}

final List<Map<String, dynamic>> _demoSwarmNodes = [
  <String, dynamic>{
    'ID': 'node-mgr-01',
    'Name': 'primary-manager-1',
    'Hostname': 'prod-node-01',
    'Role': 'manager',
    'Availability': 'active',
    'Labels': <String, dynamic>{'region': 'eu-west'},
    'State': 'ready',
    'ManagerAddr': '10.0.0.10:2377',
    'CreatedAt': DateTime.now()
        .subtract(const Duration(days: 60))
        .toUtc()
        .toIso8601String(),
    'UpdatedAt': DateTime.now().toUtc().toIso8601String(),
  },
  <String, dynamic>{
    'ID': 'node-wrk-02',
    'Name': 'edge-worker-2',
    'Hostname': 'prod-node-02',
    'Role': 'worker',
    'Availability': 'active',
    'Labels': <String, dynamic>{'region': 'eu-west'},
    'State': 'ready',
    'ManagerAddr': null,
    'CreatedAt': DateTime.now()
        .subtract(const Duration(days: 42))
        .toUtc()
        .toIso8601String(),
    'UpdatedAt': DateTime.now().toUtc().toIso8601String(),
  },
  <String, dynamic>{
    'ID': 'node-wrk-03',
    'Name': 'worker-dr-3',
    'Hostname': 'prod-node-03',
    'Role': 'worker',
    'Availability': 'drain',
    'Labels': <String, dynamic>{'region': 'ap-south'},
    'State': 'ready',
    'ManagerAddr': null,
    'CreatedAt': DateTime.now()
        .subtract(const Duration(days: 20))
        .toUtc()
        .toIso8601String(),
    'UpdatedAt': DateTime.now().toUtc().toIso8601String(),
  },
];

final List<Map<String, dynamic>> _demoSwarmServices = [
  <String, dynamic>{
    'ID': 'svc-web-01',
    'Name': 'api-gateway',
    'Image': 'ghcr.io/brubytes/api-gateway:2.4.1@sha256:bc21487101ae4717',
    'Runtime': 'container',
    'Mode': 'Replicated',
    'Replicas': 3,
    'Configs': <String>['gateway-routes.yaml'],
    'Secrets': <String>['jwt-signing-key'],
    'RunningTasks': 3,
    'DesiredTasks': 3,
    'CompletedTasks': 0,
    'State': 'Healthy',
    'CreatedAt': DateTime.now()
        .subtract(const Duration(days: 14))
        .toUtc()
        .toIso8601String(),
    'UpdatedAt': DateTime.now()
        .subtract(const Duration(hours: 2))
        .toUtc()
        .toIso8601String(),
  },
  <String, dynamic>{
    'ID': 'svc-wrk-02',
    'Name': 'billing-worker',
    'Image': 'ghcr.io/brubytes/billing:1.9.0',
    'Runtime': 'container',
    'Mode': 'Replicated',
    'Replicas': 2,
    'Configs': <String>[],
    'Secrets': <String>['stripe-api-key'],
    'RunningTasks': 2,
    'DesiredTasks': 2,
    'CompletedTasks': 0,
    'State': 'Healthy',
    'CreatedAt': DateTime.now()
        .subtract(const Duration(days: 9))
        .toUtc()
        .toIso8601String(),
    'UpdatedAt': DateTime.now()
        .subtract(const Duration(hours: 5))
        .toUtc()
        .toIso8601String(),
  },
  <String, dynamic>{
    'ID': 'svc-ag-03',
    'Name': 'metrics-agent',
    'Image': 'prom/node-exporter:v1.8.2',
    'Runtime': 'container',
    'Mode': 'Global',
    'Replicas': null,
    'Configs': <String>[],
    'Secrets': <String>[],
    'RunningTasks': 2,
    'DesiredTasks': 2,
    'CompletedTasks': 0,
    'State': 'Healthy',
    'CreatedAt': DateTime.now()
        .subtract(const Duration(days: 30))
        .toUtc()
        .toIso8601String(),
    'UpdatedAt': DateTime.now()
        .subtract(const Duration(days: 3))
        .toUtc()
        .toIso8601String(),
  },
];

final List<Map<String, dynamic>> _demoSwarmTasks = [
  <String, dynamic>{
    'ID': 'tsk-a9102fb11c',
    'NodeID': 'node-mgr-01',
    'ServiceID': 'svc-web-01',
    'ContainerID': 'a3ee873ffc1325a758970ac9e23bebeec525',
    'State': 'running',
    'DesiredState': 'running',
    'UpdatedAt': DateTime.now()
        .subtract(const Duration(hours: 2))
        .toUtc()
        .toIso8601String(),
  },
  <String, dynamic>{
    'ID': 'tsk-b8291da44e',
    'NodeID': 'node-wrk-02',
    'ServiceID': 'svc-web-01',
    'ContainerID': 'f19c204411b90aa4562210bc190aa7781234',
    'State': 'running',
    'DesiredState': 'running',
    'UpdatedAt': DateTime.now()
        .subtract(const Duration(hours: 2))
        .toUtc()
        .toIso8601String(),
  },
  <String, dynamic>{
    'ID': 'tsk-c4410ef99a',
    'NodeID': 'node-wrk-02',
    'ServiceID': 'svc-wrk-02',
    'ContainerID': '91cc774209ab45112308ddfe0912bc778899',
    'State': 'running',
    'DesiredState': 'running',
    'UpdatedAt': DateTime.now()
        .subtract(const Duration(hours: 5))
        .toUtc()
        .toIso8601String(),
  },
];

final List<Map<String, dynamic>> _demoSwarmConfigs = [
  <String, dynamic>{
    'ID': 'cfg-routes-01',
    'Name': 'gateway-routes.yaml',
    'InUse': true,
    'CreatedAt': '14 days ago',
    'UpdatedAt': '2 hours ago',
    'Labels': '',
  },
  <String, dynamic>{
    'ID': 'cfg-otel-02',
    'Name': 'otel-collector.yaml',
    'InUse': false,
    'CreatedAt': '30 days ago',
    'UpdatedAt': '30 days ago',
    'Labels': '',
  },
];

final List<Map<String, dynamic>> _demoSwarmSecrets = [
  <String, dynamic>{
    'ID': 'sec-jwt-01',
    'Name': 'jwt-signing-key',
    'Driver': 'internal',
    'InUse': true,
    'CreatedAt': DateTime.now()
        .subtract(const Duration(days: 60))
        .toUtc()
        .toIso8601String(),
    'UpdatedAt': DateTime.now()
        .subtract(const Duration(days: 60))
        .toUtc()
        .toIso8601String(),
  },
  <String, dynamic>{
    'ID': 'sec-stripe-02',
    'Name': 'stripe-api-key',
    'Driver': 'internal',
    'InUse': true,
    'CreatedAt': DateTime.now()
        .subtract(const Duration(days: 15))
        .toUtc()
        .toIso8601String(),
    'UpdatedAt': DateTime.now()
        .subtract(const Duration(days: 15))
        .toUtc()
        .toIso8601String(),
  },
];

Map<String, dynamic> _demoInspectSwarmService(String? service) {
  final found = _demoSwarmServices.firstWhere(
    (s) => s['Name'] == service || s['ID'] == service,
    orElse: () => _demoSwarmServices.first,
  );
  return <String, dynamic>{
    'ID': found['ID'],
    'State': found['State'],
    'Mode': found['Mode'],
    'Replicas': found['Replicas'],
    'Spec': <String, dynamic>{
      'Name': found['Name'],
      'TaskTemplate': <String, dynamic>{
        'ContainerSpec': <String, dynamic>{'Image': found['Image']},
      },
    },
  };
}

Map<String, dynamic> _demoSwarmServiceLog(String? service) {
  final name = service ?? 'api-gateway';
  return <String, dynamic>{
    'stage': 'Get Swarm Service Log',
    'command': 'docker service logs --tail 100 -- $name',
    'stdout':
        '$name.1.tsk-a9102fb@prod-node-01 | 2026-12-06T14:10:01Z INFO Listening on :8080\n'
        '$name.2.tsk-b8291da@prod-node-02 | 2026-12-06T14:10:04Z INFO Healthcheck OK (200)\n'
        '$name.1.tsk-a9102fb@prod-node-01 | 2026-12-06T14:12:19Z INFO GET /v1/status 200 4ms\n',
    'stderr': '',
    'success': true,
  };
}
