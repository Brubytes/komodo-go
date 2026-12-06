import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_call.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/paginated_read.dart';
import 'package:komodo_go/core/api/parse_list_lenient.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/utils/debug_log.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/data/models/server_docker.dart';
import 'package:komodo_go/features/servers/data/models/system_information.dart';
import 'package:komodo_go/features/servers/data/models/system_stats.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'server_repository.g.dart';

/// Repository for server-related operations.
class ServerRepository {
  ServerRepository(this._client);

  final KomodoApiClient _client;

  /// Lists all servers.
  Future<Either<Failure, List<Server>>> listServers([
    ResourceListOptions options = const ResourceListOptions(),
  ]) async {
    return apiCall(
      () async {
        final serversJson = await readAllPages(
          _client,
          type: 'ListServers',
          params: options.params(),
          pageSize: options.pageSize,
        );
        return parseListLenient(serversJson, Server.fromJson, label: 'Server');
      },
      onUnknown: (error) {
        debugLog('Error parsing servers', name: 'API', error: error);
        return Failure.unknown(message: error.toString());
      },
    );
  }

  /// Gets a specific server by ID or name.
  Future<Either<Failure, Server>> getServer(String serverIdOrName) async {
    return apiCall(
      () async {
        final response = await _client.read(
          RpcRequest(type: 'GetServer', params: {'server': serverIdOrName}),
        );

        return Server.fromJson(response as Map<String, dynamic>);
      },
      onApiException: (e) {
        if (e.isUnauthorized) return const Failure.auth();
        if (e.isNotFound) {
          return const Failure.server(message: 'Server not found');
        }
        return Failure.server(message: e.message, statusCode: e.statusCode);
      },
    );
  }

