import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/features/admin/data/models/admin_models.dart';
import 'package:komodo_go/features/admin/data/repositories/admin_repository.dart';
import 'package:komodo_go/shared/resources/providers/resource_action_executor.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'admin_provider.g.dart';

@riverpod
Future<List<KomodoUser>> adminUsers(Ref ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listUsers());
}

@riverpod
Future<List<KomodoUserGroup>> adminUserGroups(Ref ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listUserGroups());
}

@riverpod
Future<List<ServiceUserApiKey>> serviceUserApiKeys(
  Ref ref,
  String userId,
) async {
  final repository = ref.watch(adminRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listApiKeysForServiceUser(userId));
}

@riverpod
Future<List<OnboardingKey>> onboardingKeys(Ref ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  if (repository == null) return const [];
  return unwrapOrThrow(await repository.listOnboardingKeys());
}

@riverpod
Future<KomodoCoreInfo?> komodoCoreInfo(Ref ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  if (repository == null) return null;
  return unwrapOrThrow(await repository.getCoreInfo());
}

@riverpod
class AdminActions extends _$AdminActions {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  Future<KomodoUserGroup?> createUserGroup(String name) => _run(
    (repo) => repo.createUserGroup(name),
    onSuccess: () => ref.invalidate(adminUserGroupsProvider),
  );

  Future<bool> deleteUserGroup(String id) => _runBool(
    (repo) => repo.deleteUserGroup(id),
    onSuccess: () => ref.invalidate(adminUserGroupsProvider),
  );

  Future<KomodoUser?> createServiceUser({
    required String username,
    String description = '',
  }) => _run(
    (repo) =>
        repo.createServiceUser(username: username, description: description),
    onSuccess: () => ref.invalidate(adminUsersProvider),
  );

  Future<bool> deleteUser(String userIdOrName) => _runBool(
    (repo) => repo.deleteUser(userIdOrName),
    onSuccess: () => ref.invalidate(adminUsersProvider),
  );

  Future<bool> updateUserAdmin({required String userId, required bool admin}) =>
      _runBool(
        (repo) => repo.updateUserAdmin(userId: userId, admin: admin),
        onSuccess: () => ref.invalidate(adminUsersProvider),
      );

  Future<bool> updateUserBasePermissions({
    required String userId,
    bool? enabled,
    bool? createServerPermissions,
    bool? createBuildPermissions,
  }) => _runBool(
    (repo) => repo.updateUserBasePermissions(
      userId: userId,
      enabled: enabled,
      createServerPermissions: createServerPermissions,
      createBuildPermissions: createBuildPermissions,
    ),
    onSuccess: () => ref.invalidate(adminUsersProvider),
  );

  Future<CreatedApiKeySecret?> createApiKeyForServiceUser({
    required String userId,
    required String name,
  }) => _run(
    (repo) => repo.createApiKeyForServiceUser(userId: userId, name: name),
    onSuccess: () => ref.invalidate(serviceUserApiKeysProvider(userId)),
  );

  Future<bool> deleteApiKeyForServiceUser({
    required String userId,
    required String key,
  }) => _runBool(
    (repo) => repo.deleteApiKeyForServiceUser(key),
    onSuccess: () => ref.invalidate(serviceUserApiKeysProvider(userId)),
  );

  Future<CreatedOnboardingKey?> createOnboardingKey({
    required String name,
    bool createBuilder = false,
  }) => _run(
    (repo) =>
        repo.createOnboardingKey(name: name, createBuilder: createBuilder),
    onSuccess: () => ref.invalidate(onboardingKeysProvider),
  );

  Future<bool> toggleOnboardingKey({
    required String publicKey,
    required bool enabled,
  }) => _runBool(
    (repo) => repo.updateOnboardingKey(publicKey: publicKey, enabled: enabled),
    onSuccess: () => ref.invalidate(onboardingKeysProvider),
  );

  Future<bool> deleteOnboardingKey(String publicKey) => _runBool(
    (repo) => repo.deleteOnboardingKey(publicKey),
    onSuccess: () => ref.invalidate(onboardingKeysProvider),
  );

  Future<bool> rotateServerKeys(String serverIdOrName) =>
      _runBool((repo) => repo.rotateServerKeys(serverIdOrName));

  Future<bool> rotateAllServerKeys() =>
      _runBool((repo) => repo.rotateAllServerKeys());

  Future<bool> backupCoreDatabase() =>
      _runBool((repo) => repo.backupCoreDatabase());

  Future<bool> clearRepoCache() => _runBool((repo) => repo.clearRepoCache());

  Future<String?> exportAllResourcesToToml() =>
      _run((repo) => repo.exportAllResourcesToToml());

  Future<bool> _runBool(
    Future<Either<Failure, void>> Function(AdminRepository repo) request, {
    void Function()? onSuccess,
  }) async {
    final result = await _run<bool>((repo) async {
      final either = await request(repo);
      return either.map((_) => true);
    }, onSuccess: onSuccess);
    return result ?? false;
  }

  Future<T?> _run<T>(
    Future<Either<Failure, T>> Function(AdminRepository repo) request, {
    void Function()? onSuccess,
  }) async {
    final repository = ref.read(adminRepositoryProvider);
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
        onSuccess?.call();
        ref
          ..markResourceActivity()
          ..recordReviewOutcome(succeeded: true, positive: true);
        return value;
      },
    );
  }
}
