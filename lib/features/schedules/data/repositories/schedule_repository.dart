import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_call.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/parse_list_lenient.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/features/schedules/data/models/schedule.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'schedule_repository.g.dart';

class ScheduleRepository {
  ScheduleRepository(this._client);

  final KomodoApiClient _client;

  Future<Either<Failure, List<ScheduleItem>>> listSchedules({
    List<String> tags = const [],
  }) async {
    return apiCall(() async {
      final response = await _client.read(
        RpcRequest(
          type: 'ListSchedules',
          params: <String, dynamic>{if (tags.isNotEmpty) 'tags': tags},
        ),
      );
      return parseListLenient(
        response as List<dynamic>? ?? const [],
        ScheduleItem.fromJson,
        label: 'ScheduleItem',
      );
    });
  }
}

@riverpod
ScheduleRepository? scheduleRepository(Ref ref) {
  final client = ref.watch(apiClientProvider);
  if (client == null) return null;
  return ScheduleRepository(client);
}
