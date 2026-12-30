import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_call.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/parse_list_lenient.dart';
import 'package:komodo_go/core/api/resource_list_read.dart';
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
      // Core 2.3+ paginates ListSchedules (default limit 30), so read every
      // page; Core 2.2 returns the whole list in one request.
      final items = await readFullList(
        _client,
        type: 'ListSchedules',
        params: <String, dynamic>{if (tags.isNotEmpty) 'tags': tags},
      );
      return parseListLenient(
        items,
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
