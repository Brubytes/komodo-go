import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_call.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/parse_list_lenient.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/features/notifications/data/models/alert.dart';
import 'package:komodo_go/features/notifications/data/models/update_detail.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'notifications_repository.g.dart';

class AlertsPage {
  const AlertsPage({required this.alerts, required this.nextPage});

  final List<Alert> alerts;
  final int? nextPage;
}

class UpdatesPage {
  const UpdatesPage({required this.updates, required this.nextPage});

  final List<UpdateListItem> updates;
  final int? nextPage;
}

class NotificationsRepository {
  NotificationsRepository(this._client);

  final KomodoApiClient _client;

  Future<Either<Failure, AlertsPage>> listAlerts({
    required int page,
    Map<String, dynamic>? query,
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'ListAlerts',
          params: <String, dynamic>{'query': query, 'page': page},
        ),
      );

      if (response is! Map) {
        return const AlertsPage(alerts: <Alert>[], nextPage: null);
      }

      final map = response.cast<String, dynamic>();
      final alertsJson = (map['alerts'] as List<dynamic>?) ?? <dynamic>[];
      final alerts = parseListLenient(
        alertsJson,
        Alert.fromJson,
        label: 'Alert',
      );
      final nextPage = _readNullableInt(map['next_page']);
      return AlertsPage(alerts: alerts, nextPage: nextPage);
    });
  }

  /// Fetches a single alert by id (`GetAlert`).
  Future<Either<Failure, Alert>> getAlert(String id) async {
    return apiCall(
      () async {
        final response = await _client.read(
          RpcRequest(type: 'GetAlert', params: <String, dynamic>{'id': id}),
        );
        return Alert.fromJson(
          (response as Map<dynamic, dynamic>).cast<String, dynamic>(),
        );
      },
      onApiException: (e) {
        if (e.isUnauthorized) return const Failure.auth();
        if (e.isNotFound) {
          return const Failure.server(message: 'Alert not found');
        }
        return Failure.server(message: e.message, statusCode: e.statusCode);
      },
    );
  }

  /// Closes / resolves an alert (`CloseAlert`, admin only).
  Future<Either<Failure, void>> closeAlert(String id) async {
    return apiCall(() async {
      await _client.write(
        RpcRequest(type: 'CloseAlert', params: <String, dynamic>{'id': id}),
      );
      return;
    });
  }

  /// Sends a custom alert to configured alerters (`SendAlert`).
  Future<Either<Failure, void>> sendAlert({
    required SeverityLevel level,
    required String message,
    String details = '',
    List<String> alerters = const <String>[],
  }) async {
    return apiCall(() async {
      await _client.execute(
        RpcRequest(
          type: 'SendAlert',
          params: <String, dynamic>{
            'level': level.apiValue,
            'message': message,
            'details': details,
            'alerters': alerters,
          },
        ),
      );
      return;
    });
  }

  /// Lists updates, latest first.
  ///
  /// With [hideNoOps], runs that found nothing to do (eg. a
  /// `DeployStackIfChanged` without changes, which Komodo 2.4+ records as a
  /// no-op Update) are left out, as in Komodo's own Updates page. Older Cores
  /// don't record no-ops, so the filter is only sent to 2.4+.
  Future<Either<Failure, UpdatesPage>> listUpdates({
    required int page,
    Map<String, dynamic>? query,
    bool hideNoOps = false,
  }) async {
    final effectiveQuery = hideNoOps && _client.capabilities.isAtLeastV24
        ? <String, dynamic>{
            ...?query,
            // `null` matches the Updates from before the field existed.
            'no_op': <String, dynamic>{
              r'$in': <Object?>[false, null],
            },
          }
        : query;
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'ListUpdates',
          params: <String, dynamic>{'query': effectiveQuery, 'page': page},
        ),
      );

      if (response is! Map) {
        return const UpdatesPage(
          updates: <UpdateListItem>[],
          nextPage: null,
        );
      }

      final map = response.cast<String, dynamic>();
      final updatesJson = (map['updates'] as List<dynamic>?) ?? <dynamic>[];
      final updates = parseListLenient(
        updatesJson,
        UpdateListItem.fromJson,
        label: 'UpdateListItem',
      );
      final nextPage = _readNullableInt(map['next_page']);
      return UpdatesPage(updates: updates, nextPage: nextPage);
    });
  }

  Future<Either<Failure, UpdateDetail>> getUpdate(String id) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'GetUpdate',
          params: <String, dynamic>{'id': id},
        ),
      );
      return UpdateDetail.fromJson(
        (response as Map<dynamic, dynamic>).cast<String, dynamic>(),
      );
    });
  }
}

int? _readNullableInt(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is double) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

@riverpod
NotificationsRepository? notificationsRepository(Ref ref) {
  final client = ref.watch(apiClientProvider);
  if (client == null) {
    return null;
  }
  return NotificationsRepository(client);
}
