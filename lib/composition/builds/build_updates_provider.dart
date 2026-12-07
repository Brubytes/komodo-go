import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/features/notifications/data/models/update_detail.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/notifications/data/repositories/notifications_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'build_updates_provider.g.dart';

/// Fetches recent build runs (`RunBuild` updates) for a specific Build.
@riverpod
Future<List<UpdateListItem>> buildUpdates(Ref ref, String buildId) async {
  final repository = ref.watch(notificationsRepositoryProvider);
  if (repository == null || buildId.trim().isEmpty) {
    return const <UpdateListItem>[];
  }
  final result = await repository.listUpdates(
    page: 0,
    query: <String, dynamic>{
      'target.type': 'Build',
      'target.id': buildId.trim(),
      'operation': 'RunBuild',
    },
  );
  return unwrapOrThrow(result).updates;
}

/// Fetches full execution logs (`UpdateDetail`) for a specific build update id.
@riverpod
Future<UpdateDetail?> buildUpdateDetail(Ref ref, String updateId) async {
  final repository = ref.watch(notificationsRepositoryProvider);
  if (repository == null || updateId.trim().isEmpty) {
    return null;
  }
  final result = await repository.getUpdate(updateId.trim());
  return unwrapOrThrow(result);
}
