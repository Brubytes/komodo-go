import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/app_floating_action_button.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/async/stale_data_banner.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/empty_error_state.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/providers/data/models/docker_registry_account.dart';
import 'package:komodo_go/features/providers/data/models/git_provider_account.dart';
import 'package:komodo_go/features/providers/presentation/providers/docker_registry_provider.dart';
import 'package:komodo_go/features/providers/presentation/providers/git_providers_provider.dart';
import 'package:komodo_go/features/providers/presentation/widgets/docker_registry_editor_sheet.dart';
import 'package:komodo_go/features/providers/presentation/widgets/git_provider_editor_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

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
      appBar: const MainAppBar(
        title: 'Providers',
        icon: AppIcons.repos,
      ),
      floatingActionButton: AppSecondaryFab.extended(
        onPressed: isBusy ? null : () => _createProvider(context, ref),
        icon: const Icon(AppIcons.add),
        label: const Text('Add'),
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
        const _SectionHeader(title: 'Git Providers'),
        const Gap(AppSpacing.sm),
        if (providers == null)
          ErrorStateView.fromError(
            title: 'Failed to load providers',
            error: providersAsync.error!,
            onRetry: () => ref.invalidate(gitProvidersProvider),
          )
        else if (providers.isEmpty)
          const _SectionHint(message: 'No git provider accounts yet.')
        else
          ..._buildCards(
            'git',
            providers.map(
              (provider) => (
                provider.id,
                _ProviderTile(
                  provider: provider,
                  onEdit: () => _editGitProvider(context, ref, provider),
                  onDelete: () => _deleteGitProvider(context, ref, provider),
                ),
              ),
            ),
          ),
        const Gap(20),
        const _SectionHeader(title: 'Registry Accounts'),
        const Gap(AppSpacing.sm),
        if (registries == null)
          ErrorStateView.fromError(
            title: 'Failed to load registries',
            error: registriesAsync.error!,
            onRetry: () => ref.invalidate(dockerRegistryAccountsProvider),
          )
        else if (registries.isEmpty)
          const _SectionHint(message: 'No registry accounts yet.')
        else
          ..._buildCards(
            'registry',
            registries.map(
              (registry) => (
                registry.id,
                _RegistryTile(
                  registry: registry,
                  onEdit: () => _editRegistry(context, ref, registry),
                  onDelete: () => _deleteRegistry(context, ref, registry),
                ),
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _buildCards(String group, Iterable<(String, Widget)> tiles) {
    final items = <Widget>[];
    var index = 0;
    for (final (id, tile) in tiles) {
      items.add(_intro.wrap(index, tile, id: '$group/$id'));
      index += 1;
      items.add(const Gap(AppSpacing.md));
    }
    if (items.isNotEmpty) {
      items.removeLast();
    }
    return items;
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

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Skeletonizer(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Git Providers', style: textTheme.titleSmall),
            const Gap(AppSpacing.sm),
            ...List.generate(
              3,
              (_) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: AppCardSurface(
                  padding: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const CircleAvatar(radius: 16),
                        const Gap(AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Provider name',
                                style: textTheme.titleSmall,
                              ),
                              const Gap(AppSpacing.xs),
                              Text(
                                'Username • Host',
                                style: textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const Gap(AppSpacing.sm),
                        const Chip(label: Text('Active')),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const Gap(AppSpacing.sm),
            Text('Registry Accounts', style: textTheme.titleSmall),
            const Gap(AppSpacing.sm),
            ...List.generate(
              3,
              (_) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: AppCardSurface(
                  padding: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const CircleAvatar(radius: 16),
                        const Gap(AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Registry name',
                                style: textTheme.titleSmall,
                              ),
                              const Gap(AppSpacing.xs),
                              Text(
                                'Username • Host',
                                style: textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const Gap(AppSpacing.sm),
                        const Chip(label: Text('Active')),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _ProviderAction { edit, delete }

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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Row(
        children: [
          Text(
            title,
            style: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: scheme.onSurfaceVariant,
              letterSpacing: 0.1,
            ),
          ),
          const Spacer(),
          Container(
            width: 34,
            height: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.6),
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
        horizontal: AppSpacing.sm,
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

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({
    required this.provider,
    required this.onEdit,
    required this.onDelete,
  });

  final GitProviderAccount provider;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = '${provider.username}@${provider.domain}';

    final cardRadius = BorderRadius.circular(AppTokens.radiusLg);

    return AppCardSurface(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        borderRadius: cardRadius,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            ),
            child: Icon(AppIcons.repos, color: scheme.primary, size: 18),
          ),
          title: Text(
            provider.domain,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextPill(label: provider.https ? 'HTTPS' : 'HTTP'),
              const Gap(AppSpacing.xs),
              PopupMenuButton<_ProviderAction>(
                onSelected: (action) {
                  switch (action) {
                    case _ProviderAction.edit:
                      onEdit();
                    case _ProviderAction.delete:
                      onDelete();
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _ProviderAction.edit,
                    child: Row(
                      children: [
                        Icon(AppIcons.edit, color: scheme.primary, size: 18),
                        const Gap(AppSpacing.sm),
                        const Text('Edit'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: _ProviderAction.delete,
                    child: Row(
                      children: [
                        Icon(AppIcons.delete, color: scheme.error, size: 18),
                        const Gap(AppSpacing.sm),
                        const Text('Delete'),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          onTap: onEdit,
        ),
      ),
    );
  }
}

class _RegistryTile extends StatelessWidget {
  const _RegistryTile({
    required this.registry,
    required this.onEdit,
    required this.onDelete,
  });

  final DockerRegistryAccount registry;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = '${registry.username}@${registry.domain}';

    final cardRadius = BorderRadius.circular(AppTokens.radiusLg);

    return AppCardSurface(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        borderRadius: cardRadius,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: scheme.tertiary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            ),
            child: Icon(AppIcons.package, color: scheme.tertiary, size: 18),
          ),
          title: Text(
            registry.domain,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: PopupMenuButton<_ProviderAction>(
            onSelected: (action) {
              switch (action) {
                case _ProviderAction.edit:
                  onEdit();
                case _ProviderAction.delete:
                  onDelete();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _ProviderAction.edit,
                child: Row(
                  children: [
                    Icon(AppIcons.edit, color: scheme.primary, size: 18),
                    const Gap(AppSpacing.sm),
                    const Text('Edit'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _ProviderAction.delete,
                child: Row(
                  children: [
                    Icon(AppIcons.delete, color: scheme.error, size: 18),
                    const Gap(AppSpacing.sm),
                    const Text('Delete'),
                  ],
                ),
              ),
            ],
          ),
          onTap: onEdit,
        ),
      ),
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
