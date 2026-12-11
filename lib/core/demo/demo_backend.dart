// ignore_for_file: avoid_catches_without_on_clauses, avoid_dynamic_calls, discarded_futures, leading_newlines_in_multiline_strings, use_null_aware_elements // Demo backend uses loose JSON fixtures; refactors would harm readability.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

final List<Map<String, dynamic>> _servers = [
  _serverItem(
    id: 'server-1',
    name: 'Primary Node',
    address: '10.0.0.10',
    region: 'us-east-1',
    state: 'Ok',
    description: 'Production application host',
  ),
  _serverItem(
    id: 'server-2',
    name: 'Edge Node',
    address: '10.0.0.22',
    region: 'eu-west-1',
    state: 'Ok',
    description: 'Edge proxy and cache',
  ),
  _serverItem(
    id: 'server-3',
    name: 'Staging Node',
    address: '10.0.1.12',
    region: 'us-west-2',
    state: 'NotOk',
    description: 'Pre-production environment',
  ),
  _serverItem(
    id: 'server-4',
    name: 'DR Node',
    address: '10.0.2.5',
    region: 'ap-southeast-1',
    state: 'Ok',
    description: 'Disaster recovery replica',
  ),
  _serverItem(
    id: 'server-5',
    name: 'Build Node',
    address: '10.0.0.31',
    region: 'us-east-2',
    state: 'Ok',
    description: 'CI image builds',
  ),
  _serverItem(
    id: 'server-6',
    name: 'Monitoring Node',
    address: '10.0.3.8',
    region: 'eu-central-1',
    state: 'Ok',
    description: 'Metrics, logs and uptime checks',
  ),
  _serverItem(
    id: 'server-7',
    name: 'Homelab NAS',
    address: '192.168.1.50',
    region: 'home',
    state: 'Ok',
    description: 'Media and backups at home',
  ),
];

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
    serverId: 'server-1',
    repo: '',
    branch: '',
    state: 'Running',
    fileContents: true,
    gitProvider: '',
    linkedRepo: '',
    serviceCount: 5,
  ),
  _stackListItem(
    id: 'stack-1',
    name: 'Production Stack',
    serverId: 'server-1',
    repo: 'komodo/production-stack',
    branch: 'main',
    state: 'Running',
    serviceCount: 4,
  ),
  _stackListItem(
    id: 'stack-2',
    name: 'Staging Stack',
    serverId: 'server-3',
    repo: 'komodo/staging-stack',
    branch: 'develop',
    state: 'Deploying',
  ),
  _stackListItem(
    id: 'stack-3',
    name: 'Edge Stack',
    serverId: 'server-2',
    repo: 'komodo/edge-stack',
    branch: 'main',
    state: 'Running',
  ),
  _stackListItem(
    id: 'stack-4',
    name: 'Sandbox Stack',
    serverId: 'server-4',
    repo: 'komodo/sandbox-stack',
    branch: 'experiment',
    state: 'Stopped',
  ),
];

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

final List<Map<String, dynamic>> _builds = [
  _buildListItem(
    id: 'build-1',
    name: 'API Image',
    builderId: 'builder-1',
    repo: 'komodo/api',
    branch: 'main',
    state: 'Ok',
  ),
  _buildListItem(
    id: 'build-2',
    name: 'Web Image',
    builderId: 'builder-1',
    repo: 'komodo/web',
    branch: 'main',
    state: 'Building',
  ),
  _buildListItem(
    id: 'build-3',
    name: 'Billing Image',
    builderId: 'builder-1',
    repo: 'komodo/billing',
    branch: 'release',
    state: 'Failed',
  ),
];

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

final List<Map<String, dynamic>> _containers = [
  _containerListItem(
    serverId: 'server-1',
    name: 'komodo-web-1',
    image: 'nginx:1.27-alpine',
    status: 'Up 3 days',
    state: 'Running',
    cpu: '0.4%',
    mem: '0.2%',
    memUsage: '24MiB / 32GiB',
    net: '48MB / 212MB',
  ),
  _containerListItem(
    serverId: 'server-1',
    name: 'komodo-api-1',
    image: 'ghcr.io/komodo/api:1.2.3',
    status: 'Up 3 days',
    state: 'Running',
    cpu: '3.8%',
    mem: '1.6%',
    memUsage: '512MiB / 32GiB',
    net: '212MB / 96MB',
    port: (3000, 3000),
  ),
  _containerListItem(
    serverId: 'server-1',
    name: 'komodo-worker-1',
    image: 'ghcr.io/komodo/worker:2.0.1',
    status: 'Up 3 days',
    state: 'Running',
    cpu: '1.9%',
    mem: '1.1%',
    memUsage: '352MiB / 32GiB',
    net: '18MB / 11MB',
    port: null,
  ),
  _containerListItem(
    serverId: 'server-1',
    name: 'postgres',
    image: 'postgres:16-alpine',
    status: 'Up 12 days',
    state: 'Running',
    cpu: '2.2%',
    mem: '3.4%',
    memUsage: '1.1GiB / 32GiB',
    net: '96MB / 188MB',
    port: (5432, 5432),
  ),
  _containerListItem(
    serverId: 'server-1',
    name: 'redis',
    image: 'redis:7-alpine',
    status: 'Up 12 days',
    state: 'Running',
    cpu: '0.6%',
    mem: '0.3%',
    memUsage: '96MiB / 32GiB',
    net: '64MB / 58MB',
    port: (6379, 6379),
  ),
  _containerListItem(
    serverId: 'server-1',
    name: 'traefik',
    image: 'traefik:v3.1',
    status: 'Up 12 days',
    state: 'Running',
    cpu: '1.2%',
    mem: '0.4%',
    memUsage: '128MiB / 32GiB',
    net: '1.4GB / 1.1GB',
    port: (443, 443),
  ),
  _containerListItem(
    serverId: 'server-2',
    name: 'edge-traefik',
    image: 'traefik:v3.1',
    status: 'Up 8 days',
    state: 'Running',
    cpu: '2.7%',
    mem: '1.2%',
    memUsage: '96MiB / 8GiB',
    net: '3.2GB / 2.9GB',
    port: (443, 443),
  ),
  _containerListItem(
    serverId: 'server-2',
    name: 'edge-cache',
    image: 'redis:7-alpine',
    status: 'Up 8 days',
    state: 'Running',
    cpu: '0.9%',
    mem: '2.0%',
    memUsage: '160MiB / 8GiB',
    net: '780MB / 760MB',
    port: (6379, 6379),
  ),
  _containerListItem(
    serverId: 'server-5',
    name: 'buildkit',
    image: 'moby/buildkit:v0.15.1',
    status: 'Up 5 hours',
    state: 'Running',
    cpu: '41.3%',
    mem: '18.7%',
    memUsage: '3.0GiB / 16GiB',
    net: '2.1GB / 640MB',
    port: null,
  ),
  _containerListItem(
    serverId: 'server-5',
    name: 'registry',
    image: 'registry:2.8',
    status: 'Up 5 days',
    state: 'Running',
    cpu: '0.3%',
    mem: '0.5%',
    memUsage: '82MiB / 16GiB',
    net: '5.4GB / 4.8GB',
    port: (5000, 5000),
  ),
  _containerListItem(
    serverId: 'server-6',
    name: 'prometheus',
    image: 'prom/prometheus:v2.54.1',
    status: 'Up 9 days',
    state: 'Running',
    cpu: '5.6%',
    mem: '24.8%',
    memUsage: '2.0GiB / 8GiB',
    net: '8.2GB / 1.3GB',
    port: (9090, 9090),
  ),
  _containerListItem(
    serverId: 'server-6',
    name: 'grafana',
    image: 'grafana/grafana:10.2.2',
    status: 'Up 9 days',
    state: 'Running',
    cpu: '1.1%',
    mem: '3.9%',
    memUsage: '312MiB / 8GiB',
    net: '410MB / 920MB',
    port: (3000, 3000),
  ),
  _containerListItem(
    serverId: 'server-6',
    name: 'uptime-kuma',
    image: 'louislam/uptime-kuma:1.23',
    status: 'Up 9 days',
    state: 'Running',
    cpu: '0.8%',
    mem: '2.6%',
    memUsage: '208MiB / 8GiB',
    net: '1.2GB / 340MB',
    port: (3001, 3001),
  ),
  _containerListItem(
    serverId: 'server-7',
    name: 'jellyfin',
    image: 'jellyfin/jellyfin:10.9.11',
    status: 'Up 21 days',
    state: 'Running',
    cpu: '4.4%',
    mem: '5.1%',
    memUsage: '832MiB / 16GiB',
    net: '38GB / 2.2GB',
    port: (8096, 8096),
  ),
  _containerListItem(
    serverId: 'server-7',
    name: 'vaultwarden',
    image: 'vaultwarden/server:1.32.0',
    status: 'Up 21 days',
    state: 'Running',
    cpu: '0.1%',
    mem: '0.4%',
    memUsage: '64MiB / 16GiB',
    net: '22MB / 31MB',
    port: (80, 8222),
  ),
];

