import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/sheets/editor_sheet_scaffold.dart';
import 'package:komodo_go/features/builders/data/builder_config_compatibility.dart';
import 'package:material_ui/material_ui.dart';

class BuilderConfigEditorResult {
  const BuilderConfigEditorResult({required this.config, required this.name});

  final Map<String, dynamic> config;
  final String name;
}

class BuilderConfigEditorSheet extends StatefulWidget {
  const BuilderConfigEditorSheet({
    required this.builderName,
    required this.builderType,
    required this.builderJson,
    required this.capabilities,
    super.key,
  });

  final String builderName;
  final String builderType;
  final Map<String, dynamic> builderJson;
  final KomodoApiCapabilities capabilities;

  static Future<BuilderConfigEditorResult?> show(
    BuildContext context, {
    required String builderName,
    required String builderType,
    required Map<String, dynamic> builderJson,
    required KomodoApiCapabilities capabilities,
  }) {
    return showEditorSheet<BuilderConfigEditorResult>(
      context,
      (context) => BuilderConfigEditorSheet(
        builderName: builderName,
        builderType: builderType,
        builderJson: builderJson,
        capabilities: capabilities,
      ),
    );
  }

  @override
  State<BuilderConfigEditorSheet> createState() =>
      _BuilderConfigEditorSheetState();
}

class _BuilderConfigEditorSheetState extends State<BuilderConfigEditorSheet> {
  late final _BuilderConfigShape _shape;

  late final TextEditingController _nameController;
  late final TextEditingController _addressController;
  late final TextEditingController _passkeyController;
  late final TextEditingController _serverIdController;

  late final TextEditingController _awsRegionController;
  late final TextEditingController _awsInstanceTypeController;
  late final TextEditingController _awsVolumeGbController;
  late final TextEditingController _awsPortController;
  bool _awsUseHttps = false;
  bool _awsAssignPublicIp = false;
  bool _awsUsePublicIp = false;

  bool _showPasskey = false;

  @override
  void initState() {
    super.initState();

    _shape = _parseBuilderConfig(
      widget.builderJson['config'],
      fallbackType: widget.builderType,
    );

    final inner = _shape.inner;
    _nameController = TextEditingController(text: widget.builderName);
    _addressController = TextEditingController(
      text: (inner['address'] ?? '').toString(),
    );
    _passkeyController = TextEditingController(
      text: (inner['passkey'] ?? '').toString(),
    );
    final serverIds = _stringList(inner['server_ids']);
    _serverIdController = TextEditingController(
      text: serverIds.isNotEmpty
          ? serverIds.join(', ')
          : (inner['server_id'] ?? '').toString(),
    );

    _awsRegionController = TextEditingController(
      text: (inner['region'] ?? '').toString(),
    );
    _awsInstanceTypeController = TextEditingController(
      text: (inner['instance_type'] ?? '').toString(),
    );
    _awsVolumeGbController = TextEditingController(
      text: (inner['volume_gb'] ?? '').toString(),
    );
    _awsPortController = TextEditingController(
      text: (inner['port'] ?? '').toString(),
    );

    _awsUseHttps = _toBool(inner['use_https']) ?? false;
    _awsAssignPublicIp = _toBool(inner['assign_public_ip']) ?? false;
    _awsUsePublicIp = _toBool(inner['use_public_ip']) ?? false;

    _initialSnapshot = _snapshot();
    for (final c in _controllers) {
      c.addListener(_onFieldChanged);
    }
  }

  late final String _initialSnapshot;

  List<TextEditingController> get _controllers => [
    _nameController,
    _addressController,
    _passkeyController,
    _serverIdController,
    _awsRegionController,
    _awsInstanceTypeController,
    _awsVolumeGbController,
    _awsPortController,
  ];

  String _snapshot() => [
    for (final c in _controllers) c.text,
    _awsUseHttps,
    _awsAssignPublicIp,
    _awsUsePublicIp,
  ].join('\u0000');

  void _onFieldChanged() => setState(() {});

