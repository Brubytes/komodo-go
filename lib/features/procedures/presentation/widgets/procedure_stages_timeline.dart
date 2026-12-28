import 'dart:convert';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/empty_state_view.dart';
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/procedures/data/models/procedure_execution_catalog.dart';
import 'package:komodo_go/features/procedures/presentation/widgets/procedure_execution_editor_sheet.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_option.dart';
import 'package:komodo_go/shared/resources/models/resource_ref.dart';
import 'package:komodo_go/shared/resources/providers/resource_name_resolver_provider.dart';
import 'package:material_ui/material_ui.dart';

/// Resolves a human readable name for an execution target.
// ignore: specify_nonobvious_property_types
final executionTargetNameProvider = FutureProvider.autoDispose
    .family<String?, ResourceRef>((ref, target) {
      return ref.watch(resourceNameResolverProvider)(target);
    });

/// Parameter keys that reference a target resource, in lookup order.
const _targetKeys = <String, ResourceKind>{
  'stack': ResourceKind.stacks,
  'deployment': ResourceKind.deployments,
  'server': ResourceKind.servers,
  'build': ResourceKind.builds,
  'repo': ResourceKind.repos,
  'procedure': ResourceKind.procedures,
  'action': ResourceKind.actions,
  'sync': ResourceKind.syncs,
  'alerter': ResourceKind.alerters,
};

/// Splits an execution payload into its type and target reference.
({String type, ResourceRef? target, String? rawTarget, int? sleepDurationMs})
parseExecution(Object? execution) {
  if (execution is! Map) {
    return (
      type: 'Execution',
      target: null,
      rawTarget: null,
      sleepDurationMs: null,
    );
  }
  final type = execution['type']?.toString() ?? 'Execution';
  final params = execution['params'];
  if (params is Map) {
    final duration = params['duration_ms'];
    final sleepMs = duration is int
        ? duration
        : (duration is num ? duration.toInt() : null);
    for (final entry in _targetKeys.entries) {
      final value = params[entry.key];
      if (value is String && value.trim().isNotEmpty) {
        return (
          type: type,
          target: ResourceRef(kind: entry.value, id: value.trim()),
          rawTarget: value.trim(),
          sleepDurationMs: sleepMs,
        );
      }
    }
    return (
      type: type,
      target: null,
      rawTarget: null,
      sleepDurationMs: sleepMs,
    );
  }
  return (type: type, target: null, rawTarget: null, sleepDurationMs: null);
}

/// Interactive editor for procedure stages and executions.
///
/// Tracks dirty state against [initialStages] and serializes changes via
/// `buildStagesPayload` for `UpdateProcedure`.
class ProcedureStagesEditor extends StatefulWidget {
  const ProcedureStagesEditor({
    required this.initialStages,
    this.resourceOptions = const [],
    this.onDirtyChanged,
    super.key,
  });

  final List<ProcedureStage> initialStages;
  final List<ResourceOption> resourceOptions;
  final ValueChanged<bool>? onDirtyChanged;

  @override
  State<ProcedureStagesEditor> createState() => ProcedureStagesEditorState();
}

class ProcedureStagesEditorState extends State<ProcedureStagesEditor> {
  late List<ProcedureStage> _initial;
  late List<ProcedureStage> _stages;
  var _lastDirty = false;

  @override
  void initState() {
    super.initState();
    _initial = List<ProcedureStage>.from(widget.initialStages);
    _stages = List<ProcedureStage>.from(widget.initialStages);
  }

