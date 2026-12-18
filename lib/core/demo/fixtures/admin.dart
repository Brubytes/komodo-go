part of '../demo_backend.dart';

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
