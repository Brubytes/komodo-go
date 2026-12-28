import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/app_floating_action_button.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/variables/data/models/variable.dart';
import 'package:komodo_go/features/variables/presentation/providers/variables_provider.dart';
import 'package:komodo_go/features/variables/presentation/widgets/variable_editor_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

class VariablesView extends ConsumerStatefulWidget {
  const VariablesView({super.key});

  @override
  ConsumerState<VariablesView> createState() => _VariablesViewState();
}

class _VariablesViewState extends ConsumerState<VariablesView> {
  late final _intro = AppListIntro();

  @override
  Widget build(BuildContext context) {
    final variablesAsync = ref.watch(variablesProvider);
    final actionsState = ref.watch(variableActionsProvider);

    return Scaffold(
      appBar: const MainAppBar(
        title: 'Variables',
        icon: AppIcons.key,
      ),
      floatingActionButton: AppSecondaryFab.extended(
        onPressed: actionsState.isLoading
            ? null
            : () async {
                final result = await VariableEditorSheet.show(
                  context,

                  onSubmit: (result) async {
                    final ok = await ref
                        .read(variableActionsProvider.notifier)
                        .create(
                          name: result.name,
                          value: result.value,
                          description: result.description,
                          isSecret: result.isSecret,
                        );
                    if (ok) return null;
                    return ref
                            .read(variableActionsProvider)
                            .asError
                            ?.error
                            .toString() ??
                        'Failed to create variable';
                  },
                );
                if (result == null || !context.mounted) return;
                AppSnackBar.show(
                  context,
                  'Variable created',
                  tone: AppSnackBarTone.success,
                );
              },
        icon: const Icon(AppIcons.add),
        label: const Text('Add'),
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: () => refreshProviders(ref, [variablesProvider.future]),
            child: AsyncContent<List<KomodoVariable>>(
              value: variablesAsync,
              fill: true,
              showProgress: false,
              errorTitle: 'Failed to load variables',
              onRetry: () => ref.invalidate(variablesProvider),
              skeletonBuilder: (_) => const _VariablesSkeletonList(),
              builder: (context, variables) {
                if (variables.isEmpty) {
                  return const _EmptyState();
                }

                return ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  itemCount: variables.length,
                  separatorBuilder: (_, _) => const Gap(AppSpacing.md),
                  itemBuilder: (context, index) => _intro.wrap(
                    index,
                    _VariableTile(
                      variable: variables[index],
                      onEdit: () async {
                        final variable = variables[index];
                        final result = await VariableEditorSheet.show(
                          context,
                          initial: variable,
                          onSubmit: (result) async {
                            final ok = await ref
                                .read(variableActionsProvider.notifier)
                                .update(
                                  original: variable,
                                  value: result.value,
                                  description: result.description,
                                  isSecret: result.isSecret,
                                );
                            if (ok) return null;
                            return ref
                                    .read(variableActionsProvider)
                                    .asError
                                    ?.error
                                    .toString() ??
                                'Failed to update variable';
                          },
                        );
                        if (result == null || !context.mounted) return;
                        AppSnackBar.show(
                          context,
                          'Variable updated',
                          tone: AppSnackBarTone.success,
                        );
                      },
                      onDelete: () async {
                        final variable = variables[index];
                        final confirmed = await confirmDestructive(
                          context,
                          title: 'Delete variable',
                          message: 'Delete "${variable.name}"?',
                          confirmLabel: 'Delete',
                        );
                        if (!confirmed) return;
                        if (!context.mounted) return;

                        final ok = await ref
                            .read(variableActionsProvider.notifier)
                            .delete(variable.name);

                        if (!context.mounted) return;
                        AppSnackBar.show(
                          context,
                          ok ? 'Variable deleted' : 'Failed to delete variable',
                          tone: ok
                              ? AppSnackBarTone.success
                              : AppSnackBarTone.error,
                        );
                      },
                    ),
                    id: variables[index].name,
                  ),
                );
              },
            ),
          ),
          ActionBusyOverlay(busy: actionsState.isLoading),
        ],
      ),
    );
  }
}

class _VariableTile extends StatefulWidget {
  const _VariableTile({
    required this.variable,
    required this.onEdit,
    required this.onDelete,
  });

  final KomodoVariable variable;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<_VariableTile> createState() => _VariableTileState();
}

class _VariableTileState extends State<_VariableTile> {
  var _revealed = false;

  KomodoVariable get variable => widget.variable;
  VoidCallback get onEdit => widget.onEdit;
  VoidCallback get onDelete => widget.onDelete;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: variable.value));
    if (!mounted) return;
    AppSnackBar.show(context, 'Value copied');
  }

  Widget _secretValueRow(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            _revealed ? variable.value : '••••••••',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        IconButton(
          tooltip: _revealed ? 'Hide value' : 'Reveal value',
          visualDensity: VisualDensity.compact,
          icon: Icon(_revealed ? AppIcons.eyeOff : AppIcons.eye, size: 18),
          onPressed: () => setState(() => _revealed = !_revealed),
        ),
        IconButton(
          tooltip: 'Copy value',
          visualDensity: VisualDensity.compact,
          icon: const Icon(AppIcons.copy, size: 18),
          onPressed: _copy,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final description = variable.description.trim();
    final subtitle = description.isNotEmpty
        ? description
        : (variable.isSecret ? null : 'Value: ${variable.value}');

    final cardRadius = BorderRadius.circular(AppTokens.radiusLg);

    return AppCardSurface(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        borderRadius: cardRadius,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(
            variable.isSecret ? AppIcons.lock : AppIcons.key,
            color: variable.isSecret ? scheme.tertiary : scheme.primary,
          ),
          title: Text(
            variable.name,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (subtitle != null)
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              if (variable.isSecret) _secretValueRow(context),
            ],
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (variable.isSecret) const TextPill(label: 'Secret'),
              const Gap(AppSpacing.sm),
              PopupMenuButton<_VariableAction>(
                onSelected: (action) {
                  switch (action) {
                    case _VariableAction.edit:
                      onEdit();
                    case _VariableAction.delete:
                      onDelete();
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _VariableAction.edit,
                    child: Row(
                      children: [
                        Icon(AppIcons.edit, color: scheme.primary, size: 18),
                        const Gap(AppSpacing.sm),
                        const Text('Edit'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: _VariableAction.delete,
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

class _VariablesSkeletonList extends StatelessWidget {
  const _VariablesSkeletonList();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Skeletonizer(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            for (var i = 0; i < 6; i++) ...[
              if (i > 0) const Gap(AppSpacing.md),
              AppCardSurface(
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
                            Text('Variable key', style: textTheme.titleSmall),
                            const Gap(AppSpacing.xs),
                            Text(
                              'Description or value',
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const Gap(AppSpacing.sm),
                      const Chip(label: Text('Secret')),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _VariableAction { edit, delete }

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        const Gap(48),
        Icon(
          AppIcons.key,
          size: 64,
          color: scheme.primary.withValues(alpha: 0.5),
        ),
        const Gap(AppSpacing.lg),
        Text(
          'No variables found',
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const Gap(AppSpacing.sm),
        Text(
          'Create global variables for interpolation in deployments/builds.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: scheme.onSurface.withValues(alpha: 0.7),
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
