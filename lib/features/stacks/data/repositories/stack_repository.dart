import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_call.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/paginated_read.dart';
import 'package:komodo_go/core/api/parse_list_lenient.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/utils/debug_log.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/shared/logs/server_log.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'stack_repository.g.dart';

/// Repository for stack-related operations.
class StackRepository {
  StackRepository(this._client);

  final KomodoApiClient _client;

  /// Lists all stacks.
  Future<Either<Failure, List<StackListItem>>> listStacks([
    ResourceListOptions options = const ResourceListOptions(),
  ]) async {
    return apiCall(
      () async {
        final stacksJson = await readAllPages(
          _client,
          type: 'ListStacks',
          params: options.params(
            specific: <String, dynamic>{
              'server_ids': <String>[],
              'linked_repos': <String>[],
              'repos': <String>[],
              'update_available': false,
            },
          ),
          pageSize: options.pageSize,
        );
        return parseListLenient(
          stacksJson,
          StackListItem.fromJson,
          label: 'StackListItem',
        );
      },
      onUnknown: (error) {
        debugLog('Error parsing stacks', name: 'API', error: error);
        return Failure.unknown(message: error.toString());
      },
    );
  }

  /// Lists stacks with at least one service image update available.
  Future<Either<Failure, List<StackListItem>>> listUpdateCandidates() async {
    return apiCall(() async {
      final stacksJson = await readAllPages(
        _client,
        type: 'ListStacks',
        params: const ResourceListOptions().params(
          specific: <String, dynamic>{
            'server_ids': <String>[],
            'linked_repos': <String>[],
            'repos': <String>[],
            'update_available': true,
          },
        ),
      );
      return parseListLenient(
        stacksJson,
        StackListItem.fromJson,
        label: 'StackListItem',
      );
    });
  }

  /// Gets a specific stack by ID or name.
  Future<Either<Failure, KomodoStack>> getStack(String stackIdOrName) async {
    return apiCall(
      () async {
        final response = await _client.read(
          RpcRequest(type: 'GetStack', params: {'stack': stackIdOrName}),
        );
        return KomodoStack.fromJson(response as Map<String, dynamic>);
      },
      onApiException: (e) {
        if (e.isUnauthorized) return const Failure.auth();
        if (e.isNotFound) {
          return const Failure.server(message: 'Stack not found');
        }
        return Failure.server(message: e.message, statusCode: e.statusCode);
      },
    );
  }

  /// Lists services (containers) for a stack.
  Future<Either<Failure, List<StackService>>> listStackServices(
    String stackIdOrName,
  ) async {
    return apiCall(
      () async {
        final response = await _client.read(
          RpcRequest(
            type: 'ListStackServices',
            params: {'stack': stackIdOrName},
          ),
        );

        final servicesJson = response as List<dynamic>? ?? [];
        return parseListLenient(
          servicesJson,
          StackService.fromJson,
          label: 'StackService',
        );
      },
    );
  }

  /// Retrieves recent logs for a stack.
  Future<Either<Failure, StackLog>> getStackLog({
    required String stackIdOrName,
    List<String> services = const [],
    int tail = 200,
    bool timestamps = true,
  }) async {
    return apiCall(
      () async {
        final response = await _client.read(
          RpcRequest(
            type: 'GetStackLog',
            params: <String, dynamic>{
              'stack': stackIdOrName,
              'services': services,
              'tail': tail,
              'timestamps': timestamps,
            },
          ),
        );

        return StackLog.fromJson(response as Map<String, dynamic>);
      },
    );
  }

