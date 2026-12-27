// Demo fixtures mirror nested, dynamically typed API responses.
// ignore_for_file: avoid_dynamic_calls

part of '../demo_backend.dart';

final List<Map<String, dynamic>> _repos = [
  _repoListItem(
    id: 'repo-1',
    name: 'Komodo API',
    serverId: 'server-1',
    builderId: 'builder-1',
    repo: 'komodo/api',
    branch: 'main',
    state: 'Ok',
  ),
  _repoListItem(
    id: 'repo-2',
    name: 'Komodo Web',
    serverId: 'server-2',
    builderId: 'builder-1',
    repo: 'komodo/web',
    branch: 'main',
    state: 'Pulling',
  ),
  _repoListItem(
    id: 'repo-3',
    name: 'Ops Config',
    serverId: 'server-3',
    builderId: 'builder-1',
    repo: 'komodo/ops-config',
    branch: 'main',
    state: 'Ok',
  ),
  _repoListItem(
    id: 'repo-4',
    name: 'Billing Service',
    serverId: 'server-3',
    builderId: 'builder-1',
    repo: 'komodo/billing',
    branch: 'release',
    state: 'Building',
  ),
];

class _DemoBuildRun {
  _DemoBuildRun(
    this.id,
    this.buildId,
    this.name,
    this.patch,
    Duration ago, {
    this.success = true,
  }) : endTs = DateTime.now().subtract(ago).millisecondsSinceEpoch;

  final String id;
  final String buildId;
  final String name;
  final int patch;
  final bool? success;
  final int endTs;

  Map<String, dynamic> get version => {'major': 1, 'minor': 2, 'patch': patch};

  Map<String, dynamic> toUpdate() => _updateItem(
    id: id,
    operation: 'RunBuild',
    startTs: success == null ? endTs : endTs - _demoRunDurationMs,
    success: success == true,
    username: 'demo',
    operatorName: 'Demo User',
    status: success == null ? 'InProgress' : 'Complete',
    version: version,
    otherData: 'build=$name',
    target: _targetVariant('Build', buildId),
  );
}

const _demoRunDurationMs = 42000;

// Newest first for each build. Only successful runs publish a version.
final _buildRuns = [
  _DemoBuildRun(
    'update-10',
    'build-2',
    'Web Image',
    4,
    const Duration(minutes: 1),
    success: null,
  ),
  _DemoBuildRun(
    'update-7',
    'build-3',
    'Billing Image',
    4,
    const Duration(minutes: 30),
    success: false,
  ),
  _DemoBuildRun(
    'update-2',
    'build-1',
    'API Image',
    3,
    const Duration(hours: 1),
  ),
  _DemoBuildRun(
    'update-11',
    'build-2',
    'Web Image',
    3,
    const Duration(hours: 2),
  ),
  _DemoBuildRun(
    'update-12',
    'build-3',
    'Billing Image',
    3,
    const Duration(days: 1),
  ),
  _DemoBuildRun(
    'update-13',
    'build-1',
    'API Image',
    2,
    const Duration(days: 1),
  ),
];

_DemoBuildRun _latestRun(String buildId) =>
    _buildRuns.firstWhere((run) => run.buildId == buildId);

final List<Map<String, dynamic>> _builds = [
  _buildListItem(
    id: 'build-1',
    builderId: 'builder-1',
    repo: 'komodo/api',
    branch: 'main',
  ),
  _buildListItem(
    id: 'build-2',
    builderId: 'builder-1',
    repo: 'komodo/web',
    branch: 'main',
  ),
  _buildListItem(
    id: 'build-3',
    builderId: 'builder-1',
    repo: 'komodo/billing',
    branch: 'release',
  ),
];

