import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/core/network/refresh_in_place.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';
import 'package:komodo_go/features/syncs/data/repositories/sync_repository.dart';
import 'package:komodo_go/shared/resources/providers/resource_action_executor.dart';
import 'package:komodo_go/shared/resources/providers/resource_activity_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'syncs_provider.g.dart';

/// Provides the list of all syncs.
@riverpod
class Syncs extends _$Syncs {
  @override
  Future<List<ResourceSyncListItem>> build() async {
    ref.refreshOnActivity(ActivityScope.syncs);
    final repository = ref.watch(syncRepositoryProvider);
    if (repository == null) {
      return [];
    }

    final result = await repository.listSyncs();

    return unwrapOrThrow(result);
  }

  /// Poll tick: updates the list only when something changed, without a
  /// loading state.
  Future<void> pollRefresh() async {
    final repository = ref.read(syncRepositoryProvider);
    if (repository == null || state.isLoading) return;
    await refreshInPlace<List<ResourceSyncListItem>>(
      current: state.value,
      fetch: () async => unwrapOrThrow(await repository.listSyncs()),
      apply: (value) => state = AsyncData(value),
      equals: listEq,
      isMounted: () => ref.mounted,
    );
  }

  /// Refreshes the syncs list.
  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Exception {
      // Ignore refresh errors.
    }
  }
}

/// Provides details for a specific sync.
@riverpod
Future<KomodoResourceSync?> syncDetail(Ref ref, String syncIdOrName) async {
  ref.refreshOnActivity(ActivityScope.syncs);
  final repository = ref.watch(syncRepositoryProvider);
  if (repository == null) {
    return null;
  }

  final result = await repository.getSync(syncIdOrName);

  return unwrapOrThrow(result);
}

/// Action state for sync operations.
@riverpod
class SyncActions extends _$SyncActions
    with ResourceActionExecutor<SyncRepository> {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  @override
  SyncRepository? readRepository() => ref.read(syncRepositoryProvider);

  @override
  void invalidateList() => ref.invalidate(syncsProvider);

  @override
  void markResourceActivity() =>
      ref.markResourceActivity({ActivityScope.syncs});

  @override
  void onActionOutcome({required bool succeeded, required bool positive}) =>
      ref.recordReviewOutcome(succeeded: succeeded, positive: positive);

  @override
  bool get isMounted => ref.mounted;

  Future<bool> run(String syncIdOrName) =>
      executeAction((repo) => repo.runSync(syncIdOrName), positive: true);

  Future<bool> runSelected(
    String syncIdOrName,
    List<ResourceSyncDiff> diffs,
  ) => executeAction(
    (repo) => repo.runSelected(syncIdOrName, diffs),
    positive: true,
  );

  Future<KomodoResourceSync?> refreshPending(String syncIdOrName) =>
      executeRequest((repo) => repo.refreshPending(syncIdOrName));

  Future<bool> commit(String syncIdOrName) =>
      executeAction((repo) => repo.commitSync(syncIdOrName), positive: true);

  Future<bool> writeFileContents({
    required String syncIdOrName,
    required String resourcePath,
    required String filePath,
    required String contents,
  }) => executeAction(
    (repo) => repo.writeFileContents(
      syncIdOrName: syncIdOrName,
      resourcePath: resourcePath,
      filePath: filePath,
      contents: contents,
    ),
    positive: true,
  );

  Future<String?> exportResourcesToToml(
    List<SyncResourceTarget> targets,
  ) => executeRequest((repo) => repo.exportResourcesToToml(targets));

  Future<KomodoResourceSync?> updateSyncConfig({
    required String syncId,
    required Map<String, dynamic> partialConfig,
  }) => executeRequest(
    (repo) =>
        repo.updateSyncConfig(syncId: syncId, partialConfig: partialConfig),
    positive: true,
  );
}
