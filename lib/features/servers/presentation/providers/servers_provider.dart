import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/core/network/refresh_in_place.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/data/models/server_docker.dart';
import 'package:komodo_go/features/servers/data/models/system_information.dart';
import 'package:komodo_go/features/servers/data/models/system_stats.dart';
import 'package:komodo_go/features/servers/data/repositories/server_repository.dart';
import 'package:komodo_go/shared/resources/providers/resource_action_executor.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'servers_provider.g.dart';

/// Provides the list of all servers.
@riverpod
class Servers extends _$Servers {
  @override
  Future<List<Server>> build() async {
    final repository = ref.watch(serverRepositoryProvider);

    // Not authenticated yet - return empty list and wait for auth
    if (repository == null) {
      return [];
    }

    final result = await repository.listServers();

    return unwrapOrThrow(result);
  }

  /// Refreshes the server list.
  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Exception {
      // Ignore refresh errors.
    }
  }
}

/// Provides details for a specific server.
@riverpod
Future<Server?> serverDetail(Ref ref, String serverId) async {
  final repository = ref.watch(serverRepositoryProvider);
  if (repository == null) {
    return null;
  }

  final result = await repository.getServer(serverId);

  return unwrapOrThrow(result);
}

/// Provides system stats for a specific server.
@riverpod
class ServerStats extends _$ServerStats {
  @override
  Future<SystemStats?> build(String serverId) async {
    final repository = ref.watch(serverRepositoryProvider);
    if (repository == null) {
      return null;
    }

    final result = await repository.getSystemStats(serverId);

    return unwrapOrThrow(result);
  }

  /// Poll tick: updates state only when the stats changed, so watchers do
  /// not rebuild (or flash a loading state) on identical data.
  Future<void> pollRefresh() {
    final repository = ref.read(serverRepositoryProvider);
    if (repository == null || state.isLoading) return Future.value();
    return refreshInPlace<SystemStats?>(
      current: state.value,
      fetch: () async =>
          unwrapOrThrow(await repository.getSystemStats(serverId)),
      apply: (value) => state = AsyncData(value),
      isMounted: () => ref.mounted,
    );
  }
}

/// Provides database-backed history for a server at the selected granularity.
@riverpod
Future<HistoricalSystemStatsPage?> serverStatsHistory(
  Ref ref,
  String serverId,
  ServerStatsGranularity granularity,
) async {
  final repository = ref.watch(serverRepositoryProvider);
  if (repository == null) return null;
  return unwrapOrThrow(
    await repository.getHistoricalSystemStats(
      serverIdOrName: serverId,
      granularity: granularity,
    ),
  );
}

/// Provides the current process list for a server.
@riverpod
Future<List<SystemProcess>> serverProcesses(Ref ref, String serverId) async {
  final repository = ref.watch(serverRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listSystemProcesses(serverId));
}

/// Provides system information for a specific server.
@riverpod
Future<SystemInformation?> serverSystemInformation(
  Ref ref,
  String serverId,
) async {
  final repository = ref.watch(serverRepositoryProvider);
  if (repository == null) {
    return null;
  }

  final result = await repository.getSystemInformation(serverId);

  return unwrapOrThrow(result);
}

/// Provides Docker network names available on a specific server.
///
/// Returns an empty list if the server is not found or no networks are
/// available. Built-in networks ('bridge', 'host') are always included.
@riverpod
Future<List<String>> dockerNetworks(Ref ref, String serverId) async {
  const builtinNetworks = <String>['bridge', 'host'];

  if (serverId.trim().isEmpty) {
    return builtinNetworks;
  }

  final repository = ref.watch(serverRepositoryProvider);
  if (repository == null) {
    return builtinNetworks;
  }

  final result = await repository.listDockerNetworks(serverId);

  return result.fold((_) => builtinNetworks, (networks) {
    final custom = networks.toSet().toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return [
      ...builtinNetworks,
      ...custom.where((n) => !builtinNetworks.contains(n)),
    ];
  });
}

/// Provides Docker images available on a specific server.
@riverpod
Future<List<DockerImageListItem>> serverImages(
  Ref ref,
  String serverId,
) async {
  final repository = ref.watch(serverRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listImages(serverId));
}

/// Provides full inspection metadata for a single Docker image on a server.
@riverpod
Future<DockerImageInspection?> serverImageInspection(
  Ref ref, {
  required String serverId,
  required String image,
}) async {
  final repository = ref.watch(serverRepositoryProvider);
  if (repository == null) return null;
  return unwrapOrThrow(
    await repository.inspectImage(serverIdOrName: serverId, image: image),
  );
}