final List<Map<String, dynamic>> _tags = [
  _tag(id: 'tag-1', name: 'Production', colorToken: 'Emerald'),
  _tag(id: 'tag-2', name: 'Staging', colorToken: 'Blue'),
  _tag(id: 'tag-3', name: 'Experimental', colorToken: 'Purple'),
  _tag(id: 'tag-4', name: 'Incident', colorToken: 'Red'),
];

final List<Map<String, dynamic>> _variables = [
  _variable(
    id: 'var-1',
    name: 'REGION',
    description: 'Default region for deployments',
    value: 'us-east-1',
    isSecret: false,
  ),
  _variable(
    id: 'var-2',
    name: 'LOG_LEVEL',
    description: 'Default application log level',
    value: 'INFO',
    isSecret: false,
  ),
  _variable(
    id: 'var-3',
    name: 'BILLING_TOKEN',
    description: 'Billing service token',
    value: '••••••••',
    isSecret: true,
  ),
];

final List<Map<String, dynamic>> _gitProviderAccounts = [
  _gitProviderAccount(
    id: 'git-1',
    domain: 'github.com',
    username: 'demo',
    https: true,
    token: '••••••••',
  ),
  _gitProviderAccount(
    id: 'git-2',
    domain: 'gitlab.com',
    username: 'ops-bot',
    https: true,
    token: '••••••••',
  ),
  _gitProviderAccount(
    id: 'git-3',
    domain: 'git.example.com',
    username: 'build',
    https: false,
    token: '••••••••',
  ),
];