  @override
  void dispose() {
    for (final c in _controllers) {
      c.removeListener(_onFieldChanged);
    }
    _nameController.dispose();
    _addressController.dispose();
    _passkeyController.dispose();
    _serverIdController.dispose();
    _awsRegionController.dispose();
    _awsInstanceTypeController.dispose();
    _awsVolumeGbController.dispose();
    _awsPortController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.builderJson['config'];
    final description = (widget.builderJson['description'] ?? '')
        .toString()
        .trim();
    final template = _toBool(widget.builderJson['template']) ?? false;

    final scheme = Theme.of(context).colorScheme;

    final supported = config is Map<String, dynamic>;
    final nameEmpty = _nameController.text.trim().isEmpty;

    return EditorSheetScaffold(
      title: 'Edit builder',
      dirty: _snapshot() != _initialSnapshot,
      canSave: supported && !nameEmpty,
      onSave: supported ? _onSave : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Name',
              prefixIcon: const Icon(AppIcons.tag),
              errorText: nameEmpty ? 'Enter a builder name.' : null,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              TextPill(label: _shape.variant),
              if (template) const TextPill(label: 'Template'),
              if (description.isNotEmpty)
                const TextPill(label: 'Has description'),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (!supported)
            Text(
              'Builder config format not supported yet.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            )
          else
            _buildConfigForm(context),
        ],
      ),
    );
  }

  Widget _buildConfigForm(BuildContext context) {
    return switch (_shape.variant) {
      'Url' => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _addressController,
            textInputAction: TextInputAction.next,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Address',
              prefixIcon: Icon(AppIcons.network),
            ),
          ),
          // Core 2.4 removed the passkey; Periphery uses public keys.
          if (widget.capabilities.supportsBuilderPasskey) ...[
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _passkeyController,
              textInputAction: TextInputAction.done,
              obscureText: !_showPasskey,
              decoration: InputDecoration(
                labelText: 'Passkey',
                prefixIcon: const Icon(AppIcons.lock),
                suffixIcon: IconButton(
                  tooltip: _showPasskey ? 'Hide' : 'Show',
                  icon: Icon(
                    _showPasskey ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () => setState(() => _showPasskey = !_showPasskey),
                ),
              ),
            ),
          ],
        ],
      ),
      'Server' => TextField(
        controller: _serverIdController,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: widget.capabilities.supportsMultipleServerBuilders
              ? 'Server IDs'
              : 'Server ID',
          helperText: widget.capabilities.supportsMultipleServerBuilders
              ? 'Separate multiple server IDs with commas'
              : null,
          prefixIcon: const Icon(AppIcons.server),
        ),
      ),
      'Aws' => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _awsRegionController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Region',
              prefixIcon: Icon(Icons.public),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _awsInstanceTypeController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Instance type',
              prefixIcon: Icon(AppIcons.factory),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _awsVolumeGbController,
                  textInputAction: TextInputAction.next,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Volume (GB)',
                    prefixIcon: Icon(Icons.storage_outlined),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: TextField(
                  controller: _awsPortController,
                  textInputAction: TextInputAction.done,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Port',
                    prefixIcon: Icon(Icons.settings_ethernet),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Use HTTPS'),
            value: _awsUseHttps,
            onChanged: (v) => setState(() => _awsUseHttps = v),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Assign public IP'),
            value: _awsAssignPublicIp,
            onChanged: (v) => setState(() => _awsAssignPublicIp = v),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Use public IP'),
            value: _awsUsePublicIp,
            onChanged: (v) => setState(() => _awsUsePublicIp = v),
          ),
        ],
      ),
      _ => const SizedBox.shrink(),
    };
  }

  void _onSave() {
    final next = _shape.updated((inner) {
      return switch (_shape.variant) {
        // Core merges partial configs, so only editable fields are sent. The
        // passkey is a secret and is only sent when the user changed it.
        'Url' => <String, dynamic>{
          'address': _addressController.text.trim(),
          if (widget.capabilities.supportsBuilderPasskey &&
              _passkeyController.text != (inner['passkey'] ?? '').toString())
            'passkey': _passkeyController.text,
        },
        'Server' => _serverBuilderConfig(inner),
        'Aws' => _awsBuilderConfig(inner),
        _ => inner,
      };
    });

    Navigator.of(context).pop(
      BuilderConfigEditorResult(
        config: next,
        name: _nameController.text.trim(),
      ),
    );
  }

  Map<String, dynamic> _serverBuilderConfig(Map<String, dynamic> inner) {
    return serializeServerBuilderConfig(
      current: inner,
      serverIdsText: _serverIdController.text,
      capabilities: widget.capabilities,
    );
  }

  Map<String, dynamic> _awsBuilderConfig(Map<String, dynamic> inner) {
    // Only editable fields: git_providers / image_registries (and their
    // account entries) are never echoed back, so they cannot be replaced.
    return <String, dynamic>{
      'region': _awsRegionController.text.trim(),
      'instance_type': _awsInstanceTypeController.text.trim(),
      'volume_gb': int.tryParse(_awsVolumeGbController.text.trim()),
      'port': int.tryParse(_awsPortController.text.trim()),
      'use_https': _awsUseHttps,
      'assign_public_ip': _awsAssignPublicIp,
      'use_public_ip': _awsUsePublicIp,
    }..removeWhere((key, value) => value == null);
  }
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return value.map((item) => item.toString()).toList();
}

