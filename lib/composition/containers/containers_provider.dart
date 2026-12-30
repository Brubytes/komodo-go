import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/network/refresh_in_place.dart';
import 'package:komodo_go/features/containers/data/models/container.dart';
import 'package:komodo_go/features/containers/data/repositories/container_repository.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_action_executor.dart';
import 'package:komodo_go/shared/resources/providers/resource_activity_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'containers_provider.g.dart';

@immutable
class ContainerFetchError {
  const ContainerFetchError({
    required this.serverId,
    required this.serverName,
    required this.message,
  });

  final String serverId;
  final String serverName;
  final String message;

  @override
  bool operator ==(Object other) =>
      other is ContainerFetchError &&
      other.serverId == serverId &&
      other.serverName == serverName &&
      other.message == message;

  @override
  int get hashCode => Object.hash(serverId, serverName, message);
}

@immutable
class ContainerOverviewItem {
  const ContainerOverviewItem({
    required this.serverId,
    required this.serverName,
    required this.container,
  });

  final String serverId;
  final String serverName;
  final ContainerListItem container;

  @override
  bool operator ==(Object other) =>
      other is ContainerOverviewItem &&
      other.serverId == serverId &&
      other.serverName == serverName &&
      other.container == container;

  @override
  int get hashCode => Object.hash(serverId, serverName, container);
}

@immutable
class ContainersResult {
  const ContainersResult({required this.items, required this.errors});

  final List<ContainerOverviewItem> items;
  final List<ContainerFetchError> errors;

  @override
  bool operator ==(Object other) =>
      other is ContainersResult &&
      listEquals(other.items, items) &&
      listEquals(other.errors, errors);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(items), Object.hashAll(errors));
}

/// Provides all docker containers across all servers.
@riverpod
class Containers extends _$Containers {
  @override
  Future<ContainersResult> build() async {
    ref.refreshOnActivity(ActivityScope.containers);
    final repository = ref.watch(containerRepositoryProvider);
    if (repository == null) {
      return const ContainersResult(items: [], errors: []);
    }
    // Not `ref.watch(serversProvider.future)`: that would turn every servers
    // refresh into a reload (AsyncLoading) of the containers. Listen and
    // refresh instead, only when the server list actually changed.
    ref.listen(serversProvider, (previous, next) {
      final before = previous?.value;
      final after = next.value;
      // No previous value (cold start, connection switch): build() is already
      // awaiting this very load, so invalidating would fetch twice.
      if (before == null || after == null || next.isLoading) return;
      if (!_sameServers(before, after)) ref.invalidateSelf();
    });
    return _load(repository, ref.read(serversProvider.future));
  }

  /// The list also carries the usage of each server, which changes all the
  /// time and says nothing about its containers.
  static bool _sameServers(List<Server> a, List<Server> b) => listEquals(
    [for (final s in a) (s.id, s.name, s.state)],
    [for (final s in b) (s.id, s.name, s.state)],
  );

  Future<ContainersResult> _load(
    ContainerRepository repository,
    Future<List<Server>> pendingServers, {
    ContainersResult? previous,
  }) async {
    // Both at once: the containers of all servers are a single request.
    final request = repository.listAllContainers();
    final servers = await pendingServers;
    if (servers.isEmpty) {
      return const ContainersResult(items: [], errors: []);
    }
    final fetched = request == null
        ? await _fetchPerServer(
            repository,
            // A poll skips servers known to be down: their request would only
            // time out.
            previous == null
                ? servers
                : servers.where((s) => s.state == ServerState.ok).toList(),
          )
        : _allServers(await request, servers);

    // Core forgets the containers of a server it lost. A poll keeps showing
    // the last known ones, like those of a server whose request failed.
    final answered = {for (final item in fetched.items) item.serverId};
    final failed = {for (final error in fetched.errors) error.serverId};
    final keep = {
      for (final server in servers)
        if (!answered.contains(server.id) &&
            (failed.contains(server.id) || server.state != ServerState.ok))
          server.id,
    };
    final items = [
      ...fetched.items,
      if (previous != null)
        for (final item in previous.items)
          if (keep.contains(item.serverId)) item,
    ];

    final sorted = [
      for (final item in items) (item.container.name.toLowerCase(), item),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return ContainersResult(
      items: [for (final (_, item) in sorted) item],
      errors: fetched.errors,
    );
  }

  /// Poll tick: refetch reachable servers and update state only if the
  /// result differs, so watchers do not rebuild on identical data.
  Future<void> pollRefresh() {
    // Belongs to this build: a connection switch meanwhile drops the answer.
    final ref = this.ref;
    final previous = state.value;
    final repository = ref.read(containerRepositoryProvider);
    if (previous == null || repository == null || state.isLoading) {
      return Future.value();
    }
    return refreshInPlace<ContainersResult>(
      current: previous,
      fetch: () => _load(
        repository,
        ref.read(serversProvider.future),
        previous: previous,
      ),
      apply: (value) => state = AsyncData(value),
      isMounted: () => ref.mounted,
    );
  }

  static ContainersResult _allServers(
    Either<Failure, List<ContainerListItem>> result,
    List<Server> servers,
  ) => result.fold(
    (failure) => ContainersResult(
      items: const [],
      errors: [
        for (final server in servers)
          ContainerFetchError(
            serverId: server.id,
            serverName: server.name,
            message: failure.displayMessage,
          ),
      ],
    ),
    (containers) {
      final names = {for (final server in servers) server.id: server.name};
      return ContainersResult(
        items: [
          for (final container in containers)
            if (container.serverId case final id?)
              ContainerOverviewItem(
                serverId: id,
                serverName: names[id] ?? container.serverName ?? id,
                container: container,
              ),
        ],
        errors: const [],
      );
    },
  );

  /// Komodo 2.2: one request per server, four at a time.
  Future<ContainersResult> _fetchPerServer(
    ContainerRepository repository,
    List<Server> servers,
  ) async {
    final results = List<ContainersResult?>.filled(servers.length, null);
    var next = 0;
    Future<void> work() async {
      while (next < servers.length) {
        final index = next++;
        results[index] = await _fetchForServer(repository, servers[index]);
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) work()]);
    return ContainersResult(
      items: [for (final result in results) ...result!.items],
      errors: [for (final result in results) ...result!.errors],
    );
  }

