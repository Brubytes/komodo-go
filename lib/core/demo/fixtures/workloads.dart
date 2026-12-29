// Demo fixtures mirror nested, dynamically typed API responses. Preserve embedded YAML formatting.
// ignore_for_file: avoid_dynamic_calls, leading_newlines_in_multiline_strings

part of '../demo_backend.dart';

final List<Map<String, dynamic>> _deployments = [
  _deployment(
    id: 'deployment-1',
    name: 'Frontend',
    description: 'Public web entrypoint',
    state: 'Running',
    image: 'nginx:latest',
    serverId: 'server-1',
  ),
  _deployment(
    id: 'deployment-2',
    name: 'API',
    description: 'Core API service',
    state: 'Running',
    image: 'ghcr.io/komodo/api:1.2.3',
    serverId: 'server-1',
  ),
  _deployment(
    id: 'deployment-3',
    name: 'Worker',
    description: 'Background jobs',
    state: 'Running',
    image: 'ghcr.io/komodo/worker:2.0.1',
    serverId: 'server-2',
  ),
  _deployment(
    id: 'deployment-4',
    name: 'Billing',
    description: 'Invoice pipeline',
    state: 'Exited',
    image: 'ghcr.io/komodo/billing:2.3.0',
    serverId: 'server-3',
  ),
  _deployment(
    id: 'deployment-5',
    name: 'Docs',
    description: 'Documentation site',
    state: 'not_deployed',
    image: 'nginx:alpine',
    serverId: 'server-4',
  ),
  _deployment(
    id: 'deployment-6',
    name: 'Metrics',
    description: 'Observability stack',
    state: 'Running',
    image: 'grafana/grafana:10.2.2',
    serverId: 'server-2',
  ),
];

const String _demoUiStackComposeFallbackYml = '''# Demo compose.yml (fallback)
# If you see this, the asset load failed.

services:
  web:
    image: nginx:alpine
    ports:
      - "8080:80"
''';

String _demoUiStackComposeYml = _demoUiStackComposeFallbackYml;

final List<Map<String, dynamic>> _stacks = [
  _stackListItem(
    id: 'stack-demo-ui',
    name: 'Demo Stack',
    description: 'Editable compose example',
    serverId: 'server-1',
    repo: '',
    branch: '',
    state: 'Running',
    fileContents: true,
    gitProvider: '',
    linkedRepo: '',
    serviceCount: 5,
    autoUpdateAllServices: true,
  ),
  _stackListItem(
    id: 'stack-1',
    name: 'Production Stack',
    description: 'Primary deployment stack',
    serverId: 'server-1',
    repo: 'komodo/production-stack',
    branch: 'main',
    state: 'Running',
    serviceCount: 4,
  ),
  _stackListItem(
    id: 'stack-2',
    name: 'Staging Stack',
    description: 'Staging environment for release testing',
    serverId: 'server-3',
    repo: 'komodo/staging-stack',
    branch: 'develop',
    state: 'Deploying',
  ),
  _stackListItem(
    id: 'stack-3',
    name: 'Edge Stack',
    description: 'Edge services',
    serverId: 'server-2',
    repo: 'komodo/edge-stack',
    branch: 'main',
    state: 'Running',
  ),
  _stackListItem(
    id: 'stack-4',
    name: 'Sandbox Stack',
    description: 'Sandbox for experiments',
    serverId: 'server-4',
    repo: 'komodo/sandbox-stack',
    branch: 'experiment',
    state: 'Stopped',
  ),
];

Map<String, dynamic> _deployment({
  required String id,
  required String name,
  required String description,
  required String state,
  required String image,
  required String serverId,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'description': description,
    'tags': <String>[],
    'template': false,
    'info': <String, dynamic>{
      'state': state,
      'status': null,
      'image': image,
      'update_available': false,
      'server_id': serverId,
      'build_id': null,
    },
  };
}

Map<String, dynamic> _deploymentDetail({required String? id}) {
  final match = id == null
      ? null
      : _deploymentById(id) ?? _deploymentByName(id);
  final deployment = match ?? _deployments.first;
  return <String, dynamic>{
    ...deployment,
    'config': <String, dynamic>{
      'server_id': deployment['info']?['server_id'] ?? 'server-1',
      'image': deployment['info']?['image'] ?? 'nginx:latest',
      'image_registry_account': '',
      'skip_secret_interp': false,
      'redeploy_on_build': false,
      'poll_for_updates': true,
      'auto_update': false,
      'send_alerts': true,
      'links': <String>[],
      'network': '',
      'restart': 'Always',
      'command': '',
      'termination_signal': null,
      'termination_timeout': 10,
      'extra_args': <String>[],
      'term_signal_labels': '',
      'ports': '80:80',
      'volumes': '',
      'environment': 'ENV=demo',
      'labels': '',
    },
  };
}

