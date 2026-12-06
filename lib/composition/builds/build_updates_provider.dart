import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/features/notifications/data/models/update_detail.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/notifications/data/repositories/notifications_repository.dart';

/// Fetches recent updates (build runs) targeting a specific Build.
// ignore: specify_nonobvious_property_types
final buildUpdatesProvider = FutureProvider.autoDispose
    .family<List<UpdateListItem>, String>((ref, buildId) async {
      final repository = ref.watch(notificationsRepositoryProvider);
      if (repository == null || buildId.trim().isEmpty) {
        return const <UpdateListItem>[];
      }
      final result = await repository.listUpdates(
        page: 0,
        query: <String, dynamic>{
          'target.type': 'Build',
          'target.id': buildId.trim(),
        },
      );
      return unwrapOrThrow(result).updates;
    });

/// Fetches full execution logs (`UpdateDetail`) for a specific build update id.
// ignore: specify_nonobvious_property_types
final buildUpdateDetailProvider = FutureProvider.autoDispose
    .family<UpdateDetail?, String>((ref, updateId) async {
      final repository = ref.watch(notificationsRepositoryProvider);
      if (repository == null || updateId.trim().isEmpty) {
        return null;
      }
      final result = await repository.getUpdate(updateId.trim());
      return unwrapOrThrow(result);
    });
