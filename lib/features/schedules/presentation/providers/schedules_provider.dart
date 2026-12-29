import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/core/network/refresh_in_place.dart';
import 'package:komodo_go/features/schedules/data/models/schedule.dart';
import 'package:komodo_go/features/schedules/data/repositories/schedule_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'schedules_provider.g.dart';

@riverpod
class Schedules extends _$Schedules with QuietRefresh<List<ScheduleItem>> {
  @override
  Future<List<ScheduleItem>> build() async {
    final repository = ref.watch(scheduleRepositoryProvider);
    if (repository == null) return const [];
    return unwrapOrThrow(await repository.listSchedules());
  }

  @override
  Future<List<ScheduleItem>>? fetch() =>
      ref.read(scheduleRepositoryProvider)?.listSchedules().then(unwrapOrThrow);

  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Exception {
      // Errors surface through state.
    }
  }
}
