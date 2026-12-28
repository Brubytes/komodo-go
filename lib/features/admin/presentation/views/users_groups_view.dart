import 'dart:async';

import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/utils/relative_time.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/segmented/app_segmented_control.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/admin/data/models/admin_models.dart';
import 'package:komodo_go/features/admin/presentation/providers/admin_provider.dart';
import 'package:komodo_go/features/admin/presentation/widgets/admin_access.dart';
import 'package:material_ui/material_ui.dart';

enum _UsersGroupsTab { users, groups }

class UsersGroupsView extends ConsumerStatefulWidget {
  const UsersGroupsView({super.key});

  @override
  ConsumerState<UsersGroupsView> createState() => _UsersGroupsViewState();
}

class _UsersGroupsViewState extends ConsumerState<UsersGroupsView> {
  _UsersGroupsTab _tab = _UsersGroupsTab.users;

  @override
  Widget build(BuildContext context) {
    final usersAsync = ref.watch(adminUsersProvider);
    final groupsAsync = ref.watch(adminUserGroupsProvider);
    final busy = ref.watch(adminActionsProvider).isLoading;

    String label(String title, int? count) =>
        count == null ? title : '$title ($count)';

    return Scaffold(
      appBar: MainAppBar(
        title: 'Users & Groups',
        icon: AppIcons.users,
        actions: [
          IconButton(
            tooltip: _tab == _UsersGroupsTab.users
                ? 'New service user'
                : 'New group',
            icon: const Icon(AppIcons.add),
            onPressed: busy
                ? null
                : () => unawaited(
                    _tab == _UsersGroupsTab.users
                        ? _createServiceUser()
                        : _createGroup(),
                  ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref
            ..invalidate(adminUsersProvider)
            ..invalidate(adminUserGroupsProvider);
          await Future.wait([
            ref.read(adminUsersProvider.future),
            ref.read(adminUserGroupsProvider.future),
          ]);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            AppSegmentedControl<_UsersGroupsTab>(
              segments: [
                AppSegmentOption(
                  value: _UsersGroupsTab.users,
                  label: label('Users', usersAsync.value?.length),
                ),
                AppSegmentOption(
                  value: _UsersGroupsTab.groups,
                  label: label('Groups', groupsAsync.value?.length),
                ),
              ],
              value: _tab,
              onChanged: (tab) => setState(() => _tab = tab),
            ),
            const Gap(AppSpacing.md),
            if (_tab == _UsersGroupsTab.users)
              adminRequiredNoticeFor(usersAsync) ??
                  AsyncContent<List<KomodoUser>>(
                    value: usersAsync,
                    errorTitle: 'Could not load users',
                    onRetry: () => ref.invalidate(adminUsersProvider),
                    skeletonBuilder: (_) => const DetailTabSkeleton(count: 2),
                    builder: (context, users) {
                      if (users.isEmpty) {
                        return const _AdminEmptyNotice(
                          icon: AppIcons.users,
                          message: 'No users found.',
                        );
                      }
                      return Column(
                        children: [
                          for (final user in users) ...[
                            _UserCard(
                              user: user,
                              onTap: () => _openUserSheet(user),
                            ),
                            const Gap(AppSpacing.sm),
                          ],
                        ],
                      );
                    },
                  )
            else
              adminRequiredNoticeFor(groupsAsync) ??
                  AsyncContent<List<KomodoUserGroup>>(
                    value: groupsAsync,
                    errorTitle: 'Could not load user groups',
                    onRetry: () => ref.invalidate(adminUserGroupsProvider),
                    skeletonBuilder: (_) => const DetailTabSkeleton(count: 2),
                    builder: (context, groups) {
                      if (groups.isEmpty) {
                        return const _AdminEmptyNotice(
                          icon: AppIcons.users,
                          message: 'No user groups yet. Tap + to create a permission group.',
                        );
                      }
                      return Column(
                        children: [
                          for (final group in groups) ...[
                            _GroupCard(
                              group: group,
                              onDelete: busy
                                  ? null
                                  : () => unawaited(_deleteGroup(group)),
                            ),
                            const Gap(AppSpacing.sm),
                          ],
                        ],
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }

  Future<void> _createServiceUser() async {
    final result = await showDialog<({String username, String description})>(
      context: context,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (_) => const _CreateServiceUserDialog(),
    );
    if (result == null || !mounted) return;
    final created = await ref
        .read(adminActionsProvider.notifier)
        .createServiceUser(
          username: result.username,
          description: result.description,
        );
    if (!mounted) return;
    _feedback(
      created != null,
      'Created service user "${result.username}"',
      'Failed to create service user',
    );
  }

  Future<void> _createGroup() async {
    final name = await showDialog<String>(
      context: context,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (_) => const _SingleTextDialog(
        title: 'Create user group',
        label: 'Group name',
        hint: 'e.g. operators',
        confirmLabel: 'Create',
      ),
    );
    if (name == null || !mounted) return;
    final created = await ref
        .read(adminActionsProvider.notifier)
        .createUserGroup(name);
    if (!mounted) return;
    _feedback(
      created != null,
      'Created group "$name"',
      'Failed to create group',
    );
  }

  Future<void> _deleteGroup(KomodoUserGroup group) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete group?',
      message:
          'Remove user group "${group.name}"? Group-level permissions will be revoked.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    final ok = await ref
        .read(adminActionsProvider.notifier)
        .deleteUserGroup(group.id);
    if (!mounted) return;
    _feedback(ok, 'Deleted group "${group.name}"', 'Failed to delete group');
  }

  void _openUserSheet(KomodoUser user) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _UserDetailSheet(userId: user.id, initialUser: user),
    );
  }

  void _feedback(bool ok, String success, String fallbackError) {
    if (ok) {
      AppSnackBar.show(context, success, tone: AppSnackBarTone.success);
      return;
    }
    final err = ref.read(adminActionsProvider).asError?.error;
    AppSnackBar.show(
      context,
      err != null ? 'Failed: $err' : fallbackError,
      tone: AppSnackBarTone.error,
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({required this.user, required this.onTap});

  final KomodoUser user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AppCardSurface(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  user.isServiceUser ? AppIcons.key : AppIcons.user,
                  size: 18,
                  color: scheme.primary,
                ),
              ),
              const Gap(AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.username,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Gap(4),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xxs,
                      children: [
                        if (user.superAdmin)
                          const TextPill(
                            label: 'Super Admin',
                            tone: PillTone.warning,
                          )
                        else if (user.admin)
                          const TextPill(
                            label: 'Admin',
                            tone: PillTone.success,
                          ),
                        TextPill(label: user.configType),
                        if (!user.enabled)
                          const TextPill(
                            label: 'Disabled',
                            tone: PillTone.alert,
                          ),
                      ],
                    ),
                    if (user.serviceDescription.isNotEmpty) ...[
                      const Gap(4),
                      Text(
                        user.serviceDescription,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(AppIcons.chevron, size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group, required this.onDelete});

  final KomodoUserGroup group;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return AppCardSurface(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(AppIcons.users, size: 18, color: scheme.primary),
          ),
          const Gap(AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.name,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Gap(4),
                Wrap(
                  spacing: AppSpacing.xs,
                  children: [
                    ValuePill(label: 'Members', value: '${group.users.length}'),
                    if (group.everyone)
                      const TextPill(label: 'Everyone', tone: PillTone.success),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Delete group',
            icon: Icon(AppIcons.delete, size: 18, color: scheme.error),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

class _UserDetailSheet extends ConsumerWidget {
  const _UserDetailSheet({required this.userId, required this.initialUser});

  final String userId;
  final KomodoUser initialUser;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(adminUsersProvider).value;
    final user =
        users?.firstWhere(
          (u) => u.id == userId,
          orElse: () => initialUser,
        ) ??
        initialUser;
    final busy = ref.watch(adminActionsProvider).isLoading;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  ),
                  child: Icon(
                    user.isServiceUser ? AppIcons.key : AppIcons.user,
                    color: scheme.primary,
                  ),
                ),
                const Gap(AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.username,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${user.configType} account',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!user.superAdmin)
                  IconButton(
                    tooltip: 'Delete user',
                    icon: Icon(AppIcons.delete, color: scheme.error),
                    onPressed: busy
                        ? null
                        : () => unawaited(_deleteUser(context, ref, user)),
                  ),
              ],
            ),
            const Gap(AppSpacing.md),
            DetailSubCard(
              title: 'Permissions',
              icon: AppIcons.shield,
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enabled'),
                    subtitle: const Text('Allow user to authenticate'),
                    value: user.enabled,
                    onChanged: user.superAdmin || busy
                        ? null
                        : (v) => unawaited(_setEnabled(context, ref, user, v)),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Admin'),
                    subtitle: const Text(
                      'Full administrative access across resources',
                    ),
                    value: user.admin,
                    onChanged: user.superAdmin || busy
                        ? null
                        : (v) => unawaited(_setAdmin(context, ref, user, v)),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Create servers'),
                    value: user.createServerPermissions,
                    onChanged: user.superAdmin || busy
                        ? null
                        : (v) => unawaited(
                            _applyChange(
                              context,
                              ref,
                              ref
                                  .read(adminActionsProvider.notifier)
                                  .updateUserBasePermissions(
                                    userId: user.id,
                                    createServerPermissions: v,
                                  ),
                              'Failed to update server permission',
                            ),
                          ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Create builds'),
                    value: user.createBuildPermissions,
                    onChanged: user.superAdmin || busy
                        ? null
                        : (v) => unawaited(
                            _applyChange(
                              context,
                              ref,
                              ref
                                  .read(adminActionsProvider.notifier)
                                  .updateUserBasePermissions(
                                    userId: user.id,
                                    createBuildPermissions: v,
                                  ),
                              'Failed to update build permission',
                            ),
                          ),
                  ),
                ],
              ),
            ),
            if (user.isServiceUser) ...[
              const Gap(AppSpacing.md),
              _ServiceUserApiKeysCard(userId: user.id),
            ],
          ],
        );
      },
    );
  }

  Future<void> _setEnabled(
    BuildContext context,
    WidgetRef ref,
    KomodoUser user,
    bool enabled,
  ) async {
    if (!enabled) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Disable user?',
        message:
            '"${user.username}" will no longer be able to sign in or use API keys.',
        confirmLabel: 'Disable',
      );
      if (!confirmed || !context.mounted) return;
    }
    await _applyChange(
      context,
      ref,
      ref
          .read(adminActionsProvider.notifier)
          .updateUserBasePermissions(userId: user.id, enabled: enabled),
      enabled ? 'Failed to enable user' : 'Failed to disable user',
    );
  }

  Future<void> _setAdmin(
    BuildContext context,
    WidgetRef ref,
    KomodoUser user,
    bool admin,
  ) async {
    if (!admin) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Remove admin?',
        message:
            '"${user.username}" will lose administrative access across all resources.',
        confirmLabel: 'Remove admin',
      );
      if (!confirmed || !context.mounted) return;
    }
    await _applyChange(
      context,
      ref,
      ref
          .read(adminActionsProvider.notifier)
          .updateUserAdmin(userId: user.id, admin: admin),
      admin ? 'Failed to grant admin' : 'Failed to remove admin',
    );
  }

  /// Awaits [request] and shows an error dialog when it fails.
  Future<void> _applyChange(
    BuildContext context,
    WidgetRef ref,
    Future<bool> request,
    String fallbackError,
  ) async {
    final ok = await request;
    if (ok || !context.mounted) return;
    _showActionError(context, ref, fallbackError);
  }

  Future<void> _deleteUser(
    BuildContext context,
    WidgetRef ref,
    KomodoUser user,
  ) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete user?',
      message: 'Permanently delete user "${user.username}" and all API keys?',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !context.mounted) return;
    final ok = await ref
        .read(adminActionsProvider.notifier)
        .deleteUser(user.id);
    if (!context.mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      AppSnackBar.show(
        context,
        'Deleted user "${user.username}"',
        tone: AppSnackBarTone.success,
      );
    } else {
      _showActionError(context, ref, 'Failed to delete user');
    }
  }
}