final List<Map<String, dynamic>> _builders = [
  _builderListItem(
    id: 'builder-1',
    name: 'Default Builder',
    builderType: 'Url',
    instanceType: null,
    tags: ['Production'],
    config: <String, dynamic>{
      'type': 'Url',
      'params': <String, dynamic>{
        'address': 'https://builders.example.com:8120',
        'passkey': 'demo-passkey',
        'periphery_public_key': 'ed25519-demo-pub-key',
        'insecure_tls': false,
      },
    },
  ),
  _builderListItem(
    id: 'builder-2',
    name: 'Staging Builder',
    builderType: 'Server',
    instanceType: null,
    tags: ['Staging'],
    config: <String, dynamic>{
      'type': 'Server',
      'params': <String, dynamic>{
        'server_ids': ['server-3'],
      },
    },
  ),
  _builderListItem(
    id: 'builder-3',
    name: 'AWS Build Pool',
    builderType: 'Aws',
    instanceType: 'c6i.large',
    tags: ['Production'],
    config: <String, dynamic>{
      'type': 'Aws',
      'params': <String, dynamic>{
        'region': 'eu-central-1',
        'instance_type': 'c6i.large',
        'volume_gb': 50,
        'ami_id': 'ami-0a1b2c3d4e5f60708',
        'subnet_id': 'subnet-09f8e7d6c5b4a3210',
        'security_group_ids': ['sg-0123456789abcdef0', 'sg-0fedcba9876543210'],
        'key_pair_name': 'komodo-builders-eu',
        'user_data': '#!/bin/bash\nset -euo pipefail\ndocker info',
        'port': 8120,
        'use_https': true,
        'assign_public_ip': true,
        'use_public_ip': false,
        'periphery_public_key': 'ed25519-aws-builder-pub',
        'insecure_tls': false,
        'secrets': ['NPM_TOKEN', 'GHCR_PAT'],
        'git_providers': [
          {
            'domain': 'github.com',
            'https': true,
            'accounts': [
              {'username': 'komodo-bot'},
            ],
          },
        ],
        'image_registries': [
          {
            'domain': 'ghcr.io',
            'accounts': [
              {'username': 'komodo-bot'},
            ],
            'organizations': ['brubytes'],
          },
        ],
      },
    },
  ),
];

Map<String, dynamic> _repoListItem({
  required String id,
  required String name,
  required String serverId,
  required String builderId,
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
      'server_id': serverId,
      'builder_id': builderId,
      'git_provider': 'GitHub',
      'repo': repo,
      'branch': branch,
      'repo_link': 'https://github.com/$repo',
      'state': state,
      'last_pulled_at': DateTime.now().millisecondsSinceEpoch - 3600000,
      'last_built_at': DateTime.now().millisecondsSinceEpoch - 7200000,
      'cloned_hash': 'abc123',
      'cloned_message': 'Demo commit',
      'built_hash': 'abc123',
      'latest_hash': 'abc123',
    },
  };
}

Map<String, dynamic> _repoDetail({required String? id}) {
  final match = id == null ? null : _repoById(id) ?? _repoByName(id);
  final repo = match ?? _repos.first;
  return <String, dynamic>{
    'id': repo['id'],
    'name': repo['name'],
    'description': 'Demo repository',
    'template': false,
    'tags': <String>[],
    'config': <String, dynamic>{
      'server_id': repo['info']?['server_id'] ?? 'server-1',
      'builder_id': repo['info']?['builder_id'] ?? 'builder-1',
      'git_provider': 'GitHub',
      'git_https': true,
      'git_account': 'demo',
      'repo': repo['info']?['repo'] ?? 'komodo/api',
      'branch': repo['info']?['branch'] ?? 'main',
      'commit': 'abc123',
      'path': '/srv/komodo',
      'webhook_enabled': false,
      'skip_secret_interp': false,
    },
    'info': <String, dynamic>{
      'last_pulled_at': DateTime.now().millisecondsSinceEpoch - 3600000,
      'last_built_at': DateTime.now().millisecondsSinceEpoch - 7200000,
      'built_hash': 'abc123',
      'built_message': 'Demo build',
      'latest_hash': 'abc123',
      'latest_message': 'Demo commit',
    },
  };
}

Map<String, dynamic> _buildListItem({
  required String id,
  required String builderId,
  required String repo,
  required String branch,
}) {
  final run = _latestRun(id);
  final completed = _buildRuns.firstWhere(
    (item) => item.buildId == id && item.success != null,
  );
  return <String, dynamic>{
    'id': id,
    'name': run.name,
    'template': false,
    'tags': <String>[],
    'info': <String, dynamic>{
      'state': switch (run.success) {
        true => 'Ok',
        false => 'Failed',
        null => 'Building',
      },
      'last_built_at': completed.endTs,
      'version': run.version,
      'builder_id': builderId,
      'linked_repo': repo,
      'repo': repo,
      'branch': branch,
      'repo_link': 'https://github.com/$repo',
      'built_hash': 'abc123',
      'latest_hash': 'abc123',
      'image_registry_domain': 'ghcr.io',
    },
  };
}

