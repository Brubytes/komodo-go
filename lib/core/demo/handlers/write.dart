// Demo fixtures mirror nested, dynamically typed API responses.
// ignore_for_file: avoid_dynamic_calls

part of '../demo_backend.dart';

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
            'update_available': deployment['info']?['update_available'] == true,
          },
      ];
    case 'CheckStackForUpdate':
      return <String, dynamic>{
        'stack': params['stack'],
        'services': _stackServices(params['stack']?.toString()),
      };
    case 'BatchCheckStackForUpdate':
      return [
        for (final stack in _stacks)
          <String, dynamic>{
            'stack': stack['id'],
            'services': stack['info']?['services'] ?? <Object>[],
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
      final secret = 'S_demo_secret_${DateTime.now().millisecondsSinceEpoch}_S';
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
