// Demo fixtures mirror nested, dynamically typed API responses.
// ignore_for_file: avoid_dynamic_calls

part of '../demo_backend.dart';

final List<Map<String, dynamic>> _syncs = [
  _syncListItem(
    id: 'sync-1',
    name: 'Resource Sync',
    repo: 'komodo/ops-config',
    branch: 'main',
    state: 'Ok',
  ),
  _syncListItem(
    id: 'sync-2',
    name: 'Staging Sync',
    repo: 'komodo/staging-stack',
    branch: 'develop',
    state: 'Syncing',
  ),
  _syncListItem(
    id: 'sync-3',
    name: 'Edge Config',
    repo: 'komodo/edge-stack',
    branch: 'main',
    state: 'Ok',
  ),
  _syncListItem(
    id: 'sync-4',
    name: 'Sandbox Sync',
    repo: 'komodo/sandbox-stack',
    branch: 'experiment',
    state: 'Pending',
  ),
];

final List<Map<String, dynamic>> _procedures = [
  _procedureListItem(
    id: 'procedure-1',
    name: 'Nightly Cleanup',
    stages: 3,
    state: 'Ok',
  ),
  _procedureListItem(
    id: 'procedure-2',
    name: 'Rotate Secrets',
    stages: 5,
    state: 'Running',
  ),
  _procedureListItem(
    id: 'procedure-3',
    name: 'Incident Drill',
    stages: 2,
    state: 'Ok',
  ),
];

final List<Map<String, dynamic>> _actions = [
  _actionListItem(id: 'action-1', name: 'Restart Web', state: 'Ok'),
  _actionListItem(id: 'action-2', name: 'Flush Cache', state: 'Running'),
  _actionListItem(id: 'action-3', name: 'Rollback Release', state: 'Ok'),
];

Map<String, dynamic> _syncListItem({
  required String id,
  required String name,
  required String repo,
  required String branch,
  required String state,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'template': false,
    'tags': <String>[],
    'info': <String, dynamic>{
      'last_sync_ts': DateTime.now().millisecondsSinceEpoch - 7200000,
      'files_on_host': false,
      'file_contents': false,
      'managed': true,
      'resource_path': <String>['resources'],
      'linked_repo': repo,
      'git_provider': 'GitHub',
      'repo': repo,
      'branch': branch,
      'repo_link': 'https://github.com/$repo',
      'last_sync_hash': 'abc123',
      'last_sync_message': 'Demo sync',
      'state': state,
    },
  };
}

