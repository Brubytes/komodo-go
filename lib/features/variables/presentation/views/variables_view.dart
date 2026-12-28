import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group_list_view.dart';
import 'package:komodo_go/features/variables/data/models/variable.dart';
import 'package:komodo_go/features/variables/presentation/providers/variables_provider.dart';
import 'package:komodo_go/features/variables/presentation/widgets/variable_editor_sheet.dart';
import 'package:material_ui/material_ui.dart';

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
      appBar: MainAppBar(
        title: 'Variables',
        icon: AppIcons.key,
        actions: [
          IconButton(
            key: const ValueKey('variables_add'),
            tooltip: 'Add variable',
            icon: const Icon(AppIcons.add),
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
          ),
        ],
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
              skeletonBuilder: (_) => const ResourceCardSkeletonList(
                title: 'Variable key',
                subtitle: 'Description or value',
              ),
              builder: (context, variables) {
                if (variables.isEmpty) {
                  return const _EmptyState();
                }

                return RowGroupListView<KomodoVariable>(
                  items: variables,
                  idOf: (variable) => variable.name,
                  intro: _intro,
                  itemBuilder: (context, variable) => _VariableTile(
                    variable: variable,
                    onEdit: () async {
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

    return ResourceCard(
      icon: variable.isSecret ? AppIcons.lock : AppIcons.key,
      iconColor: scheme.primary,
      title: variable.name,
      details: subtitle == null && !variable.isSecret
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (subtitle != null)
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                if (variable.isSecret) _secretValueRow(context),
              ],
            ),
      pills: [if (variable.isSecret) const TextPill(label: 'Secret')],
      menuBuilder: () => editDeleteMenu(onEdit: onEdit, onDelete: onDelete),
      onTap: onEdit,
    );
  }
}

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
