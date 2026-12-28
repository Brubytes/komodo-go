import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/async/stale_data_banner.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/empty_error_state.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/providers/data/models/docker_registry_account.dart';
import 'package:komodo_go/features/providers/data/models/git_provider_account.dart';
import 'package:komodo_go/features/providers/presentation/providers/docker_registry_provider.dart';
import 'package:komodo_go/features/providers/presentation/providers/git_providers_provider.dart';
import 'package:komodo_go/features/providers/presentation/widgets/docker_registry_editor_sheet.dart';
import 'package:komodo_go/features/providers/presentation/widgets/git_provider_editor_sheet.dart';
import 'package:material_ui/material_ui.dart';

class ProvidersView extends ConsumerStatefulWidget {
  const ProvidersView({super.key});

  @override
  ConsumerState<ProvidersView> createState() => _ProvidersViewState();
}

class _ProvidersViewState extends ConsumerState<ProvidersView> {
  late final _intro = AppListIntro();

  @override
  Widget build(BuildContext context) {
    final providersAsync = ref.watch(gitProvidersProvider);
    final registriesAsync = ref.watch(dockerRegistryAccountsProvider);
    final gitActionsState = ref.watch(gitProviderActionsProvider);
    final registryActionsState = ref.watch(dockerRegistryActionsProvider);
    final isBusy = gitActionsState.isLoading || registryActionsState.isLoading;

    return Scaffold(
      appBar: MainAppBar(
        title: 'Providers',
        icon: AppIcons.repos,
        actions: [
          IconButton(
            key: const ValueKey('providers_add'),
            tooltip: 'Add provider',
            icon: const Icon(AppIcons.add),
            onPressed: isBusy ? null : () => _createProvider(context, ref),
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _refresh,
            child: AppSwitcher(
              animateSize: false,
              alignment: Alignment.center,
              child: _body(context, providersAsync, registriesAsync),
            ),
          ),
          ActionBusyOverlay(busy: isBusy),
        ],
      ),
    );
  }

  Future<void> _refresh() => refreshProviders(ref, [
    gitProvidersProvider.future,
    dockerRegistryAccountsProvider.future,
  ]);

