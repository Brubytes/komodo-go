import 'package:dio/dio.dart';

/// Exception thrown when an API request fails.
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.trace,
    this.isTransient = false,
  });

  /// Creates an [ApiException] from a [DioException].
  ///
  /// [isRetryable] marks requests that are safe to send twice (reads). Only
  /// those can become [isTransient].
  factory ApiException.fromDioException(
    DioException error, {
    bool isRetryable = false,
  }) {
    final response = error.response;
    final proxyRedirectMessage = _proxyRedirectMessage(response);
    if (proxyRedirectMessage != null) {
      return ApiException(
        message: proxyRedirectMessage,
        statusCode: response?.statusCode,
      );
    }

    final responseData = response?.data;
    final serverMessage = _extractServerMessage(responseData);
    final serverTrace = _extractServerTrace(responseData);

    if (serverMessage != null) {
      return ApiException(
        message: serverMessage,
        statusCode: response?.statusCode,
        trace: serverTrace,
      );
    }

    // Handle different DioException types
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => const ApiException(
        message: 'Connection timed out',
      ),
      DioExceptionType.connectionError => ApiException(
        message: 'Could not connect to server',
        isTransient: isRetryable,
      ),
      DioExceptionType.badCertificate => const ApiException(
        message: _untrustedCertificateMessage,
      ),
      DioExceptionType.badResponse => ApiException(
        message: _fallbackBadResponseMessage(error),
        statusCode: response?.statusCode,
      ),
      DioExceptionType.cancel => const ApiException(
        message: 'Request cancelled',
      ),
      _ => ApiException(
        message:
            _tlsMessage(error.error) ??
            error.message ??
            'Unknown network error',
      ),
    };
  }

  final String message;
  final int? statusCode;
  final String? trace;

  /// A read that never reached the server and may be repeated. Timeouts are
  /// not included: repeating them doubles an already long wait.
  final bool isTransient;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isServerError => statusCode != null && statusCode! >= 500;

  @override
  String toString() => 'ApiException: $message (status: $statusCode)';

  static const _untrustedCertificateMessage =
      "This device does not trust the server's certificate. Install "
      'your CA certificate on this device, use a certificate from a trusted '
      'authority, or an http:// address on a private network.';

  /// Explains a failed TLS handshake. Matched by text because `dart:io` types
  /// are not available on every platform.
  static String? _tlsMessage(Object? error) {
    final text = error?.toString() ?? '';
    if (text.contains('CERTIFICATE_VERIFY_FAILED')) {
      return _untrustedCertificateMessage;
    }
    if (text.contains('HandshakeException') || text.contains('TlsException')) {
      return 'Could not establish a secure connection. If the server does not '
          'use HTTPS, start its address with http://.';
    }
    return null;
  }

  static String? _proxyRedirectMessage(Response<dynamic>? response) {
    final statusCode = response?.statusCode;
    if (statusCode == null || statusCode < 300 || statusCode >= 400) {
      return null;
    }

    final location = response?.headers.value('location')?.trim();
    final locationInfo = location != null && location.isNotEmpty
        ? ' Redirect target: $location.'
        : '';

    if (location != null &&
        location.isNotEmpty &&
        _looksLikeAuthRedirect(location)) {
      return 'Request was redirected to an authentication page (HTTP $statusCode).$locationInfo '
          'Your reverse proxy is likely enforcing browser login for API requests. '
          'Allow machine access for API paths like /read, /write, and /execute.';
    }

    return 'Request was redirected by a reverse proxy (HTTP $statusCode).$locationInfo '
        'Ensure API paths support non-interactive machine access.';
  }

  static bool _looksLikeAuthRedirect(String location) {
    final lower = location.toLowerCase();
    return lower.contains('/auth') ||
        lower.contains('login') ||
        lower.contains('signin') ||
        lower.contains('oauth') ||
        lower.contains('sso');
  }

  static String _fallbackBadResponseMessage(DioException error) {
    final response = error.response;
    final statusCode = response?.statusCode;
    final statusMessage = response?.statusMessage?.trim();

    if (statusCode != null) {
      final base = statusMessage != null && statusMessage.isNotEmpty
          ? 'HTTP $statusCode $statusMessage'
          : 'HTTP $statusCode';
      final location = response?.headers.value('location')?.trim();
      if (location != null && location.isNotEmpty) {
        return '$base (Location: $location)';
      }
      return base;
    }

    if (statusMessage != null && statusMessage.isNotEmpty) {
      return statusMessage;
    }

    final dioMessage = error.message?.trim();
    if (dioMessage != null && dioMessage.isNotEmpty) return dioMessage;

    return 'Request failed';
  }

  static const _maxMessageLength = 500;

  static String? _extractServerMessage(Object? responseData) {
    if (responseData == null) {
      return null;
    }

    if (responseData is String) {
      final value = responseData.trim();
      // Proxies answer with HTML pages; the HTTP status says more than those.
      if (value.isEmpty || value.startsWith('<')) return null;
      return value.length > _maxMessageLength
          ? '${value.substring(0, _maxMessageLength)}…'
          : value;
    }

    if (responseData is Map) {
      final messageKeys = ['error', 'message', 'detail'];
      for (final key in messageKeys) {
        final value = responseData[key];
        if (value is String && value.trim().isNotEmpty) {
          return value.trim();
        }
      }
    }

    return null;
  }

  static String? _extractServerTrace(Object? responseData) {
    if (responseData is! Map) {
      return null;
    }

    final trace = responseData['trace'];
    if (trace is List) {
      final lines = trace
          .whereType<String>()
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList();
      if (lines.isNotEmpty) {
        return lines.join('\n');
      }
    }

    return null;
  }
}
