import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_call.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/paginated_read.dart';
import 'package:komodo_go/core/api/parse_list_lenient.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/utils/debug_log.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'build_repository.g.dart';

/// Repository for build-related operations.
class BuildRepository {
  BuildRepository(this._client);

  final KomodoApiClient _client;

  /// Lists all builds.
  Future<Either<Failure, List<BuildListItem>>> listBuilds([
    ResourceListOptions options = const ResourceListOptions(),
  ]) async {
    return apiCall(
      () async {
        final buildsJson = await readAllPages(
          _client,
          type: 'ListBuilds',
          params: options.params(
            specific: <String, dynamic>{
              'builder_ids': <String>[],
              'repos': <String>[],
              'built_since': 0,
            },
          ),
          pageSize: options.pageSize,
        );
        return parseListLenient(
          buildsJson,
          BuildListItem.fromJson,
          label: 'BuildListItem',
        );
      },
      onUnknown: (error) {
        debugLog('Error parsing builds', name: 'API', error: error);
        return Failure.unknown(message: error.toString());
      },
    );
  }

  /// Gets a specific build by ID or name.
  Future<Either<Failure, KomodoBuild>> getBuild(String buildIdOrName) async {
    return apiCall(
      () async {
        final response = await _client.read(
          RpcRequest(type: 'GetBuild', params: {'build': buildIdOrName}),
        );
        return KomodoBuild.fromJson(response as Map<String, dynamic>);
      },
      onApiException: (e) {
        if (e.isUnauthorized) return const Failure.auth();
        if (e.isNotFound) {
          return const Failure.server(message: 'Build not found');
        }
        return Failure.server(message: e.message, statusCode: e.statusCode);
      },
    );
  }

  /// Runs the target build.
  Future<Either<Failure, void>> runBuild(String buildIdOrName) async {
    return _executeAction('RunBuild', {'build': buildIdOrName});
  }

  /// Cancels the target build (only if currently building).
  Future<Either<Failure, void>> cancelBuild(String buildIdOrName) async {
    return _executeAction('CancelBuild', {'build': buildIdOrName});
  }

  /// Resolves a builder id/name to its display name.
  Future<Either<Failure, String?>> getBuilderName(
    String builderIdOrName,
  ) async {
    return apiCall(
      () async {
        final response = await _client.read(
          RpcRequest(type: 'GetBuilder', params: {'builder': builderIdOrName}),
        );

        if (response is Map) {
          final name = response['name'];
          if (name is String && name.trim().isNotEmpty) {
            return name.trim();
          }
        }

        return null;
      },
      onApiException: (e) {
        if (e.isUnauthorized) return const Failure.auth();
        if (e.isNotFound) {
          return const Failure.server(message: 'Builder not found');
        }
        return Failure.server(message: e.message, statusCode: e.statusCode);
      },
    );
  }

  /// Updates a build configuration and returns the updated build.
  ///
  /// Uses the `/write` module `UpdateBuild` RPC.
  ///
  /// Note: Only fields included in [partialConfig] will be updated.
  Future<Either<Failure, KomodoBuild>> updateBuildConfig({
    required String buildId,
    required Map<String, dynamic> partialConfig,
  }) async {
    return apiCall(
      () async {
        final response = await _client.write(
          RpcRequest(
            type: 'UpdateBuild',
            params: <String, dynamic>{'id': buildId, 'config': partialConfig},
          ),
        );

        return KomodoBuild.fromJson(response as Map<String, dynamic>);
      },
      onApiException: (e) {
        if (e.isUnauthorized) return const Failure.auth();
        if (e.isNotFound) {
          return const Failure.server(message: 'Build not found');
        }
        return Failure.server(message: e.message, statusCode: e.statusCode);
      },
    );
  }

  /// Lists historical built versions for [buildIdOrName].
  Future<Either<Failure, List<BuildVersionEntry>>> listBuildVersions(
    String buildIdOrName,
  ) async {
    return apiCall(
      () async {
        final response = await _client.read(
          RpcRequest(
            type: 'ListBuildVersions',
            params: <String, dynamic>{'build': buildIdOrName},
          ),
        );
        if (response is! List) return const <BuildVersionEntry>[];
        return parseListLenient(
          response,
          BuildVersionEntry.fromJson,
          label: 'BuildVersionEntry',
        );
      },
    );
  }

  /// Gets global monthly build stats (`GetBuildMonthlyStats`).
  Future<Either<Failure, BuildMonthlyStats>> getBuildMonthlyStats({
    int page = 0,
  }) async {
    return apiCall(
      () async {
        final response = await _client.read(
          RpcRequest(
            type: 'GetBuildMonthlyStats',
            params: <String, dynamic>{'page': page},
          ),
        );
        return BuildMonthlyStats.fromJson(
          response is Map
              ? Map<String, dynamic>.from(response)
              : const <String, dynamic>{},
        );
      },
    );
  }

  /// Writes remote Dockerfile contents for a Files-on-Host or Git-backed build.
  Future<Either<Failure, void>> writeBuildFileContents({
    required String buildIdOrName,
    required String contents,
  }) async {
    return apiCall(
      () async {
        final response = await _client.write(
          RpcRequest(
            type: 'WriteBuildFileContents',
            params: <String, dynamic>{
              'build': buildIdOrName,
              'contents': contents,
            },
          ),
        );
        // A failed commit/push is reported inside the returned Update.
        await resolveUpdateOutcome(_client, response);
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
BuildRepository? buildRepository(Ref ref) {
  final client = ref.watch(apiClientProvider);
  if (client == null) {
    return null;
  }
  return BuildRepository(client);
}