  Widget _body(
    BuildContext context,
    AsyncValue<List<GitProviderAccount>> providersAsync,
    AsyncValue<List<DockerRegistryAccount>> registriesAsync,
  ) {
    final providers = providersAsync.value;
    final registries = registriesAsync.value;
    final firstLoad = providersAsync.isFirstLoad || registriesAsync.isFirstLoad;
    if (firstLoad) {
      return const SingleChildScrollView(
        key: ValueKey('providers_skeleton'),
        physics: AlwaysScrollableScrollPhysics(),
        child: _ProvidersSkeletonList(),
      );
    }
    if (providers != null &&
        registries != null &&
        providers.isEmpty &&
        registries.isEmpty) {
      return const _EmptyState(key: ValueKey('providers_empty'));
    }

    final staleError = providersAsync.hasStaleError
        ? providersAsync.error
        : registriesAsync.hasStaleError
        ? registriesAsync.error
        : null;

    return ListView(
      key: const ValueKey('providers_content'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        StaleDataBanner(
          visible: staleError != null,
          error: staleError,
          onRetry: () => unawaited(_refresh()),
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
        ),
        const GroupHeader(title: 'Git Providers'),
        if (providers == null)
          ErrorStateView.fromError(
            title: 'Failed to load providers',
            error: providersAsync.error!,
            onRetry: () => ref.invalidate(gitProvidersProvider),
          )
        else if (providers.isEmpty)
          const _SectionHint(message: 'No git provider accounts yet.')
        else
          _rows(
            'git',
            providers.map(
              (provider) => (
                provider.id,
                _AccountTile(
                  icon: AppIcons.repos,
                  domain: provider.domain,
                  username: provider.username,
                  https: provider.https,
                  onEdit: () => _editGitProvider(context, ref, provider),
                  onDelete: () => _deleteGitProvider(context, ref, provider),
                ),
              ),
            ),
          ),
        const Gap(AppSpacing.xl),
        const GroupHeader(title: 'Registry Accounts'),
        if (registries == null)
          ErrorStateView.fromError(
            title: 'Failed to load registries',
            error: registriesAsync.error!,
            onRetry: () => ref.invalidate(dockerRegistryAccountsProvider),
          )
        else if (registries.isEmpty)
          const _SectionHint(message: 'No registry accounts yet.')
        else
          _rows(
            'registry',
            registries.map(
              (registry) => (
                registry.id,
                _AccountTile(
                  icon: AppIcons.package,
                  domain: registry.domain,
                  username: registry.username,
                  onEdit: () => _editRegistry(context, ref, registry),
                  onDelete: () => _deleteRegistry(context, ref, registry),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _rows(String group, Iterable<(String, Widget)> tiles) {
    return RowGroup(
      children: [
        for (final (index, (id, tile)) in tiles.indexed)
          KeyedSubtree(
            key: ValueKey('$group/$id'),
            child: _intro.wrap(index, tile, id: '$group/$id'),
          ),
      ],
    );
  }

  Future<void> _createProvider(BuildContext context, WidgetRef ref) async {
    final type = await _ProviderTypeSheet.show(context);
    if (type == null) return;
    if (!context.mounted) return;

    switch (type) {
      case _ProviderType.git:
        final result = await GitProviderEditorSheet.show(
          context,

          onSubmit: (result) async {
            final ok = await ref
                .read(gitProviderActionsProvider.notifier)
                .create(
                  domain: result.domain,
                  username: result.username,
                  token: result.token,
                  https: result.https,
                );
            if (ok) return null;
            return ref
                    .read(gitProviderActionsProvider)
                    .asError
                    ?.error
                    .toString() ??
                'Failed to create provider';
          },
        );
        if (result == null || !context.mounted) return;
        AppSnackBar.show(
          context,
          'Provider created',
          tone: AppSnackBarTone.success,
        );
      case _ProviderType.registry:
        final result = await DockerRegistryEditorSheet.show(
          context,

          onSubmit: (result) async {
            final ok = await ref
                .read(dockerRegistryActionsProvider.notifier)
                .create(
                  domain: result.domain,
                  username: result.username,
                  token: result.token,
                );
            if (ok) return null;
            return ref
                    .read(dockerRegistryActionsProvider)
                    .asError
                    ?.error
                    .toString() ??
                'Failed to create registry';
          },
        );
        if (result == null || !context.mounted) return;
        AppSnackBar.show(
          context,
          'Registry created',
          tone: AppSnackBarTone.success,
        );
    }
  }

  Future<void> _editGitProvider(
    BuildContext context,
    WidgetRef ref,
    GitProviderAccount provider,
  ) async {
    final result = await GitProviderEditorSheet.show(
      context,
      initial: provider,
      onSubmit: (result) async {
        final ok = await ref
            .read(gitProviderActionsProvider.notifier)
            .update(
              original: provider,
              domain: result.domain,
              username: result.username,
              https: result.https,
              token: result.token,
            );
        if (ok) return null;
        return ref.read(gitProviderActionsProvider).asError?.error.toString() ??
            'Failed to update provider';
      },
    );
    if (result == null || !context.mounted) return;
    AppSnackBar.show(
      context,
      'Provider updated',
      tone: AppSnackBarTone.success,
    );
  }

  Future<void> _deleteGitProvider(
    BuildContext context,
    WidgetRef ref,
    GitProviderAccount provider,
  ) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete provider',
      message: 'Delete ${provider.username}@${provider.domain}?',
      confirmLabel: 'Delete',
    );
    if (!confirmed) return;
    if (!context.mounted) return;

    final ok = await ref
        .read(gitProviderActionsProvider.notifier)
        .delete(provider.id);

    if (!context.mounted) return;
    AppSnackBar.show(
      context,
      ok ? 'Provider deleted' : 'Failed to delete provider',
      tone: ok ? AppSnackBarTone.success : AppSnackBarTone.error,
    );
  }

  Future<void> _editRegistry(
    BuildContext context,
    WidgetRef ref,
    DockerRegistryAccount registry,
  ) async {
    final result = await DockerRegistryEditorSheet.show(
      context,
      initial: registry,
      onSubmit: (result) async {
        final ok = await ref
            .read(dockerRegistryActionsProvider.notifier)
            .update(
              original: registry,
              domain: result.domain,
              username: result.username,
              token: result.token,
            );
        if (ok) return null;
        return ref
                .read(dockerRegistryActionsProvider)
                .asError
                ?.error
                .toString() ??
            'Failed to update registry';
      },
    );
    if (result == null || !context.mounted) return;
    AppSnackBar.show(
      context,
      'Registry updated',
      tone: AppSnackBarTone.success,
    );
  }

  Future<void> _deleteRegistry(
    BuildContext context,
    WidgetRef ref,
    DockerRegistryAccount registry,
  ) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete registry',
      message: 'Delete ${registry.username}@${registry.domain}?',
      confirmLabel: 'Delete',
    );
    if (!confirmed) return;
    if (!context.mounted) return;

    final ok = await ref
        .read(dockerRegistryActionsProvider.notifier)
        .delete(registry.id);

    if (!context.mounted) return;
    AppSnackBar.show(
      context,
      ok ? 'Registry deleted' : 'Failed to delete registry',
      tone: ok ? AppSnackBarTone.success : AppSnackBarTone.error,
    );
  }
}

class _ProvidersSkeletonList extends StatelessWidget {
  const _ProvidersSkeletonList();

  static const _rows = ResourceCardSkeletonList(
    title: 'Account domain',
    metaLeft: 'username@domain',
    count: 3,
    padding: EdgeInsets.zero,
  );

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupHeader(title: 'Git Providers'),
          _rows,
          Gap(AppSpacing.xl),
          GroupHeader(title: 'Registry Accounts'),
          _rows,
        ],
      ),
    );
  }
}