final List<Map<String, dynamic>> _dockerRegistryAccounts = [
  _dockerRegistryAccount(
    id: 'registry-1',
    domain: 'ghcr.io',
    username: 'demo',
    token: '••••••••',
  ),
  _dockerRegistryAccount(
    id: 'registry-2',
    domain: 'docker.io',
    username: 'demo-bot',
    token: '••••••••',
  ),
  _dockerRegistryAccount(
    id: 'registry-3',
    domain: 'registry.example.com',
    username: 'deploy',
    token: '••••••••',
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
    level: 'Warning',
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
  _alertItem(
    id: 'alert-3',
    level: 'Warning',
    timestamp: DateTime.now().millisecondsSinceEpoch - 1800000,
    resolved: false,
    target: _targetVariant('Build', 'build-3'),
    variant: 'BuildFailed',
    data: <String, dynamic>{'name': 'Billing Image'},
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
  _updateItem(
    id: 'update-1',
    operation: 'DeployStack',
    startTs: DateTime.now().millisecondsSinceEpoch - 7200000,
    success: true,
    username: 'demo',
    operatorName: 'Demo User',
    status: 'Success',
    version: const <String, dynamic>{'major': 1, 'minor': 2, 'patch': 3},
    otherData: 'stack=Production Stack',
    target: _targetVariant('Stack', 'stack-1'),
  ),
  _updateItem(
    id: 'update-2',
    operation: 'BuildImage',
    startTs: DateTime.now().millisecondsSinceEpoch - 3600000,
    success: true,
    username: 'demo',
    operatorName: 'Demo User',
    status: 'Success',
    version: const <String, dynamic>{'major': 1, 'minor': 3, 'patch': 0},
    otherData: 'build=API Image',
    target: _targetVariant('Build', 'build-1'),
  ),
  _updateItem(
    id: 'update-3',
    operation: 'SyncResources',
    startTs: DateTime.now().millisecondsSinceEpoch - 2400000,
    success: true,
    username: 'demo',
    operatorName: 'Demo User',
    status: 'Success',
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
    status: 'Running',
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
    status: 'Success',
    version: const <String, dynamic>{'major': 1, 'minor': 4, 'patch': 2},
    otherData: 'deployment=Metrics',
    target: _targetVariant('Deployment', 'deployment-6'),
  ),
  _updateItem(
    id: 'update-7',
    operation: 'BuildImage',
    startTs: DateTime.now().millisecondsSinceEpoch - 90000000,
    success: false,
    username: 'demo',
    operatorName: 'Demo User',
    status: 'Failed',
    version: const <String, dynamic>{'major': 1, 'minor': 4, 'patch': 2},
    otherData: 'build=Billing Image',
    target: _targetVariant('Build', 'build-3'),
  ),
  _updateItem(
    id: 'update-8',
    operation: 'SyncResources',
    startTs: DateTime.now().millisecondsSinceEpoch - 300000,
    success: true,
    username: 'demo',
    operatorName: 'Demo User',
    status: 'Success',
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
    status: 'Success',
    version: const <String, dynamic>{'major': 1, 'minor': 4, 'patch': 3},
    otherData: 'repo=Komodo API',
    target: _targetVariant('Repo', 'repo-1'),
  ),
];

class DemoBackend {
  DemoBackend({required this.apiKey, required this.apiSecret, this.port = 0});

  final String apiKey;
  final String apiSecret;
  final int port;

  HttpServer? _server;

  Uri get baseUri {
    final server = _server;
    if (server == null) {
      throw StateError('DemoBackend not started');
    }
    return Uri.parse('http://127.0.0.1:${server.port}');
  }

  String get baseUrl => baseUri.toString();

  Future<void> start() async {
    if (_server != null) return;

    // Load demo UI-defined stack compose.yml from assets.
    // This makes it obvious that the demo stack is configurable.
    try {
      final loaded = await rootBundle.loadString(
        'assets/demo_mode/ui_defined_stack/compose.yml',
      );
      if (loaded.trim().isNotEmpty) {
        _demoUiStackComposeYml = loaded;
      }
    } catch (_) {
      // Keep fallback.
    }

    try {
      _server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    } on SocketException {
      if (port == 0) rethrow;
      _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    }
    unawaited(_serve());
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close(force: true);
    }
  }

  Future<void> _serve() async {
    final server = _server;
    if (server == null) return;

    await for (final request in server) {
      try {
        if (request.method != 'POST') {
          _jsonError(request, 405, 'Only POST is supported');
          continue;
        }

        final incomingKey = request.headers.value('X-Api-Key') ?? '';
        final incomingSecret = request.headers.value('X-Api-Secret') ?? '';
        if (incomingKey != apiKey || incomingSecret != apiSecret) {
          _jsonError(request, 401, 'Invalid API credentials');
          continue;
        }

        final rawBody = await utf8.decoder.bind(request).join();
        final decoded = jsonDecode(rawBody);
        if (decoded is! Map<String, dynamic>) {
          _jsonError(request, 400, 'Invalid JSON body');
          continue;
        }

        final type = decoded['type'];
        final params = decoded['params'];
        if (type is! String || (params != null && params is! Map)) {
          _jsonError(request, 400, 'Invalid RPC shape');
          continue;
        }

        final paramsMap = (params is Map)
            ? params.map((k, v) => MapEntry(k.toString(), v))
            : <String, dynamic>{};

        final response = _handleRpc(request.uri.path, type, paramsMap);
        await _jsonOk(request, response);
      } on Object catch (e) {
        _jsonError(request, 500, 'Unhandled demo backend error: $e');
      }
    }
  }

  Object _handleRpc(String path, String type, Map<String, dynamic> params) {
    switch (path) {
      case '/read':
        return _handleRead(type, params);
      case '/write':
        return _handleWrite(type, params);
      case '/execute':
        return _handleExecute(type, params);
      case '/auth':
        return <String, dynamic>{};
      default:
        return <String, dynamic>{};
    }
  }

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

  Object _handleWrite(String type, Map<String, dynamic> params) {
    switch (type) {
      case 'CheckDeploymentForUpdate':
        return <String, dynamic>{
          'deployment': params['deployment'],
          'update_available': true,
        };
      case 'BatchCheckDeploymentForUpdate':
        return [
          for (final deployment in _deployments)
            <String, dynamic>{
              'deployment': deployment['id'],
              'update_available':
                  deployment['info']?['update_available'] == true,
            },
        ];
      case 'CheckStackForUpdate':
        return <String, dynamic>{
          'stack': params['stack'],
          'services': _stackServices(),
        };
      case 'BatchCheckStackForUpdate':
        return [
          for (final stack in _stacks)
            <String, dynamic>{
              'stack': stack['id'],
              'services': stack['info']?['services'] ?? _stackServices(),
            },
        ];
      case 'CreateNetwork':
        final name = (params['name'] as String?)?.trim() ?? '';
        if (name.isNotEmpty &&
            !_demoDockerNetworks.any((n) => n['name'] == name)) {
          _demoDockerNetworks.add(<String, dynamic>{
            'name': name,
            'id': 'net-${DateTime.now().millisecondsSinceEpoch}',
            'created': DateTime.now().toUtc().toIso8601String(),
            'scope': 'local',
            'driver': 'bridge',
            'enable_ipv6': false,
            'ipam_driver': 'default',
            'ipam_subnet': '172.${20 + _demoDockerNetworks.length}.0.0/16',
            'ipam_gateway': '172.${20 + _demoDockerNetworks.length}.0.1',
            'internal': false,
            'attachable': true,
            'ingress': false,
            'in_use': false,
          });
        }
        return <String, dynamic>{};
      case 'CreateTerminal':
        final name = (params['name'] as String?)?.trim() ?? 'main';
        final command = (params['command'] as String?)?.trim() ?? 'bash';
        final existing = _demoTerminals.indexWhere((t) => t['name'] == name);
        final created = <String, dynamic>{
          'name': name,
          'target': params['target'] ?? const <String, dynamic>{},
          'command': command,
          'stored_size_kb': 0.0,
          'created_at': DateTime.now().millisecondsSinceEpoch,
        };
        if (existing == -1) {
          _demoTerminals.add(created);
        } else {
          _demoTerminals[existing] = created;
        }
        return created;
      case 'DeleteTerminal':
        final termName = params['terminal']?.toString() ?? '';
        _demoTerminals.removeWhere((t) => t['name'] == termName);
        return <String, dynamic>{};
      case 'DeleteAllTerminals':
        _demoTerminals.clear();
        return <String, dynamic>{};
      case 'CreateUserGroup':
        final name = (params['name'] as String?)?.trim() ?? '';
        final group = <String, dynamic>{
          '_id': {r'$oid': 'group-${DateTime.now().millisecondsSinceEpoch}'},
          'name': name,
          'everyone': false,
          'users': <String>[],
          'all': <String, dynamic>{},
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        };
        if (name.isNotEmpty) _demoUserGroups.add(group);
        return group;
      case 'DeleteUserGroup':
        final id = params['id']?.toString() ?? '';
        _demoUserGroups.removeWhere(
          (g) => g['_id']?[r'$oid'] == id || g['id'] == id,
        );
        return <String, dynamic>{};
      case 'CreateServiceUser':
        final username = (params['username'] as String?)?.trim() ?? 'service';
        final description = (params['description'] as String?)?.trim() ?? '';
        final user = <String, dynamic>{
          '_id': {r'$oid': 'user-${DateTime.now().millisecondsSinceEpoch}'},
          'username': username,
          'enabled': true,
          'super_admin': false,
          'admin': false,
          'create_server_permissions': false,
          'create_build_permissions': false,
          'config': {
            'type': 'Service',
            'data': {'description': description},
          },
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        };
        _demoUsers.add(user);
        return user;
      case 'DeleteUser':
        final target = params['user']?.toString() ?? '';
        _demoUsers.removeWhere(
          (u) =>
              u['_id']?[r'$oid'] == target ||
              u['id'] == target ||
              u['username'] == target,
        );
        return <String, dynamic>{};
      case 'UpdateUserAdmin':
        final userId = params['user_id']?.toString() ?? '';
        final admin = params['admin'] == true;
        final idx = _demoUsers.indexWhere(
          (u) => u['_id']?[r'$oid'] == userId || u['id'] == userId,
        );
        if (idx != -1) _demoUsers[idx] = {..._demoUsers[idx], 'admin': admin};
        return <String, dynamic>{};
      case 'UpdateUserBasePermissions':
        final userId = params['user_id']?.toString() ?? '';
        final idx = _demoUsers.indexWhere(
          (u) => u['_id']?[r'$oid'] == userId || u['id'] == userId,
        );
        if (idx != -1) {
          _demoUsers[idx] = {
            ..._demoUsers[idx],
            if (params.containsKey('enabled')) 'enabled': params['enabled'],
            if (params.containsKey('create_servers'))
              'create_server_permissions': params['create_servers'],
            if (params.containsKey('create_builds'))
              'create_build_permissions': params['create_builds'],
          };
        }
        return <String, dynamic>{};
      case 'CreateApiKeyForServiceUser':
        final userId = params['user_id']?.toString() ?? '';
        final name = params['name']?.toString() ?? 'token';
        final key = 'K_demo_${DateTime.now().millisecondsSinceEpoch}_K';
        final secret =
            'S_demo_secret_${DateTime.now().millisecondsSinceEpoch}_S';
        _demoServiceApiKeys.add(<String, dynamic>{
          'key': key,
          'secret': '',
          'user_id': userId,
          'name': name,
          'created_at': DateTime.now().millisecondsSinceEpoch,
          'expires': 0,
        });
        return <String, dynamic>{'key': key, 'secret': secret};
      case 'DeleteApiKeyForServiceUser':
        final key = params['key']?.toString() ?? '';
        _demoServiceApiKeys.removeWhere((k) => k['key'] == key);
        return <String, dynamic>{};
      case 'CreateOnboardingKey':
        final name = (params['name'] as String?)?.trim() ?? 'new-key';
        final pub =
            'MCowBQYDK2VuAyEA${DateTime.now().millisecondsSinceEpoch}DemoKey=';
        final created = <String, dynamic>{
          'public_key': pub,
          'name': name,
          'enabled': true,
          'expires': 0,
          'onboarded': <String>[],
          'created_at': DateTime.now().millisecondsSinceEpoch,
          'tags': <String>[],
          'privileged': false,
          'copy_server': '',
          'create_builder': params['create_builder'] == true,
        };
        _demoOnboardingKeys.add(created);
        return <String, dynamic>{
          'private_key':
              'O_demo_private_${DateTime.now().millisecondsSinceEpoch}_O',
          'created': created,
        };
      case 'UpdateOnboardingKey':
        final pub = params['public_key']?.toString() ?? '';
        final idx = _demoOnboardingKeys.indexWhere(
          (k) => k['public_key'] == pub,
        );
        if (idx != -1) {
          _demoOnboardingKeys[idx] = {
            ..._demoOnboardingKeys[idx],
            if (params.containsKey('enabled')) 'enabled': params['enabled'],
            if (params.containsKey('name')) 'name': params['name'],
          };
          return _demoOnboardingKeys[idx];
        }
        return <String, dynamic>{};
      case 'DeleteOnboardingKey':
        final pub = params['public_key']?.toString() ?? '';
        _demoOnboardingKeys.removeWhere((k) => k['public_key'] == pub);
        return <String, dynamic>{};
      case 'RotateServerKeys':
        return <String, dynamic>{};
      case 'CreateTag':
        final name = (params['name'] as String?)?.trim() ?? '';
        if (name.isEmpty) return <String, dynamic>{};
        final created = _tag(
          id: 'tag-${_tags.length + 1}',
          name: name,
          colorToken: (params['color'] as String?)?.trim() ?? 'Slate',
        );
        _tags.add(created);
        return created;
      case 'DeleteTag':
        final id = (params['id'] as String?)?.trim() ?? '';
        _tags.removeWhere((t) => t['id'] == id);
        return <String, dynamic>{};
      case 'RenameTag':
        final id = (params['id'] as String?)?.trim() ?? '';
        final name = (params['name'] as String?)?.trim() ?? '';
        final index = _tags.indexWhere((t) => t['id'] == id);
        if (index != -1 && name.isNotEmpty) {
          _tags[index] = {..._tags[index], 'name': name};
        }
        return <String, dynamic>{};
      case 'UpdateTagColor':
        final tagIdOrName = (params['tag'] as String?)?.trim() ?? '';
        final colorToken = (params['color'] as String?)?.trim() ?? '';
        final index = _tags.indexWhere(
          (t) => t['id'] == tagIdOrName || t['name'] == tagIdOrName,
        );
        if (index != -1 && colorToken.isNotEmpty) {
          _tags[index] = {..._tags[index], 'color': colorToken};
        }
        return <String, dynamic>{};

      case 'CreateGitProviderAccount':
        final account = params['account'];
        if (account is Map) {
          final id = 'git-${_gitProviderAccounts.length + 1}';
          final created = _gitProviderAccount(
            id: id,
            domain: account['domain']?.toString() ?? '',
            username: account['username']?.toString() ?? '',
            https: account['https'] == true,
            token: account['token']?.toString() ?? '',
          );
          _gitProviderAccounts.add(created);
          return created;
        }
        return <String, dynamic>{};
      case 'UpdateGitProviderAccount':
        final id = params['id']?.toString() ?? '';
        final account = params['account'];
        final index = _gitProviderAccounts.indexWhere((a) => a['id'] == id);
        if (index != -1 && account is Map) {
          _gitProviderAccounts[index] = {
            ..._gitProviderAccounts[index],
            if (account['domain'] != null) 'domain': account['domain'],
            if (account['username'] != null) 'username': account['username'],
            if (account['https'] != null) 'https': account['https'],
            if (account['token'] != null) 'token': account['token'],
          };
          return _gitProviderAccounts[index];
        }
        return <String, dynamic>{};
      case 'DeleteGitProviderAccount':
        final id = params['id']?.toString() ?? '';
        final index = _gitProviderAccounts.indexWhere((a) => a['id'] == id);
        if (index != -1) {
          final removed = _gitProviderAccounts.removeAt(index);
          return removed;
        }
        return <String, dynamic>{};

      case 'CreateImageRegistryAccount':
      case 'CreateDockerRegistryAccount':
        final account = params['account'];
        if (account is Map) {
          final id = 'registry-${_dockerRegistryAccounts.length + 1}';
          final created = _dockerRegistryAccount(
            id: id,
            domain: account['domain']?.toString() ?? '',
            username: account['username']?.toString() ?? '',
            token: account['token']?.toString() ?? '',
          );
          _dockerRegistryAccounts.add(created);
          return created;
        }
        return <String, dynamic>{};
      case 'UpdateImageRegistryAccount':
      case 'UpdateDockerRegistryAccount':
        final id = params['id']?.toString() ?? '';
        final account = params['account'];
        final index = _dockerRegistryAccounts.indexWhere((a) => a['id'] == id);
        if (index != -1 && account is Map) {
          _dockerRegistryAccounts[index] = {
            ..._dockerRegistryAccounts[index],
            if (account['domain'] != null) 'domain': account['domain'],
            if (account['username'] != null) 'username': account['username'],
            if (account['token'] != null) 'token': account['token'],
          };
          return _dockerRegistryAccounts[index];
        }
        return <String, dynamic>{};
      case 'DeleteImageRegistryAccount':
      case 'DeleteDockerRegistryAccount':
        final id = params['id']?.toString() ?? '';
        final index = _dockerRegistryAccounts.indexWhere((a) => a['id'] == id);
        if (index != -1) {
          final removed = _dockerRegistryAccounts.removeAt(index);
          return removed;
        }
        return <String, dynamic>{};

      case 'RenameBuilder':
        final id = params['id']?.toString() ?? '';
        final name = params['name']?.toString() ?? '';
        final index = _builders.indexWhere((b) => b['id'] == id);
        if (index != -1 && name.isNotEmpty) {
          _builders[index] = {..._builders[index], 'name': name};
        }
        return <String, dynamic>{};
      case 'DeleteBuilder':
        final id = params['id']?.toString() ?? '';
        _builders.removeWhere((b) => b['id'] == id);
        return <String, dynamic>{};
      case 'RefreshStackCache':
        return <String, dynamic>{};

      case 'UpdateBuilder':
        final id = params['id']?.toString() ?? '';
        final config = params['config'];
        final index = _builders.indexWhere((b) => b['id'] == id);
        if (index != -1 && config is Map) {
          final cfgMap = config.map((k, v) => MapEntry(k.toString(), v));
          final existingInfo = _builders[index]['info'];
          final infoMap = existingInfo is Map
              ? existingInfo.map((k, v) => MapEntry(k.toString(), v))
              : <String, dynamic>{};
          final nextType = cfgMap['type']?.toString();
          final nextParams = cfgMap['params'];
          if (nextType != null && nextType.isNotEmpty) {
            infoMap['builder_type'] = nextType;
            infoMap['instance_type'] = nextParams is Map
                ? nextParams['instance_type']
                : null;
          }
          _builders[index] = {
            ..._builders[index],
            'info': infoMap,
            'config': cfgMap,
          };
        }
        return _builderDetail(id: id);

      case 'RenameAlerter':
        final id = params['id']?.toString() ?? '';
        final name = params['name']?.toString() ?? '';
        final index = _alerters.indexWhere((a) => a['id'] == id);
        if (index != -1 && name.isNotEmpty) {
          _alerters[index] = {..._alerters[index], 'name': name};
        }
        return <String, dynamic>{};
      case 'DeleteAlerter':
        final id = params['id']?.toString() ?? '';
        _alerters.removeWhere((a) => a['id'] == id);
        return <String, dynamic>{};
      case 'UpdateAlerter':
        final id = params['id']?.toString() ?? '';
        final config = params['config'];
        final index = _alerters.indexWhere((a) => a['id'] == id);
        if (index != -1 && config is Map) {
          final enabled = config['enabled'];
          final existingInfo = _alerters[index]['info'];
          final infoMap = existingInfo is Map
              ? existingInfo.map((k, v) => MapEntry(k.toString(), v))
              : <String, dynamic>{};
          _alerters[index] = {
            ..._alerters[index],
            if (enabled is bool)
              'info': <String, dynamic>{...infoMap, 'enabled': enabled},
            'config': config.map((k, v) => MapEntry(k.toString(), v)),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          };
        }
        return <String, dynamic>{};

      case 'WriteBuildFileContents':
        final target = params['build']?.toString() ?? '';
        final contents = params['contents']?.toString() ?? '';
        final idx = _builds.indexWhere(
          (b) => b['id'] == target || b['name'] == target,
        );
        if (idx != -1) {
          _builds[idx] = <String, dynamic>{
            ..._builds[idx],
            'remote_contents': contents,
          };
        }
        return <String, dynamic>{};

      case 'UpdateProcedure':
        final id = params['id']?.toString() ?? '';
        final config = params['config'];
        final index = _procedures.indexWhere((p) => p['id'] == id);
        if (index != -1 && config is Map) {
          final existing = _procedureDetail(id: id);
          final existingConfig = existing['config'] is Map
              ? Map<String, dynamic>.from(existing['config'] as Map)
              : <String, dynamic>{};
          final mergedConfig = <String, dynamic>{
            ...existingConfig,
            ...config.map((k, v) => MapEntry(k.toString(), v)),
          };
          final stages = mergedConfig['stages'];
          final info = _procedures[index]['info'] is Map
              ? Map<String, dynamic>.from(_procedures[index]['info'] as Map)
              : <String, dynamic>{};
          if (stages is List) {
            info['stages'] = stages.length;
          }
          _procedures[index] = <String, dynamic>{
            ..._procedures[index],
            'info': info,
            'config': mergedConfig,
          };
          return _procedureDetail(id: id);
        }
        return _procedureDetail(id: id);

      case 'CreateBuild':
        final name = params['name']?.toString().trim() ?? 'new-build';
        final id = 'build-${DateTime.now().millisecondsSinceEpoch}';
        final config = params['config'] is Map
            ? Map<String, dynamic>.from(params['config'] as Map)
            : <String, dynamic>{};
        final created = <String, dynamic>{
          'id': id,
          'name': name,
          'template': false,
          'tags': <String>[],
          'description': '',
          'info': <String, dynamic>{
            'state': 'Ok',
            'last_built_at': 0,
            'version': <String, dynamic>{'major': 0, 'minor': 0, 'patch': 0},
            'builder_id': config['builder_id']?.toString() ?? '',
            'repo': config['repo']?.toString() ?? '',
            'branch': config['branch']?.toString() ?? 'main',
          },
          'config': config,
        };
        _builds.add(created);
        return <String, dynamic>{'id': id, 'name': name};
      case 'CopyBuild':
        final id = params['id']?.toString() ?? '';
        final name = params['name']?.toString().trim() ?? 'build-copy';
        final source = _buildById(id) ?? _builds.first;
        final copyId = 'build-${DateTime.now().millisecondsSinceEpoch}';
        _builds.add(<String, dynamic>{
          ...source,
          'id': copyId,
          'name': name,
          'template': false,
        });
        return <String, dynamic>{'id': copyId, 'name': name};

      case 'CreateRepo':
        final name = params['name']?.toString().trim() ?? 'new-repo';
        final id = 'repo-${DateTime.now().millisecondsSinceEpoch}';
        final config = params['config'] is Map
            ? Map<String, dynamic>.from(params['config'] as Map)
            : <String, dynamic>{};
        _repos.add(<String, dynamic>{
          'id': id,
          'name': name,
          'template': false,
          'tags': <String>[],
          'description': '',
          'info': <String, dynamic>{
            'state': 'Ok',
            'last_pulled_at': 0,
            'git_provider': config['git_provider']?.toString() ?? 'github.com',
            'repo': config['repo']?.toString() ?? '',
            'branch': config['branch']?.toString() ?? 'main',
            'repo_link': '',
          },
          'config': config,
        });
        return <String, dynamic>{'id': id, 'name': name};
      case 'CopyRepo':
        final id = params['id']?.toString() ?? '';
        final name = params['name']?.toString().trim() ?? 'repo-copy';
        final source = _repoById(id) ?? _repos.first;
        final copyId = 'repo-${DateTime.now().millisecondsSinceEpoch}';
        _repos.add(<String, dynamic>{
          ...source,
          'id': copyId,
          'name': name,
          'template': false,
        });
        return <String, dynamic>{'id': copyId, 'name': name};

      case 'CreateResourceSync':
        final name = params['name']?.toString().trim() ?? 'new-sync';
        final id = 'sync-${DateTime.now().millisecondsSinceEpoch}';
        final config = params['config'] is Map
            ? Map<String, dynamic>.from(params['config'] as Map)
            : <String, dynamic>{};
        _syncs.add(<String, dynamic>{
          'id': id,
          'name': name,
          'template': false,
          'tags': <String>[],
          'description': '',
          'info': <String, dynamic>{
            'state': 'Ok',
            'last_sync_ts': 0,
            'git_provider': config['git_provider']?.toString() ?? 'github.com',
            'repo': config['repo']?.toString() ?? '',
            'branch': config['branch']?.toString() ?? 'main',
            'linked_repo': config['linked_repo']?.toString() ?? '',
            'resource_path': <String>[],
          },
          'config': config,
        });
        return <String, dynamic>{'id': id, 'name': name};
      case 'CopyResourceSync':
        final id = params['id']?.toString() ?? '';
        final name = params['name']?.toString().trim() ?? 'sync-copy';
        final source = _syncById(id) ?? _syncs.first;
        final copyId = 'sync-${DateTime.now().millisecondsSinceEpoch}';
        _syncs.add(<String, dynamic>{
          ...source,
          'id': copyId,
          'name': name,
          'template': false,
        });
        return <String, dynamic>{'id': copyId, 'name': name};

      case 'CreateAlerter':
        final name = params['name']?.toString().trim() ?? 'new-alerter';
        final id = 'alerter-${DateTime.now().millisecondsSinceEpoch}';
        final config = params['config'] is Map
            ? Map<String, dynamic>.from(params['config'] as Map)
            : <String, dynamic>{};
        final endpoint = config['endpoint'] is Map
            ? Map<String, dynamic>.from(config['endpoint'] as Map)
            : <String, dynamic>{};
        _alerters.add(<String, dynamic>{
          'id': id,
          'name': name,
          'template': false,
          'tags': <String>[],
          'description': '',
          'info': <String, dynamic>{
            'enabled': config['enabled'] == true,
            'endpoint_type': endpoint['type']?.toString() ?? 'Custom',
          },
          'config': config,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
        return <String, dynamic>{'id': id, 'name': name};
      case 'CopyAlerter':
        final id = params['id']?.toString() ?? '';
        final name = params['name']?.toString().trim() ?? 'alerter-copy';
        final source = _alerterById(id) ?? _alerters.first;
        final copyId = 'alerter-${DateTime.now().millisecondsSinceEpoch}';
        _alerters.add(<String, dynamic>{
          ...source,
          'id': copyId,
          'name': name,
          'template': false,
        });
        return <String, dynamic>{'id': copyId, 'name': name};

      case 'CreateBuilder':
        final name = params['name']?.toString().trim() ?? 'new-builder';
        final id = 'builder-${DateTime.now().millisecondsSinceEpoch}';
        final config = params['config'] is Map
            ? Map<String, dynamic>.from(params['config'] as Map)
            : <String, dynamic>{
                'type': 'Server',
                'params': <String, dynamic>{},
              };
        final bType = config['type']?.toString() ?? 'Server';
        final bParams = config['params'] is Map
            ? Map<String, dynamic>.from(config['params'] as Map)
            : <String, dynamic>{};
        _builders.add(<String, dynamic>{
          'id': id,
          'name': name,
          'template': false,
          'tags': <String>[],
          'description': '',
          'info': <String, dynamic>{
            'builder_type': bType,
            if (bParams['instance_type'] != null)
              'instance_type': bParams['instance_type'].toString(),
          },
          'config': config,
        });
        return <String, dynamic>{'id': id, 'name': name};
      case 'CopyBuilder':
        final id = params['id']?.toString() ?? '';
        final name = params['name']?.toString().trim() ?? 'builder-copy';
        final source = _builderById(id) ?? _builders.first;
        final copyId = 'builder-${DateTime.now().millisecondsSinceEpoch}';
        _builders.add(<String, dynamic>{
          ...source,
          'id': copyId,
          'name': name,
          'template': false,
        });
        return <String, dynamic>{'id': copyId, 'name': name};

      case 'UpdateResourceMeta':
        final target = params['target'];
        if (target is Map) {
          final targetType = target['type']?.toString() ?? '';
          final targetId = target['id']?.toString() ?? '';
          final list = switch (targetType) {
            'Build' => _builds,
            'Repo' => _repos,
            'ResourceSync' => _syncs,
            'Alerter' => _alerters,
            'Builder' => _builders,
            _ => null,
          };
          if (list != null) {
            final idx = list.indexWhere((e) => e['id'] == targetId);
            if (idx != -1) {
              list[idx] = <String, dynamic>{
                ...list[idx],
                if (params.containsKey('description'))
                  'description': params['description'],
                if (params.containsKey('template'))
                  'template': params['template'],
                if (params.containsKey('tags')) 'tags': params['tags'],
              };
            }
          }
        }
        return <String, dynamic>{};

      case 'CloseAlert':
        final id = params['id']?.toString() ?? '';
        final index = _alerts.indexWhere((a) => a['id'] == id);
        if (index != -1) {
          _alerts[index] = <String, dynamic>{
            ..._alerts[index],
            'resolved': true,
            'resolved_ts': DateTime.now().millisecondsSinceEpoch,
          };
        }
        return <String, dynamic>{};

      default:
        return <String, dynamic>{};
    }
  }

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

Map<String, dynamic> _serverItem({
  required String id,
  required String name,
  required String address,
  required String region,
  required String state,
  String description = 'Demo server running Komodo',
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'description': description,
    'tags': <String>[],
    'template': false,
    'info': <String, dynamic>{
      'state': state,
      'region': region,
      'address': address,
      'external_address': address,
      'version': '1.2.3',
      'send_unreachable_alerts': true,
      'send_cpu_alerts': true,
      'send_mem_alerts': true,
      'send_disk_alerts': true,
      'send_version_mismatch_alerts': true,
      'terminals_disabled': false,
      'container_terminals_disabled': false,
    },
  };
}

Map<String, dynamic> _serverDetail({required String? id}) {
  final match = id == null ? null : _serverById(id) ?? _serverByName(id);
  final server = match ?? _servers.first;
  return <String, dynamic>{
    ...server,
    'config': <String, dynamic>{
      'address': server['info']?['address'] ?? '10.0.0.10',
      'external_address': server['info']?['external_address'] ?? '10.0.0.10',
      'region': server['info']?['region'] ?? 'us-east-1',
      'enabled': true,
      'timeout_seconds': 30,
      'passkey': '',
      'ignore_mounts': <String>[],
      'stats_monitoring': true,
      'auto_prune': false,
      'links': <String>[],
      'send_unreachable_alerts': true,
      'send_cpu_alerts': true,
      'send_mem_alerts': true,
      'send_disk_alerts': true,
      'send_version_mismatch_alerts': true,
      'cpu_warning': 70,
      'cpu_critical': 90,
      'mem_warning': 75,
      'mem_critical': 90,
      'disk_warning': 80,
      'disk_critical': 92,
      'maintenance_windows': <Object>[],
    },
  };
}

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
  required String serverId,
  required String repo,
  required String branch,
  required String state,
  bool fileContents = false,
  bool filesOnHost = false,
  String gitProvider = 'GitHub',
  String? linkedRepo,
  int serviceCount = 2,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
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
            'update_available': false,
          },
      ],
      'missing_files': <String>[],
      'deployed_hash': null,
      'latest_hash': null,
      'project_missing': false,
    },
  };
}