  /// Gets system stats for a server.
  Future<Either<Failure, SystemStats>> getSystemStats(
    String serverIdOrName,
  ) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(type: 'GetSystemStats', params: {'server': serverIdOrName}),
      );

      return SystemStats.fromJson(response as Map<String, dynamic>);
    });
  }

  /// Gets database-backed historical system stats for charting.
  Future<Either<Failure, HistoricalSystemStatsPage>> getHistoricalSystemStats({
    required String serverIdOrName,
    required ServerStatsGranularity granularity,
    int page = 0,
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'GetHistoricalServerStats',
          params: {
            'server': serverIdOrName,
            'granularity': granularity.apiValue,
            'page': page,
          },
        ),
      );
      return HistoricalSystemStatsPage.fromJson(
        response as Map<String, dynamic>,
      );
    });
  }

  /// Lists the processes cached for a server.
  Future<Either<Failure, List<SystemProcess>>> listSystemProcesses(
    String serverIdOrName,
  ) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'ListSystemProcesses',
          params: {'server': serverIdOrName},
        ),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        SystemProcess.fromJson,
        label: 'SystemProcess',
      );
    });
  }

  /// Gets system information for a server.
  Future<Either<Failure, SystemInformation>> getSystemInformation(
    String serverIdOrName,
  ) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'GetSystemInformation',
          params: {'server': serverIdOrName},
        ),
      );

      return SystemInformation.fromJson(response as Map<String, dynamic>);
    });
  }

  /// Updates a server configuration and returns the updated server.
  ///
  /// Uses the `/write` module `UpdateServer` RPC.
  ///
  /// Note: Only fields included in [partialConfig] will be updated.
  Future<Either<Failure, Server>> updateServerConfig({
    required String serverId,
    required Map<String, dynamic> partialConfig,
  }) async {
    return apiCall(
      () async {
        final response = await _client.write(
          RpcRequest(
            type: 'UpdateServer',
            params: <String, dynamic>{'id': serverId, 'config': partialConfig},
          ),
        );

        return Server.fromJson(response as Map<String, dynamic>);
      },
      onApiException: (e) {
        if (e.isUnauthorized) return const Failure.auth();
        if (e.isNotFound) {
          return const Failure.server(message: 'Server not found');
        }
        return Failure.server(message: e.message, statusCode: e.statusCode);
      },
    );
  }

  /// Lists Docker networks available on a server.
  Future<Either<Failure, List<String>>> listDockerNetworks(
    String serverIdOrName,
  ) async {
    return apiCall(
      () async {
        final response = await _client.read(
          RpcRequest(
            type: _client.capabilities.listNetworksRpc,
            params: {'server': serverIdOrName},
          ),
        );

        final networksList = response as List<dynamic>? ?? [];
        final names = <String>[];
        for (final item in networksList) {
          if (item is Map) {
            final name = item['name'];
            if (name is String && name.trim().isNotEmpty) {
              names.add(name.trim());
            }
          }
        }
        return names;
      },
      onApiException: (e) {
        if (e.isUnauthorized) return const Failure.auth();
        return Failure.server(message: e.message, statusCode: e.statusCode);
      },
    );
  }

  /// Lists Docker images cached on a server.
  Future<Either<Failure, List<DockerImageListItem>>> listImages(
    String serverIdOrName,
  ) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: _client.capabilities.listImagesRpc,
          params: {'server': serverIdOrName},
        ),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        DockerImageListItem.fromJson,
        label: 'DockerImageListItem',
      );
    });
  }

  /// Inspects a single Docker image on a server.
  Future<Either<Failure, DockerImageInspection>> inspectImage({
    required String serverIdOrName,
    required String image,
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: _client.capabilities.inspectImageRpc,
          params: {'server': serverIdOrName, 'image': image},
        ),
      );
      return DockerImageInspection.fromJson(response as Map<String, dynamic>);
    });
  }

  /// Lists layer history for a Docker image on a server.
  Future<Either<Failure, List<DockerImageHistoryEntry>>> listImageHistory({
    required String serverIdOrName,
    required String image,
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: _client.capabilities.listImageHistoryRpc,
          params: {'server': serverIdOrName, 'image': image},
        ),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        DockerImageHistoryEntry.fromJson,
        label: 'DockerImageHistoryEntry',
      );
    });
  }

  /// Deletes a Docker image by name or ID on a server.
  Future<Either<Failure, void>> deleteImage({
    required String serverIdOrName,
    required String name,
  }) async {
    return apiCall(() async {
      await _client.execute(
        RpcRequest(
          type: 'DeleteImage',
          params: {'server': serverIdOrName, 'name': name},
        ),
      );
    });
  }

  /// Lists Docker volumes on a server.
  Future<Either<Failure, List<DockerVolumeListItem>>> listVolumes(
    String serverIdOrName,
  ) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: _client.capabilities.listVolumesRpc,
          params: {'server': serverIdOrName},
        ),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        DockerVolumeListItem.fromJson,
        label: 'DockerVolumeListItem',
      );
    });
  }

  /// Inspects a Docker volume on a server.
  Future<Either<Failure, DockerVolumeInspection>> inspectVolume({
    required String serverIdOrName,
    required String volume,
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: _client.capabilities.inspectVolumeRpc,
          params: {'server': serverIdOrName, 'volume': volume},
        ),
      );
      return DockerVolumeInspection.fromJson(response as Map<String, dynamic>);
    });
  }

  /// Deletes a Docker volume on a server.
  Future<Either<Failure, void>> deleteVolume({
    required String serverIdOrName,
    required String name,
  }) async {
    return apiCall(() async {
      await _client.execute(
        RpcRequest(
          type: 'DeleteVolume',
          params: {'server': serverIdOrName, 'name': name},
        ),
      );
    });
  }

  /// Lists Docker networks with full metadata on a server.
  Future<Either<Failure, List<DockerNetworkListItem>>> listNetworks(
    String serverIdOrName,
  ) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: _client.capabilities.listNetworksRpc,
          params: {'server': serverIdOrName},
        ),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        DockerNetworkListItem.fromJson,
        label: 'DockerNetworkListItem',
      );
    });
  }

  /// Inspects a Docker network on a server.
  Future<Either<Failure, DockerNetworkInspection>> inspectNetwork({
    required String serverIdOrName,
    required String network,
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: _client.capabilities.inspectNetworkRpc,
          params: {'server': serverIdOrName, 'network': network},
        ),
      );
      return DockerNetworkInspection.fromJson(response as Map<String, dynamic>);
    });
  }

  /// Creates a Docker network on a server (`/write` `CreateNetwork`).
  Future<Either<Failure, void>> createNetwork({
    required String serverIdOrName,
    required String name,
  }) async {
    return apiCall(() async {
      await _client.write(
        RpcRequest(
          type: 'CreateNetwork',
          params: {'server': serverIdOrName, 'name': name},
        ),
      );
    });
  }

  /// Deletes a Docker network on a server (`/execute` `DeleteNetwork`).
  Future<Either<Failure, void>> deleteNetwork({
    required String serverIdOrName,
    required String name,
  }) async {
    return apiCall(() async {
      await _client.execute(
        RpcRequest(
          type: 'DeleteNetwork',
          params: {'server': serverIdOrName, 'name': name},
        ),
      );
    });
  }

  /// Runs a server-wide Docker prune operation (`/execute` `Prune*`).
  Future<Either<Failure, void>> prune({
    required String serverIdOrName,
    required ServerPruneKind kind,
  }) async {
    return apiCall(() async {
      await _client.execute(
        RpcRequest(type: kind.rpcType, params: {'server': serverIdOrName}),
      );
    });
  }

  /// Runs a bulk container lifecycle operation on a server (`/execute`).
  Future<Either<Failure, void>> bulkContainerAction({
    required String serverIdOrName,
    required ServerContainerBulkAction action,
  }) async {
    return apiCall(() async {
      await _client.execute(
        RpcRequest(type: action.rpcType, params: {'server': serverIdOrName}),
      );
    });
  }
}

@riverpod
ServerRepository? serverRepository(Ref ref) {
  final client = ref.watch(apiClientProvider);
  if (client == null) {
    return null;
  }
  return ServerRepository(client);
}
