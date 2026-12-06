import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_call.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/parse_list_lenient.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/features/admin/data/models/admin_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'admin_repository.g.dart';

/// Repository for Komodo admin operations: Users, Groups, Service API Keys,
/// Server Onboarding Keys, Key Rotation, and Core Maintenance.
class AdminRepository {
  AdminRepository(this._client);

  final KomodoApiClient _client;

  // --- Users & Groups ---

  Future<Either<Failure, List<KomodoUser>>> listUsers() async {
    return apiCall(() async {
      final response = await _client.read(
        const RpcRequest(type: 'ListUsers', params: <String, dynamic>{}),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        KomodoUser.fromJson,
        label: 'KomodoUser',
      );
    });
  }

  Future<Either<Failure, List<KomodoUserGroup>>> listUserGroups() async {
    return apiCall(() async {
      final response = await _client.read(
        const RpcRequest(type: 'ListUserGroups', params: <String, dynamic>{}),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        KomodoUserGroup.fromJson,
        label: 'KomodoUserGroup',
      );
    });
  }

  Future<Either<Failure, KomodoUserGroup>> createUserGroup(String name) async {
    return apiCall(() async {
      final response = await _client.write(
        RpcRequest(type: 'CreateUserGroup', params: {'name': name}),
      );
      return KomodoUserGroup.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, void>> deleteUserGroup(String id) async {
    return apiCall(() async {
      await _client.write(
        RpcRequest(type: 'DeleteUserGroup', params: {'id': id}),
      );
    });
  }

  Future<Either<Failure, KomodoUser>> createServiceUser({
    required String username,
    String description = '',
  }) async {
    return apiCall(() async {
      final response = await _client.write(
        RpcRequest(
          type: 'CreateServiceUser',
          params: {'username': username, 'description': description},
        ),
      );
      return KomodoUser.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, void>> deleteUser(String userIdOrName) async {
    return apiCall(() async {
      await _client.write(
        RpcRequest(type: 'DeleteUser', params: {'user': userIdOrName}),
      );
    });
  }

  Future<Either<Failure, void>> updateUserAdmin({
    required String userId,
    required bool admin,
  }) async {
    return apiCall(() async {
      await _client.write(
        RpcRequest(
          type: 'UpdateUserAdmin',
          params: {'user_id': userId, 'admin': admin},
        ),
      );
    });
  }

  Future<Either<Failure, void>> updateUserBasePermissions({
    required String userId,
    bool? enabled,
    bool? createServerPermissions,
    bool? createBuildPermissions,
  }) async {
    return apiCall(() async {
      await _client.write(
        RpcRequest(
          type: 'UpdateUserBasePermissions',
          params: <String, dynamic>{
            'user_id': userId,
            'enabled': ?enabled,
            // The request uses `create_servers` / `create_builds`, unlike
            // the User document's `create_*_permissions` fields.
            'create_servers': ?createServerPermissions,
            'create_builds': ?createBuildPermissions,
          },
        ),
      );
    });
  }

  Future<Either<Failure, List<ServiceUserApiKey>>> listApiKeysForServiceUser(
    String userId,
  ) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(type: 'ListApiKeysForServiceUser', params: {'user': userId}),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        ServiceUserApiKey.fromJson,
        label: 'ServiceUserApiKey',
      );
    });
  }

  Future<Either<Failure, CreatedApiKeySecret>> createApiKeyForServiceUser({
    required String userId,
    required String name,
    int expires = 0,
  }) async {
    return apiCall(() async {
      final response = await _client.write(
        RpcRequest(
          type: 'CreateApiKeyForServiceUser',
          params: {'user_id': userId, 'name': name, 'expires': expires},
        ),
      );
      return CreatedApiKeySecret.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, void>> deleteApiKeyForServiceUser(String key) async {
    return apiCall(() async {
      await _client.write(
        RpcRequest(type: 'DeleteApiKeyForServiceUser', params: {'key': key}),
      );
    });
  }

  // --- Onboarding & Server Keys ---

  Future<Either<Failure, List<OnboardingKey>>> listOnboardingKeys() async {
    return apiCall(() async {
      final response = await _client.read(
        const RpcRequest(
          type: 'ListOnboardingKeys',
          params: <String, dynamic>{},
        ),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        OnboardingKey.fromJson,
        label: 'OnboardingKey',
      );
    });
  }

  Future<Either<Failure, CreatedOnboardingKey>> createOnboardingKey({
    required String name,
    int expires = 0,
    List<String> tags = const [],
    String copyServer = '',
    bool createBuilder = false,
  }) async {
    return apiCall(() async {
      final response = await _client.write(
        RpcRequest(
          type: 'CreateOnboardingKey',
          params: {
            'name': name,
            'expires': expires,
            'tags': tags,
            'copy_server': copyServer,
            'create_builder': createBuilder,
          },
        ),
      );
      return CreatedOnboardingKey.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, OnboardingKey>> updateOnboardingKey({
    required String publicKey,
    bool? enabled,
    String? name,
  }) async {
    return apiCall(() async {
      final response = await _client.write(
        RpcRequest(
          type: 'UpdateOnboardingKey',
          params: <String, dynamic>{
            'public_key': publicKey,
            'enabled': ?enabled,
            'name': ?name,
          },
        ),
      );
      return OnboardingKey.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, void>> deleteOnboardingKey(String publicKey) async {
    return apiCall(() async {
      await _client.write(
        RpcRequest(
          type: 'DeleteOnboardingKey',
          params: {'public_key': publicKey},
        ),
      );
    });
  }

  Future<Either<Failure, void>> rotateServerKeys(String serverIdOrName) async {
    return apiCall(() async {
      await _client.write(
        RpcRequest(
          type: 'RotateServerKeys',
          params: {'server': serverIdOrName},
        ),
      );
    });
  }

  Future<Either<Failure, void>> rotateAllServerKeys() async {
    return apiCall(() async {
      await _client.execute(
        const RpcRequest(
          type: 'RotateAllServerKeys',
          params: <String, dynamic>{},
        ),
      );
    });
  }

  // --- Core Info & Maintenance ---

  Future<Either<Failure, KomodoCoreInfo>> getCoreInfo() async {
    return apiCall(() async {
      final response = await _client.read(
        const RpcRequest(type: 'GetCoreInfo', params: <String, dynamic>{}),
      );
      return KomodoCoreInfo.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, void>> backupCoreDatabase() async {
    return apiCall(() async {
      await _client.execute(
        const RpcRequest(
          type: 'BackupCoreDatabase',
          params: <String, dynamic>{},
        ),
      );
    });
  }

  Future<Either<Failure, void>> clearRepoCache() async {
    return apiCall(() async {
      await _client.execute(
        const RpcRequest(type: 'ClearRepoCache', params: <String, dynamic>{}),
      );
    });
  }

  Future<Either<Failure, String>> exportAllResourcesToToml({
    List<String> tags = const [],
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'ExportAllResourcesToToml',
          params: <String, dynamic>{if (tags.isNotEmpty) 'tags': tags},
        ),
      );
      if (response is Map && response['toml'] is String) {
        return response['toml'] as String;
      }
      return '';
    });
  }
}

@riverpod
AdminRepository? adminRepository(Ref ref) {
  final client = ref.watch(apiClientProvider);
  if (client == null) return null;
  return AdminRepository(client);
}