/// Provides layer history for a single Docker image on a server.
@riverpod
Future<List<DockerImageHistoryEntry>> serverImageHistory(
  Ref ref, {
  required String serverId,
  required String image,
}) async {
  final repository = ref.watch(serverRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(
    await repository.listImageHistory(serverIdOrName: serverId, image: image),
  );
}

/// Provides Docker volumes on a specific server.
@riverpod
Future<List<DockerVolumeListItem>> serverVolumes(
  Ref ref,
  String serverId,
) async {
  final repository = ref.watch(serverRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listVolumes(serverId));
}

/// Provides full inspection metadata for a single Docker volume on a server.
@riverpod
Future<DockerVolumeInspection?> serverVolumeInspection(
  Ref ref, {
  required String serverId,
  required String volume,
}) async {
  final repository = ref.watch(serverRepositoryProvider);
  if (repository == null) return null;
  return unwrapOrThrow(
    await repository.inspectVolume(serverIdOrName: serverId, volume: volume),
  );
}

/// Provides Docker networks with full metadata on a specific server.
@riverpod
Future<List<DockerNetworkListItem>> serverNetworks(
  Ref ref,
  String serverId,
) async {
  final repository = ref.watch(serverRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listNetworks(serverId));
}

/// Provides full inspection metadata for a single Docker network on a server.
@riverpod
Future<DockerNetworkInspection?> serverNetworkInspection(
  Ref ref, {
  required String serverId,
  required String network,
}) async {
  final repository = ref.watch(serverRepositoryProvider);
  if (repository == null) return null;
  return unwrapOrThrow(
    await repository.inspectNetwork(serverIdOrName: serverId, network: network),
  );
}

/// Action state for server operations.
@riverpod
class ServerActions extends _$ServerActions {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  Future<Server?> updateServerConfig({
    required String serverId,
    required Map<String, dynamic> partialConfig,
  }) => _executeRequest(
    (repo) => repo.updateServerConfig(
      serverId: serverId,
      partialConfig: partialConfig,
    ),
  );

  Future<bool> deleteImage({
    required String serverId,
    required String name,
  }) => _executeVoidAction(
    (repo) => repo.deleteImage(serverIdOrName: serverId, name: name),
    onSuccess: () => ref.invalidate(serverImagesProvider(serverId)),
  );

  Future<bool> deleteVolume({
    required String serverId,
    required String name,
  }) => _executeVoidAction(
    (repo) => repo.deleteVolume(serverIdOrName: serverId, name: name),
    onSuccess: () => ref.invalidate(serverVolumesProvider(serverId)),
  );

  Future<bool> createNetwork({
    required String serverId,
    required String name,
  }) => _executeVoidAction(
    (repo) => repo.createNetwork(serverIdOrName: serverId, name: name),
    onSuccess: () {
      ref
        ..invalidate(serverNetworksProvider(serverId))
        ..invalidate(dockerNetworksProvider(serverId));
    },
  );

  Future<bool> deleteNetwork({
    required String serverId,
    required String name,
  }) => _executeVoidAction(
    (repo) => repo.deleteNetwork(serverIdOrName: serverId, name: name),
    onSuccess: () {
      ref
        ..invalidate(serverNetworksProvider(serverId))
        ..invalidate(dockerNetworksProvider(serverId));
    },
  );

  Future<bool> prune({
    required String serverId,
    required ServerPruneKind kind,
  }) => _executeVoidAction(
    (repo) => repo.prune(serverIdOrName: serverId, kind: kind),
    onSuccess: () => _invalidateDockerResources(serverId),
  );

  Future<bool> bulkContainerAction({
    required String serverId,
    required ServerContainerBulkAction action,
  }) => _executeVoidAction(
    (repo) =>
        repo.bulkContainerAction(serverIdOrName: serverId, action: action),
    onSuccess: () => _invalidateDockerResources(serverId),
  );

  void _invalidateDockerResources(String serverId) {
    ref
      ..invalidate(serverImagesProvider(serverId))
      ..invalidate(serverVolumesProvider(serverId))
      ..invalidate(serverNetworksProvider(serverId))
      ..invalidate(dockerNetworksProvider(serverId));
  }

  Future<bool> _executeVoidAction(
    Future<Either<Failure, void>> Function(ServerRepository repo) request, {
    void Function()? onSuccess,
  }) async {
    final repository = ref.read(serverRepositoryProvider);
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
          ..invalidate(serversProvider)
          ..markResourceActivity()
          ..recordReviewOutcome(succeeded: true, positive: true);
        return true;
      },
    );
  }

  Future<T?> _executeRequest<T>(
    Future<Either<Failure, T>> Function(ServerRepository repo) request,
  ) async {
    final repository = ref.read(serverRepositoryProvider);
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
        ref.recordReviewOutcome(succeeded: false, positive: true);
        return null;
      },
      (value) {
        state = const AsyncValue.data(null);
        ref
          ..invalidate(serversProvider)
          ..recordReviewOutcome(succeeded: true, positive: true);
        return value;
      },
    );
  }
}
