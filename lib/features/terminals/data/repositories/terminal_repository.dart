import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_call.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/parse_list_lenient.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/features/terminals/data/models/terminal_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'terminal_repository.g.dart';

class TerminalRepository {
  TerminalRepository(this._client);

  final KomodoApiClient _client;

  Future<Either<Failure, List<TerminalInfo>>> listTerminals(
    TerminalTarget target, {
    bool cached = false,
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'ListTerminals',
          params: <String, dynamic>{
            'target': target.toJson(),
            'cached': cached,
          },
        ),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        TerminalInfo.fromJson,
        label: 'TerminalInfo',
      );
    });
  }

  Future<Either<Failure, TerminalInfo>> createTerminal({
    required TerminalTarget target,
    required String name,
    String? command,
  }) async {
    return apiCall(() async {
      final response = await _client.write(
        RpcRequest(
          type: 'CreateTerminal',
          params: <String, dynamic>{
            'target': target.toJson(),
            'name': name,
            if (command != null && command.trim().isNotEmpty)
              'command': command.trim(),
          },
        ),
      );
      return TerminalInfo.fromJson(response as Map<String, dynamic>);
    });
  }

  Future<Either<Failure, void>> deleteTerminal({
    required TerminalTarget target,
    required String terminal,
  }) async {
    return apiCall(() async {
      await _client.write(
        RpcRequest(
          type: 'DeleteTerminal',
          params: <String, dynamic>{
            'target': target.toJson(),
            'terminal': terminal,
          },
        ),
      );
    });
  }

  Future<Either<Failure, void>> deleteAllTerminals(
    TerminalTarget target,
  ) async {
    return apiCall(() async {
      await _client.write(
        RpcRequest(
          type: 'DeleteAllTerminals',
          params: <String, dynamic>{'target': target.toJson()},
        ),
      );
    });
  }
}

@riverpod
TerminalRepository? terminalRepository(Ref ref) {
  final client = ref.watch(apiClientProvider);
  if (client == null) return null;
  return TerminalRepository(client);
}
