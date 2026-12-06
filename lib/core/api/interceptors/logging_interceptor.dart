import 'dart:developer' as developer;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Interceptor that logs HTTP requests and responses for debugging.
///
/// Sensitive headers (X-Api-Key, X-Api-Secret, Authorization, etc.) and
/// body fields containing secrets are automatically redacted.
class LoggingInterceptor extends Interceptor {
  LoggingInterceptor({this.enabled = kDebugMode});

  final bool enabled;

  /// Header names that should be redacted from logs.
  static const _sensitiveHeaders = <String>{
    'x-api-key',
    'x-api-secret',
    'authorization',
    'cookie',
    'set-cookie',
    'x-auth-token',
  };

  /// RPC request types whose `params.data` field carries secret material.
  ///
  /// Redacted by request type rather than redacting every `data` key, because
  /// `data` is a common, non-sensitive field name in Komodo payloads.
  static const _secretDataRequestTypes = <String>{'CreateSwarmSecret'};

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (enabled) {
      developer.log('→ ${options.method} ${options.uri}', name: 'HTTP');
      if (options.data != null) {
        developer.log('  Body: ${_sanitize(options.data)}', name: 'HTTP');
      }
      // Log redacted headers for debugging connectivity issues.
      final safeHeaders = _redactHeaders(options.headers);
      if (safeHeaders.isNotEmpty) {
        developer.log('  Headers: $safeHeaders', name: 'HTTP');
      }
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (enabled) {
      developer.log(
        '← ${response.statusCode} ${response.requestOptions.uri}',
        name: 'HTTP',
      );
      if (response.data != null) {
        developer.log('  Response: ${_sanitize(response.data)}', name: 'HTTP');
      }
      final statusCode = response.statusCode;
      if (statusCode != null && statusCode >= 300 && statusCode < 400) {
        final location = response.headers.value('location')?.trim();
        if (location != null && location.isNotEmpty) {
          developer.log('  Redirect location: $location', name: 'HTTP');
        }
      }
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (enabled) {
      developer.log(
        '✖ ${err.response?.statusCode ?? 'ERR'} ${err.requestOptions.uri}',
        name: 'HTTP',
        error: err.message,
      );

      final responseHeaders = err.response?.headers.map;
      if (responseHeaders != null && responseHeaders.isNotEmpty) {
        final safeHeaders = _redactHeaders(_flattenHeaders(responseHeaders));
        developer.log('  Response headers: $safeHeaders', name: 'HTTP');
      }

      final data = err.response?.data;
      if (data != null) {
        developer.log('  Error response: ${_sanitize(data)}', name: 'HTTP');
      }
    }
    handler.next(err);
  }

  /// Redacts sensitive header values while preserving header names.
  Map<String, String> _redactHeaders(Map<String, dynamic> headers) {
    final result = <String, String>{};
    for (final entry in headers.entries) {
      final key = entry.key;
      final lowerKey = key.toLowerCase();
      if (_sensitiveHeaders.contains(lowerKey) || _looksSensitiveKey(key)) {
        result[key] = '***';
      } else {
        result[key] = entry.value?.toString() ?? '';
      }
    }
    return result;
  }

  /// Returns a copy of [value] with secret fields replaced by `***`.
  @visibleForTesting
  Object? sanitizeForLog(Object? value) => _sanitize(value);

  Object? _sanitize(Object? value) {
    if (value is Map) {
      final type = value['type'];
      final params = value['params'];
      if (type is String &&
          _secretDataRequestTypes.contains(type) &&
          params is Map &&
          params.containsKey('data')) {
        return {
          for (final entry in value.entries)
            entry.key: entry.key == 'params'
                ? {
                    for (final param in params.entries)
                      param.key: param.key == 'data'
                          ? '***'
                          : _sanitizeEntry(param.key, param.value),
                  }
                : _sanitizeEntry(entry.key, entry.value),
        };
      }
      return {
        for (final entry in value.entries)
          entry.key: _sanitizeEntry(entry.key, entry.value),
      };
    }
    if (value is List) {
      return value.map(_sanitize).toList();
    }
    return value;
  }

  Map<String, String> _flattenHeaders(Map<String, List<String>> headers) {
    return {
      for (final entry in headers.entries)
        entry.key: entry.value.where((value) => value.isNotEmpty).join(', '),
    };
  }

  Object? _sanitizeEntry(Object? key, Object? value) {
    if (key is String && _looksSensitiveKey(key)) {
      return '***';
    }
    return _sanitize(value);
  }

  bool _looksSensitiveKey(String key) {
    final lower = key.toLowerCase();
    return lower.contains('secret') ||
        lower.contains('token') ||
        lower.contains('password') ||
        lower.contains('authorization') ||
        lower.contains('cookie') ||
        lower.contains('api_key') ||
        lower.contains('api-key') ||
        lower.contains('api-secret') ||
        lower.contains('api_secret') ||
        lower.contains('credential') ||
        lower.contains('private') ||
        lower == 'key' ||
        lower == 'value';
  }
}