Map<String, dynamic> _syncDetail({required String? id}) {
  final match = id == null ? null : _syncById(id) ?? _syncByName(id);
  final sync = match ?? _syncs.first;
  return <String, dynamic>{
    'id': sync['id'],
    'name': sync['name'],
    'description': 'Sync shared resources',
    'template': false,
    'tags': <String>[],
    'config': <String, dynamic>{
      'linked_repo': sync['info']?['linked_repo'] ?? 'komodo/ops-config',
      'git_provider': 'GitHub',
      'git_https': true,
      'repo': sync['info']?['repo'] ?? 'komodo/ops-config',
      'branch': sync['info']?['branch'] ?? 'main',
      'commit': 'abc123',
      'git_account': 'demo',
      'webhook_enabled': false,
      'webhook_secret': '',
      'files_on_host': false,
      'resource_path': <String>[
        'resources/stacks.toml',
        'resources/variables.toml',
      ],
      'managed': true,
      'delete': false,
      'include_resources': true,
      'match_tags': <String>[],
      'include_variables': true,
      'include_user_groups': true,
      'pending_alert': false,
      'file_contents': '',
    },
    'info': <String, dynamic>{
      'last_sync_ts': DateTime.now().millisecondsSinceEpoch - 7200000,
      'last_sync_hash': 'abc123',
      'last_sync_message': 'Demo sync',
      'pending_error': null,
      'pending_hash': 'f4a9c21',
      'pending_message': 'Update production variables and ops group',
      'resource_updates': <Map<String, dynamic>>[
        {
          'target': {'type': 'Stack', 'id': 'stack-1'},
          'data': {
            'type': 'Update',
            'data': {
              'name': 'Core Platform',
              'current': 'auto_pull = false\nrun_build = false',
              'proposed': 'auto_pull = true\nrun_build = true',
            },
          },
        },
      ],
      'variable_updates': <Map<String, dynamic>>[
        {
          'type': 'Update',
          'data': {
            'name': 'API_LOG_LEVEL',
            'current': '[[variable]]\nname = "API_LOG_LEVEL"\nvalue = "info"',
            'proposed': '[[variable]]\nname = "API_LOG_LEVEL"\nvalue = "warn"',
          },
        },
        {
          'type': 'Create',
          'data': {
            'name': 'OTEL_ENDPOINT',
            'proposed': '[[variable]]\nname = "OTEL_ENDPOINT"\nvalue = "https://otel.internal:4317"',
          },
        },
      ],
      'user_group_updates': <Map<String, dynamic>>[
        {
          'type': 'Update',
          'data': {
            'name': 'platform-ops',
            'current':
                '[[user_group]]\nname = "platform-ops"\nusers = ["alice"]',
            'proposed': '[[user_group]]\nname = "platform-ops"\nusers = ["alice", "bob"]',
          },
        },
      ],
      'remote_contents': <Map<String, dynamic>>[
        {
          'resource_path': 'resources/stacks.toml',
          'path': 'stacks.toml',
          'contents': '[[stack]]\nname = "Core Platform"\n[stack.config]\nauto_pull = true\nrun_build = true\n',
        },
        {
          'resource_path': 'resources/variables.toml',
          'path': 'variables.toml',
          'contents': '[[variable]]\nname = "API_LOG_LEVEL"\nvalue = "warn"\n\n[[variable]]\nname = "OTEL_ENDPOINT"\nvalue = "https://otel.internal:4317"\n',
        },
      ],
    },
  };
}

Map<String, dynamic> _procedureListItem({
  required String id,
  required String name,
  required int stages,
  required String state,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'template': false,
    'tags': <String>[],
    'info': <String, dynamic>{
      'stages': stages,
      'state': state,
      'last_run_at': DateTime.now().millisecondsSinceEpoch - 3600000,
      'next_scheduled_run': DateTime.now().millisecondsSinceEpoch + 3600000,
      'schedule_error': null,
    },
  };
}

Map<String, dynamic> _procedureDetail({required String? id}) {
  final match = id == null ? null : _procedureById(id) ?? _procedureByName(id);
  final procedure = match ?? _procedures.first;
  final storedConfig = procedure['config'];
  if (storedConfig is Map) {
    return <String, dynamic>{
      'id': procedure['id'],
      'name': procedure['name'],
      'description': procedure['description'] ?? 'Routine maintenance',
      'template': procedure['template'] ?? false,
      'tags': procedure['tags'] ?? <String>[],
      'config': storedConfig.map((k, v) => MapEntry(k.toString(), v)),
    };
  }
  final stages = _procedureStagesFor(
    id: procedure['id']?.toString(),
    name: procedure['name']?.toString(),
  );
  return <String, dynamic>{
    'id': procedure['id'],
    'name': procedure['name'],
    'description': 'Routine maintenance',
    'template': false,
    'tags': <String>[],
    'config': <String, dynamic>{
      'stages': stages,
      'schedule_format': 'English',
      'schedule': 'Every day at 02:00',
      'schedule_enabled': true,
      'schedule_timezone': 'UTC',
      'schedule_alert': false,
      'failure_alert': true,
      'webhook_enabled': false,
      'webhook_secret': '',
    },
  };
}

