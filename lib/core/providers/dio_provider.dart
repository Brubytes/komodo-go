import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/interceptors/auth_interceptor.dart';
import 'package:komodo_go/core/api/interceptors/logging_interceptor.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/api/transport_base_url.dart';
import 'package:komodo_go/core/network/network_status.dart';
import 'package:komodo_go/core/storage/secure_storage_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'dio_provider.g.dart';

class ActiveConnectionData {
  const ActiveConnectionData({
    required this.connectionId,
    required this.name,
    required this.credentials,
    required this.coreVersion,
  });

  final String connectionId;
  final String name;
  final ApiCredentials credentials;
  final KomodoCoreVersion coreVersion;
}

@riverpod
KomodoCoreVersion? komodoCoreVersion(Ref ref) {
  return ref.watch(activeConnectionProvider)?.coreVersion;
}

@riverpod
KomodoApiCapabilities komodoApiCapabilities(Ref ref) {
  final version = ref.watch(komodoCoreVersionProvider);
  return version == null
      ? KomodoApiCapabilities.v23
      : KomodoApiCapabilities.fromVersion(version);
}

/// In-memory active connection (base URL + credentials) used to configure Dio.
@Riverpod(keepAlive: true)
class ActiveConnection extends _$ActiveConnection {
  @override
  ActiveConnectionData? build() => null;

  ActiveConnectionData? get active => state;

  set active(ActiveConnectionData? data) {
    state = data;
  }

  void clear() {
    state = null;
  }
}

/// Provides the Dio HTTP client configured for Komodo API.
/// Returns null if no active connection is configured (user not authenticated).
@Riverpod(keepAlive: true)
Dio? dio(Ref ref) {
  // Only the credentials matter here: a renamed connection keeps its client,
  // and with it everything loaded through it.
  final credentials = ref.watch(
    activeConnectionProvider.select((active) => active?.credentials),
  );

  if (credentials == null || credentials.baseUrl.isEmpty) {
    return null;
  }

  final dio = Dio(
    BaseOptions(
      baseUrl: normalizeTransportBaseUrl(credentials.baseUrl),
      contentType: 'application/json',
      // dart:io negotiates gzip by default (autoUncompress); stated
      // explicitly so compression never silently regresses.
      headers: const {'Accept-Encoding': 'gzip'},
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      // Never follow redirects: dart:io re-sends all headers (including
      // X-Api-Key/X-Api-Secret) to the redirect target, which could leak
      // credentials cross-origin. A 3xx surfaces as a badResponse and is
      // translated into proxy-redirect guidance by ApiException.
      followRedirects: false,
      maxRedirects: 0,
    ),
  );

  dio.interceptors.addAll([
    AuthInterceptor(
      apiKey: credentials.apiKey,
      apiSecret: credentials.apiSecret,
      additionalHeaders: credentials.additionalHeaders(),
    ),
    InterceptorsWrapper(
      onResponse: (response, handler) {
        if (ref.mounted && ref.read(networkStatusProvider.exists)) {
          ref.read(networkStatusProvider.notifier).markReachable();
        }
        handler.next(response);
      },
    ),
    if (kDebugMode) LoggingInterceptor(),
  ]);

  // Close the previous instance's keep-alive sockets when the active
  // connection changes and this provider is rebuilt.
  ref.onDispose(dio.close);

  return dio;
}

/// Provides the Komodo API client.
/// Returns null if Dio is not configured (user not authenticated).
@Riverpod(keepAlive: true)
KomodoApiClient? apiClient(Ref ref) {
  final dio = ref.watch(dioProvider);
  final capabilities = ref.watch(komodoApiCapabilitiesProvider);
  if (dio == null) {
    return null;
  }
  return KomodoApiClient(dio, capabilities: capabilities);
}

/// Creates a Dio instance for validating credentials before saving.
/// This instance doesn't use stored credentials.
///
/// The user waits for this one, so an unreachable server fails sooner.
Dio createValidationDio(String baseUrl, ApiCredentials credentials) {
  return Dio(
    BaseOptions(
      baseUrl: normalizeTransportBaseUrl(baseUrl),
      contentType: 'application/json',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
      followRedirects: false,
      maxRedirects: 0,
      headers: {
        'X-Api-Key': credentials.apiKey,
        'X-Api-Secret': credentials.apiSecret,
        ...credentials.additionalHeaders(),
      },
    ),
  )..interceptors.addAll([if (kDebugMode) LoggingInterceptor()]);
}
