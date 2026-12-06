import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/features/swarms/data/models/swarm.dart';
import 'package:komodo_go/features/swarms/data/repositories/swarm_repository.dart';
import 'package:komodo_go/shared/resources/providers/resource_action_executor.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'swarms_provider.g.dart';

@riverpod
class Swarms extends _$Swarms {
  @override
  Future<List<SwarmListItem>> build() async {
    final repository = ref.watch(swarmRepositoryProvider);
    if (repository == null) return const [];
    return unwrapOrThrow(await repository.listSwarms());
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Exception {
      // Errors surface via AsyncError.
    }
  }
}

@riverpod
Future<SwarmDetail?> swarmDetail(Ref ref, String swarmId) async {
  final repository = ref.watch(swarmRepositoryProvider);
  if (repository == null) return null;
  return unwrapOrThrow(await repository.getSwarm(swarmId));
}

@riverpod
Future<List<SwarmNodeItem>> swarmNodes(Ref ref, String swarmId) async {
  final repository = ref.watch(swarmRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listNodes(swarmId));
}

@riverpod
Future<List<SwarmServiceItem>> swarmServices(Ref ref, String swarmId) async {
  final repository = ref.watch(swarmRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listServices(swarmId));
}

@riverpod
Future<Map<String, dynamic>?> swarmServiceInspection(
  Ref ref, {
  required String swarmId,
  required String service,
}) async {
  final repository = ref.watch(swarmRepositoryProvider);
  if (repository == null) return null;
  return unwrapOrThrow(
    await repository.inspectService(swarmIdOrName: swarmId, service: service),
  );
}

@riverpod
Future<SwarmServiceLog?> swarmServiceLog(
  Ref ref, {
  required String swarmId,
  required String service,
}) async {
  final repository = ref.watch(swarmRepositoryProvider);
  if (repository == null) return null;
  return unwrapOrThrow(
    await repository.getServiceLog(swarmIdOrName: swarmId, service: service),
  );
}

@riverpod
Future<List<SwarmTaskItem>> swarmTasks(Ref ref, String swarmId) async {
  final repository = ref.watch(swarmRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listTasks(swarmId));
}

@riverpod
Future<List<SwarmConfigItem>> swarmConfigs(Ref ref, String swarmId) async {
  final repository = ref.watch(swarmRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listConfigs(swarmId));
}

@riverpod
Future<List<SwarmSecretItem>> swarmSecrets(Ref ref, String swarmId) async {
  final repository = ref.watch(swarmRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listSecrets(swarmId));
}

@riverpod
class SwarmActions extends _$SwarmActions {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  Future<bool> updateNodeAvailability({
    required String swarmId,
    required String node,
    required String availability,
  }) => _run(
    (repo) => repo.updateNodeAvailability(
      swarmIdOrName: swarmId,
      node: node,
      availability: availability,
    ),
    onSuccess: () {
      ref
        ..invalidate(swarmNodesProvider(swarmId))
        ..invalidate(swarmTasksProvider(swarmId))
        ..invalidate(swarmServicesProvider(swarmId));
    },
  );

  Future<bool> removeService({
    required String swarmId,
    required String service,
  }) => _run(
    (repo) => repo.removeServices(swarmIdOrName: swarmId, services: [service]),
    onSuccess: () {
      ref
        ..invalidate(swarmServicesProvider(swarmId))
        ..invalidate(swarmTasksProvider(swarmId));
    },
  );

  Future<bool> createConfig({
    required String swarmId,
    required String name,
    required String data,
  }) => _run(
    (repo) => repo.createConfig(swarmIdOrName: swarmId, name: name, data: data),
    onSuccess: () => ref.invalidate(swarmConfigsProvider(swarmId)),
  );

  Future<bool> removeConfig({required String swarmId, required String name}) =>
      _run(
        (repo) => repo.removeConfigs(swarmIdOrName: swarmId, configs: [name]),
        onSuccess: () => ref.invalidate(swarmConfigsProvider(swarmId)),
      );

  Future<bool> createSecret({
    required String swarmId,
    required String name,
    required String data,
  }) => _run(
    (repo) => repo.createSecret(swarmIdOrName: swarmId, name: name, data: data),
    onSuccess: () => ref.invalidate(swarmSecretsProvider(swarmId)),
  );

  Future<bool> removeSecret({required String swarmId, required String name}) =>
      _run(
        (repo) => repo.removeSecrets(swarmIdOrName: swarmId, secrets: [name]),
        onSuccess: () => ref.invalidate(swarmSecretsProvider(swarmId)),
      );

  Future<bool> _run(
    Future<Either<Failure, void>> Function(SwarmRepository repo) request, {
    void Function()? onSuccess,
  }) async {
    final repository = ref.read(swarmRepositoryProvider);
    if (repository == null) {
      state = AsyncValue.error('Not authenticated', StackTrace.current);
      return false;
    }
    state = const AsyncValue.loading();
    final result = await request(repository);
    if (!ref.mounted) return false;
    return result.fold(
      (failure) {
        state = AsyncValue.error(failure.displayMessage, StackTrace.current);
        ref.recordReviewOutcome(succeeded: false, positive: true);
        return false;
      },
      (_) {
        state = const AsyncValue.data(null);
        onSuccess?.call();
        ref
          ..invalidate(swarmsProvider)
          ..markResourceActivity()
          ..recordReviewOutcome(succeeded: true, positive: true);
        return true;
      },
    );
  }
}