Map<String, dynamic> _buildDetail({required String? id}) {
  final match = id == null ? null : _buildById(id) ?? _buildByName(id);
  final build = match ?? _builds.first;
  return <String, dynamic>{
    'id': build['id'],
    'name': build['name'],
    'description': 'Demo build pipeline',
    'template': false,
    'tags': <String>[],
    'config': <String, dynamic>{
      'builder_id': build['info']?['builder_id'] ?? 'builder-1',
      'version': build['info']['version'],
      'auto_increment_version': false,
      'image_name': build['info']['repo'],
      'image_tag': "1.2.${build['info']['version']['patch']}",
      'git_provider': 'github.com',
      'git_https': true,
      'git_account': 'komodo-bot',
      'linked_repo': build['info']?['linked_repo'] ?? 'komodo/api',
      'repo': build['info']?['repo'] ?? 'komodo/api',
      'branch': build['info']?['branch'] ?? 'main',
      'commit': 'abc123',
      'webhook_enabled': false,
      'webhook_secret': '',
      'files_on_host': false,
      'build_path': '/srv/komodo',
      'dockerfile_path': 'Dockerfile',
      'image_registry': <Map<String, dynamic>>[
        <String, dynamic>{
          'domain': 'ghcr.io',
          'account': 'komodo-bot',
          'organization': 'brubytes',
        },
      ],
      'skip_secret_interp': false,
      'use_buildx': false,
      'extra_args': <String>[],
      'pre_build': <String, dynamic>{
        'path': '.',
        'command': 'npm run build',
      },
      'dockerfile': '',
      'build_args': 'NODE_ENV=production',
      'secret_args': '',
      'labels': 'org.opencontainers.image.source=https://github.com/komodo/api',
    },
    'info': <String, dynamic>{
      'last_built_at': build['info']['last_built_at'],
      'built_hash': 'abc123',
      'built_message': 'Demo build',
      'built_contents': 'FROM node:22-alpine\nWORKDIR /app\nCOPY . .\nRUN npm ci\nCMD ["node", "dist/server.js"]',
      'remote_path': 'Dockerfile',
      'remote_contents': build['remote_contents'] ?? 'FROM node:22-alpine\nWORKDIR /app\nCOPY . .\nRUN npm ci\nCMD ["node", "dist/server.js"]',
      'remote_error': null,
      'latest_hash': 'abc123',
      'latest_message': 'Demo commit',
    },
  };
}

Map<String, dynamic> _builderDetail({required String? id}) {
  final match = id == null ? null : _builderById(id) ?? _builderByName(id);
  final builder = match ?? _builders.first;
  final builderType =
      (builder['info']?['builder_type'] ?? builder['builder_type'] ?? 'Url')
          .toString();

  final storedConfig = builder['config'];
  final config = storedConfig is Map
      ? storedConfig.map((k, v) => MapEntry(k.toString(), v))
      : switch (builderType) {
          'Server' => <String, dynamic>{
            'Server': <String, dynamic>{'server_id': 'server-2'},
          },
          'Aws' => <String, dynamic>{
            'Aws': <String, dynamic>{
              'region': 'us-east-1',
              'instance_type': 't3.medium',
              'volume_gb': 50,
              'port': 2376,
              'use_https': true,
              'assign_public_ip': true,
              'use_public_ip': false,
            },
          },
          _ => <String, dynamic>{
            'Url': <String, dynamic>{
              'address': 'https://builders.example.com',
              'passkey': 'demo-passkey',
            },
          },
        };

  return <String, dynamic>{
    'id': builder['id'],
    'name': builder['name'],
    'description': 'Demo builder for $builderType workloads',
    'template': builder['template'] ?? false,
    'tags': builder['tags'] ?? <String>[],
    'config': config,
  };
}

Map<String, dynamic> _builderListItem({
  required String id,
  required String name,
  required String builderType,
  required String? instanceType,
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
    'info': <String, dynamic>{
      'builder_type': builderType,
      'instance_type': instanceType,
    },
  };
}

Map<String, dynamic>? _repoById(String id) {
  return _repos.cast<Map<String, dynamic>?>().firstWhere(
    (r) => r?['id'] == id,
    orElse: () => null,
  );
}

Map<String, dynamic>? _repoByName(String name) {
  return _repos.cast<Map<String, dynamic>?>().firstWhere(
    (r) => r?['name'] == name,
    orElse: () => null,
  );
}

Map<String, dynamic>? _buildById(String id) {
  return _builds.cast<Map<String, dynamic>?>().firstWhere(
    (b) => b?['id'] == id,
    orElse: () => null,
  );
}

Map<String, dynamic>? _buildByName(String name) {
  return _builds.cast<Map<String, dynamic>?>().firstWhere(
    (b) => b?['name'] == name,
    orElse: () => null,
  );
}

Map<String, dynamic>? _builderById(String id) {
  return _builders.cast<Map<String, dynamic>?>().firstWhere(
    (b) => b?['id'] == id,
    orElse: () => null,
  );
}

Map<String, dynamic>? _builderByName(String name) {
  return _builders.cast<Map<String, dynamic>?>().firstWhere(
    (b) => b?['name'] == name,
    orElse: () => null,
  );
}