enum _ProviderType { git, registry }

class _ProviderTypeSheet extends StatelessWidget {
  const _ProviderTypeSheet();

  static Future<_ProviderType?> show(BuildContext context) {
    return showModalBottomSheet<_ProviderType>(
      context: context,
      useSafeArea: true,
      useRootNavigator: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (context) => const _ProviderTypeSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Add provider',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: -0.2,
            ),
          ),
          const Gap(AppSpacing.md),
          ListTile(
            leading: const Icon(AppIcons.repos),
            title: const Text('Git provider'),
            subtitle: const Text('Connect GitHub, GitLab, and more'),
            onTap: () => Navigator.of(context).pop(_ProviderType.git),
          ),
          const Gap(AppSpacing.xs),
          ListTile(
            leading: const Icon(AppIcons.package),
            title: const Text('Registry account'),
            subtitle: const Text('Authenticate to container registries'),
            onTap: () => Navigator.of(context).pop(_ProviderType.registry),
          ),
        ],
      ),
    );
  }
}

class _SectionHint extends StatelessWidget {
  const _SectionHint({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: 6,
      ),
      child: Text(
        message,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.icon,
    required this.domain,
    required this.username,
    required this.onEdit,
    required this.onDelete,
    this.https,
  });

  final IconData icon;
  final String domain;
  final String username;

  /// Null for registries, which have no such setting.
  final bool? https;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final https = this.https;
    return ResourceCard(
      icon: icon,
      iconColor: Theme.of(context).colorScheme.primary,
      title: domain,
      meta: [
        ResourceIconLabel(icon: AppIcons.user, label: username),
        if (https != null)
          ResourceIconLabel(
            icon: https ? AppIcons.lock : AppIcons.globe,
            label: https ? 'HTTPS' : 'HTTP',
          ),
      ],
      menuBuilder: () => editDeleteMenu(onEdit: onEdit, onDelete: onDelete),
      onTap: onEdit,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        const Gap(48),
        Icon(
          AppIcons.repos,
          size: 64,
          color: scheme.primary.withValues(alpha: 0.5),
        ),
        const Gap(AppSpacing.lg),
        Text(
          'No providers found',
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const Gap(AppSpacing.sm),
        Text(
          'Create git providers and registry accounts to access private sources.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
