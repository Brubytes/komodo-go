import 'dart:async';

import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/api_exception.dart';

/// How a Komodo `Update` returned by an RPC ended from the client's view.
enum UpdateOutcome {
  /// The update finished successfully (or the response carried no update).
  completed,

  /// The update is still running after the wait timed out. The operation was
  /// accepted by Komodo but its final result is not known yet.
  started,
}

/// Default time to wait for an update before reporting it as [UpdateOutcome.started].
const Duration defaultUpdateWaitTimeout = Duration(seconds: 30);

/// Default delay between `GetUpdate` polls.
const Duration defaultUpdatePollInterval = Duration(milliseconds: 500);

/// Reads the update id (`id`, `_id` or `_id.$oid`) from an RPC response.
String? readUpdateId(Object? response) {
  if (response is! Map) return null;
  final raw = response['id'] ?? response['_id'];
  final value = raw is Map ? raw[r'$oid'] : raw;
  return value is String && value.isNotEmpty ? value : null;
}

/// Whether an update map has reached a terminal status.
bool isUpdateFinished(Map<dynamic, dynamic> update) {
  final status = update['status']?.toString().toLowerCase();
  return status == 'complete' || status == 'failed' || status == 'canceled';
}

/// Polls `GetUpdate` until the update with [updateId] reaches a terminal
/// status. Returns the final update, or `null` when its result is unknown:
/// [timeout] elapsed first, or the server refuses to return the update.
///
/// A failed poll says nothing about the operation itself, so transient errors
/// are retried on the next poll instead of being reported as its result.
Future<Map<String, dynamic>?> waitForUpdateCompletion(
  KomodoApiClient client,
  String updateId, {
  Duration timeout = defaultUpdateWaitTimeout,
  Duration pollInterval = defaultUpdatePollInterval,
}) async {
  final stopwatch = Stopwatch()..start();
  while (true) {
    try {
      final response = await client.read(
        RpcRequest(type: 'GetUpdate', params: {'id': updateId}),
      );
      if (response is Map && isUpdateFinished(response)) {
        return Map<String, dynamic>.from(response);
      }
    } on ApiException catch (e) {
      if (e.isUnauthorized || e.isForbidden || e.isNotFound) return null;
    }
    if (stopwatch.elapsed + pollInterval > timeout) return null;
    await Future<void>.delayed(pollInterval);
  }
}

/// Resolves the outcome of an RPC that returns a Komodo `Update`.
///
/// Waits for an in-progress update to finish (up to [timeout]). Throws an
/// [ApiException] when the finished update reports `success: false`, so callers
/// wrapped in `apiCall` surface it as a `Left`. Responses that are not an
/// update (or carry no status) count as [UpdateOutcome.completed].
Future<UpdateOutcome> resolveUpdateOutcome(
  KomodoApiClient client,
  Object? response, {
  Duration timeout = defaultUpdateWaitTimeout,
  Duration pollInterval = defaultUpdatePollInterval,
}) async {
  if (response is! Map) return UpdateOutcome.completed;

  var update = response;
  final hasStatus = update['status'] != null;
  if (hasStatus && !isUpdateFinished(update)) {
    final id = readUpdateId(update);
    if (id == null) return UpdateOutcome.started;
    final finished = await waitForUpdateCompletion(
      client,
      id,
      timeout: timeout,
      pollInterval: pollInterval,
    );
    if (finished == null) return UpdateOutcome.started;
    update = finished;
  }

  final status = update['status']?.toString().toLowerCase();
  if (update['success'] == false || status == 'failed') {
    throw ApiException(message: _failureMessage(update));
  }
  if (status == 'canceled') {
    throw const ApiException(message: 'The operation was canceled.');
  }
  return UpdateOutcome.completed;
}

String _failureMessage(Map<dynamic, dynamic> update) {
  final logs = update['logs'];
  if (logs is List) {
    for (final log in logs.reversed) {
      if (log is! Map || log['success'] != false) continue;
      final stderr = log['stderr']?.toString().trim() ?? '';
      final stdout = log['stdout']?.toString().trim() ?? '';
      final detail = stderr.isNotEmpty ? stderr : stdout;
      if (detail.isEmpty) continue;
      return detail.length > 300 ? '${detail.substring(0, 300)}…' : detail;
    }
  }
  final operation = update['operation']?.toString() ?? '';
  return operation.isEmpty
      ? 'The operation failed.'
      : '$operation failed on the server.';
}