  Future<ContainersResult> _fetchForServer(
    ContainerRepository repository,
    Server server,
  ) async {
    final result = await repository.listDockerContainers(server.id);

    return result.fold(
      (failure) => ContainersResult(
        items: const [],
        errors: [
          ContainerFetchError(
            serverId: server.id,
            serverName: server.name,
            message: failure.displayMessage,
          ),
        ],
      ),
      (containers) => ContainersResult(
        items: [
          for (final container in containers)
            ContainerOverviewItem(
              serverId: server.id,
              serverName: server.name,
              container: container.copyWith(
                serverId: container.serverId ?? server.id,
              ),
            ),
        ],
        errors: const [],
      ),
    );
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Exception {
      // Ignore refresh errors.
    }
  }
}

/// Action state for container operations.
@riverpod
class ContainerActions extends _$ContainerActions {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  Future<bool> stop({
    required String serverIdOrName,
    required String containerIdOrName,
  }) {
    return _executeAction(
      (repo) => repo.stopContainer(
        serverIdOrName: serverIdOrName,
        containerIdOrName: containerIdOrName,
      ),
    );
  }

  Future<bool> restart({
    required String serverIdOrName,
    required String containerIdOrName,
  }) {
    return _executeAction(
      (repo) => repo.restartContainer(
        serverIdOrName: serverIdOrName,
        containerIdOrName: containerIdOrName,
      ),
      positive: true,
    );
  }

  Future<bool> start({
    required String serverIdOrName,
    required String containerIdOrName,
  }) => _executeAction(
    (repo) => repo.startContainer(
      serverIdOrName: serverIdOrName,
      containerIdOrName: containerIdOrName,
    ),
    positive: true,
  );

  Future<bool> pause({
    required String serverIdOrName,
    required String containerIdOrName,
  }) => _executeAction(
    (repo) => repo.pauseContainer(
      serverIdOrName: serverIdOrName,
      containerIdOrName: containerIdOrName,
    ),
  );

  Future<bool> unpause({
    required String serverIdOrName,
    required String containerIdOrName,
  }) => _executeAction(
    (repo) => repo.unpauseContainer(
      serverIdOrName: serverIdOrName,
      containerIdOrName: containerIdOrName,
    ),
    positive: true,
  );

  Future<bool> remove({
    required String serverIdOrName,
    required String containerIdOrName,
  }) => _executeAction(
    (repo) => repo.removeContainer(
      serverIdOrName: serverIdOrName,
      containerIdOrName: containerIdOrName,
    ),
  );

  Future<bool> _executeAction(
    Future<Either<Failure, void>> Function(ContainerRepository repo) action, {
    bool positive = false,
  }) async {
    final repository = ref.read(containerRepositoryProvider);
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
        ref.invalidate(containersProvider);
        ref
            .read(resourceActivityProvider.notifier)
            .markChanged(
              scopes: {ActivityScope.containers},
            );
        ref.recordReviewOutcome(succeeded: true, positive: positive);
        return true;
      },
    );
  }
}
