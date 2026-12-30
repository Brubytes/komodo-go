import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_call.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/api_exception.dart';
import 'package:komodo_go/core/api/parse_list_lenient.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/utils/debug_log.dart';
import 'package:komodo_go/features/containers/data/models/container.dart';
import 'package:komodo_go/features/containers/data/models/container_log.dart';
import 'package:komodo_go/shared/logs/server_log.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'container_repository.g.dart';

/// Repository for docker container related operations.
class ContainerRepository {
  ContainerRepository(this._client);

  final KomodoApiClient _client;

  /// Lists all docker containers on the target server.
  Future<Either<Failure, List<ContainerListItem>>> listDockerContainers(
    String serverIdOrName,
  ) => _list(
    _client.capabilities.listContainersRpc,
    <String, dynamic>{'server': serverIdOrName},
  );

  /// Lists the containers of every server with one request. Null on Komodo
  /// 2.2, which has to be asked per server.
  Future<Either<Failure, List<ContainerListItem>>>? listAllContainers() =>
      _client.capabilities.supportsListingAllContainers
      ? _list('ListAllContainers', const <String, dynamic>{'limit': 0})
      : null;

  Future<Either<Failure, List<ContainerListItem>>> _list(
    String type,
    Map<String, dynamic> params,
  ) => apiCall(() async {
    try {
      final response = await _client.read(
        RpcRequest(type: type, params: params),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        ContainerListItem.fromJson,
        label: 'ContainerListItem',
      );
    } catch (e, stackTrace) {
      if (e is ApiException) rethrow;
      debugLog(
        'Error parsing containers',
        name: 'API',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  });

  Future<Either<Failure, ContainerLog>> getContainerLog({
    required String serverIdOrName,
    required String containerIdOrName,
    int tail = 200,
    bool timestamps = false,
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'GetContainerLog',
          params: {
            'server': serverIdOrName,
            'container': containerIdOrName,
            'tail': tail,
            'timestamps': timestamps,
          },
        ),
      );

      return ContainerLog.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, ServerLogSnapshot>> loadServerLog({
    required String serverIdOrName,
    required String containerIdOrName,
    int tail = 200,
    bool timestamps = true,
  }) {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'GetContainerLog',
          params: <String, dynamic>{
            'server': serverIdOrName,
            'container': containerIdOrName,
            'tail': tail,
            'timestamps': timestamps,
          },
        ),
      );
      return ServerLogSnapshot.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, ServerLogSnapshot>> searchServerLog({
    required String serverIdOrName,
    required String containerIdOrName,
    required List<String> terms,
    required LogSearchCombinator combinator,
    bool invert = false,
    bool timestamps = true,
  }) {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'SearchContainerLog',
          params: <String, dynamic>{
            'server': serverIdOrName,
            'container': containerIdOrName,
            'terms': terms,
            'combinator': combinator.apiValue,
            'invert': invert,
            'timestamps': timestamps,
          },
        ),
      );
      return ServerLogSnapshot.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, ContainerInspection>> inspectContainer({
    required String serverIdOrName,
    required String containerIdOrName,
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: _client.capabilities.inspectContainerRpc,
          params: {
            'server': serverIdOrName,
            'container': containerIdOrName,
          },
        ),
      );
      return ContainerInspection.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, ContainerAssociatedResource?>>
  getResourceMatchingContainer({
    required String serverIdOrName,
    required String containerIdOrName,
  }) async {
    return apiCall(() async {
      final matched = await _matchResource(serverIdOrName, containerIdOrName);
      if (matched != null) return matched;

      final inspectionResponse = await _client.read(
        RpcRequest(
          type: _client.capabilities.inspectContainerRpc,
          params: {
            'server': serverIdOrName,
            'container': containerIdOrName,
          },
        ),
      );
      final inspection = ContainerInspection.fromJson(
        inspectionResponse as Map<String, dynamic>,
      );

      // Core matches deployments by container name only, so a lookup by
      // Docker container id misses them. Retry with the inspected name.
      final containerName = inspection.containerName;
      if (containerName != null && containerName != containerIdOrName) {
        final byName = await _matchResource(serverIdOrName, containerName);
        if (byName != null) return byName;
      }

      final stackName = inspection.managedStackName;
      if (stackName == null) return null;
      return ContainerAssociatedResource(
        type: ContainerResourceType.stack,
        id: stackName,
      );
    });
  }

  Future<ContainerAssociatedResource?> _matchResource(
    String serverIdOrName,
    String container,
  ) async {
    final response = await _client.read(
      RpcRequest(
        type: 'GetResourceMatchingContainer',
        params: {'server': serverIdOrName, 'container': container},
      ),
    );
    final resource = (response as Map<String, dynamic>)['resource'];
    if (resource is Map<String, dynamic>) {
      final type = resource['type'] as String? ?? '';
      if (type == 'Stack' || type == 'Deployment') {
        return ContainerAssociatedResource.fromJson(resource);
      }
    }
    return null;
  }

  Future<Either<Failure, void>> startContainer({
    required String serverIdOrName,
    required String containerIdOrName,
  }) => _executeAction('StartContainer', {
    'server': serverIdOrName,
    'container': containerIdOrName,
  });

  Future<Either<Failure, void>> pauseContainer({
    required String serverIdOrName,
    required String containerIdOrName,
  }) => _executeAction('PauseContainer', {
    'server': serverIdOrName,
    'container': containerIdOrName,
  });

  Future<Either<Failure, void>> unpauseContainer({
    required String serverIdOrName,
    required String containerIdOrName,
  }) => _executeAction('UnpauseContainer', {
    'server': serverIdOrName,
    'container': containerIdOrName,
  });

  Future<Either<Failure, void>> removeContainer({
    required String serverIdOrName,
    required String containerIdOrName,
  }) => _executeAction('DestroyContainer', {
    'server': serverIdOrName,
    'container': containerIdOrName,
    'signal': null,
    'time': null,
  });

  /// Stops a docker container on the target server.
  Future<Either<Failure, void>> stopContainer({
    required String serverIdOrName,
    required String containerIdOrName,
  }) async {
    return _executeAction(
      'StopContainer',
      {'server': serverIdOrName, 'container': containerIdOrName},
    );
  }

  /// Restarts a docker container on the target server.
  Future<Either<Failure, void>> restartContainer({
    required String serverIdOrName,
    required String containerIdOrName,
  }) async {
    return _executeAction(
      'RestartContainer',
      {'server': serverIdOrName, 'container': containerIdOrName},
    );
  }

  Future<Either<Failure, void>> _executeAction(
    String actionType,
    Map<String, dynamic> params,
  ) async {
    return apiCall(() async {
      await _client.execute(RpcRequest(type: actionType, params: params));
      return;
    });
  }
}

@riverpod
ContainerRepository? containerRepository(Ref ref) {
  final client = ref.watch(apiClientProvider);
  if (client == null) {
    return null;
  }
  return ContainerRepository(client);
}