class _ServiceUserApiKeysCard extends ConsumerWidget {
  const _ServiceUserApiKeysCard({required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keysAsync = ref.watch(serviceUserApiKeysProvider(userId));
    final scheme = Theme.of(context).colorScheme;

    return DetailSubCard(
      title: 'Service API Keys',
      icon: AppIcons.key,
      trailing: TextButton.icon(
        onPressed: () => unawaited(_createKey(context, ref)),
        icon: const Icon(AppIcons.add, size: 16),
        label: const Text('New'),
      ),
      child: AsyncContent<List<ServiceUserApiKey>>(
        value: keysAsync,
        errorTitle: 'Could not load API keys',
        onRetry: () => ref.invalidate(serviceUserApiKeysProvider(userId)),
        showProgress: false,
        skeletonBuilder: (_) => const DetailTabSkeleton(count: 1),
        builder: (context, keys) {
          if (keys.isEmpty) {
            return Text(
              'No API keys generated for this service user.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            );
          }
          return Column(
            children: [
              for (final apiKey in keys)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(apiKey.name.isNotEmpty ? apiKey.name : 'Unnamed'),
                  subtitle: Text(
                    '${apiKey.key}${apiKey.createdAt > 0 ? ' · ${formatTimeAgo(apiKey.createdAt)}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: 'Revoke API key',
                    icon: Icon(AppIcons.delete, size: 18, color: scheme.error),
                    onPressed: () => unawaited(
                      _deleteKey(context, ref, apiKey),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _createKey(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(
      context: context,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (_) => const _SingleTextDialog(
        title: 'Create API key',
        label: 'Key name',
        hint: 'e.g. ci-deploy',
        confirmLabel: 'Create',
      ),
    );
    if (name == null || !context.mounted) return;
    final secret = await ref
        .read(adminActionsProvider.notifier)
        .createApiKeyForServiceUser(userId: userId, name: name);
    if (!context.mounted) return;
    if (secret == null) {
      _showActionError(context, ref, 'Failed to create API key');
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (dialogContext) => AlertDialog(
        title: const Text('API key created'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Copy the secret now. It will not be shown again.',
            ),
            const Gap(AppSpacing.md),
            DetailCodeBlock(
              code: 'Key: ${secret.key}\nSecret: ${secret.secret}',
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(
                  text:
                      'KOMODO_API_KEY=${secret.key}\nKOMODO_API_SECRET=${secret.secret}',
                ),
              );
              if (dialogContext.mounted) {
                AppSnackBar.show(
                  dialogContext,
                  'Copied credentials',
                  tone: AppSnackBarTone.success,
                );
              }
            },
            icon: const Icon(AppIcons.copy, size: 16),
            label: const Text('Copy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteKey(
    BuildContext context,
    WidgetRef ref,
    ServiceUserApiKey apiKey,
  ) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Revoke API key?',
      message: 'Revoke "${apiKey.name}"? Clients using this key will fail.',
      confirmLabel: 'Revoke',
    );
    if (!confirmed || !context.mounted) return;
    final ok = await ref
        .read(adminActionsProvider.notifier)
        .deleteApiKeyForServiceUser(userId: userId, key: apiKey.key);
    if (!context.mounted) return;
    if (ok) {
      AppSnackBar.show(
        context,
        'Revoked API key "${apiKey.name}"',
        tone: AppSnackBarTone.success,
      );
    } else {
      _showActionError(context, ref, 'Failed to revoke API key');
    }
  }
}

/// Shows the last admin action error, or [fallback] when none is recorded.
///
/// A dialog, because the user sheet would cover a snackbar.
void _showActionError(BuildContext context, WidgetRef ref, String fallback) {
  final err = ref.read(adminActionsProvider).asError?.error;
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(fallback),
      content: err == null ? null : Text('$err'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

class _AdminEmptyNotice extends StatelessWidget {
  const _AdminEmptyNotice({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppCardSurface(
      child: Row(
        children: [
          Icon(icon, color: scheme.onSurfaceVariant, size: 20),
          const Gap(AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SingleTextDialog extends StatefulWidget {
  const _SingleTextDialog({
    required this.title,
    required this.label,
    required this.hint,
    required this.confirmLabel,
  });

  final String title;
  final String label;
  final String hint;
  final String confirmLabel;

  @override
  State<_SingleTextDialog> createState() => _SingleTextDialogState();
}

class _SingleTextDialogState extends State<_SingleTextDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = 'Required');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          errorText: _error,
        ),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}

class _CreateServiceUserDialog extends StatefulWidget {
  const _CreateServiceUserDialog();

  @override
  State<_CreateServiceUserDialog> createState() =>
      _CreateServiceUserDialogState();
}

class _CreateServiceUserDialogState extends State<_CreateServiceUserDialog> {
  final _usernameController = TextEditingController();
  final _descriptionController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _usernameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _submit() {
    final username = _usernameController.text.trim();
    if (username.isEmpty) {
      setState(() => _error = 'Enter a username');
      return;
    }
    Navigator.of(context).pop((
      username: username,
      description: _descriptionController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create service user'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _usernameController,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Username',
              hintText: 'e.g. ci-bot',
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const Gap(AppSpacing.sm),
          TextField(
            controller: _descriptionController,
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
              hintText: 'Used by deployment pipelines',
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Create')),
      ],
    );
  }
}
