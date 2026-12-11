import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/data/repositories/deployment_repository.dart';
import 'package:komodo_go/shared/resources/providers/resource_action_executor.dart';
import 'package:komodo_go/shared/resources/providers/resource_activity_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'deployments_provider.g.dart';

/// Provides the list of all deployments.
@riverpod
class Deployments extends _$Deployments {
  @override
  Future<List<Deployment>> build() async {
    ref.refreshOnActivity(ActivityScope.deployments);
    final repository = ref.watch(deploymentRepositoryProvider);

    // Not authenticated yet - return empty list and wait for auth
    if (repository == null) {
      return [];
    }

    final result = await repository.listDeployments();

    return unwrapOrThrow(result);
  }

  /// Refreshes the deployment list.
  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Exception {
      // Ignore refresh errors.
    }
  }
}

/// Provides details for a specific deployment.
@riverpod
Future<Deployment?> deploymentDetail(Ref ref, String deploymentId) async {
  ref.refreshOnActivity(ActivityScope.deployments);
  final repository = ref.watch(deploymentRepositoryProvider);
  if (repository == null) {
    return null;
  }

  final result = await repository.getDeployment(deploymentId);
  final deployment = unwrapOrThrow(result);
  if (deployment.info != null) {
    return deployment;
  }

  // `GetDeployment` only returns `config`; runtime info (state, image, build,
  // update availability) is only exposed by `ListDeployments`.
  try {
    final deployments = await ref.watch(deploymentsProvider.future);
    final listItem = deployments
        .where((d) => d.id == deployment.id || d.id == deploymentId)
        .firstOrNull;
    return deployment.copyWith(info: listItem?.info);
  } on Exception {
    return deployment;
  }
}

/// Action state for deployment operations.
@riverpod
class DeploymentActions extends _$DeploymentActions {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  Future<bool> start(String deploymentId) => _executeAction(
    (repo) => repo.startDeployment(deploymentId),
    positive: true,
  );

  Future<bool> stop(String deploymentId) =>
      _executeAction((repo) => repo.stopDeployment(deploymentId));

  Future<bool> restart(String deploymentId) => _executeAction(
    (repo) => repo.restartDeployment(deploymentId),
    positive: true,
  );

  Future<bool> destroy(String deploymentId) =>
      _executeAction((repo) => repo.destroyDeployment(deploymentId));

  Future<bool> cancelDeploy(String deploymentId) =>
      _executeAction((repo) => repo.cancelDeploy(deploymentId));

  Future<bool> deploy(String deploymentId) =>
      _executeAction((repo) => repo.deploy(deploymentId), positive: true);

  Future<bool> pullImages(String deploymentId) => _executeAction(
    (repo) => repo.pullDeployment(deploymentId),
    positive: true,
  );

  Future<bool?> checkForUpdate(String deploymentId) =>
      _executeRequest((repo) => repo.checkForUpdate(deploymentId));

  Future<bool> pause(String deploymentId) =>
      _executeAction((repo) => repo.pauseDeployment(deploymentId));

  Future<bool> unpause(String deploymentId) => _executeAction(
    (repo) => repo.unpauseDeployment(deploymentId),
    positive: true,
  );

  Future<Deployment?> updateDeploymentConfig({
    required String deploymentId,
    required Map<String, dynamic> partialConfig,
  }) => _executeRequest(
    (repo) => repo.updateDeploymentConfig(
      deploymentId: deploymentId,
      partialConfig: partialConfig,
    ),
    positive: true,
  );

  Future<bool> _executeAction(
    Future<Either<Failure, void>> Function(DeploymentRepository repo) action, {
    bool positive = false,
  }) async {
    final repository = ref.read(deploymentRepositoryProvider);
    if (repository == null) {
      state = AsyncValue.error('Not authenticated', StackTrace.current);
      return false;
    }

    state = const AsyncValue.loading();

    final result = await action(repository);

    if (!ref.mounted) return false;

    return result.fold(
      (failure) {
        state = AsyncValue.error(failure.displayMessage, StackTrace.current);
        ref.recordReviewOutcome(succeeded: false, positive: positive);
        return false;
      },
      (_) {
        state = const AsyncValue.data(null);
        ref.invalidate(deploymentsProvider);
        ref
            .read(resourceActivityProvider.notifier)
            .markChanged(
              scopes: {ActivityScope.deployments, ActivityScope.containers},
            );
        ref.recordReviewOutcome(succeeded: true, positive: positive);
        return true;
      },
    );
  }

  Future<T?> _executeRequest<T>(
    Future<Either<Failure, T>> Function(DeploymentRepository repo) request, {
    bool positive = false,
  }) async {
    final repository = ref.read(deploymentRepositoryProvider);
    if (repository == null) {
      state = AsyncValue.error('Not authenticated', StackTrace.current);
      return null;
    }

    state = const AsyncValue.loading();

    final result = await request(repository);

    if (!ref.mounted) return null;

    return result.fold(
      (failure) {
        state = AsyncValue.error(failure.displayMessage, StackTrace.current);
        ref.recordReviewOutcome(succeeded: false, positive: positive);
        return null;
      },
      (value) {
        state = const AsyncValue.data(null);
        ref.invalidate(deploymentsProvider);
        ref
            .read(resourceActivityProvider.notifier)
            .markChanged(
              scopes: {ActivityScope.deployments, ActivityScope.containers},
            );
        ref.recordReviewOutcome(succeeded: true, positive: positive);
        return value;
      },
    );
  }
}
