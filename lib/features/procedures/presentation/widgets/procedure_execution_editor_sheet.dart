import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:gap/gap.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/inputs/literal_text_form_field.dart';
import 'package:komodo_go/core/widgets/menus/komodo_select_menu_field.dart';
import 'package:komodo_go/core/widgets/sheets/editor_sheet_scaffold.dart';
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/procedures/data/models/procedure_execution_catalog.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_option.dart';
import 'package:material_ui/material_ui.dart';

class ProcedureExecutionEditorSheet extends StatefulWidget {
  const ProcedureExecutionEditorSheet({
    required this.resourceOptions,
    this.initial,
    super.key,
  });

  final List<ResourceOption> resourceOptions;
  final EnabledExecution? initial;

  static Future<EnabledExecution?> show(
    BuildContext context, {
    required List<ResourceOption> resourceOptions,
    EnabledExecution? initial,
  }) {
    return showEditorSheet<EnabledExecution>(
      context,
      (context) => ProcedureExecutionEditorSheet(
        resourceOptions: resourceOptions,
        initial: initial,
      ),
    );
  }

  @override
  State<ProcedureExecutionEditorSheet> createState() =>
      _ProcedureExecutionEditorSheetState();
}

class _ProcedureExecutionEditorSheetState
    extends State<ProcedureExecutionEditorSheet> {
  late bool _enabled;
  late ProcedureExecutionCategory _category;
  late String _executionType;
  var _isCustomType = false;

  late final TextEditingController _customTypeController;
  late final TextEditingController _targetController;
  late final TextEditingController _durationMsController;
  late final TextEditingController _extraParamsController;

  var _extraExpanded = false;
  String? _error;
  late final List<Object> _initialValues;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _enabled = initial?.enabled ?? true;

    var initialType = 'DeployStack';
    var initialParams = <String, dynamic>{};

    final rawExec = initial?.execution;
    if (rawExec is Map) {
      final rawType = rawExec['type']?.toString().trim();
      if (rawType != null && rawType.isNotEmpty) {
        initialType = rawType;
      }
      final rawParams = rawExec['params'];
      if (rawParams is Map) {
        initialParams = rawParams.map((k, v) => MapEntry(k.toString(), v));
      }
    }

    final spec = specForExecutionType(initialType);
    if (spec != null) {
      _category = spec.category;
      _executionType = spec.type;
      _isCustomType = false;
    } else {
      _category = ProcedureExecutionCategory.system;
      _executionType = initialType;
      _isCustomType = true;
    }

    _customTypeController = TextEditingController(text: initialType);

    final targetKey = spec?.targetParamKey;
    final initialTarget = targetKey != null
        ? (initialParams[targetKey]?.toString() ?? '')
        : '';
    _targetController = TextEditingController(text: initialTarget);

    final initialDuration = (spec?.isSleep ?? false)
        ? (initialParams['duration_ms']?.toString() ?? '1000')
        : '1000';
    _durationMsController = TextEditingController(text: initialDuration);

    final extra = Map<String, dynamic>.from(initialParams);
    if (targetKey != null) extra.remove(targetKey);
    if (spec?.isSleep ?? false) extra.remove('duration_ms');
    _extraExpanded = extra.isNotEmpty || _isCustomType;
    _extraParamsController = TextEditingController(
      text: extra.isEmpty
          ? ''
          : const JsonEncoder.withIndent('  ').convert(extra),
    );

    _initialValues = _values;
    for (final c in _controllers) {
      c.addListener(_onEdited);
    }
  }

  List<TextEditingController> get _controllers => [
    _customTypeController,
    _targetController,
    _durationMsController,
    _extraParamsController,
  ];

  List<Object> get _values => [
    _enabled,
    _category,
    _executionType,
    _isCustomType,
    for (final c in _controllers) c.text,
  ];

  void _onEdited() => setState(() {});

  @override
  void dispose() {
    _customTypeController.dispose();
    _targetController.dispose();
    _durationMsController.dispose();
    _extraParamsController.dispose();
    super.dispose();
  }

  Map<String, dynamic>? _tryDecodeExtra() {
    final text = _extraParamsController.text.trim();
    if (text.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    } on FormatException {
      // Leave invalid JSON untouched; _save reports it.
    }
    return null;
  }

  void _writeExtra(Map<String, dynamic> extra) {
    _extraParamsController.text = extra.isEmpty
        ? ''
        : const JsonEncoder.withIndent('  ').convert(extra);
  }

  void _moveGuidedFieldsIntoExtra(ProcedureExecutionSpec? spec) {
    if (spec == null) return;
    final extra = _tryDecodeExtra();
    if (extra == null) return;
    final target = _targetController.text.trim();
    if (spec.targetParamKey != null && target.isNotEmpty) {
      extra[spec.targetParamKey!] = target;
    }
    if (spec.isSleep) {
      final duration = int.tryParse(_durationMsController.text.trim());
      if (duration != null) extra['duration_ms'] = duration;
    }
    _writeExtra(extra);
  }

  void _moveExtraIntoGuidedFields(ProcedureExecutionSpec? spec) {
    if (spec == null) return;
    final extra = _tryDecodeExtra();
    if (extra == null) return;
    final key = spec.targetParamKey;
    if (key != null && extra.containsKey(key)) {
      _targetController.text = extra.remove(key)?.toString() ?? '';
    }
    if (spec.isSleep && extra.containsKey('duration_ms')) {
      _durationMsController.text = extra.remove('duration_ms').toString();
    }
    _writeExtra(extra);
  }

  ProcedureExecutionSpec? get _currentSpec =>
      _isCustomType ? null : specForExecutionType(_executionType);

  List<ProcedureExecutionSpec> get _specsInCategory => [
    for (final spec in kProcedureExecutionSpecs)
      if (spec.category == _category) spec,
  ];

  @override
  Widget build(BuildContext context) {
    final spec = _currentSpec;
    final targetKind = spec?.targetKind;
    final matchingResources = targetKind == null
        ? const <ResourceOption>[]
        : [
            for (final option in widget.resourceOptions)
              if (option.ref.kind == targetKind) option,
          ];
    final selectedResourceId =
        matchingResources.any((o) => o.ref.id == _targetController.text.trim())
        ? _targetController.text.trim()
        : null;

    return EditorSheetScaffold(
      title: widget.initial == null ? 'Add execution' : 'Edit execution',
      saveLabel: widget.initial == null ? 'Add' : 'Apply',
      dirty: !listEquals(_values, _initialValues),
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile.adaptive(
            key: const ValueKey('execution_enabled_switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Enabled'),
            subtitle: const Text(
              'Disabled executions are skipped when the procedure runs.',
            ),
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
          ),
          const Gap(AppSpacing.md),
          SwitchListTile.adaptive(
            key: const ValueKey('execution_custom_type_switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Custom execution type'),
            subtitle: const Text(
              'Enter any Komodo execution variant name manually.',
            ),
            value: _isCustomType,
            onChanged: (value) {
              setState(() {
                _error = null;
                if (value) {
                  // Carry the guided target/duration into the JSON params so
                  // they are not lost in custom mode.
                  _moveGuidedFieldsIntoExtra(_currentSpec);
                  _customTypeController.text = _executionType;
                  _isCustomType = true;
                  _extraExpanded = true;
                } else {
                  final typed = specForExecutionType(
                    _customTypeController.text.trim(),
                  );
                  if (typed != null) {
                    _category = typed.category;
                    _executionType = typed.type;
                  } else if (specForExecutionType(_executionType) == null) {
                    _category = ProcedureExecutionCategory.stacks;
                    _executionType = kProcedureExecutionSpecs.first.type;
                  }
                  _isCustomType = false;
                  _moveExtraIntoGuidedFields(_currentSpec);
                }
              });
            },
          ),
          const Gap(AppSpacing.md),
          if (_isCustomType)
            LiteralTextFormField(
              key: const ValueKey('execution_custom_type_field'),
              controller: _customTypeController,
              decoration: const InputDecoration(
                labelText: 'Execution type',
                hintText: 'e.g. DeployStack, RunAction, Sleep',
                prefixIcon: Icon(AppIcons.config),
              ),
            )
          else ...[
            KomodoSelectMenuField<ProcedureExecutionCategory>(
              key: ValueKey('execution_category_$_category'),
              value: _category,
              decoration: const InputDecoration(
                labelText: 'Category',
                prefixIcon: Icon(AppIcons.resources),
              ),
              items: [
                for (final cat in ProcedureExecutionCategory.values)
                  KomodoSelectMenuItem(value: cat, label: cat.label),
              ],
              onChanged: (value) {
                if (value == null || value == _category) return;
                setState(() {
                  _category = value;
                  final first = _specsInCategory.first;
                  _executionType = first.type;
                  _targetController.clear();
                  _error = null;
                });
              },
            ),
            const Gap(AppSpacing.md),
            KomodoSelectMenuField<String>(
              key: ValueKey('execution_type_$_executionType'),
              value: _executionType,
              decoration: const InputDecoration(
                labelText: 'Execution',
                prefixIcon: Icon(AppIcons.config),
              ),
              items: [
                for (final item in _specsInCategory)
                  KomodoSelectMenuItem(value: item.type, label: item.label),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  final prevKind = _currentSpec?.targetKind;
                  _executionType = value;
                  if (_currentSpec?.targetKind != prevKind) {
                    _targetController.clear();
                  }
                  _error = null;
                });
              },
            ),
          ],
          if (spec?.targetParamKey != null) ...[
            const Gap(AppSpacing.md),
            if (matchingResources.isNotEmpty) ...[
              KomodoSelectMenuField<String>(
                key: ValueKey(
                  'execution_target_select_${targetKind?.name}_$selectedResourceId',
                ),
                value: selectedResourceId,
                decoration: InputDecoration(
                  labelText: 'Target ${targetKind!.singularLabel}',
                  prefixIcon: Icon(targetKind.icon),
                ),
                items: [
                  for (final option in matchingResources)
                    KomodoSelectMenuItem(
                      value: option.ref.id,
                      label: option.name,
                    ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    _targetController.text = value;
                    _error = null;
                  });
                },
              ),
              const Gap(AppSpacing.sm),
            ],
            LiteralTextFormField(
              key: const ValueKey('execution_target_field'),
              controller: _targetController,
              decoration: InputDecoration(
                labelText: '${targetKind!.singularLabel} ID or name',
                hintText: 'Resource ID or exact name',
                prefixIcon: Icon(targetKind.icon),
              ),
            ),
          ],
          if (spec?.isSleep ?? false) ...[
            const Gap(AppSpacing.md),
            LiteralTextFormField(
              key: const ValueKey('execution_duration_ms_field'),
              controller: _durationMsController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Duration (ms)',
                hintText: '1000',
                prefixIcon: Icon(AppIcons.clock),
              ),
            ),
          ],
          const Gap(AppSpacing.sm),
          KeyedSubtree(
            // Recreate the tile when custom mode flips so it picks up
            // [_extraExpanded] as its initial state.
            key: ValueKey('execution_extra_params_custom_$_isCustomType'),
            child: Theme(
              data: Theme.of(context)
                  .copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                key: const ValueKey('execution_extra_params_tile'),
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                initiallyExpanded: _extraExpanded,
                onExpansionChanged: (value) =>
                    setState(() => _extraExpanded = value),
                title: const Text('Additional params (JSON)'),
                subtitle: const Text(
                  'Optional extra fields such as services, stop_time, or args.',
                ),
                children: [
                  const Gap(AppSpacing.xs),
                  LiteralTextFormField(
                    key: const ValueKey('execution_extra_params_field'),
                    controller: _extraParamsController,
                    minLines: 3,
                    maxLines: 8,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                    ),
                    decoration: const InputDecoration(
                      hintText: '{"services": ["web"]}',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null) ...[
            const Gap(AppSpacing.md),
            Text(
              _error!,
              key: const ValueKey('execution_editor_error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    );
  }

  void _save() {
    final type = _isCustomType
        ? _customTypeController.text.trim()
        : _executionType.trim();
    if (type.isEmpty) {
      setState(() => _error = 'Enter an execution type.');
      return;
    }

    final params = <String, dynamic>{};

    final extraText = _extraParamsController.text.trim();
    if (extraText.isNotEmpty) {
      try {
        final decoded = jsonDecode(extraText);
        if (decoded is! Map) {
          setState(
            () => _error = 'Additional params must be a JSON object ({...}).',
          );
          return;
        }
        for (final entry in decoded.entries) {
          params[entry.key.toString()] = entry.value;
        }
      } on FormatException catch (e) {
        setState(() => _error = 'Invalid JSON: ${e.message}');
        return;
      }
    }

    final spec = _currentSpec;
    if (spec?.targetParamKey != null) {
      final target = _targetController.text.trim();
      if (target.isEmpty) {
        setState(
          () => _error =
              'Select or enter a target ${spec!.targetKind!.singularLabel.toLowerCase()}.',
        );
        return;
      }
      params[spec!.targetParamKey!] = target;
    }

    if (spec?.isSleep ?? false) {
      final duration = int.tryParse(_durationMsController.text.trim());
      if (duration == null || duration < 0) {
        setState(() => _error = 'Enter a valid duration in milliseconds.');
        return;
      }
      params['duration_ms'] = duration;
    }

    Navigator.of(context).pop(
      EnabledExecution(
        enabled: _enabled,
        execution: <String, dynamic>{'type': type, 'params': params},
      ),
    );
  }
}