List<Map<String, dynamic>> _procedureStagesFor({
  required String? id,
  required String? name,
}) {
  switch (id ?? name ?? '') {
    case 'procedure-1':
    case 'Nightly Cleanup':
      return [
        _procedureStage(
          name: 'Preflight checks',
          executions: [_execution(command: 'komodo health --format=json')],
        ),
        _procedureStage(
          name: 'Cleanup resources',
          executions: [
            _execution(command: 'docker system prune -af', timeout: '5m'),
            _execution(command: 'rm -rf /tmp/komodo-cache', enabled: false),
          ],
        ),
        _procedureStage(
          name: 'Report',
          executions: [
            _execution(
              command: 'notify --channel=ops --message="Cleanup complete"',
            ),
          ],
        ),
      ];
    case 'procedure-2':
    case 'Rotate Secrets':
      return [
        _procedureStage(
          name: 'Freeze writes',
          executions: [_execution(command: 'komodo maintenance enable')],
        ),
        _procedureStage(
          name: 'Rotate database',
          executions: [
            _typedExecution(
              'RotateSecret',
              params: {'target': 'postgres', 'path': 'secret/prod/db'},
            ),
          ],
        ),
        _procedureStage(
          name: 'Rotate API keys',
          executions: [
            _typedExecution(
              'RotateSecret',
              params: {'target': 'api', 'path': 'secret/prod/api'},
            ),
            _typedExecution(
              'RotateSecret',
              params: {'target': 'worker', 'path': 'secret/prod/worker'},
              enabled: false,
            ),
          ],
        ),
        _procedureStage(
          name: 'Restart services',
          executions: [
            _typedExecution('RestartService', params: {'service': 'api'}),
            _typedExecution('RestartService', params: {'service': 'worker'}),
          ],
        ),
        _procedureStage(
          name: 'Notify',
          executions: [
            _execution(
              command: 'notify --channel=security --message="Secrets rotated"',
            ),
          ],
        ),
      ];
    case 'procedure-3':
    case 'Incident Drill':
      return [
        _procedureStage(
          name: 'Simulate outage',
          executions: [
            _execution(command: 'komodo drill start --scenario=region-failure'),
          ],
        ),
        _procedureStage(
          name: 'Restore',
          executions: [
            _execution(command: 'komodo drill stop'),
            _execution(
              command: 'notify --channel=incident --message="Drill complete"',
            ),
          ],
        ),
      ];
    default:
      return [
        _procedureStage(
          name: 'Default stage',
          executions: [_typedExecution('RunBuild')],
        ),
      ];
  }
}

Map<String, dynamic> _procedureStage({
  required String name,
  required List<Map<String, dynamic>> executions,
  bool enabled = true,
}) {
  return <String, dynamic>{
    'name': name,
    'enabled': enabled,
    'executions': executions,
  };
}

Map<String, dynamic> _execution({
  required String command,
  bool enabled = true,
  String? timeout,
}) {
  return <String, dynamic>{
    'enabled': enabled,
    'execution': <String, dynamic>{
      'type': 'RunCommand',
      'command': command,
      'timeout': ?timeout,
    },
  };
}

Map<String, dynamic> _typedExecution(
  String type, {
  Map<String, dynamic>? params,
  bool enabled = true,
}) {
  return <String, dynamic>{
    'enabled': enabled,
    'execution': <String, dynamic>{
      'type': type,
      'params': ?params,
    },
  };
}

Map<String, dynamic> _actionListItem({
  required String id,
  required String name,
  required String state,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'template': false,
    'tags': <String>[],
    'info': <String, dynamic>{
      'state': state,
      'last_run_at': DateTime.now().millisecondsSinceEpoch - 5400000,
      'next_scheduled_run': null,
      'schedule_error': null,
    },
  };
}

Map<String, dynamic> _actionDetail({required String? id}) {
  final match = id == null ? null : _actionById(id) ?? _actionByName(id);
  final action = match ?? _actions.first;
  return <String, dynamic>{
    'id': action['id'],
    'name': action['name'],
    'description': 'Restart the frontend service',
    'template': false,
    'tags': <String>[],
    'config': <String, dynamic>{
      'run_at_startup': false,
      'schedule_format': 'English',
      'schedule': 'On demand',
      'schedule_enabled': false,
      'schedule_timezone': 'UTC',
      'schedule_alert': false,
      'failure_alert': true,
      'webhook_enabled': false,
      'webhook_secret': '',
      'reload_deno_deps': false,
      'file_contents': '',
      'arguments_format': 'key_value',
      'arguments': 'service=frontend',
    },
  };
}