Map<String, dynamic> _stackDetail({required String? id}) {
  final match = id == null ? null : _stackById(id) ?? _stackByName(id);
  final stack = match ?? _stacks.first;
  final isUiDefined = stack['info']?['file_contents'] == true;
  return <String, dynamic>{
    'id': stack['id'],
    'name': stack['name'],
    'description': 'Primary deployment stack',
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

List<Map<String, dynamic>> _stackServices() {
  const updateAvailable = {'api'};
  const uptime = {
    'web': 'Up 3 days',
    'api': 'Up 3 days',
    'worker': 'Up 3 days',
    'redis': 'Up 12 days',
    'postgres': 'Up 12 days',
  };
  var index = 0;
  return [
    for (final service in _demoStackServiceNames)
      <String, dynamic>{
        'service': service,
        'image': _demoStackServiceImages[service],
        'update_available': updateAvailable.contains(service),
        'container': <String, dynamic>{
          'name': 'komodo-$service-1',
          'state': 'running',
          'status': uptime[service],
          'image': _demoStackServiceImages[service],
          'id': 'container-stack-${index++}',
          // Komodo 2.4 healthcheck status: web and api define one.
          'health': service == 'web' || service == 'api' ? 'healthy' : 'none',
        },
      },
  ];
}

Map<String, dynamic> _stackLog() {
  final now = DateTime.now().toUtc();
  String ts(int secondsAgo) => now
      .subtract(Duration(seconds: secondsAgo))
      .toIso8601String()
      .substring(11, 19);
  final lines = <String>[
    '[+] Running 8/8',
    ' ✔ Network komodo_default       Created',
    ' ✔ Volume "komodo_pg-data"      Created',
    ' ✔ Volume "komodo_redis-data"   Created',
    ' ✔ Container komodo-postgres-1  Healthy',
    ' ✔ Container komodo-redis-1     Healthy',
    ' ✔ Container komodo-api-1       Started',
    ' ✔ Container komodo-worker-1    Started',
    ' ✔ Container komodo-web-1       Started',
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
  return <String, dynamic>{
    'stage': 'deploy',
    'command': 'docker compose up -d',
    'stdout': lines.join('\n'),
    'stderr': '',
    'success': true,
    'start_ts': DateTime.now().millisecondsSinceEpoch - 120000,
    'end_ts': DateTime.now().millisecondsSinceEpoch - 1000,
  };
}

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
    if (resolvedTs != null) 'resolved_ts': resolvedTs,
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

/// Detail for `GetUpdate`: the list item plus a short, successful log.
Map<String, dynamic> _updateDetail(String? id) {
  final item = _updates.firstWhere(
    (update) => update['id'] == id,
    orElse: () => _updates.first,
  );
  final start = item['start_ts'] as int;
  return <String, dynamic>{
    ...item,
    'end_ts': start + 42000,
    'logs': <Map<String, dynamic>>[
      <String, dynamic>{
        'stage': item['operation'],
        'command': 'komodo run ${item['operation']}',
        'stdout': 'Started ${item['operation']}\nDone.',
        'stderr': '',
        'success': item['success'],
        'start_ts': start,
        'end_ts': start + 42000,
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
  required String name,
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
      'state': state,
      'last_built_at': DateTime.now().millisecondsSinceEpoch - 7200000,
      'version': <String, dynamic>{'major': 1, 'minor': 2, 'patch': 3},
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
      'version': <String, dynamic>{'major': 1, 'minor': 2, 'patch': 3},
      'auto_increment_version': false,
      'image_name': 'komodo/api',
      'image_tag': '1.2.3',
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
      'last_built_at': DateTime.now().millisecondsSinceEpoch - 7200000,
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
    if (config != null) 'config': config,
    'info': <String, dynamic>{
      'builder_type': builderType,
      'instance_type': instanceType,
    },
  };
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
    if (config != null) 'config': config,
    'updated_at': DateTime.now().toUtc().toIso8601String(),
    'info': <String, dynamic>{
      'enabled': enabled,
      'endpoint_type': endpointType,
    },
  };
}

Map<String, dynamic> _gitProviderAccount({
  required String id,
  required String domain,
  required String username,
  required bool https,
  required String token,
}) {
  return <String, dynamic>{
    'id': id,
    'domain': domain,
    'username': username,
    'https': https,
    'token': token,
  };
}

Map<String, dynamic> _dockerRegistryAccount({
  required String id,
  required String domain,
  required String username,
  required String token,
}) {
  return <String, dynamic>{
    'id': id,
    'domain': domain,
    'username': username,
    'token': token,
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
      if (timeout != null) 'timeout': timeout,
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
      if (params != null) 'params': params,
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

Map<String, dynamic> _containerListItem({
  required String serverId,
  required String name,
  required String image,
  required String status,
  required String state,
  String cpu = '2.4%',
  String mem = '1.8%',
  String memUsage = '128MiB / 8GiB',
  String net = '1.2MB / 980kB',
  (int, int)? port = (80, 8080),
}) {
  return <String, dynamic>{
    'server_id': serverId,
    'name': name,
    'id': 'container-$name',
    'image': image,
    'status': status,
    'state': state,
    'networks': <String>['bridge'],
    'ports': [
      if (port != null)
        <String, dynamic>{
          'ip': '0.0.0.0',
          'private_port': port.$1,
          'public_port': port.$2,
          'type': 'tcp',
        },
    ],
    'stats': <String, dynamic>{
      'cpu_perc': cpu,
      'mem_perc': mem,
      'mem_usage': memUsage,
      'net_io': net,
      'block_io': '0B / 0B',
      'pids': '12',
    },
  };
}

Map<String, dynamic> _containerLog() {
  final now = DateTime.now().toUtc();
  String ts(int secondsAgo) => now
      .subtract(Duration(seconds: secondsAgo))
      .toIso8601String()
      .substring(11, 19);
  final lines = <String>[
    '${ts(240)} INFO  Starting service v1.2.3',
    '${ts(240)} INFO  Connected to database',
    '${ts(239)} INFO  Listening on 0.0.0.0:3000',
    for (var i = 0; i < 24; i++)
      '${ts(220 - i * 9)} INFO  GET ${const ['/healthz', '/v1/servers', '/v1/stacks', '/v1/alerts'][i % 4]} 200 ${3 + (i * 7) % 19}ms',
    '${ts(12)} INFO  Ready to accept connections',
  ];
  return <String, dynamic>{
    'stage': 'logs',
    'command': 'docker logs',
    'stdout': lines.join('\n'),
    'stderr': '',
    'success': true,
    'start_ts': DateTime.now().millisecondsSinceEpoch - 3000,
    'end_ts': DateTime.now().millisecondsSinceEpoch - 1000,
  };
}

Map<String, dynamic> _tag({
  required String id,
  required String name,
  required String colorToken,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'owner': '',
    'color': colorToken,
  };
}

Map<String, dynamic> _variable({
  required String id,
  required String name,
  required String description,
  required String value,
  required bool isSecret,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'description': description,
    'value': value,
    'is_secret': isSecret,
  };
}

class _DemoServerProfile {
  const _DemoServerProfile({
    required this.cpu,
    required this.memUsedGb,
    required this.memTotalGb,
    required this.disks,
    required this.cores,
    required this.host,
    required this.cpuBrand,
    required this.load,
  });

  final double cpu;
  final double memUsedGb;
  final double memTotalGb;
  final List<(String mount, double used, double total)> disks;
  final int cores;
  final String host;
  final String cpuBrand;
  final double load;
}

const Map<String, _DemoServerProfile> _serverProfiles = {
  'server-1': _DemoServerProfile(
    cpu: 24.6,
    memUsedGb: 11.8,
    memTotalGb: 32,
    disks: [('/', 94, 256), ('/data', 410, 1000)],
    cores: 16,
    host: 'primary-01',
    cpuBrand: 'AMD EPYC 7443P',
    load: 1.12,
  ),
  'server-2': _DemoServerProfile(
    cpu: 17.3,
    memUsedGb: 3.1,
    memTotalGb: 8,
    disks: [('/', 22, 80)],
    cores: 4,
    host: 'edge-eu-01',
    cpuBrand: 'Intel Xeon E-2288G',
    load: 0.64,
  ),
  'server-3': _DemoServerProfile(
    cpu: 0,
    memUsedGb: 0,
    memTotalGb: 8,
    disks: [('/', 18, 80)],
    cores: 4,
    host: 'staging-01',
    cpuBrand: 'Intel Xeon E-2288G',
    load: 0,
  ),
  'server-4': _DemoServerProfile(
    cpu: 7.9,
    memUsedGb: 4.6,
    memTotalGb: 16,
    disks: [('/', 61, 256)],
    cores: 8,
    host: 'dr-apse-01',
    cpuBrand: 'AMD EPYC 7313',
    load: 0.31,
  ),
  'server-5': _DemoServerProfile(
    cpu: 46.8,
    memUsedGb: 9.4,
    memTotalGb: 16,
    disks: [('/', 118, 200)],
    cores: 8,
    host: 'build-01',
    cpuBrand: 'AMD EPYC 7313',
    load: 3.72,
  ),
  'server-6': _DemoServerProfile(
    cpu: 12.1,
    memUsedGb: 4.4,
    memTotalGb: 8,
    disks: [('/', 47, 120), ('/var/lib/prometheus', 138, 400)],
    cores: 4,
    host: 'monitor-01',
    cpuBrand: 'Intel Xeon E-2288G',
    load: 0.48,
  ),
  'server-7': _DemoServerProfile(
    cpu: 8.4,
    memUsedGb: 5.7,
    memTotalGb: 16,
    disks: [('/', 28, 120), ('/mnt/tank', 2300, 4000)],
    cores: 6,
    host: 'nas',
    cpuBrand: 'Intel N100',
    load: 0.42,
  ),
};

_DemoServerProfile _profileFor(String? serverIdOrName) {
  final server = serverIdOrName == null
      ? null
      : _serverById(serverIdOrName) ?? _serverByName(serverIdOrName);
  return _serverProfiles[server?['id']] ?? _serverProfiles['server-1']!;
}

Map<String, dynamic> _systemStats([String? serverIdOrName]) {
  final profile = _profileFor(serverIdOrName);
  final now = DateTime.now().millisecondsSinceEpoch;
  return <String, dynamic>{
    'cpu_perc': profile.cpu,
    'load_average': <String, dynamic>{
      'one': profile.load,
      'five': profile.load * 0.9,
      'fifteen': profile.load * 0.8,
    },
    'mem_free_gb': profile.memTotalGb - profile.memUsedGb,
    'mem_used_gb': profile.memUsedGb,
    'mem_total_gb': profile.memTotalGb,
    'disks': [
      for (final (mount, used, total) in profile.disks)
        <String, dynamic>{
          'mount': mount,
          'file_system': 'ext4',
          'used_gb': used,
          'total_gb': total,
        },
    ],
    'network_ingress_bytes': 123456.0,
    'network_egress_bytes': 654321.0,
    'refresh_ts': now,
    'refresh_list_ts': now,
  };
}

Map<String, dynamic> _historicalServerStats(Map<String, dynamic> params) {
  if (_readPage(params['page']) > 0) {
    return <String, dynamic>{'stats': <Object>[], 'next_page': null};
  }
  final profile = _profileFor(params['server']?.toString());
  final stepSeconds = switch (params['granularity']?.toString()) {
    '5-min' => 300,
    '1-hr' => 3600,
    _ => 60,
  };
  const samples = 60;
  final now = DateTime.now().millisecondsSinceEpoch;
  final totalDisk = profile.disks.fold<double>(0, (sum, d) => sum + d.$3);
  final usedDisk = profile.disks.fold<double>(0, (sum, d) => sum + d.$2);
  var ingress = 8.0e9;
  var egress = 5.0e9;
  final stats = <Map<String, dynamic>>[];
  for (var i = 0; i < samples; i++) {
    final age = samples - 1 - i;
    // Deterministic wobble so the charts look alive but are stable.
    final wave = math.sin(i / 4.5) * 0.35 + math.sin(i / 1.7) * 0.15;
    final cpu = (profile.cpu * (1 + wave)).clamp(0.5, 97.0);
    final mem = (profile.memUsedGb * (1 + wave * 0.12)).clamp(
      0.1,
      profile.memTotalGb,
    );
    ingress += stepSeconds * (180000 + 90000 * (1 + wave));
    egress += stepSeconds * (95000 + 60000 * (1 - wave));
    stats.add(<String, dynamic>{
      'ts': now - age * stepSeconds * 1000,
      'cpu_perc': cpu,
      'mem_used_gb': mem,
      'mem_total_gb': profile.memTotalGb,
      'disk_used_gb': usedDisk + i * 0.02,
      'disk_total_gb': totalDisk,
      'disks': [
        for (final (mount, used, total) in profile.disks)
          <String, dynamic>{
            'mount': mount,
            'file_system': 'ext4',
            'used_gb': used + i * 0.02,
            'total_gb': total,
          },
      ],
      'network_ingress_bytes': ingress,
      'network_egress_bytes': egress,
    });
  }
  return <String, dynamic>{'stats': stats, 'next_page': null};
}

Map<String, dynamic> _systemInformation([String? serverIdOrName]) {
  final profile = _profileFor(serverIdOrName);
  return <String, dynamic>{
    'name': profile.host,
    'os': 'Ubuntu 24.04 LTS',
    'kernel': '6.8.0-45-generic',
    'core_count': profile.cores,
    'host_name': profile.host,
    'cpu_brand': profile.cpuBrand,
    'terminals_disabled': false,
    'container_terminals_disabled': false,
  };
}

Map<String, dynamic>? _serverById(String id) {
  return _servers.cast<Map<String, dynamic>?>().firstWhere(
    (s) => s?['id'] == id,
    orElse: () => null,
  );
}

Map<String, dynamic>? _serverByName(String name) {
  return _servers.cast<Map<String, dynamic>?>().firstWhere(
    (s) => s?['name'] == name,
    orElse: () => null,
  );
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

Future<void> _jsonOk(HttpRequest request, Object body) async {
  request.response.statusCode = 200;
  request.response.headers.contentType = ContentType.json;
  request.response.write(jsonEncode(body));
  await request.response.close();
}

void _jsonError(HttpRequest request, int statusCode, String message) {
  request.response.statusCode = statusCode;
  request.response.headers.contentType = ContentType.json;
  request.response.write(
    jsonEncode(<String, dynamic>{'error': message, 'trace': null}),
  );
  request.response.close();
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

final List<Map<String, dynamic>> _demoUsers = [
  <String, dynamic>{
    '_id': <String, dynamic>{r'$oid': 'user-admin-1'},
    'username': 'admin',
    'enabled': true,
    'super_admin': true,
    'admin': true,
    'create_server_permissions': true,
    'create_build_permissions': true,
    'config': <String, dynamic>{'type': 'Local', 'data': <String, dynamic>{}},
    'updated_at': DateTime.now()
        .subtract(const Duration(days: 14))
        .millisecondsSinceEpoch,
  },
  <String, dynamic>{
    '_id': <String, dynamic>{r'$oid': 'user-ops-2'},
    'username': 'elena.ops',
    'enabled': true,
    'super_admin': false,
    'admin': true,
    'create_server_permissions': true,
    'create_build_permissions': true,
    'config': <String, dynamic>{'type': 'Oidc', 'data': <String, dynamic>{}},
    'updated_at': DateTime.now()
        .subtract(const Duration(days: 3))
        .millisecondsSinceEpoch,
  },
  <String, dynamic>{
    '_id': <String, dynamic>{r'$oid': 'user-ci-3'},
    'username': 'github-actions-bot',
    'enabled': true,
    'super_admin': false,
    'admin': false,
    'create_server_permissions': false,
    'create_build_permissions': true,
    'config': <String, dynamic>{
      'type': 'Service',
      'data': <String, dynamic>{
        'description': 'Automated release builds & stack deploys',
      },
    },
    'updated_at': DateTime.now()
        .subtract(const Duration(days: 1))
        .millisecondsSinceEpoch,
  },
];

final List<Map<String, dynamic>> _demoUserGroups = [
  <String, dynamic>{
    '_id': <String, dynamic>{r'$oid': 'group-ops-1'},
    'name': 'Platform Operators',
    'everyone': false,
    'users': <String>['user-admin-1', 'user-ops-2'],
    'all': <String, dynamic>{},
    'updated_at': DateTime.now()
        .subtract(const Duration(days: 10))
        .millisecondsSinceEpoch,
  },
  <String, dynamic>{
    '_id': <String, dynamic>{r'$oid': 'group-viewers-2'},
    'name': 'Read-Only Observers',
    'everyone': true,
    'users': <String>[],
    'all': <String, dynamic>{},
    'updated_at': DateTime.now()
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch,
  },
];

final List<Map<String, dynamic>> _demoServiceApiKeys = [
  <String, dynamic>{
    'key': 'K_ci_deploy_demo_99184a2_K',
    'secret': '',
    'user_id': 'user-ci-3',
    'name': 'prod-deploy-pipeline',
    'created_at': DateTime.now()
        .subtract(const Duration(days: 9))
        .millisecondsSinceEpoch,
    'expires': 0,
  },
];

final List<Map<String, dynamic>> _demoOnboardingKeys = [
  <String, dynamic>{
    'public_key':
        'MCowBQYDK2VuAyEAliUvZd7M+nwBSrNXyw32AlK+Dgd/SDvTzvZxShhPAQQ=',
    'name': 'eu-west-nodes',
    'enabled': true,
    'expires': 0,
    'onboarded': <String>['server-1', 'server-2'],
    'created_at': DateTime.now()
        .subtract(const Duration(days: 20))
        .millisecondsSinceEpoch,
    'tags': <String>['production'],
    'privileged': false,
    'copy_server': '',
    'create_builder': true,
  },
  <String, dynamic>{
    'public_key':
        'MCowBQYDK2VuAyEA9TxPX8XW5KBSv3Z4GqRf8ltsj9OgRSLGfHYg0bBDzAA=',
    'name': 'staging-ephemeral',
    'enabled': false,
    'expires': 0,
    'onboarded': <String>[],
    'created_at': DateTime.now()
        .subtract(const Duration(days: 5))
        .millisecondsSinceEpoch,
    'tags': <String>['staging'],
    'privileged': false,
    'copy_server': '',
    'create_builder': false,
  },
];

const Map<String, dynamic> _demoCoreInfo = <String, dynamic>{
  'title': 'Komodo Production Core',
  'monitoring_interval': '15-sec',
  'webhook_base_url': 'https://komodo.example.internal',
  'transparent_mode': false,
  'ui_write_disabled': false,
  'disable_non_admin_create': false,
  'timezone': 'Europe/Brussels',
  'public_key': 'MCowBQYDK2VuAyEAk3PvkGp9wLMvi2cih8N25LcVspsy0XLhTAbkdSpP+B8=',
  'default_pagination_limit': 50,
};

const String _demoResourcesToml = '''
[[server]]
name = "Primary Node"
description = "Production application host"
[server.config]
address = "https://10.0.0.10:8120"
region = "us-east-1"
enabled = true

##

[[procedure]]
name = "Backup Core Database"
tags = ["system"]
config.schedule = "Every day at 01:00"

[[procedure.config.stage]]
name = "Stage 1"
enabled = true
executions = [
  { execution.type = "BackupCoreDatabase", execution.params = {}, enabled = true }
]
''';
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

final List<Map<String, dynamic>> _demoDockerImages = [
  <String, dynamic>{
    'id': 'sha256:9c7a54a9a43cca047013b82af109fe963fde787f63f9e016fdc3384500c2823d',
    'parent_id': '',
    'name': 'ghcr.io/moghtech/komodo-core:2.3.4',
    'tags': ['ghcr.io/moghtech/komodo-core:2.3.4'],
    'digests': [
      'ghcr.io/moghtech/komodo-core@sha256:bc21487101ae47172509130ee1092cc273a831968d64b617776d1f69c81e42ab',
    ],
    'created':
        DateTime.now()
            .subtract(const Duration(days: 3))
            .millisecondsSinceEpoch ~/
        1000,
    'size': 148291584,
    'in_use': true,
  },
  <String, dynamic>{
    'id': 'sha256:ed2dcc5679354d1c17b64f71343e311652c575a6551bbce979eab00644a14eee',
    'parent_id': '',
    'name': 'postgres:16-alpine',
    'tags': ['postgres:16-alpine'],
    'digests': [
      'postgres@sha256:73aaf090f3d85aa34ee199857f03fa3a95c8ede2ffd4cc2cdb5b94e566b11662',
    ],
    'created':
        DateTime.now()
            .subtract(const Duration(days: 12))
            .millisecondsSinceEpoch ~/
        1000,
    'size': 251658240,
    'in_use': true,
  },
  <String, dynamic>{
    'id': 'sha256:b7c873bd97bdc9046fc894e0b216c8aef31e0db4c5b761fb53022e40577ab6c0',
    'parent_id': '',
    'name': 'caddy:2.8-alpine',
    'tags': ['caddy:2.8-alpine'],
    'digests': <String>[],
    'created':
        DateTime.now()
            .subtract(const Duration(days: 28))
            .millisecondsSinceEpoch ~/
        1000,
    'size': 49283072,
    'in_use': false,
  },
];

final List<Map<String, dynamic>> _demoDockerVolumes = [
  <String, dynamic>{
    'name': 'postgres-data',
    'driver': 'local',
    'mountpoint': '/var/lib/docker/volumes/postgres-data/_data',
    'created': DateTime.now()
        .subtract(const Duration(days: 45))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'size': 1845493760,
    'in_use': true,
  },
  <String, dynamic>{
    'name': 'caddy-certs',
    'driver': 'local',
    'mountpoint': '/var/lib/docker/volumes/caddy-certs/_data',
    'created': DateTime.now()
        .subtract(const Duration(days: 30))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'size': 12582912,
    'in_use': true,
  },
  <String, dynamic>{
    'name': 'old-cache-vol',
    'driver': 'local',
    'mountpoint': '/var/lib/docker/volumes/old-cache-vol/_data',
    'created': DateTime.now()
        .subtract(const Duration(days: 90))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'size': 314572800,
    'in_use': false,
  },
];

final List<Map<String, dynamic>> _demoDockerNetworks = [
  <String, dynamic>{
    'name': 'app-edge',
    'id': 'd0b4c9195a8faa5bb8c90b75f46a922b47301974e773bdb191a729c5f6fe0898',
    'created': DateTime.now()
        .subtract(const Duration(days: 30))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'driver': 'bridge',
    'enable_ipv6': false,
    'ipam_driver': 'default',
    'ipam_subnet': '172.18.0.0/16',
    'ipam_gateway': '172.18.0.1',
    'internal': false,
    'attachable': true,
    'ingress': false,
    'in_use': true,
  },
  <String, dynamic>{
    'name': 'db-internal',
    'id': 'a4f1c9195a8faa5bb8c90b75f46a922b47301974e773bdb191a729c5f6fe9901',
    'created': DateTime.now()
        .subtract(const Duration(days: 20))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'driver': 'bridge',
    'enable_ipv6': false,
    'ipam_driver': 'default',
    'ipam_subnet': '172.19.0.0/16',
    'ipam_gateway': '172.19.0.1',
    'internal': true,
    'attachable': false,
    'ingress': false,
    'in_use': true,
  },
  <String, dynamic>{
    'name': 'bridge',
    'id': '1330ebdf0ff897faf895bdb9872401baa9d3850b690c8ad6ca867b94ca077677',
    'created': DateTime.now()
        .subtract(const Duration(days: 120))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'driver': 'bridge',
    'enable_ipv6': false,
    'ipam_driver': 'default',
    'ipam_subnet': '172.17.0.0/16',
    'ipam_gateway': '172.17.0.1',
    'internal': false,
    'attachable': false,
    'ingress': false,
    'in_use': true,
  },
  <String, dynamic>{
    'name': 'host',
    'id': '9cf135640d38249e13f2ef545f9a46dbb4c5657d3cf41cd86013cbb827bae656',
    'created': DateTime.now()
        .subtract(const Duration(days: 120))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'driver': 'host',
    'enable_ipv6': false,
    'ipam_driver': 'default',
    'ipam_subnet': null,
    'ipam_gateway': null,
    'internal': false,
    'attachable': false,
    'ingress': false,
    'in_use': false,
  },
];

Map<String, dynamic> _demoInspectImage(String? idOrName) {
  final found = _demoDockerImages.firstWhere(
    (img) => img['id'] == idOrName || img['name'] == idOrName,
    orElse: () => _demoDockerImages.first,
  );
  return <String, dynamic>{
    'Id': found['id'],
    'RepoTags': found['tags'],
    'RepoDigests': found['digests'],
    'Comment': 'buildkit.dockerfile.v0',
    'Created': DateTime.fromMillisecondsSinceEpoch(
      ((found['created'] as num?)?.toInt() ?? 0) * 1000,
      isUtc: true,
    ).toIso8601String(),
    'Architecture': 'arm64',
    'Variant': 'v8',
    'Os': 'linux',
    'Size': found['size'],
    'GraphDriver': <String, dynamic>{'Name': 'overlay2'},
    'Config': <String, dynamic>{
      'User': 'root',
      'WorkingDir': '/app',
      'Env': <String>[
        'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin',
        'RUST_LOG=info',
      ],
      'Cmd': <String>['/usr/local/bin/server'],
      'ExposedPorts': <String>['9120/tcp'],
      'Volumes': <String>['/data'],
      'Labels': <String, dynamic>{
        'org.opencontainers.image.source': 'https://github.com/moghtech/komodo',
      },
    },
    'RootFS': <String, dynamic>{
      'Type': 'layers',
      'Layers': <String>[
        'sha256:c414b70900bff0fc663162f3cff355e6efe10fd87a218fbb99cec3bc8fb1ffa2',
        'sha256:1b42a9d2218c9012f0ab2c112a5e8f7002b2d0317c891e11fa08c32e2291c0aa',
      ],
    },
  };
}

List<Map<String, dynamic>> _demoImageHistory(String? idOrName) {
  final found = _demoDockerImages.firstWhere(
    (img) => img['id'] == idOrName || img['name'] == idOrName,
    orElse: () => _demoDockerImages.first,
  );
  final created = (found['created'] as num?)?.toInt() ?? 0;
  final totalSize = (found['size'] as num?)?.toInt() ?? 0;
  return [
    <String, dynamic>{
      'Id': found['id'],
      'Created': created,
      'CreatedBy': 'CMD ["/usr/local/bin/server"]',
      'Tags': found['tags'],
      'Size': 0,
      'Comment': 'buildkit.dockerfile.v0',
    },
    <String, dynamic>{
      'Id': '<missing>',
      'Created': created - 60,
      'CreatedBy':
          'COPY --from=builder /target/release/app /usr/local/bin/server',
      'Tags': <String>[],
      'Size': (totalSize * 0.7).round(),
      'Comment': 'buildkit.dockerfile.v0',
    },
    <String, dynamic>{
      'Id': '<missing>',
      'Created': created - 3600,
      'CreatedBy': 'ADD alpine-minirootfs.tar.gz / # buildkit',
      'Tags': <String>[],
      'Size': (totalSize * 0.3).round(),
      'Comment': 'buildkit.dockerfile.v0',
    },
  ];
}

Map<String, dynamic> _demoInspectVolume(String? name) {
  final found = _demoDockerVolumes.firstWhere(
    (v) => v['name'] == name,
    orElse: () => _demoDockerVolumes.first,
  );
  return <String, dynamic>{
    'Name': found['name'],
    'Driver': found['driver'],
    'Mountpoint': found['mountpoint'],
    'CreatedAt': found['created'],
    'Scope': found['scope'],
    'Labels': <String, dynamic>{'com.docker.compose.project': 'komodo-demo'},
    'Options': <String, dynamic>{},
    'UsageData': <String, dynamic>{
      'Size': found['size'],
      'RefCount': found['in_use'] == true ? 1 : 0,
    },
  };
}

Map<String, dynamic> _demoInspectNetwork(String? name) {
  final found = _demoDockerNetworks.firstWhere(
    (n) => n['name'] == name || n['id'] == name,
    orElse: () => _demoDockerNetworks.first,
  );
  return <String, dynamic>{
    'Name': found['name'],
    'Id': found['id'],
    'Created': found['created'],
    'Scope': found['scope'],
    'Driver': found['driver'],
    'EnableIPv6': found['enable_ipv6'],
    'Internal': found['internal'],
    'Attachable': found['attachable'],
    'Ingress': found['ingress'],
    'IPAM': <String, dynamic>{
      'Driver': found['ipam_driver'],
      'Config': [
        if (found['ipam_subnet'] != null)
          <String, dynamic>{
            'Subnet': found['ipam_subnet'],
            'Gateway': found['ipam_gateway'],
          },
      ],
    },
    'Containers': [
      if (found['in_use'] == true)
        <String, dynamic>{
          'ContainerID': '6f5b7a0a014aa3dedf331792daf78f6750684db2',
          'Name': 'api-gateway',
          'EndpointID': 'c5983145775e9a27a10910e33a4901193794fe83',
          'MacAddress': '02:42:ac:12:00:02',
          'IPv4Address': '172.18.0.2/16',
          'IPv6Address': '',
        },
    ],
    'Options': <String, dynamic>{},
    'Labels': <String, dynamic>{},
  };
}

final List<Map<String, dynamic>> _demoTerminals = [
  <String, dynamic>{
    'name': 'main',
    'target': <String, dynamic>{
      'type': 'Server',
      'params': <String, dynamic>{'server': 'server-1'},
    },
    'command': 'bash',
    'stored_size_kb': 4.2,
    'created_at': DateTime.now()
        .subtract(const Duration(minutes: 18))
        .millisecondsSinceEpoch,
  },
  <String, dynamic>{
    'name': 'logs',
    'target': <String, dynamic>{
      'type': 'Server',
      'params': <String, dynamic>{'server': 'server-1'},
    },
    'command': 'sh',
    'stored_size_kb': 1.1,
    'created_at': DateTime.now()
        .subtract(const Duration(minutes: 5))
        .millisecondsSinceEpoch,
  },
];
