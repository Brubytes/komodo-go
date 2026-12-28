import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_call.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/paginated_read.dart';
import 'package:komodo_go/core/api/parse_list_lenient.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/features/swarms/data/models/swarm.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'swarm_repository.g.dart';

class SwarmRepository {
  SwarmRepository(
    this._client, {
    this.updateWaitTimeout = defaultUpdateWaitTimeout,
    this.updatePollInterval = defaultUpdatePollInterval,
  });

  final KomodoApiClient _client;

  /// How long operations wait for their Komodo update to finish before being
  /// reported as started.
  final Duration updateWaitTimeout;

  /// Delay between update status polls.
  final Duration updatePollInterval;

  Future<Either<Failure, List<SwarmListItem>>> listSwarms([
    ResourceListOptions options = const ResourceListOptions(),
  ]) async {
    return apiCall(() async {
      final raw = await readAllPages(
        _client,
        type: 'ListSwarms',
        params: options.params(
          specific: const <String, dynamic>{'servers': <String>[]},
        ),
        pageSize: options.pageSize,
      );
      return parseListLenient(
        raw,
        SwarmListItem.fromJson,
        label: 'SwarmListItem',
      );
    });
  }

  Future<Either<Failure, SwarmDetail>> getSwarm(String swarmIdOrName) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(type: 'GetSwarm', params: {'swarm': swarmIdOrName}),
      );
      return SwarmDetail.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, List<SwarmNodeItem>>> listNodes(
    String swarmIdOrName,
  ) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(type: 'ListSwarmNodes', params: {'swarm': swarmIdOrName}),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        SwarmNodeItem.fromJson,
        label: 'SwarmNodeItem',
      );
    });
  }

  Future<Either<Failure, List<SwarmServiceItem>>> listServices(
    String swarmIdOrName,
  ) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(type: 'ListSwarmServices', params: {'swarm': swarmIdOrName}),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        SwarmServiceItem.fromJson,
        label: 'SwarmServiceItem',
      );
    });
  }

  Future<Either<Failure, Map<String, dynamic>>> inspectService({
    required String swarmIdOrName,
    required String service,
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'InspectSwarmService',
          params: {'swarm': swarmIdOrName, 'service': service},
        ),
      );
      return Map<String, dynamic>.from(response as Map);
    });
  }

  Future<Either<Failure, SwarmServiceLog>> getServiceLog({
    required String swarmIdOrName,
    required String service,
    int tail = 100,
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'GetSwarmServiceLog',
          params: {'swarm': swarmIdOrName, 'service': service, 'tail': tail},
        ),
      );
      return SwarmServiceLog.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, List<SwarmTaskItem>>> listTasks(
    String swarmIdOrName,
  ) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(type: 'ListSwarmTasks', params: {'swarm': swarmIdOrName}),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        SwarmTaskItem.fromJson,
        label: 'SwarmTaskItem',
      );
    });
  }

  Future<Either<Failure, List<SwarmConfigItem>>> listConfigs(
    String swarmIdOrName,
  ) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(type: 'ListSwarmConfigs', params: {'swarm': swarmIdOrName}),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        SwarmConfigItem.fromJson,
        label: 'SwarmConfigItem',
      );
    });
  }

  Future<Either<Failure, List<SwarmSecretItem>>> listSecrets(
    String swarmIdOrName,
  ) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(type: 'ListSwarmSecrets', params: {'swarm': swarmIdOrName}),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        SwarmSecretItem.fromJson,
        label: 'SwarmSecretItem',
      );
    });
  }

  Future<Either<Failure, UpdateOutcome>> updateNodeAvailability({
    required String swarmIdOrName,
    required String node,
    required String availability,
  }) async {
    return _execute(
      RpcRequest(
        type: 'UpdateSwarmNode',
        params: {
          'swarm': swarmIdOrName,
          'node': node,
          'availability': availability,
        },
      ),
    );
  }

  Future<Either<Failure, UpdateOutcome>> removeServices({
    required String swarmIdOrName,
    required List<String> services,
  }) async {
    return _execute(
      RpcRequest(
        type: 'RemoveSwarmServices',
        params: {'swarm': swarmIdOrName, 'services': services},
      ),
    );
  }

  Future<Either<Failure, UpdateOutcome>> createConfig({
    required String swarmIdOrName,
    required String name,
    required String data,
  }) async {
    return _execute(
      RpcRequest(
        type: 'CreateSwarmConfig',
        params: {'swarm': swarmIdOrName, 'name': name, 'data': data},
      ),
    );
  }

  Future<Either<Failure, UpdateOutcome>> removeConfigs({
    required String swarmIdOrName,
    required List<String> configs,
  }) async {
    return _execute(
      RpcRequest(
        type: 'RemoveSwarmConfigs',
        params: {'swarm': swarmIdOrName, 'configs': configs},
      ),
    );
  }

  Future<Either<Failure, UpdateOutcome>> createSecret({
    required String swarmIdOrName,
    required String name,
    required String data,
  }) async {
    return _execute(
      RpcRequest(
        type: 'CreateSwarmSecret',
        params: {'swarm': swarmIdOrName, 'name': name, 'data': data},
      ),
    );
  }

  Future<Either<Failure, UpdateOutcome>> removeSecrets({
    required String swarmIdOrName,
    required List<String> secrets,
  }) async {
    return _execute(
      RpcRequest(
        type: 'RemoveSwarmSecrets',
        params: {'swarm': swarmIdOrName, 'secrets': secrets},
      ),
    );
  }

  /// Runs an operation and waits for the `Update` it returns, so a failure
  /// while it runs is reported instead of counted as done.
  Future<Either<Failure, UpdateOutcome>> _execute(
    RpcRequest<Map<String, dynamic>> request,
  ) => apiCall(
    () async => resolveUpdateOutcome(
      _client,
      await _client.execute(request),
      timeout: updateWaitTimeout,
      pollInterval: updatePollInterval,
    ),
  );
}

@riverpod
SwarmRepository? swarmRepository(Ref ref) {
  final client = ref.watch(apiClientProvider);
  if (client == null) return null;
  return SwarmRepository(client);
}