Map<String, dynamic>? _syncById(String id) {
  return _syncs.cast<Map<String, dynamic>?>().firstWhere(
    (s) => s?['id'] == id,
    orElse: () => null,
  );
}

Map<String, dynamic>? _syncByName(String name) {
  return _syncs.cast<Map<String, dynamic>?>().firstWhere(
    (s) => s?['name'] == name,
    orElse: () => null,
  );
}

Map<String, dynamic>? _procedureById(String id) {
  return _procedures.cast<Map<String, dynamic>?>().firstWhere(
    (p) => p?['id'] == id,
    orElse: () => null,
  );
}

Map<String, dynamic>? _procedureByName(String name) {
  return _procedures.cast<Map<String, dynamic>?>().firstWhere(
    (p) => p?['name'] == name,
    orElse: () => null,
  );
}

Map<String, dynamic>? _actionById(String id) {
  return _actions.cast<Map<String, dynamic>?>().firstWhere(
    (a) => a?['id'] == id,
    orElse: () => null,
  );
}

Map<String, dynamic>? _actionByName(String name) {
  return _actions.cast<Map<String, dynamic>?>().firstWhere(
    (a) => a?['name'] == name,
    orElse: () => null,
  );
}

final List<Map<String, dynamic>> _demoSchedules = [
  <String, dynamic>{
    'target': <String, dynamic>{'type': 'Procedure', 'id': 'proc-1'},
    'name': 'Backup Core Database',
    'schedule_format': 'English',
    'schedule': 'Every day at 01:00',
    'enabled': true,
    'schedule_timezone': 'Europe/Brussels',
    'last_run_at': DateTime.now()
        .subtract(const Duration(hours: 12))
        .millisecondsSinceEpoch,
    'next_scheduled_run': DateTime.now()
        .add(const Duration(hours: 11))
        .millisecondsSinceEpoch,
    'schedule_error': null,
    'tags': <String>['system'],
  },
  <String, dynamic>{
    'target': <String, dynamic>{'type': 'Procedure', 'id': 'proc-2'},
    'name': 'Global Auto Update',
    'schedule_format': 'English',
    'schedule': 'Every day at 03:00',
    'enabled': true,
    'schedule_timezone': 'Europe/Brussels',
    'last_run_at': DateTime.now()
        .subtract(const Duration(hours: 10))
        .millisecondsSinceEpoch,
    'next_scheduled_run': DateTime.now()
        .add(const Duration(hours: 13))
        .millisecondsSinceEpoch,
    'schedule_error': null,
    'tags': <String>['system'],
  },
  <String, dynamic>{
    'target': <String, dynamic>{'type': 'Action', 'id': 'action-1'},
    'name': 'Prune Staging Caches',
    'schedule_format': 'Cron',
    'schedule': '0 4 * * 0',
    'enabled': true,
    'schedule_timezone': 'UTC',
    'last_run_at': DateTime.now()
        .subtract(const Duration(days: 4))
        .millisecondsSinceEpoch,
    'next_scheduled_run': DateTime.now()
        .add(const Duration(days: 3))
        .millisecondsSinceEpoch,
    'schedule_error': null,
    'tags': <String>['maintenance'],
  },
  <String, dynamic>{
    'target': <String, dynamic>{'type': 'Action', 'id': 'action-2'},
    'name': 'Legacy Sync Check',
    'schedule_format': 'Cron',
    'schedule': '*/15 * * * *',
    'enabled': false,
    'schedule_timezone': '',
    'last_run_at': null,
    'next_scheduled_run': null,
    'schedule_error': null,
    'tags': <String>[],
  },
];
