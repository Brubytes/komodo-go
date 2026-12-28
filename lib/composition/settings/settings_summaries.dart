import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/features/admin/presentation/providers/admin_provider.dart';
import 'package:komodo_go/features/alerters/presentation/providers/alerters_provider.dart';
import 'package:komodo_go/features/builders/presentation/providers/builders_provider.dart';
import 'package:komodo_go/features/providers/presentation/providers/docker_registry_provider.dart';
import 'package:komodo_go/features/providers/presentation/providers/git_providers_provider.dart';
import 'package:komodo_go/features/tags/presentation/providers/tags_provider.dart';
import 'package:komodo_go/features/variables/presentation/providers/variables_provider.dart';

/// What is set up in Komodo, as one short text per settings row
/// ("2 plain, 1 secret"). Null while there is nothing to count: not loaded,
/// not allowed, or empty.
class SettingsSummaries {
  SettingsSummaries.watch(WidgetRef ref)
    : variables = _text(ref.watch(variablesProvider), (variables) {
        final secrets = variables.where((v) => v.isSecret).length;
        return {'plain': variables.length - secrets, 'secret': secrets};
      }),
      tags = _text(
        ref.watch(tagsProvider),
        (tags) => {tags.length == 1 ? 'tag' : 'tags': tags.length},
      ),
      providers = _providers(ref),
      builders = _text(ref.watch(buildersProvider), (builders) {
        final count = builders.where((b) => !b.template).length;
        return {count == 1 ? 'builder' : 'builders': count};
      }),
      alerters = _text(ref.watch(alertersProvider), (alerters) {
        final real = alerters.where((a) => !a.template);
        final enabled = real.where((a) => a.info.enabled).length;
        return {'enabled': enabled, 'disabled': real.length - enabled};
      }),
      users = _users(ref);

  final String? variables;
  final String? tags;
  final String? providers;
  final String? builders;
  final String? alerters;
  final String? users;

  static Future<void> refresh(WidgetRef ref) => refreshProviders(ref, [
    variablesProvider.future,
    tagsProvider.future,
    gitProvidersProvider.future,
    dockerRegistryAccountsProvider.future,
    buildersProvider.future,
    alertersProvider.future,
    adminUsersProvider.future,
    adminUserGroupsProvider.future,
  ]);

  static String? _providers(WidgetRef ref) {
    final git = ref.watch(gitProvidersProvider);
    // Half of the count would be misleading.
    return _text(
      ref.watch(dockerRegistryAccountsProvider),
      (registries) => git.hasValue
          ? {'git': git.requireValue.length, 'registry': registries.length}
          : const {},
    );
  }

  static String? _users(WidgetRef ref) {
    final groups = ref.watch(adminUserGroupsProvider).value?.length ?? 0;
    return _text(
      ref.watch(adminUsersProvider),
      (users) => {
        users.length == 1 ? 'user' : 'users': users.length,
        groups == 1 ? 'group' : 'groups': groups,
      },
    );
  }

  static String? _text<T>(
    AsyncValue<T> value,
    Map<String, int> Function(T value) count,
  ) {
    if (!value.hasValue) return null;
    final parts = [
      for (final MapEntry(:key, :value) in count(value.requireValue).entries)
        if (value > 0) '$value $key',
    ];
    return parts.isEmpty ? null : parts.join(', ');
  }
}