  @override
  void didUpdateWidget(covariant ProcedureStagesEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!procedureStagesEqual(widget.initialStages, oldWidget.initialStages) &&
        !isDirty) {
      resetTo(widget.initialStages);
    }
  }

  bool get isDirty => !procedureStagesEqual(_stages, _initial);

  List<Map<String, dynamic>> buildStagesPayload() =>
      serializeProcedureStages(_stages);

  void resetTo(List<ProcedureStage> stages) {
    setState(() {
      _initial = List<ProcedureStage>.from(stages);
      _stages = List<ProcedureStage>.from(stages);
    });
    _notifyDirtyIfChanged();
  }

  void _updateStages(void Function() mutate) {
    setState(mutate);
    _notifyDirtyIfChanged();
  }

  void _notifyDirtyIfChanged() {
    final dirty = isDirty;
    if (dirty == _lastDirty) return;
    _lastDirty = dirty;
    widget.onDirtyChanged?.call(dirty);
  }

  Future<void> _addStage() async {
    final name = await _promptStageName(
      context,
      title: 'Add stage',
      actionLabel: 'Add',
      initialValue: 'Stage ${_stages.length + 1}',
    );
    if (name == null || !mounted) return;
    _updateStages(() {
      _stages.add(ProcedureStage(name: name));
    });
  }

  Future<void> _renameStage(int index) async {
    final current = _stages[index];
    final name = await _promptStageName(
      context,
      title: 'Rename stage',
      actionLabel: 'Save',
      initialValue: current.name,
    );
    if (name == null || !mounted || index >= _stages.length) return;
    _updateStages(() {
      _stages[index] = _stages[index].copyWith(name: name);
    });
  }

  Future<void> _deleteStage(int index) async {
    final stage = _stages[index];
    if (stage.executions.isNotEmpty) {
      final confirmed = await confirmDestructive(
        context,
        title: 'Delete stage?',
        message:
            'Remove "${stage.name.isEmpty ? 'Stage ${index + 1}' : stage.name}" '
            'and its ${stage.executions.length} '
            '${stage.executions.length == 1 ? 'execution' : 'executions'}?',
        confirmLabel: 'Delete',
      );
      if (!confirmed || !mounted || index >= _stages.length) return;
    }
    _updateStages(() {
      _stages.removeAt(index);
    });
  }

  void _moveStage(int index, int delta) {
    final next = index + delta;
    if (next < 0 || next >= _stages.length) return;
    _updateStages(() {
      final item = _stages.removeAt(index);
      _stages.insert(next, item);
    });
  }

  void _toggleStageEnabled(int index, bool enabled) {
    _updateStages(() {
      _stages[index] = _stages[index].copyWith(enabled: enabled);
    });
  }

  Future<void> _addExecution(int stageIndex) async {
    final created = await ProcedureExecutionEditorSheet.show(
      context,
      resourceOptions: widget.resourceOptions,
    );
    if (created == null || !mounted || stageIndex >= _stages.length) return;
    _updateStages(() {
      final stage = _stages[stageIndex];
      _stages[stageIndex] = stage.copyWith(
        executions: [...stage.executions, created],
      );
    });
  }

  Future<void> _editExecution(int stageIndex, int execIndex) async {
    final stage = _stages[stageIndex];
    final updated = await ProcedureExecutionEditorSheet.show(
      context,
      resourceOptions: widget.resourceOptions,
      initial: stage.executions[execIndex],
    );
    if (updated == null || !mounted) return;
    if (stageIndex >= _stages.length ||
        execIndex >= _stages[stageIndex].executions.length) {
      return;
    }
    _updateStages(() {
      final list = List<EnabledExecution>.from(_stages[stageIndex].executions);
      list[execIndex] = updated;
      _stages[stageIndex] = _stages[stageIndex].copyWith(executions: list);
    });
  }

  void _toggleExecutionEnabled(int stageIndex, int execIndex, bool enabled) {
    _updateStages(() {
      final list = List<EnabledExecution>.from(_stages[stageIndex].executions);
      list[execIndex] = list[execIndex].copyWith(enabled: enabled);
      _stages[stageIndex] = _stages[stageIndex].copyWith(executions: list);
    });
  }

  void _moveExecution(int stageIndex, int execIndex, int delta) {
    final list = List<EnabledExecution>.from(_stages[stageIndex].executions);
    final next = execIndex + delta;
    if (next < 0 || next >= list.length) return;
    _updateStages(() {
      final item = list.removeAt(execIndex);
      list.insert(next, item);
      _stages[stageIndex] = _stages[stageIndex].copyWith(executions: list);
    });
  }

  void _deleteExecution(int stageIndex, int execIndex) {
    _updateStages(() {
      final list = List<EnabledExecution>.from(_stages[stageIndex].executions)
        ..removeAt(execIndex);
      _stages[stageIndex] = _stages[stageIndex].copyWith(executions: list);
    });
  }

  @override
  Widget build(BuildContext context) {
    final totalExecutions = _stages.fold<int>(
      0,
      (sum, stage) => sum + stage.executions.length,
    );

    if (_stages.isEmpty) {
      return Column(
        children: [
          const EmptyStateView.inline(
            icon: AppIcons.procedures,
            title: 'No stages configured',
            message:
                'Add stages to chain stacks, builds, actions, or server '
                'maintenance tasks in order.',
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            key: const ValueKey('procedure_add_stage_empty'),
            onPressed: _addStage,
            icon: const Icon(AppIcons.add),
            label: const Text('Add stage'),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${_stages.length} ${_stages.length == 1 ? 'stage' : 'stages'} '
                '· $totalExecutions '
                '${totalExecutions == 1 ? 'execution' : 'executions'}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('procedure_add_stage'),
              onPressed: _addStage,
              icon: const Icon(AppIcons.add, size: 18),
              label: const Text('Add stage'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        for (var i = 0; i < _stages.length; i++)
          _StageNode(
            index: i,
            total: _stages.length,
            stage: _stages[i],
            isLast: i == _stages.length - 1,
            editable: true,
            onRenameStage: () => _renameStage(i),
            onToggleStage: (v) => _toggleStageEnabled(i, v),
            onMoveStageUp: i > 0 ? () => _moveStage(i, -1) : null,
            onMoveStageDown: i < _stages.length - 1
                ? () => _moveStage(i, 1)
                : null,
            onDeleteStage: () => _deleteStage(i),
            onAddExecution: () => _addExecution(i),
            onEditExecution: (execIdx) => _editExecution(i, execIdx),
            onToggleExecution: (execIdx, {required enabled}) =>
                _toggleExecutionEnabled(i, execIdx, enabled),
            onMoveExecutionUp: (execIdx) =>
                execIdx > 0 ? () => _moveExecution(i, execIdx, -1) : null,
            onMoveExecutionDown: (execIdx) =>
                execIdx < _stages[i].executions.length - 1
                ? () => _moveExecution(i, execIdx, 1)
                : null,
            onDeleteExecution: (execIdx) => _deleteExecution(i, execIdx),
          ),
      ],
    );
  }
}

/// Read-only numbered vertical timeline of procedure stages.
class ProcedureStagesTimeline extends StatelessWidget {
  const ProcedureStagesTimeline({required this.stages, super.key});

  final List<ProcedureStage> stages;

  @override
  Widget build(BuildContext context) {
    if (stages.isEmpty) {
      return const EmptyStateView.inline(
        icon: AppIcons.procedures,
        title: 'No stages configured',
        message: 'Add a stage to define procedure steps.',
      );
    }
    return Column(
      children: [
        for (var i = 0; i < stages.length; i++)
          _StageNode(
            index: i,
            total: stages.length,
            stage: stages[i],
            isLast: i == stages.length - 1,
            editable: false,
          ),
      ],
    );
  }
}

class _StageNode extends StatelessWidget {
  const _StageNode({
    required this.index,
    required this.total,
    required this.stage,
    required this.isLast,
    required this.editable,
    this.onRenameStage,
    this.onToggleStage,
    this.onMoveStageUp,
    this.onMoveStageDown,
    this.onDeleteStage,
    this.onAddExecution,
    this.onEditExecution,
    this.onToggleExecution,
    this.onMoveExecutionUp,
    this.onMoveExecutionDown,
    this.onDeleteExecution,
  });

  final int index;
  final int total;
  final ProcedureStage stage;
  final bool isLast;
  final bool editable;
  final VoidCallback? onRenameStage;
  final ValueChanged<bool>? onToggleStage;
  final VoidCallback? onMoveStageUp;
  final VoidCallback? onMoveStageDown;
  final VoidCallback? onDeleteStage;
  final VoidCallback? onAddExecution;
  final void Function(int execIndex)? onEditExecution;
  final void Function(int execIndex, {required bool enabled})?
  onToggleExecution;
  final VoidCallback? Function(int execIndex)? onMoveExecutionUp;
  final VoidCallback? Function(int execIndex)? onMoveExecutionDown;
  final void Function(int execIndex)? onDeleteExecution;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final muted = !stage.enabled;
    final count = stage.executions.length;
    final railColor = scheme.outlineVariant;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 32,
            child: Column(
              children: [
                CircleAvatar(
                  radius: AppTokens.radiusMd,
                  backgroundColor: muted
                      ? scheme.surfaceContainerHighest
                      : scheme.primaryContainer,
                  foregroundColor: muted
                      ? scheme.onSurfaceVariant
                      : scheme.onPrimaryContainer,
                  child: Text(
                    '${index + 1}',
                    style: textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (!isLast)
                  Expanded(child: Container(width: 2, color: railColor)),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : AppSpacing.lg),
              child: DetailSurface(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Stage ${index + 1}/$total',
                                style: textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (stage.name.trim().isNotEmpty)
                                Text(
                                  stage.name,
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              if (count > 1) TextPill(label: '$count parallel'),
                              if (!stage.enabled)
                                const TextPill(label: 'Disabled'),
                            ],
                          ),
                        ),
                        if (editable) ...[
                          Switch.adaptive(
                            key: ValueKey('stage_enabled_switch_$index'),
                            value: stage.enabled,
                            onChanged: onToggleStage,
                          ),
                          PopupMenuButton<_StageMenuAction>(
                            key: ValueKey('stage_menu_$index'),
                            tooltip: 'Stage actions',
                            icon: const Icon(AppIcons.moreVertical, size: 20),
                            onSelected: (action) {
                              switch (action) {
                                case _StageMenuAction.rename:
                                  onRenameStage?.call();
                                case _StageMenuAction.moveUp:
                                  onMoveStageUp?.call();
                                case _StageMenuAction.moveDown:
                                  onMoveStageDown?.call();
                                case _StageMenuAction.delete:
                                  onDeleteStage?.call();
                              }
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: _StageMenuAction.rename,
                                child: Text('Rename stage'),
                              ),
                              if (onMoveStageUp != null)
                                const PopupMenuItem(
                                  value: _StageMenuAction.moveUp,
                                  child: Text('Move up'),
                                ),
                              if (onMoveStageDown != null)
                                const PopupMenuItem(
                                  value: _StageMenuAction.moveDown,
                                  child: Text('Move down'),
                                ),
                              PopupMenuItem(
                                value: _StageMenuAction.delete,
                                child: Text(
                                  'Delete stage',
                                  style: TextStyle(color: scheme.error),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (count == 0)
                      Text(
                        'No executions yet',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    else
                      for (var execIdx = 0; execIdx < count; execIdx++)
                        _ExecutionRow(
                          stageIndex: index,
                          execIndex: execIdx,
                          execution: stage.executions[execIdx],
                          stageEnabled: stage.enabled,
                          editable: editable,
                          onEdit: onEditExecution == null
                              ? null
                              : () => onEditExecution!(execIdx),
                          onToggle: onToggleExecution == null
                              ? null
                              : (v) => onToggleExecution!(execIdx, enabled: v),
                          onMoveUp: onMoveExecutionUp?.call(execIdx),
                          onMoveDown: onMoveExecutionDown?.call(execIdx),
                          onDelete: onDeleteExecution == null
                              ? null
                              : () => onDeleteExecution!(execIdx),
                        ),
                    if (editable) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: ValueKey('stage_add_execution_$index'),
                          onPressed: onAddExecution,
                          icon: const Icon(AppIcons.add, size: 16),
                          label: const Text('Add execution'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _StageMenuAction { rename, moveUp, moveDown, delete }

enum _ExecutionMenuAction { edit, toggle, moveUp, moveDown, toggleJson, delete }

class _ExecutionRow extends ConsumerStatefulWidget {
  const _ExecutionRow({
    required this.stageIndex,
    required this.execIndex,
    required this.execution,
    required this.stageEnabled,
    required this.editable,
    this.onEdit,
    this.onToggle,
    this.onMoveUp,
    this.onMoveDown,
    this.onDelete,
  });

  final int stageIndex;
  final int execIndex;
  final EnabledExecution execution;
  final bool stageEnabled;
  final bool editable;
  final VoidCallback? onEdit;
  final ValueChanged<bool>? onToggle;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onDelete;

  @override
  ConsumerState<_ExecutionRow> createState() => _ExecutionRowState();
}

class _ExecutionRowState extends ConsumerState<_ExecutionRow> {
  var _showJson = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final parsed = parseExecution(widget.execution.execution);
    final target = parsed.target;
    final nameAsync = target == null
        ? null
        : ref.watch(executionTargetNameProvider(target));
    final subtitle = target != null
        ? (nameAsync?.value ?? parsed.rawTarget ?? '—')
        : parsed.sleepDurationMs != null
        ? '${parsed.sleepDurationMs} ms'
        : '—';
    final off = !widget.execution.enabled || !widget.stageEnabled;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Opacity(
            opacity: off ? 0.55 : 1,
            child: InkWell(
              onTap: widget.editable ? widget.onEdit : null,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    TextPill(label: parsed.type),
                    const SizedBox(width: AppSpacing.sm),
                    if (target != null)
                      Icon(
                        target.kind.icon,
                        size: 14,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    if (target != null) const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (!widget.execution.enabled)
                      Padding(
                        padding: const EdgeInsets.only(left: AppSpacing.xs),
                        child: Text(
                          'Off',
                          style: textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    if (widget.editable)
                      PopupMenuButton<_ExecutionMenuAction>(
                        key: ValueKey(
                          'stage_${widget.stageIndex}_exec_menu_${widget.execIndex}',
                        ),
                        tooltip: 'Execution actions',
                        icon: const Icon(AppIcons.moreVertical, size: 18),
                        onSelected: (action) {
                          switch (action) {
                            case _ExecutionMenuAction.edit:
                              widget.onEdit?.call();
                            case _ExecutionMenuAction.toggle:
                              widget.onToggle?.call(!widget.execution.enabled);
                            case _ExecutionMenuAction.moveUp:
                              widget.onMoveUp?.call();
                            case _ExecutionMenuAction.moveDown:
                              widget.onMoveDown?.call();
                            case _ExecutionMenuAction.toggleJson:
                              setState(() => _showJson = !_showJson);
                            case _ExecutionMenuAction.delete:
                              widget.onDelete?.call();
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: _ExecutionMenuAction.edit,
                            child: Text('Edit execution'),
                          ),
                          PopupMenuItem(
                            value: _ExecutionMenuAction.toggle,
                            child: Text(
                              widget.execution.enabled ? 'Disable' : 'Enable',
                            ),
                          ),
                          if (widget.onMoveUp != null)
                            const PopupMenuItem(
                              value: _ExecutionMenuAction.moveUp,
                              child: Text('Move up'),
                            ),
                          if (widget.onMoveDown != null)
                            const PopupMenuItem(
                              value: _ExecutionMenuAction.moveDown,
                              child: Text('Move down'),
                            ),
                          PopupMenuItem(
                            value: _ExecutionMenuAction.toggleJson,
                            child: Text(_showJson ? 'Hide JSON' : 'View JSON'),
                          ),
                          PopupMenuItem(
                            value: _ExecutionMenuAction.delete,
                            child: Text(
                              'Delete execution',
                              style: TextStyle(color: scheme.error),
                            ),
                          ),
                        ],
                      )
                    else
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                          ),
                        ),
                        onPressed: () => setState(() => _showJson = !_showJson),
                        child: Text(_showJson ? 'Hide JSON' : 'View JSON'),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (_showJson)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: DetailCodeBlock(
                code: prettyJson(widget.execution.execution),
                maxHeight: 220,
              ),
            ),
        ],
      ),
    );
  }
}

Future<String?> _promptStageName(
  BuildContext context, {
  required String title,
  required String actionLabel,
  required String initialValue,
}) {
  return showDialog<String>(
    context: context,
    animationStyle: AppMotion.dialogStyle(context),
    builder: (context) => _StageNameDialog(
      title: title,
      actionLabel: actionLabel,
      initialValue: initialValue,
    ),
  );
}

class _StageNameDialog extends StatefulWidget {
  const _StageNameDialog({
    required this.title,
    required this.actionLabel,
    required this.initialValue,
  });

  final String title;
  final String actionLabel;
  final String initialValue;

  @override
  State<_StageNameDialog> createState() => _StageNameDialogState();
}

class _StageNameDialogState extends State<_StageNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const ValueKey('stage_name_field'),
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(
          labelText: 'Stage name',
          hintText: 'e.g. Build & Deploy',
        ),
        onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('stage_name_confirm'),
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(widget.actionLabel),
        ),
      ],
    );
  }
}

/// Pretty-prints an arbitrary decoded JSON value.
String prettyJson(Object? value) {
  if (value == null) return 'null';
  if (value is String) return value.trim().isEmpty ? '""' : value.trim();
  try {
    return const JsonEncoder.withIndent('  ').convert(value);
  } on Object {
    return value.toString();
  }
}
