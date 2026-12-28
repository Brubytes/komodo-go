import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/core/network/refresh_in_place.dart';
import 'package:komodo_go/features/actions/data/models/action.dart';
import 'package:komodo_go/features/actions/data/repositories/action_repository.dart';
import 'package:komodo_go/shared/resources/providers/resource_action_executor.dart';
import 'package:komodo_go/shared/resources/providers/resource_activity_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'actions_provider.g.dart';

/// Provides the list of all actions.
@riverpod
class Actions extends _$Actions {
  @override
  Future<List<ActionListItem>> build() async {
    ref.refreshOnActivity(ActivityScope.actions);
    final repository = ref.watch(actionRepositoryProvider);
    if (repository == null) {
      return [];
    }

    final result = await repository.listActions();

    return unwrapOrThrow(result);
  }

  /// Poll tick: updates the list only when something changed, without a
  /// loading state.
  Future<void> pollRefresh() async {
    final repository = ref.read(actionRepositoryProvider);
    if (repository == null || state.isLoading) return;
    await refreshInPlace<List<ActionListItem>>(
      current: state.value,
      fetch: () async => unwrapOrThrow(await repository.listActions()),
      apply: (value) => state = AsyncData(value),
      equals: listEq,
      isMounted: () => ref.mounted,
    );
  }

  /// Refreshes the actions list.
  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Exception {
      // Ignore refresh errors.
    }
  }
}

/// Provides details for a specific action.
@riverpod
Future<KomodoAction?> actionDetail(Ref ref, String actionIdOrName) async {
  ref.refreshOnActivity(ActivityScope.actions);
  final repository = ref.watch(actionRepositoryProvider);
  if (repository == null) {
    return null;
  }

  final result = await repository.getAction(actionIdOrName);

  return unwrapOrThrow(result);
}

/// Action state for action operations.
@riverpod
class ActionActions extends _$ActionActions
    with ResourceActionExecutor<ActionRepository> {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  @override
  ActionRepository? readRepository() => ref.read(actionRepositoryProvider);

  @override
  void invalidateList() => ref.invalidate(actionsProvider);

  @override
  void markResourceActivity() =>
      ref.markResourceActivity({ActivityScope.actions});

  @override
  void onActionOutcome({required bool succeeded, required bool positive}) =>
      ref.recordReviewOutcome(succeeded: succeeded, positive: positive);

  @override
  bool get isMounted => ref.mounted;

  Future<bool> run(String actionIdOrName, {Map<String, dynamic>? args}) async =>
      await runWithUpdate(actionIdOrName, args: args) != null;

  /// Runs the action and returns the started update id (empty when the API
  /// did not return one), or null on failure.
  Future<String?> runWithUpdate(
    String actionIdOrName, {
    Map<String, dynamic>? args,
  }) => executeRequest(
    (repo) => repo.runAction(actionIdOrName, args: args),
    positive: true,
  );

  Future<bool> cancel(String actionIdOrName, {String? updateId}) =>
      executeAction(
        (repo) => repo.cancelAction(actionIdOrName, updateId: updateId),
      );

  Future<KomodoAction?> updateActionConfig({
    required String actionId,
    required Map<String, dynamic> partialConfig,
  }) => executeRequest(
    (repo) => repo.updateActionConfig(
      actionId: actionId,
      partialConfig: partialConfig,
    ),
    positive: true,
  );
}
