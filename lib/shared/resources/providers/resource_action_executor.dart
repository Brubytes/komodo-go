import 'dart:async';

import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/review/app_review_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_activity_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

/// Shared `_executeAction`/`_executeRequest` logic for resource action states.
///
/// Hosts provide repository access, list invalidation, and mount state.
mixin ResourceActionExecutor<RepoT> {
  AsyncValue<void> get state;

  set state(AsyncValue<void> value);

  RepoT? readRepository();

  void invalidateList();

  void markResourceActivity() {}

  /// Called after an action or request settles (while still mounted).
  void onActionOutcome({required bool succeeded, required bool positive}) {}

  bool get isMounted;

  Future<bool> executeAction(
    Future<Either<Failure, void>> Function(RepoT repo) action, {
    bool positive = false,
  }) async {
    final repository = readRepository();
    if (repository == null) {
      state = AsyncValue.error('Not authenticated', StackTrace.current);
      return false;
    }

    state = const AsyncValue.loading();

    final result = await action(repository);

    if (!isMounted) return false;

    return result.fold(
      (failure) {
        state = AsyncValue.error(failure.displayMessage, StackTrace.current);
        onActionOutcome(succeeded: false, positive: positive);
        return false;
      },
      (_) {
        state = const AsyncValue.data(null);
        invalidateList();
        markResourceActivity();
        onActionOutcome(succeeded: true, positive: positive);
        return true;
      },
    );
  }

  Future<T?> executeRequest<T>(
    Future<Either<Failure, T>> Function(RepoT repo) request, {
    bool positive = false,
  }) async {
    final repository = readRepository();
    if (repository == null) {
      state = AsyncValue.error('Not authenticated', StackTrace.current);
      return null;
    }

    state = const AsyncValue.loading();

    final result = await request(repository);

    if (!isMounted) return null;

    return result.fold(
      (failure) {
        state = AsyncValue.error(failure.displayMessage, StackTrace.current);
        onActionOutcome(succeeded: false, positive: positive);
        return null;
      },
      (value) {
        state = const AsyncValue.data(null);
        invalidateList();
        markResourceActivity();
        onActionOutcome(succeeded: true, positive: positive);
        return value;
      },
    );
  }
}

extension ResourceActionRef on Ref {
  void markResourceActivity([Set<ActivityScope>? scopes]) {
    read(resourceActivityProvider.notifier).markChanged(scopes: scopes);
  }

  void recordReviewOutcome({required bool succeeded, required bool positive}) {
    final review = read(appReviewServiceProvider);
    if (!succeeded) {
      review.recordSessionError();
    } else if (positive) {
      unawaited(review.recordPositiveAction());
    }
  }
}