const List<String> _demoStackServiceNames = [
  'web',
  'api',
  'worker',
  'redis',
  'postgres',
];

const Map<String, String> _demoStackServiceImages = {
  'web': 'nginx:1.27-alpine',
  'api': 'ghcr.io/komodo/api:1.2.3',
  'worker': 'ghcr.io/komodo/worker:2.0.1',
  'redis': 'redis:7-alpine',
  'postgres': 'postgres:16-alpine',
};

Map<String, dynamic> _stackListItem({
  required String id,
  required String name,
  required String description,
  required String serverId,
  required String repo,
  required String branch,
  required String state,
  bool fileContents = false,
  bool filesOnHost = false,
  String gitProvider = 'GitHub',
  String? linkedRepo,
  int serviceCount = 2,
  bool autoUpdateAllServices = false,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'description': description,
    'template': false,
    'tags': <String>[],
    'info': <String, dynamic>{
      'server_id': serverId,
      'files_on_host': filesOnHost,
      'file_contents': fileContents,
      'git_provider': gitProvider,
      'state': state,
      'status': null,
      'repo': repo,
      'branch': branch,
      'linked_repo': linkedRepo ?? repo,
      'repo_link': repo.isEmpty ? '' : 'https://github.com/$repo',
      'services': [
        for (final service in _demoStackServiceNames.take(serviceCount))
          <String, dynamic>{
            'service': service,
            'image': _demoStackServiceImages[service],
            'update_available': service == 'api' && fileContents,
          },
      ],
      'missing_files': <String>[],
      'deployed_hash': null,
      'latest_hash': null,
      'project_missing': false,
      'auto_update_all_services': autoUpdateAllServices,
    },
  };
}

Map<String, dynamic> _stackDetail({required String? id}) {
  final stack = _stackFor(id);
  final isUiDefined = stack['info']?['file_contents'] == true;
  return <String, dynamic>{
    'id': stack['id'],
    'name': stack['name'],
    'description': stack['description'],
    'template': false,
    'tags': <String>[],
    'config': <String, dynamic>{
      'server_id': stack['info']?['server_id'] ?? 'server-1',
      'links': <String>[],
      'project_name': 'komodo',
      'auto_pull': true,
      'run_build': true,
      'destroy_before_deploy': false,
      'linked_repo': isUiDefined ? '' : (stack['info']?['linked_repo'] ?? ''),
      'repo': isUiDefined ? '' : (stack['info']?['repo'] ?? ''),
      'branch': isUiDefined ? '' : (stack['info']?['branch'] ?? ''),
      'commit': '',
      'clone_path': '/srv/komodo',
      'reclone': false,
      'run_directory': '/srv/komodo',
      'auto_update': false,
      'poll_for_updates': true,
      'send_alerts': true,
      'webhook_enabled': false,
      'webhook_force_deploy': false,
      'webhook_secret': '',
      'files_on_host': false,
      'file_paths': <String>[],
      'env_file_path': '',
      'file_contents': isUiDefined ? _demoUiStackComposeYml : '',
      'use_internal_registry': false,
      'include_services': <String>[],
      'exclude_services': <String>[],
      'use_compose_config': false,
      'compose_config': '',
      'compose_extends': <String>[],
      'compose_file_path': 'docker-compose.yml',
      'git_https': true,
      'git_account': 'demo',
      'skip_secret_interp': false,
      'build_extra_args': <String>['--pull'],
      'pre_deploy': <String, dynamic>{
        'path': '.',
        'command': './scripts/pre-deploy.sh',
      },
      'post_deploy': <String, dynamic>{
        'path': '.',
        'command': './scripts/verify-health.sh',
      },
    },
    'info': <String, dynamic>{
      'missing_files': <String>[],
      'deployed_config': null,
      'remote_contents': <Object>[],
      'remote_errors': <Object>[],
      'deployed_hash': 'abc123',
      'latest_hash': 'abc123',
      'latest_message': 'Initial demo deploy',
      'deployed_message': 'Initial demo deploy',
    },
  };
}

Map<String, dynamic> _stackFor(String? id) => id == null
    ? _stacks.first
    : _stackById(id) ?? _stackByName(id) ?? _stacks.first;

