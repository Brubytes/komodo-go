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
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/admin/data/models/admin_models.dart';
import 'package:komodo_go/features/admin/presentation/providers/admin_provider.dart';
import 'package:komodo_go/features/admin/presentation/widgets/admin_access.dart';
import 'package:material_ui/material_ui.dart';

class OnboardingKeysView extends ConsumerWidget {
  const OnboardingKeysView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keysAsync = ref.watch(onboardingKeysProvider);
    final coreInfoAsync = ref.watch(komodoCoreInfoProvider);
    final busy = ref.watch(adminActionsProvider).isLoading;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: MainAppBar(
        title: 'Onboarding & Keys',
        icon: AppIcons.key,
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'New onboarding key',
            icon: const Icon(AppIcons.add),
            onPressed: busy ? null : () => unawaited(_createKey(context, ref)),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref
            ..invalidate(onboardingKeysProvider)
            ..invalidate(komodoCoreInfoProvider);
          await Future.wait([
            ref.read(onboardingKeysProvider.future),
            ref.read(komodoCoreInfoProvider.future),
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
            if (coreInfoAsync.value?.publicKey.isNotEmpty ?? false) ...[
              DetailSubCard(
                title: 'Core public key',
                icon: AppIcons.shield,
                trailing: IconButton(
                  tooltip: 'Copy public key',
                  icon: const Icon(AppIcons.copy, size: 18),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: coreInfoAsync.value!.publicKey),
                    );
                    if (context.mounted) {
                      AppSnackBar.show(
                        context,
                        'Copied Core public key',
                        tone: AppSnackBarTone.success,
                      );
                    }
                  },
                ),
                child: DetailCodeBlock(code: coreInfoAsync.value!.publicKey),
              ),
              const Gap(AppSpacing.md),
            ],
            DetailSubCard(
              title: 'Server key rotation',
              icon: AppIcons.refresh,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Rotate Ed25519 keys across all connected Periphery agents.',
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Gap(AppSpacing.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonalIcon(
                      onPressed: busy
                          ? null
                          : () => unawaited(_rotateAllKeys(context, ref)),
                      icon: const Icon(AppIcons.refresh, size: 16),
                      label: const Text('Rotate all server keys'),
                    ),
                  ),
                ],
              ),
            ),
            const Gap(AppSpacing.md),
            Text(
              'ONBOARDING KEYS',
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
              ),
            ),
            const Gap(AppSpacing.sm),
            adminRequiredNoticeFor(keysAsync) ??
                AsyncContent<List<OnboardingKey>>(
                  value: keysAsync,
                  errorTitle: 'Could not load onboarding keys',
                  onRetry: () => ref.invalidate(onboardingKeysProvider),
                  skeletonBuilder: (_) => const DetailTabSkeleton(count: 2),
                  builder: (context, keys) {
                    if (keys.isEmpty) {
                      return AppCardSurface(
                        child: Row(
                          children: [
                            Icon(AppIcons.key, color: scheme.onSurfaceVariant),
                            const Gap(AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'No onboarding keys yet. Tap + to create a Periphery onboarding key.',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    return Column(
                      children: [
                        for (final key in keys) ...[
                          _OnboardingKeyCard(
                            item: key,
                            busy: busy,
                            onToggle: (enabled) => unawaited(
                              _toggleKey(context, ref, key, enabled),
                            ),
                            onDelete: () => unawaited(
                              _deleteKey(context, ref, key),
                            ),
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

  Future<void> _createKey(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<({String name, bool createBuilder})>(
      context: context,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (_) => const _CreateOnboardingKeyDialog(),
    );
    if (result == null || !context.mounted) return;
    final created = await ref
        .read(adminActionsProvider.notifier)
        .createOnboardingKey(
          name: result.name,
          createBuilder: result.createBuilder,
        );
    if (!context.mounted) return;
    if (created == null) {
      final err = ref.read(adminActionsProvider).asError?.error;
      AppSnackBar.show(
        context,
        err != null ? 'Failed: $err' : 'Failed to create onboarding key',
        tone: AppSnackBarTone.error,
      );
      return;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (dialogContext) => AlertDialog(
        title: const Text('Onboarding key created'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Save this private onboarding key now. Pass it via PERIPHERY_ONBOARDING_KEY on the new server — it will not be shown again.',
            ),
            const Gap(AppSpacing.md),
            DetailCodeBlock(code: created.privateKey),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: created.privateKey));
              if (dialogContext.mounted) {
                AppSnackBar.show(
                  dialogContext,
                  'Copied private onboarding key',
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

  Future<void> _toggleKey(
    BuildContext context,
    WidgetRef ref,
    OnboardingKey key,
    bool enabled,
  ) async {
    final ok = await ref
        .read(adminActionsProvider.notifier)
        .toggleOnboardingKey(publicKey: key.publicKey, enabled: enabled);
    if (ok || !context.mounted) return;
    final err = ref.read(adminActionsProvider).asError?.error;
    final fallback = enabled
        ? 'Failed to enable onboarding key'
        : 'Failed to disable onboarding key';
    AppSnackBar.show(
      context,
      err != null ? 'Failed: $err' : fallback,
      tone: AppSnackBarTone.error,
    );
  }

  Future<void> _deleteKey(
    BuildContext context,
    WidgetRef ref,
    OnboardingKey key,
  ) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete onboarding key?',
      message:
          'Delete "${key.name.isNotEmpty ? key.name : key.shortPublicKey}"? New servers will no longer be able to onboard with this key.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !context.mounted) return;
    final ok = await ref
        .read(adminActionsProvider.notifier)
        .deleteOnboardingKey(key.publicKey);
    if (!context.mounted) return;
    AppSnackBar.show(
      context,
      ok ? 'Onboarding key deleted' : 'Failed to delete onboarding key',
      tone: ok ? AppSnackBarTone.success : AppSnackBarTone.error,
    );
  }

  Future<void> _rotateAllKeys(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Rotate all server keys?',
      message: 'Rotate private/public key pairs for every connected server on this Komodo Core instance?',
      confirmLabel: 'Rotate all',
    );
    if (!confirmed || !context.mounted) return;
    final ok = await ref
        .read(adminActionsProvider.notifier)
        .rotateAllServerKeys();
    if (!context.mounted) return;
    AppSnackBar.show(
      context,
      ok ? 'Server key rotation triggered' : 'Failed to rotate server keys',
      tone: ok ? AppSnackBarTone.success : AppSnackBarTone.error,
    );
  }
}

class _OnboardingKeyCard extends StatelessWidget {
  const _OnboardingKeyCard({
    required this.item,
    required this.busy,
    required this.onToggle,
    required this.onDelete,
  });

  final OnboardingKey item;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AppCardSurface(
      radius: 18,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name.isNotEmpty ? item.name : 'Unnamed key',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Gap(2),
                    Text(
                      item.shortPublicKey,
                      style: textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: item.enabled,
                onChanged: busy ? null : onToggle,
              ),
              IconButton(
                tooltip: 'Delete onboarding key',
                icon: Icon(AppIcons.delete, size: 18, color: scheme.error),
                onPressed: busy ? null : onDelete,
              ),
            ],
          ),
          const Gap(AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              TextPill(
                label: item.enabled ? 'Enabled' : 'Disabled',
                tone: item.enabled ? PillTone.success : PillTone.neutral,
              ),
              ValuePill(label: 'Onboarded', value: '${item.onboarded.length}'),
              if (item.createBuilder) const TextPill(label: 'Auto builder'),
              if (item.createdAt > 0)
                ValuePill(
                  label: 'Created',
                  value: formatTimeAgo(item.createdAt),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CreateOnboardingKeyDialog extends StatefulWidget {
  const _CreateOnboardingKeyDialog();

  @override
  State<_CreateOnboardingKeyDialog> createState() =>
      _CreateOnboardingKeyDialogState();
}

class _CreateOnboardingKeyDialogState
    extends State<_CreateOnboardingKeyDialog> {
  final _nameController = TextEditingController();
  var _createBuilder = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a key name');
      return;
    }
    Navigator.of(context).pop((name: name, createBuilder: _createBuilder));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New onboarding key'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Key name',
              hintText: 'e.g. prod-eu-nodes',
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          const Gap(AppSpacing.xs),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Create matching Builder'),
            value: _createBuilder,
            onChanged: (v) => setState(() => _createBuilder = v),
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