  Future<Either<Failure, ServerLogSnapshot>> loadServerLog({
    required String stackIdOrName,
    List<String> services = const [],
    int tail = 200,
    bool timestamps = true,
  }) {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'GetStackLog',
          params: <String, dynamic>{
            'stack': stackIdOrName,
            'services': services,
            'tail': tail,
            'timestamps': timestamps,
          },
        ),
      );
      return ServerLogSnapshot.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, ServerLogSnapshot>> searchServerLog({
    required String stackIdOrName,
    required List<String> terms,
    required LogSearchCombinator combinator,
    List<String> services = const [],
    bool invert = false,
    bool timestamps = true,
  }) {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'SearchStackLog',
          params: <String, dynamic>{
            'stack': stackIdOrName,
            'services': services,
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

  Future<Either<Failure, void>> deployStack(
    String stackIdOrName, {
    List<String> services = const [],
    int? stopTime,
  }) async {
    return _executeAction('DeployStack', <String, dynamic>{
      'stack': stackIdOrName,
      'services': services,
      'stop_time': stopTime,
    });
  }

  /// Deploys a stack and waits (up to [timeout]) for Komodo to finish it.
  ///
  /// `DeployStack` returns an in-progress `Update` as soon as Komodo accepts
  /// it, so [deployStack] cannot report a deploy that fails on the server.
  /// This polls the update instead: a failed deploy is a `Left`, a finished
  /// one is [UpdateOutcome.completed], and one still running at [timeout] is
  /// [UpdateOutcome.started].
  Future<Either<Failure, UpdateOutcome>> deployStackAndWait(
    String stackIdOrName, {
    Duration timeout = const Duration(minutes: 3),
    Duration pollInterval = const Duration(seconds: 1),
  }) async {
    return apiCall(
      () async {
        final response = await _client.execute(
          RpcRequest(
            type: 'DeployStack',
            params: <String, dynamic>{
              'stack': stackIdOrName,
              'services': const <String>[],
              'stop_time': null,
            },
          ),
        );
        return resolveUpdateOutcome(
          _client,
          response,
          timeout: timeout,
          pollInterval: pollInterval,
        );
      },
    );
  }

  /// Checks every service image without triggering configured auto-update.
  Future<Either<Failure, List<StackServiceWithUpdate>>> checkForUpdates(
    String stackIdOrName,
  ) async {
    return apiCall(() async {
      final response = await _client.write(
        RpcRequest(
          type: 'CheckStackForUpdate',
          params: <String, dynamic>{
            'stack': stackIdOrName,
            'skip_auto_update': true,
            'wait_for_auto_update': false,
            'skip_cache_refresh': false,
          },
        ),
      );
      final json = response as Map<String, dynamic>;
      return parseListLenient(
        json['services'] as List<dynamic>? ?? const [],
        StackServiceWithUpdate.fromJson,
        label: 'StackServiceWithUpdate',
      );
    });
  }

  /// Deploys only when compose contents or referenced images have changed.
  Future<Either<Failure, void>> deployStackIfChanged(
    String stackIdOrName, {
    int? stopTime,
  }) async {
    return _executeAction('DeployStackIfChanged', <String, dynamic>{
      'stack': stackIdOrName,
      'stop_time': stopTime,
    });
  }

  Future<Either<Failure, void>> pullStackImages(
    String stackIdOrName, {
    List<String> services = const [],
  }) async {
    return _executeAction('PullStack', <String, dynamic>{
      'stack': stackIdOrName,
      'services': services,
    });
  }

  Future<Either<Failure, void>> restartStack(
    String stackIdOrName, {
    List<String> services = const [],
  }) async {
    return _executeAction('RestartStack', <String, dynamic>{
      'stack': stackIdOrName,
      'services': services,
    });
  }

  Future<Either<Failure, void>> pauseStack(
    String stackIdOrName, {
    List<String> services = const [],
  }) async {
    return _executeAction('PauseStack', <String, dynamic>{
      'stack': stackIdOrName,
      'services': services,
    });
  }

  Future<Either<Failure, void>> unpauseStack(
    String stackIdOrName, {
    List<String> services = const [],
  }) async {
    return _executeAction('UnpauseStack', <String, dynamic>{
      'stack': stackIdOrName,
      'services': services,
    });
  }

  Future<Either<Failure, void>> startStack(
    String stackIdOrName, {
    List<String> services = const [],
  }) async {
    return _executeAction('StartStack', <String, dynamic>{
      'stack': stackIdOrName,
      'services': services,
    });
  }

  Future<Either<Failure, void>> stopStack(
    String stackIdOrName, {
    List<String> services = const [],
    int? stopTime,
  }) async {
    return _executeAction('StopStack', <String, dynamic>{
      'stack': stackIdOrName,
      'services': services,
      'stop_time': stopTime,
    });
  }

  Future<Either<Failure, void>> destroyStack(
    String stackIdOrName, {
    List<String> services = const [],
  }) async {
    return _executeAction('DestroyStack', <String, dynamic>{
      'stack': stackIdOrName,
      'services': services,
    });
  }

  /// Cancels the stack's deploy in progress (Komodo Core 2.4+, and Periphery
  /// 2.4+ on the stack's server; with an older Periphery the cancel fails and
  /// the deploy goes on).
  Future<Either<Failure, void>> cancelStackDeploy(String stackIdOrName) async {
    if (!_client.capabilities.isAtLeastV24) {
      return const Left(
        Failure.server(
          message: 'Canceling deploys requires Komodo 2.4 or newer.',
        ),
      );
    }
    return _executeAction('CancelStackDeploy', <String, dynamic>{
      'stack': stackIdOrName,
    });
  }

  /// Runs a one-time command against a service (`docker compose run`).
  Future<Either<Failure, void>> runStackService({
    required String stackIdOrName,
    required String service,
    List<String>? command,
    bool? noTty,
    bool? noDeps,
    bool? detach,
    bool? servicePorts,
    Map<String, String>? env,
    String? workdir,
    String? user,
    String? entrypoint,
    bool? pull,
  }) async {
    return _executeAction('RunStackService', <String, dynamic>{
      'stack': stackIdOrName,
      'service': service,
      if (command != null && command.isNotEmpty) 'command': command,
      'no_tty': ?noTty,
      'no_deps': ?noDeps,
      'detach': ?detach,
      'service_ports': ?servicePorts,
      if (env != null && env.isNotEmpty) 'env': env,
      if (workdir != null && workdir.trim().isNotEmpty)
        'workdir': workdir.trim(),
      if (user != null && user.trim().isNotEmpty) 'user': user.trim(),
      if (entrypoint != null && entrypoint.trim().isNotEmpty)
        'entrypoint': entrypoint.trim(),
      'pull': ?pull,
    });
  }

  /// Refreshes the stack's cached remote files and git info (`RefreshStackCache`).
  Future<Either<Failure, void>> refreshStackCache(
    String stackIdOrName,
  ) async {
    return apiCall(() async {
      await _client.write(
        RpcRequest(
          type: 'RefreshStackCache',
          params: <String, dynamic>{'stack': stackIdOrName},
        ),
      );
      return;
    });
  }

  /// Writes file contents for a stack in files-on-host or git mode.
  Future<Either<Failure, void>> writeStackFileContents({
    required String stackIdOrName,
    required String filePath,
    required String contents,
  }) async {
    return apiCall(
      () async {
        await _client.write(
          RpcRequest(
            type: 'WriteStackFileContents',
            params: <String, dynamic>{
              'stack': stackIdOrName,
              'file_path': filePath,
              'contents': contents,
            },
          ),
        );
        return;
      },
    );
  }

  /// Updates a stack configuration and returns the updated stack.
  ///
  /// Uses the `/write` module `UpdateStack` RPC.
  ///
  /// Note: Only fields included in [partialConfig] will be updated.
  Future<Either<Failure, KomodoStack>> updateStackConfig({
    required String stackId,
    required Map<String, dynamic> partialConfig,
  }) async {
    return apiCall(
      () async {
        final response = await _client.write(
          RpcRequest(
            type: 'UpdateStack',
            params: <String, dynamic>{
              'id': stackId,
              'config': partialConfig,
            },
          ),
        );

        return KomodoStack.fromJson(response as Map<String, dynamic>);
      },
      onApiException: (e) {
        if (e.isUnauthorized) return const Failure.auth();
        if (e.isNotFound) {
          return const Failure.server(message: 'Stack not found');
        }
        return Failure.server(message: e.message, statusCode: e.statusCode);
      },
    );
  }

  Future<Either<Failure, void>> _executeAction(
    String actionType,
    Map<String, dynamic> params,
  ) async {
    return apiCall(
      () async {
        await _client.execute(RpcRequest(type: actionType, params: params));
        return;
      },
    );
  }
}

@riverpod
StackRepository? stackRepository(Ref ref) {
  final client = ref.watch(apiClientProvider);
  if (client == null) {
    return null;
  }
  return StackRepository(client);
}