enum _ConfigEncoding { externalTagged, adjacentlyTagged, map }

class _BuilderConfigShape {
  const _BuilderConfigShape({
    required this.variant,
    required this.raw,
    required this.inner,
    required this.encoding,
  });

  final String variant;
  final Map<String, dynamic> raw;
  final Map<String, dynamic> inner;
  final _ConfigEncoding encoding;

  Map<String, dynamic> updated(
    Map<String, dynamic> Function(Map<String, dynamic> inner) updateInner,
  ) {
    final nextInner = updateInner(Map<String, dynamic>.from(inner));
    return switch (encoding) {
      _ConfigEncoding.externalTagged => <String, dynamic>{variant: nextInner},
      // Komodo 2.x: `{"type": "Aws", "params": {...}}`.
      _ConfigEncoding.adjacentlyTagged => <String, dynamic>{
        ...raw,
        'type': variant,
        'params': nextInner,
      },
      _ConfigEncoding.map => <String, dynamic>{...raw, ...nextInner},
    };
  }
}

_BuilderConfigShape _parseBuilderConfig(
  Object? raw, {
  required String fallbackType,
}) {
  if (raw is Map<String, dynamic>) {
    final taggedType = raw['type'];
    final taggedParams = raw['params'];
    if (taggedType is String &&
        taggedType.trim().isNotEmpty &&
        taggedParams is Map) {
      return _BuilderConfigShape(
        variant: taggedType.trim(),
        raw: raw,
        inner: Map<String, dynamic>.from(taggedParams),
        encoding: _ConfigEncoding.adjacentlyTagged,
      );
    }
    if (raw.length == 1) {
      final entry = raw.entries.first;
      if (entry.value is Map) {
        final inner = Map<String, dynamic>.from(entry.value as Map);
        return _BuilderConfigShape(
          variant: entry.key,
          raw: raw,
          inner: inner,
          encoding: _ConfigEncoding.externalTagged,
        );
      }
    }

    final inner = Map<String, dynamic>.from(raw);
    final type = (inner['type'] ?? inner['variant'])?.toString().trim();
    return _BuilderConfigShape(
      variant: (type?.isNotEmpty ?? false) ? type! : fallbackType,
      raw: inner,
      inner: inner,
      encoding: _ConfigEncoding.map,
    );
  }

  return _BuilderConfigShape(
    variant: fallbackType,
    raw: const <String, dynamic>{},
    inner: const <String, dynamic>{},
    encoding: _ConfigEncoding.map,
  );
}

bool? _toBool(Object? v) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) {
    final s = v.trim().toLowerCase();
    if (s == 'true') return true;
    if (s == 'false') return false;
  }
  return null;
}
