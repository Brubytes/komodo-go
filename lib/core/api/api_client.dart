import 'package:dio/dio.dart';

import 'package:komodo_go/core/api/api_exception.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';

/// RPC request structure for Komodo API.
class RpcRequest<T> {
  const RpcRequest({required this.type, required this.params});

  final String type;
  final T params;

  Map<String, dynamic> toJson() => {'type': type, 'params': params};
}

/// Client for interacting with the Komodo API.
///
/// Komodo uses an RPC-like API where all requests are POST requests
/// to module endpoints (/auth, /read, /write, /execute) with a JSON body
/// containing the operation type and parameters.
///
/// Note: The API can return either a Map or a List depending on the endpoint.
/// - Single object endpoints return `Map<String, dynamic>`
/// - List endpoints return `List<dynamic>` directly
class KomodoApiClient {
  KomodoApiClient(
    this._dio, {
    this.capabilities = KomodoApiCapabilities.v23,
  });

  final Dio _dio;
  final KomodoApiCapabilities capabilities;

  /// Sends a request to the auth module.
  Future<dynamic> auth(RpcRequest<dynamic> request) => _post('/auth', request);

  /// Sends a request to the read module.
  Future<dynamic> read(RpcRequest<dynamic> request) =>
      _post('/read', request, isRetryable: true);

  /// Sends a request to the write module.
  Future<dynamic> write(RpcRequest<dynamic> request) =>
      _post('/write', request);

  /// Sends a request to the execute module.
  Future<dynamic> execute(RpcRequest<dynamic> request) async {
    final result = await _post('/execute', request);
    // Execute RPCs can return HTTP 200 with a failed, completed Update.
    // In-progress updates also have success=false until they finish.
    if (result is Map &&
        result['status'] == 'Complete' &&
        result['success'] == false) {
      throw const ApiException(
        message:
            'Operation failed. Open its update details for execution logs.',
      );
    }
    return result;
  }

  Future<dynamic> _post(
    String path,
    RpcRequest<dynamic> request, {
    bool isRetryable = false,
  }) async {
    try {
      final response = await _dio.post<dynamic>(path, data: request.toJson());
      return response.data;
    } on DioException catch (e) {
      throw ApiException.fromDioException(e, isRetryable: isRetryable);
    }
  }
}
