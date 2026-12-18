import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/features/actions/data/repositories/action_repository.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/alerters/data/repositories/alerter_repository.dart';
import 'package:komodo_go/features/alerters/presentation/providers/alerters_provider.dart';
import 'package:komodo_go/features/builders/presentation/providers/builders_provider.dart';
import 'package:komodo_go/features/builds/data/repositories/build_repository.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/deployments/data/repositories/deployment_repository.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_provider.dart';
import 'package:komodo_go/features/procedures/data/repositories/procedure_repository.dart';
import 'package:komodo_go/features/procedures/presentation/providers/procedures_provider.dart';
import 'package:komodo_go/features/repos/data/repositories/repo_repository.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/servers/data/repositories/server_repository.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/stacks/data/repositories/stack_repository.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/syncs/data/repositories/sync_repository.dart';
import 'package:komodo_go/features/syncs/presentation/providers/syncs_provider.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_ref.dart';
import 'package:komodo_go/shared/resources/providers/resource_name_resolver_provider.dart';
import 'package:riverpod/misc.dart';

final composedResourceNameResolverProvider = Provider<ResourceNameResolver>((
  ref,
) {
  return (resourceRef) => _fetchName(ref, resourceRef);
});

/// Looks up [id] inside an already-loaded Riverpod list provider without
/// initializing it (so cache misses never kick off extra list fetches).
String? _lookupLoaded<T>(
  Ref ref,
  ProviderBase<AsyncValue<List<T>>> provider,
  String id,
  String Function(T item) idOf,
  String Function(T item) nameOf,
) {
  if (!ref.read(provider.exists)) return null;
  final items = ref.read(provider).value;
  if (items == null) return null;
  for (final item in items) {
    if (idOf(item) == id) {
      final name = nameOf(item).trim();
      return name.isEmpty ? null : name;
    }
  }
  return null;
}

Future<String?> _fetchName(Ref ref, ResourceRef resourceRef) async {
  final id = resourceRef.id;
  switch (resourceRef.kind) {
    case ResourceKind.system:
      return 'System';
    case ResourceKind.servers:
      final cached = _lookupLoaded(
        ref,
        serversProvider,
        id,
        (s) => s.id,
        (s) => s.name,
      );
      if (cached != null) return cached;
      final repo = ref.read(serverRepositoryProvider);
      if (repo == null) return null;
      final result = await repo.getServer(id);
      return result.fold((_) => null, (server) => server.name);
    case ResourceKind.stacks:
      final cached = _lookupLoaded(
        ref,
        stacksProvider,
        id,
        (s) => s.id,
        (s) => s.name,
      );
      if (cached != null) return cached;
      final repo = ref.read(stackRepositoryProvider);
      if (repo == null) return null;
      final result = await repo.getStack(id);
      return result.fold((_) => null, (stack) => stack.name);
    case ResourceKind.deployments:
      final cached = _lookupLoaded(
        ref,
        deploymentsProvider,
        id,
        (d) => d.id,
        (d) => d.name,
      );
      if (cached != null) return cached;
      final repo = ref.read(deploymentRepositoryProvider);
      if (repo == null) return null;
      final result = await repo.getDeployment(id);
      return result.fold((_) => null, (deployment) => deployment.name);
    case ResourceKind.builds:
      final cached = _lookupLoaded(
        ref,
        buildsProvider,
        id,
        (b) => b.id,
        (b) => b.name,
      );
      if (cached != null) return cached;
      final repo = ref.read(buildRepositoryProvider);
      if (repo == null) return null;
      final result = await repo.getBuild(id);
      return result.fold((_) => null, (build) => build.name);
    case ResourceKind.repos:
      final cached = _lookupLoaded(
        ref,
        reposProvider,
        id,
        (r) => r.id,
        (r) => r.name,
      );
      if (cached != null) return cached;
      final repo = ref.read(repoRepositoryProvider);
      if (repo == null) return null;
      final result = await repo.getRepo(id);
      return result.fold((_) => null, (repo) => repo.name);
    case ResourceKind.procedures:
      final cached = _lookupLoaded(
        ref,
        proceduresProvider,
        id,
        (p) => p.id,
        (p) => p.name,
      );
      if (cached != null) return cached;
      final repo = ref.read(procedureRepositoryProvider);
      if (repo == null) return null;
      final result = await repo.getProcedure(id);
      return result.fold((_) => null, (procedure) => procedure.name);
    case ResourceKind.actions:
      final cached = _lookupLoaded(
        ref,
        actionsProvider,
        id,
        (a) => a.id,
        (a) => a.name,
      );
      if (cached != null) return cached;
      final repo = ref.read(actionRepositoryProvider);
      if (repo == null) return null;
      final result = await repo.getAction(id);
      return result.fold((_) => null, (action) => action.name);
    case ResourceKind.syncs:
      final cached = _lookupLoaded(
        ref,
        syncsProvider,
        id,
        (s) => s.id,
        (s) => s.name,
      );
      if (cached != null) return cached;
      final repo = ref.read(syncRepositoryProvider);
      if (repo == null) return null;
      final result = await repo.getSync(id);
      return result.fold((_) => null, (sync) => sync.name);
    case ResourceKind.alerters:
      final cached = _lookupLoaded(
        ref,
        alertersProvider,
        id,
        (a) => a.id,
        (a) => a.name,
      );
      if (cached != null) return cached;
      final repo = ref.read(alerterRepositoryProvider);
      if (repo == null) return null;
      final result = await repo.getAlerterDetail(alerterIdOrName: id);
      return result.fold((_) => null, (alerter) => alerter.name);
    case ResourceKind.builders:
      return _lookupLoaded(
        ref,
        buildersProvider,
        id,
        (b) => b.id,
        (b) => b.name,
      );
    case ResourceKind.unknown:
      return null;
  }
}
