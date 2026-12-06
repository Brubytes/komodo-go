import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_call.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/update_tracking.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'update_control_repository.g.dart';

/// Coordinates instance-wide image checks without applying auto-updates.
class UpdateControlRepository {
  UpdateControlRepository(this._client);

  final KomodoApiClient _client;

  Future<Either<Failure, String?>> checkGlobalCandidates() {
    return apiCall(() async {
      final response = await _client.execute(
        const RpcRequest(
          type: 'GlobalAutoUpdate',
          params: <String, dynamic>{'skip_auto_update': true},
        ),
      );
      final updateId = readUpdateId(response);
      if (updateId != null) {
        await waitForUpdateCompletion(
          _client,
          updateId,
          timeout: const Duration(seconds: 20),
        );
      }
      return updateId;
    });
  }
}

@riverpod
UpdateControlRepository? updateControlRepository(Ref ref) {
  final client = ref.watch(apiClientProvider);
  return client == null ? null : UpdateControlRepository(client);
}