List<Map<String, dynamic>> _stackServices(String? id) {
  final stack = _stackFor(id);
  final info = stack['info'] as Map<String, dynamic>;
  final services = info['services'] as List<Map<String, dynamic>>;
  final stopped = info['state'] == 'Stopped';
  const uptime = {
    'web': 'Up 3 days',
    'api': 'Up 3 days',
    'worker': 'Up 3 days',
    'redis': 'Up 12 days',
    'postgres': 'Up 12 days',
  };
  const usage = {
    'web': ('0.4%', '24MiB / 32GiB'),
    'api': ('3.8%', '512MiB / 32GiB'),
    'worker': ('1.9%', '352MiB / 32GiB'),
    'redis': ('0.6%', '96MiB / 32GiB'),
    'postgres': ('2.2%', '1.1GiB / 32GiB'),
  };
  return [
    for (final service in services)
      <String, dynamic>{
        ...service,
        'container': <String, dynamic>{
          'name': 'komodo-${service['service']}-1',
          'state': stopped ? 'exited' : 'running',
          'status': stopped ? 'Exited (0)' : uptime[service['service']],
          'image': service['image'],
          'id': "container-${stack['id']}-${service['service']}",
          'health':
              !stopped && const {'web', 'api'}.contains(service['service'])
              ? 'healthy'
              : 'none',
          if (usage[service['service']] case (final cpu, final memory)
              when !stopped)
            'stats': <String, dynamic>{
              'cpu_perc': cpu,
              'mem_usage': memory,
            },
        },
      },
  ];
}

