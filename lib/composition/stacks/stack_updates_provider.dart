import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/core/network/app_lifecycle_provider.dart';
import 'package:komodo_go/core/network/network_status.dart';
import 'package:komodo_go/features/notifications/data/models/resource_target.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/notifications/data/repositories/notifications_repository.dart';
import 'package:komodo_go/features/notifications/presentation/providers/updates_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_activity_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'stack_updates_provider.g.dart';

@riverpod
class StackUpdates extends _$StackUpdates {
  @override
  Future<UpdatesState> build(String stackId) async {
    ref.refreshOnActivity(ActivityScope.stacks);
    final repository = ref.watch(notificationsRepositoryProvider);
    if (repository == null || stackId.trim().isEmpty) {
      return const UpdatesState(items: <UpdateListItem>[], nextPage: null);
    }

    final result = await repository.listUpdates(
      page: 0,
      query: _stackUpdatesQuery(stackId),
    );
    final page = unwrapOrThrow(result);
    // One repeating timer; ticks only fetch while an update is unfinished.
    final timer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_pollTick()),
    );
    ref.onDispose(timer.cancel);
    return UpdatesState(items: page.updates, nextPage: page.nextPage);
  }

  final _pollGate = PollGate();
  var _polling = false;

  /// Follows queued and running updates until they finish. Only the first page
  /// is fetched; older pages stay as loaded.
  Future<void> _pollTick() async {
    final current = state.value;
    if (_polling || current == null || state.isLoading) return;
    if (current.isLoadingMore || !current.items.any(_isActive)) return;
    if (ref.read(appLifecycleProvider) != AppLifecycleState.resumed) return;
    if (!_pollGate.shouldRun(ref.read(networkStatusProvider))) return;
    final repository = ref.read(notificationsRepositoryProvider);
    if (repository == null) return;

    _polling = true;
    try {
      final result = await repository.listUpdates(
        page: 0,
        query: _stackUpdatesQuery(stackId),
      );
      if (!ref.mounted) return;
      final latest = state.value;
      // A reload or a further page won the race; the next tick catches up.
      if (latest == null || !identical(latest, current)) return;
      result.fold((_) {}, (page) {
        state = AsyncData(
          latest.copyWith(
            items: appendDedupedById(page.updates, latest.items, (i) => i.id),
          ),
        );
      });
    } finally {
      _polling = false;
    }
  }

  static bool _isActive(UpdateListItem item) =>
      item.status == UpdateStatus.queued || item.status == UpdateStatus.running;

  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Exception {
      // Ignore refresh errors.
    }
  }

  Future<void> fetchNextPage() async {
    final current = state.value;
    if (current == null) return;
    final nextPage = current.nextPage;
    if (nextPage == null) return;
    if (current.isLoadingMore) return;

    final repository = ref.read(notificationsRepositoryProvider);
    if (repository == null) return;

    state = AsyncValue.data(current.copyWith(isLoadingMore: true));

    final result = await repository.listUpdates(
      page: nextPage,
      query: _stackUpdatesQuery(stackId),
    );

    if (!ref.mounted) return;

    state = result.fold(
      (_) => AsyncValue.data(current.copyWith(isLoadingMore: false)),
      (page) => AsyncValue.data(
        UpdatesState(
          items: appendDedupedById(
            current.items,
            page.updates,
            (i) => i.id,
          ),
          nextPage: page.nextPage,
          loadedPages: current.loadedPages + 1,
        ),
      ),
    );
  }
}

Map<String, dynamic> _stackUpdatesQuery(String stackId) {
  return <String, dynamic>{
    'target.type': ResourceTargetType.stack.apiType,
    'target.id': stackId,
  };
}

/// A queued deploy can coexist with a running one. Prefer the running
/// execution and leave ambiguous cases to the stack's filtered history.
String? activeStackDeployId(String stackId, List<UpdateListItem> items) {
  final deploys = items.where(
    (item) =>
        item.target?.type == ResourceTargetType.stack &&
        item.target?.id == stackId &&
        (item.operation == 'DeployStack' ||
            item.operation == 'DeployStackIfChanged'),
  );
  for (final status in [UpdateStatus.running, UpdateStatus.queued]) {
    final matches = deploys.where((item) => item.status == status);
    if (matches.isEmpty) continue;
    final id = matches.singleOrNull?.id.trim();
    return id == null || id.isEmpty ? null : id;
  }
  return null;
}