Map<String, dynamic> _stackLog(
  Map<String, dynamic> params, {
  bool search = false,
}) {
  final now = DateTime.now().toUtc();
  String ts(int secondsAgo) => now
      .subtract(Duration(seconds: secondsAgo))
      .toIso8601String()
      .substring(11, 19);
  final lines = <String>[
    'postgres-1  | LOG:  database system is ready to accept connections',
    'redis-1     | Ready to accept connections tcp',
    'api-1       | ${ts(118)} INFO  Starting komodo-api v1.2.3',
    'api-1       | ${ts(118)} INFO  Connected to postgres://postgres:5432/komodo',
    'api-1       | ${ts(117)} INFO  Applying migration 0012_add_alert_index',
    'api-1       | ${ts(117)} INFO  Applying migration 0013_updates_status',
    'api-1       | ${ts(117)} INFO  Applying migration 0014_server_regions',
    'api-1       | ${ts(117)} INFO  Applied 14 migrations (0 pending)',
    'api-1       | ${ts(117)} INFO  Warming cache (servers, stacks, alerts)',
    'api-1       | ${ts(117)} INFO  Listening on 0.0.0.0:3000',
    'worker-1    | ${ts(116)} INFO  Worker v2.0.1 booted (concurrency=4)',
    'worker-1    | ${ts(116)} INFO  Subscribed to queues: default, mailers',
    'web-1       | /docker-entrypoint.sh: Configuration complete; ready for start up',
    for (var i = 0; i < 6; i++)
      'api-1       | ${ts(112 - i * 2)} INFO  GET ${const ['/healthz', '/v1/servers', '/v1/stacks'][i % 3]} 200 ${2 + i * 3}ms',
    'worker-1    | ${ts(108)} INFO  job=PruneImages id=19ae done in 1.1s',
    'worker-1    | ${ts(104)} INFO  job=SyncMetrics id=77c1 done in 204ms',
    'web-1       | 172.18.0.1 "GET /servers HTTP/1.1" 200 4377',
    'web-1       | 172.18.0.1 "GET /assets/app.js HTTP/1.1" 200 88214',
    'api-1       | ${ts(98)} INFO  GET /healthz 200 2ms',
    'web-1       | 172.18.0.1 "GET / HTTP/1.1" 200 1842 "Mozilla/5.0"',
    'web-1       | 172.18.0.1 "GET /assets/app.css HTTP/1.1" 200 20418',
    'api-1       | ${ts(86)} INFO  GET /v1/servers 200 14ms',
    'api-1       | ${ts(85)} INFO  GET /v1/stacks 200 18ms',
    'worker-1    | ${ts(80)} INFO  job=SendDigest id=8f2c done in 412ms',
    'api-1       | ${ts(71)} INFO  POST /v1/deployments 201 63ms',
    'web-1       | 172.18.0.1 "GET /dashboard HTTP/1.1" 200 5120',
    'api-1       | ${ts(64)} INFO  GET /healthz 200 1ms',
    'api-1       | ${ts(58)} INFO  GET /v1/alerts?resolved=false 200 9ms',
    'worker-1    | ${ts(52)} INFO  job=PruneImages id=a41b done in 1.3s',
    'api-1       | ${ts(49)} ERROR GET /v1/updates 503 upstream unavailable',
    'api-1       | ${ts(47)} WARN  slow query (212ms): SELECT * FROM updates',
    'api-1       | ${ts(45)} INFO  GET /v1/updates 200 24ms',
    'web-1       | 172.18.0.1 "GET /notifications HTTP/1.1" 200 3902',
    'worker-1    | ${ts(44)} INFO  job=SendDigest id=e5b2 done in 389ms',
    'api-1       | ${ts(42)} INFO  GET /healthz 200 1ms',
    'web-1       | 172.18.0.1 "GET /assets/logo.svg HTTP/1.1" 200 4120',
    'api-1       | ${ts(41)} INFO  GET /v1/stacks/demo 200 12ms',
    'web-1       | 172.18.0.1 "GET /api/stats HTTP/1.1" 200 733',
    'api-1       | ${ts(39)} INFO  GET /v1/servers/primary 200 11ms',
    'redis-1     | 1 changes in 3600 seconds. Saving...',
    'redis-1     | Background saving started by pid 29',
    'redis-1     | DB saved on disk',
    'api-1       | ${ts(31)} INFO  GET /healthz 200 1ms',
    'web-1       | 172.18.0.1 "GET /favicon.ico HTTP/1.1" 200 1150',
    'api-1       | ${ts(24)} INFO  POST /v1/auth/refresh 200 7ms',
    'worker-1    | ${ts(19)} INFO  job=SyncMetrics id=c9d0 done in 238ms',
    'api-1       | ${ts(12)} INFO  GET /v1/containers 200 21ms',
    'web-1       | 172.18.0.1 "GET /containers HTTP/1.1" 200 4861',
    'api-1       | ${ts(6)} INFO  GET /healthz 200 1ms',
    'postgres-1  | LOG:  checkpoint complete: wrote 42 buffers (0.3%)',
    'api-1       | ${ts(2)} INFO  GET /v1/updates 200 16ms',
  ];
  final requested = params['services'] as List<dynamic>? ?? const [];
  final services = _stackServices(params['stack']?.toString())
      .map((item) => item['service'] as String)
      .where((name) => requested.isEmpty || requested.contains(name))
      .toSet();
  final terms = (params['terms'] as List<dynamic>? ?? const [])
      .whereType<String>()
      .map((term) => term.trim().toLowerCase())
      .where((term) => term.isNotEmpty)
      .toList();
  final timestamp = RegExp(r'(?<=\| )\d{2}:\d{2}:\d{2} ');
  final filtered = lines
      .where((line) => services.contains(line.split('-').first))
      .map(
        (line) => params['timestamps'] == false
            ? line.replaceFirst(timestamp, '')
            : line,
      )
      .where((line) {
        if (!search || terms.isEmpty) return true;
        final lower = line.toLowerCase();
        final matches = params['combinator'] == 'Or'
            ? terms.any(lower.contains)
            : terms.every(lower.contains);
        return matches != (params['invert'] == true);
      })
      .toList();
  final tail = params['tail'];
  final offset = tail is int && tail >= 0
      ? math.max(0, filtered.length - tail)
      : 0;
  return <String, dynamic>{
    'stage': 'deploy',
    'command': 'docker compose up -d',
    'stdout': filtered.skip(offset).join('\n'),
    'stderr': '',
    'success': true,
    'start_ts': DateTime.now().millisecondsSinceEpoch - 120000,
    'end_ts': DateTime.now().millisecondsSinceEpoch - 1000,
  };
}

Map<String, dynamic>? _deploymentById(String id) {
  return _deployments.cast<Map<String, dynamic>?>().firstWhere(
    (d) => d?['id'] == id,
    orElse: () => null,
  );
}

Map<String, dynamic>? _deploymentByName(String name) {
  return _deployments.cast<Map<String, dynamic>?>().firstWhere(
    (d) => d?['name'] == name,
    orElse: () => null,
  );
}

Map<String, dynamic>? _stackById(String id) {
  return _stacks.cast<Map<String, dynamic>?>().firstWhere(
    (s) => s?['id'] == id,
    orElse: () => null,
  );
}

Map<String, dynamic>? _stackByName(String name) {
  return _stacks.cast<Map<String, dynamic>?>().firstWhere(
    (s) => s?['name'] == name,
    orElse: () => null,
  );
}
