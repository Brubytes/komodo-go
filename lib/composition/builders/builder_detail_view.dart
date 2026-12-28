import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resource_advanced_menu.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/inputs/literal_text_form_field.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/features/builders/data/builder_config_compatibility.dart';
import 'package:komodo_go/features/builders/presentation/providers/builders_provider.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_metadata.dart';
import 'package:material_ui/material_ui.dart';

const _builderTypes = <String>['Server', 'Url', 'Aws'];

/// Dedicated detail & configuration view for a Komodo Builder.
class BuilderDetailView extends ConsumerStatefulWidget {
  const BuilderDetailView({required this.builderIdOrName, super.key});

  final String builderIdOrName;

  @override
  ConsumerState<BuilderDetailView> createState() => _BuilderDetailViewState();
}

class _BuilderDetailViewState extends ConsumerState<BuilderDetailView>
    with DetailDirtySnackBarMixin<BuilderDetailView> {
  String? _loadedSignature;
  _BuilderConfigShape _initialShape = const _BuilderConfigShape(
    variant: 'Url',
    raw: <String, dynamic>{},
    inner: <String, dynamic>{},
    encoding: _ConfigEncoding.adjacentlyTagged,
  );
  String _initialName = '';
  String _variant = 'Url';
  String _initialSnapshot = '';
  String _initialConfigSnapshot = '';
  var _saveInFlight = false;
  var _suppressDirtyNotify = false;
  var _showPasskey = false;

  late final TextEditingController _nameController;
  // Server
  late final TextEditingController _serverIdsController;
  // URL
  late final TextEditingController _urlAddressController;
  late final TextEditingController _urlPasskeyController;
  late final TextEditingController _urlPublicKeyController;
  var _urlInsecureTls = false;
  // AWS
  late final TextEditingController _awsRegionController;
  late final TextEditingController _awsInstanceTypeController;
  late final TextEditingController _awsVolumeGbController;
  late final TextEditingController _awsAmiIdController;
  late final TextEditingController _awsSubnetIdController;
  late final TextEditingController _awsSecurityGroupsController;
  late final TextEditingController _awsKeyPairController;
  late final TextEditingController _awsUserDataController;
  late final TextEditingController _awsPortController;
  late final TextEditingController _awsPublicKeyController;
  late final TextEditingController _awsSecretsController;
  var _awsUseHttps = true;
  var _awsAssignPublicIp = false;
  var _awsUsePublicIp = false;
  var _awsInsecureTls = true;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _serverIdsController = TextEditingController();
    _urlAddressController = TextEditingController();
    _urlPasskeyController = TextEditingController();
    _urlPublicKeyController = TextEditingController();
    _awsRegionController = TextEditingController();
    _awsInstanceTypeController = TextEditingController();
    _awsVolumeGbController = TextEditingController();
    _awsAmiIdController = TextEditingController();
    _awsSubnetIdController = TextEditingController();
    _awsSecurityGroupsController = TextEditingController();
    _awsKeyPairController = TextEditingController();
    _awsUserDataController = TextEditingController();
    _awsPortController = TextEditingController();
    _awsPublicKeyController = TextEditingController();
    _awsSecretsController = TextEditingController();

    for (final c in _controllers) {
      c.addListener(_onChanged);
    }
  }

  List<TextEditingController> get _controllers => [
    _nameController,
    _serverIdsController,
    _urlAddressController,
    _urlPasskeyController,
    _urlPublicKeyController,
    _awsRegionController,
    _awsInstanceTypeController,
    _awsVolumeGbController,
    _awsAmiIdController,
    _awsSubnetIdController,
    _awsSecurityGroupsController,
    _awsKeyPairController,
    _awsUserDataController,
    _awsPortController,
    _awsPublicKeyController,
    _awsSecretsController,
  ];

  @override
  void dispose() {
    for (final c in _controllers) {
      c
        ..removeListener(_onChanged)
        ..dispose();
    }
    super.dispose();
  }

  void _onChanged() {
    if (_suppressDirtyNotify) return;
    if (mounted) setState(() {});
  }

  String _snapshot() =>
      [_nameController.text, _configSnapshot()].join('\u0000');

  /// Snapshot of everything except the name, to tell whether the config
  /// itself needs an `UpdateBuilder` call.
  String _configSnapshot() => [
    _variant,
    for (final c in _controllers)
      if (!identical(c, _nameController)) c.text,
    _urlInsecureTls,
    _awsUseHttps,
    _awsAssignPublicIp,
    _awsUsePublicIp,
    _awsInsecureTls,
  ].join('\u0000');

  bool get _isDirty =>
      _loadedSignature != null && _snapshot() != _initialSnapshot;

  String _signatureFor(Map<String, dynamic> json) =>
      '${json['id'] ?? json['_id']}|${json['name']}|${json['config']}';

  void _loadFromJson(Map<String, dynamic> json) {
    final sig = _signatureFor(json);
    if (_loadedSignature == sig) return;
    if (_loadedSignature != null && _isDirty) return;
    _applyJson(json);
  }

  void _applyJson(Map<String, dynamic> json) {
    _suppressDirtyNotify = true;
    final name = (json['name'] ?? '').toString();
    final shape = _parseBuilderConfig(json['config']);
    final inner = shape.inner;

    _loadedSignature = _signatureFor(json);
    _initialShape = shape;
    _initialName = name;
    _variant = _builderTypes.contains(shape.variant) ? shape.variant : 'Url';

    _nameController.text = name;

    // Server fields
    final serverIds = _stringList(inner['server_ids']);
    final singleServerId = (inner['server_id'] ?? '').toString().trim();
    _serverIdsController.text = serverIds.isNotEmpty
        ? serverIds.join(', ')
        : singleServerId;

    // URL fields
    _urlAddressController.text = (inner['address'] ?? '').toString();
    _urlPasskeyController.text = (inner['passkey'] ?? '').toString();
    _urlPublicKeyController.text = (inner['periphery_public_key'] ?? '')
        .toString();
    _urlInsecureTls = _toBool(inner['insecure_tls']) ?? false;

    // AWS fields
    _awsRegionController.text = (inner['region'] ?? '').toString();
    _awsInstanceTypeController.text = (inner['instance_type'] ?? '').toString();
    _awsVolumeGbController.text = (inner['volume_gb'] ?? '').toString();
    _awsAmiIdController.text = (inner['ami_id'] ?? '').toString();
    _awsSubnetIdController.text = (inner['subnet_id'] ?? '').toString();
    _awsSecurityGroupsController.text = _stringList(
      inner['security_group_ids'],
    ).join('\n');
    _awsKeyPairController.text = (inner['key_pair_name'] ?? '').toString();
    _awsUserDataController.text = (inner['user_data'] ?? '').toString();
    _awsPortController.text = (inner['port'] ?? '').toString();
    _awsPublicKeyController.text = (inner['periphery_public_key'] ?? '')
        .toString();
    _awsSecretsController.text = _stringList(inner['secrets']).join('\n');
    _awsUseHttps = _toBool(inner['use_https']) ?? true;
    _awsAssignPublicIp = _toBool(inner['assign_public_ip']) ?? false;
    _awsUsePublicIp = _toBool(inner['use_public_ip']) ?? false;
    _awsInsecureTls = _toBool(inner['insecure_tls']) ?? true;

    _initialSnapshot = _snapshot();
    _initialConfigSnapshot = _configSnapshot();
    _suppressDirtyNotify = false;
    if (mounted) setState(() {});
  }

  void _discard(Map<String, dynamic> json) {
    _applyJson(json);
    hideDirtySnackBar();
  }

  List<String> _parsedServerIds() => _serverIdsController.text
      .split(RegExp(r'[\n,]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  void _toggleServerSelection(String serverId, KomodoApiCapabilities caps) {
    final current = _parsedServerIds();
    if (!caps.supportsMultipleServerBuilders) {
      _serverIdsController.text = current.contains(serverId) ? '' : serverId;
      return;
    }
    if (current.contains(serverId)) {
      current.remove(serverId);
    } else {
      current.add(serverId);
    }
    _serverIdsController.text = current.join(', ');
  }

  Map<String, dynamic> _buildConfigPayload(KomodoApiCapabilities caps) {
    final switchingType = _variant != _initialShape.variant;
    final prevInner = switchingType
        ? const <String, dynamic>{}
        : _initialShape.inner;

    final params = switch (_variant) {
      'Server' => serializeServerBuilderConfig(
        current: const <String, dynamic>{},
        serverIdsText: _parsedServerIds().join(', '),
        capabilities: caps,
      ),
      'Url' => <String, dynamic>{
        'address': _urlAddressController.text.trim(),
        'periphery_public_key': _urlPublicKeyController.text.trim(),
        'insecure_tls': _urlInsecureTls,
        if (caps.supportsBuilderPasskey &&
            _urlPasskeyController.text !=
                (prevInner['passkey'] ?? '').toString())
          'passkey': _urlPasskeyController.text,
      },
      'Aws' => _buildAwsParams(),
      _ => Map<String, dynamic>.from(prevInner),
    };

    return switch (_initialShape.encoding) {
      _ConfigEncoding.externalTagged => <String, dynamic>{_variant: params},
      _ConfigEncoding.adjacentlyTagged => <String, dynamic>{
        'type': _variant,
        'params': params,
      },
      _ConfigEncoding.map => <String, dynamic>{
        'type': _variant,
        'params': params,
      },
    };
  }

  Map<String, dynamic> _buildAwsParams() {
    final securityGroups = _awsSecurityGroupsController.text
        .split(RegExp(r'[\n,]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final secrets = _awsSecretsController.text
        .split(RegExp(r'[\n,]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final params = <String, dynamic>{
      'region': _awsRegionController.text.trim(),
      'instance_type': _awsInstanceTypeController.text.trim(),
      'volume_gb': int.tryParse(_awsVolumeGbController.text.trim()),
      'ami_id': _awsAmiIdController.text.trim(),
      'subnet_id': _awsSubnetIdController.text.trim(),
      'security_group_ids': securityGroups,
      'key_pair_name': _awsKeyPairController.text.trim(),
      'user_data': _awsUserDataController.text,
      'port': int.tryParse(_awsPortController.text.trim()),
      'use_https': _awsUseHttps,
      'assign_public_ip': _awsAssignPublicIp,
      'use_public_ip': _awsUsePublicIp,
      'periphery_public_key': _awsPublicKeyController.text.trim(),
      'insecure_tls': _awsInsecureTls,
      'secrets': secrets,
    }..removeWhere((_, value) => value == null);
    return params;
  }

  Future<void> _save(Map<String, dynamic> json) async {
    if (_saveInFlight) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      AppSnackBar.show(
        context,
        'Builder name cannot be empty.',
        tone: AppSnackBarTone.error,
      );
      return;
    }

    final switchingToServer =
        _variant == 'Server' && _initialShape.variant != 'Server';
    if (switchingToServer && _parsedServerIds().isEmpty) {
      AppSnackBar.show(
        context,
        'Select at least one server before switching to a Server builder.',
        tone: AppSnackBarTone.error,
      );
      return;
    }

    final id = _extractId(json) ?? widget.builderIdOrName;
    final caps = ref.read(komodoApiCapabilitiesProvider);
    final actions = ref.read(builderActionsProvider.notifier);

    setState(() => _saveInFlight = true);
    syncDirtySnackBar(
      dirty: true,
      onDiscard: () => _discard(json),
      onSave: () => _save(json),
      saving: true,
      saveEnabled: false,
    );

    var ok = true;
    if (name != _initialName) {
      ok = await actions.rename(id: id, name: name);
      if (ok) {
        // Record the rename right away so a failed config update below
        // doesn't leave a stale name or re-send the rename on retry.
        _initialName = name;
        ref.invalidate(buildersProvider);
      }
    }
    if (ok && mounted && _configSnapshot() != _initialConfigSnapshot) {
      final config = _buildConfigPayload(caps);
      ok = await actions.updateConfig(id: id, config: config);
    }

    if (!mounted) return;
    setState(() => _saveInFlight = false);

    if (ok) {
      _loadedSignature = null;
      ref
        ..invalidate(builderJsonProvider(widget.builderIdOrName))
        ..invalidate(buildersProvider);
      hideDirtySnackBar();
      AppSnackBar.show(
        context,
        'Builder updated',
        tone: AppSnackBarTone.success,
      );
      return;
    }

    AppSnackBar.show(
      context,
      'Failed to update builder',
      tone: AppSnackBarTone.error,
    );
    reShowDirtySnackBarIfStillDirty(
      isStillDirty: () => _isDirty,
      onDiscard: () => _discard(json),
      onSave: () => _save(json),
    );
  }

  @override
  Widget build(BuildContext context) {
    final builderAsync = ref.watch(builderJsonProvider(widget.builderIdOrName));
    final serversAsync = ref.watch(serversProvider);
    final actionsState = ref.watch(builderActionsProvider);
    final caps = ref.watch(komodoApiCapabilitiesProvider);

    final json = builderAsync.value;
    if (json != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadFromJson(json);
      });
    }

    final title = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : (json?['name']?.toString().trim().isNotEmpty ?? false)
        ? json!['name'].toString().trim()
        : 'Builder';

    final metadata = json == null
        ? null
        : ResourceMetadata(
            kind: ResourceKind.builders,
            id: _extractId(json) ?? widget.builderIdOrName,
            name: (json['name'] ?? '').toString(),
            description: (json['description'] ?? '').toString(),
            template: _toBool(json['template']) ?? false,
            tags: _stringList(json['tags']),
          );

    if (json != null) {
      if (_saveInFlight || actionsState.isLoading) {
        hideDirtySnackBar();
      } else {
        syncDirtySnackBar(
          dirty: _isDirty,
          onDiscard: () => _discard(json),
          onSave: () => _save(json),
        );
      }
    }

    final servers = serversAsync.value ?? const <Server>[];

    return UnsavedChangesGuard(
      dirty: _isDirty,
      onDiscarded: hideDirtySnackBar,
      child: Scaffold(
        appBar: MainAppBar(
          title: title,
          icon: AppIcons.factory,
          actions: [
            if (metadata != null)
              ResourceAdvancedMenuButton(
                metadata: metadata,
                onMutated: () {
                  _loadedSignature = null;
                  ref
                    ..invalidate(builderJsonProvider(widget.builderIdOrName))
                    ..invalidate(buildersProvider);
                },
              ),
          ],
        ),
        body: Stack(
          children: [
            RefreshIndicator(
              onRefresh: () => refreshProviders(ref, [
                builderJsonProvider(widget.builderIdOrName).future,
                buildersProvider.future,
              ]),
              child: AsyncContent<Map<String, dynamic>?>(
                value: builderAsync,
                fill: true,
                errorTitle: 'Failed to load builder',
                onRetry: () => ref.invalidate(
                  builderJsonProvider(widget.builderIdOrName),
                ),
                skeletonBuilder: (_) => const AppSkeletonCentered(),
                builder: (context, detail) {
                  if (detail == null) {
                    return const Center(child: Text('Builder not found'));
                  }
                  return _buildForm(
                    context,
                    detail: detail,
                    servers: servers,
                    caps: caps,
                  );
                },
              ),
            ),
            ActionBusyOverlay(busy: _saveInFlight || actionsState.isLoading),
          ],
        ),
      ),
    );
  }

  Widget _buildForm(
    BuildContext context, {
    required Map<String, dynamic> detail,
    required List<Server> servers,
    required KomodoApiCapabilities caps,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final description = (detail['description'] ?? '').toString().trim();
    final template = _toBool(detail['template']) ?? false;
    final tags = _stringList(detail['tags']);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xl + MediaQuery.paddingOf(context).bottom + 64,
      ),
      children: [
        DetailSubCard(
          key: const ValueKey('builder_general_card'),
          title: 'Builder',
          icon: AppIcons.factory,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LiteralTextFormField(
                key: const ValueKey('builder_name_field'),
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Name',
                  prefixIcon: const Icon(AppIcons.tag),
                  errorText: _nameController.text.trim().isEmpty
                      ? 'Enter a builder name.'
                      : null,
                ),
              ),
              if (description.isNotEmpty) ...[
                const Gap(AppSpacing.sm),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (template || tags.isNotEmpty) ...[
                const Gap(AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (template) const TextPill(label: 'Template'),
                    for (final tag in tags) TextPill(label: tag),
                  ],
                ),
              ],
              const Gap(AppSpacing.md),
              Text('Type', style: Theme.of(context).textTheme.labelLarge),
              const Gap(AppSpacing.xs),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  key: const ValueKey('builder_type_selector'),
                  segments: const [
                    ButtonSegment(value: 'Server', label: Text('Server')),
                    ButtonSegment(value: 'Url', label: Text('URL')),
                    ButtonSegment(value: 'Aws', label: Text('AWS')),
                  ],
                  selected: {_variant},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) {
                    setState(() => _variant = selection.first);
                  },
                ),
              ),
            ],
          ),
        ),
        const Gap(AppSpacing.md),
        if (_variant == 'Server')
          _buildServerCard(context, servers: servers, caps: caps),
        if (_variant == 'Url') _buildUrlCard(context),
        if (_variant == 'Aws') ..._buildAwsCards(context, detail),
      ],
    );
  }

  Widget _buildServerCard(
    BuildContext context, {
    required List<Server> servers,
    required KomodoApiCapabilities caps,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final selectedIds = _parsedServerIds().toSet();
    final sortedServers = [...servers]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return DetailSubCard(
      key: const ValueKey('builder_server_card'),
      title: 'Server Target',
      icon: AppIcons.server,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (sortedServers.isNotEmpty) ...[
            Text(
              caps.supportsMultipleServerBuilders
                  ? 'Select one or more servers'
                  : 'Select a server',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const Gap(AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final server in sortedServers)
                  FilterChip(
                    key: ValueKey('builder_server_chip_${server.id}'),
                    label: Text(server.name),
                    selected: selectedIds.contains(server.id),
                    onSelected: (_) => _toggleServerSelection(server.id, caps),
                  ),
              ],
            ),
            const Gap(AppSpacing.md),
          ],
          LiteralTextFormField(
            key: const ValueKey('builder_server_ids_field'),
            controller: _serverIdsController,
            decoration: InputDecoration(
              labelText: caps.supportsMultipleServerBuilders
                  ? 'Server IDs'
                  : 'Server ID',
              helperText: caps.supportsMultipleServerBuilders
                  ? 'Comma-separated server IDs.'
                  : 'Server ID to run builds on.',
              prefixIcon: const Icon(AppIcons.server),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUrlCard(BuildContext context) {
    return DetailSubCard(
      key: const ValueKey('builder_url_card'),
      title: 'URL Configuration',
      icon: AppIcons.network,
      child: Column(
        children: [
          LiteralTextFormField(
            key: const ValueKey('builder_url_address'),
            controller: _urlAddressController,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Address',
              hintText: 'https://builder.example.com:8120',
              prefixIcon: Icon(AppIcons.network),
            ),
          ),
          // Core 2.4 removed the passkey; Periphery uses public keys.
          if (ref
              .watch(komodoApiCapabilitiesProvider)
              .supportsBuilderPasskey) ...[
            const Gap(AppSpacing.md),
            LiteralTextFormField(
              key: const ValueKey('builder_url_passkey'),
              controller: _urlPasskeyController,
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
          const Gap(AppSpacing.md),
          LiteralTextFormField(
            key: const ValueKey('builder_url_public_key'),
            controller: _urlPublicKeyController,
            decoration: const InputDecoration(
              labelText: 'Periphery public key',
              prefixIcon: Icon(AppIcons.lock),
            ),
          ),
          const Gap(AppSpacing.sm),
          SwitchListTile.adaptive(
            key: const ValueKey('builder_url_insecure_tls'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Insecure TLS'),
            subtitle: const Text('Skip TLS certificate verification.'),
            value: _urlInsecureTls,
            onChanged: (v) => setState(() => _urlInsecureTls = v),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildAwsCards(
    BuildContext context,
    Map<String, dynamic> detail,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final rawInner = _initialShape.variant == 'Aws'
        ? _initialShape.inner
        : const <String, dynamic>{};
    final gitProviders = _providerSummaries(rawInner['git_providers']);
    final imageRegistries = _providerSummaries(
      rawInner['image_registries'] ?? rawInner['docker_registries'],
    );

    return [
      DetailSubCard(
        key: const ValueKey('builder_aws_instance_card'),
        title: 'AWS Instance',
        icon: AppIcons.cpu,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: LiteralTextFormField(
                    key: const ValueKey('builder_aws_region'),
                    controller: _awsRegionController,
                    decoration: const InputDecoration(
                      labelText: 'Region',
                      hintText: 'us-east-1',
                      prefixIcon: Icon(Icons.public),
                    ),
                  ),
                ),
                const Gap(AppSpacing.sm),
                Expanded(
                  child: LiteralTextFormField(
                    key: const ValueKey('builder_aws_instance_type'),
                    controller: _awsInstanceTypeController,
                    decoration: const InputDecoration(
                      labelText: 'Instance type',
                      hintText: 'c5.2xlarge',
                      prefixIcon: Icon(AppIcons.factory),
                    ),
                  ),
                ),
              ],
            ),
            const Gap(AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: LiteralTextFormField(
                    key: const ValueKey('builder_aws_volume_gb'),
                    controller: _awsVolumeGbController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Volume (GB)',
                      prefixIcon: Icon(Icons.storage_outlined),
                    ),
                  ),
                ),
                const Gap(AppSpacing.sm),
                Expanded(
                  child: LiteralTextFormField(
                    key: const ValueKey('builder_aws_ami_id'),
                    controller: _awsAmiIdController,
                    decoration: const InputDecoration(
                      labelText: 'AMI ID',
                      hintText: 'ami-...',
                      prefixIcon: Icon(AppIcons.package),
                    ),
                  ),
                ),
              ],
            ),
            const Gap(AppSpacing.md),
            LiteralTextFormField(
              key: const ValueKey('builder_aws_key_pair'),
              controller: _awsKeyPairController,
              decoration: const InputDecoration(
                labelText: 'Key pair name',
                prefixIcon: Icon(AppIcons.lock),
              ),
            ),
            const Gap(AppSpacing.md),
            LiteralTextFormField(
              key: const ValueKey('builder_aws_user_data'),
              controller: _awsUserDataController,
              minLines: 3,
              maxLines: 8,
              style: const TextStyle(fontFamily: 'monospace'),
              decoration: const InputDecoration(
                labelText: 'User data script',
                hintText: '#!/bin/bash',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
      const Gap(AppSpacing.md),
      DetailSubCard(
        key: const ValueKey('builder_aws_network_card'),
        title: 'Networking & Periphery',
        icon: AppIcons.network,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: LiteralTextFormField(
                    key: const ValueKey('builder_aws_subnet_id'),
                    controller: _awsSubnetIdController,
                    decoration: const InputDecoration(
                      labelText: 'Subnet ID',
                      hintText: 'subnet-...',
                      prefixIcon: Icon(AppIcons.network),
                    ),
                  ),
                ),
                const Gap(AppSpacing.sm),
                Expanded(
                  child: LiteralTextFormField(
                    key: const ValueKey('builder_aws_port'),
                    controller: _awsPortController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Port',
                      hintText: '8120',
                    ),
                  ),
                ),
              ],
            ),
            const Gap(AppSpacing.md),
            LiteralTextFormField(
              key: const ValueKey('builder_aws_security_groups'),
              controller: _awsSecurityGroupsController,
              minLines: 1,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Security group IDs',
                hintText: 'sg-12345 (comma or line separated)',
                prefixIcon: Icon(AppIcons.lock),
              ),
            ),
            const Gap(AppSpacing.md),
            LiteralTextFormField(
              key: const ValueKey('builder_aws_public_key'),
              controller: _awsPublicKeyController,
              decoration: const InputDecoration(
                labelText: 'Periphery public key',
                prefixIcon: Icon(AppIcons.lock),
              ),
            ),
            const Gap(AppSpacing.sm),
            SwitchListTile.adaptive(
              key: const ValueKey('builder_aws_use_https'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Use HTTPS'),
              value: _awsUseHttps,
              onChanged: (v) => setState(() => _awsUseHttps = v),
            ),
            SwitchListTile.adaptive(
              key: const ValueKey('builder_aws_insecure_tls'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Insecure TLS'),
              value: _awsInsecureTls,
              onChanged: (v) => setState(() => _awsInsecureTls = v),
            ),
            SwitchListTile.adaptive(
              key: const ValueKey('builder_aws_assign_public_ip'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Assign public IP'),
              value: _awsAssignPublicIp,
              onChanged: (v) => setState(() => _awsAssignPublicIp = v),
            ),
            SwitchListTile.adaptive(
              key: const ValueKey('builder_aws_use_public_ip'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Use public IP'),
              value: _awsUsePublicIp,
              onChanged: (v) => setState(() => _awsUsePublicIp = v),
            ),
          ],
        ),
      ),
      const Gap(AppSpacing.md),
      DetailSubCard(
        key: const ValueKey('builder_aws_secrets_card'),
        title: 'Secrets & Providers',
        icon: AppIcons.key,
        collapsible: true,
        initiallyExpanded: false,
        summary: _awsSecretsSummary(
          gitCount: gitProviders.length,
          registryCount: imageRegistries.length,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LiteralTextFormField(
              key: const ValueKey('builder_aws_secrets'),
              controller: _awsSecretsController,
              minLines: 2,
              maxLines: 6,
              style: const TextStyle(fontFamily: 'monospace'),
              decoration: const InputDecoration(
                labelText: 'Forwarded secrets (one per line)',
                hintText: 'NPM_TOKEN',
                alignLabelWithHint: true,
              ),
            ),
            if (gitProviders.isNotEmpty) ...[
              const Gap(AppSpacing.md),
              Text(
                'Git providers',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const Gap(AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final label in gitProviders) TextPill(label: label),
                ],
              ),
            ],
            if (imageRegistries.isNotEmpty) ...[
              const Gap(AppSpacing.md),
              Text(
                'Image registries',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const Gap(AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final label in imageRegistries) TextPill(label: label),
                ],
              ),
            ],
            if (gitProviders.isNotEmpty || imageRegistries.isNotEmpty) ...[
              const Gap(AppSpacing.sm),
              Text(
                'Provider credentials are write-only on Komodo Core and '
                'preserved automatically when saving.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  String _awsSecretsSummary({
    required int gitCount,
    required int registryCount,
  }) {
    final secretCount = _awsSecretsController.text
        .split(RegExp(r'[\n,]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .length;
    final parts = <String>[
      if (secretCount > 0) '$secretCount secret${secretCount == 1 ? '' : 's'}',
      if (gitCount > 0) '$gitCount git',
      if (registryCount > 0)
        '$registryCount registr${registryCount == 1 ? 'y' : 'ies'}',
    ];
    return parts.isEmpty ? 'None' : parts.join(' · ');
  }
}

List<String> _providerSummaries(Object? raw) {
  if (raw is! List) return const [];
  final labels = <String>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final domain = (item['domain'] ?? '').toString().trim();
    if (domain.isEmpty) continue;
    final accounts = item['accounts'];
    final usernames = <String>[
      if (accounts is List)
        for (final acc in accounts)
          if (acc is Map &&
              (acc['username']?.toString().trim().isNotEmpty ?? false))
            acc['username'].toString().trim(),
    ];
    labels.add(
      usernames.isEmpty ? domain : '$domain (${usernames.join(', ')})',
    );
  }
  return labels;
}

String? _extractId(Map<String, dynamic> json) {
  final direct = json['id']?.toString().trim();
  if (direct != null && direct.isNotEmpty) return direct;
  final raw = json['_id'];
  if (raw is Map && raw[r'$oid'] != null) {
    return raw[r'$oid'].toString();
  }
  if (raw is String && raw.trim().isNotEmpty) return raw.trim();
  return null;
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return value.map((item) => item.toString()).toList();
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
}

_BuilderConfigShape _parseBuilderConfig(Object? raw) {
  if (raw is Map) {
    final map = Map<String, dynamic>.from(raw);
    final taggedType = map['type'];
    final taggedParams = map['params'];
    if (taggedType is String &&
        taggedType.trim().isNotEmpty &&
        taggedParams is Map) {
      return _BuilderConfigShape(
        variant: taggedType.trim(),
        raw: map,
        inner: Map<String, dynamic>.from(taggedParams),
        encoding: _ConfigEncoding.adjacentlyTagged,
      );
    }
    if (map.length == 1) {
      final entry = map.entries.first;
      if (entry.value is Map) {
        return _BuilderConfigShape(
          variant: entry.key,
          raw: map,
          inner: Map<String, dynamic>.from(entry.value as Map),
          encoding: _ConfigEncoding.externalTagged,
        );
      }
    }
    final type = (map['type'] ?? map['variant'])?.toString().trim();
    return _BuilderConfigShape(
      variant: (type?.isNotEmpty ?? false) ? type! : 'Url',
      raw: map,
      inner: map,
      encoding: _ConfigEncoding.map,
    );
  }
  return const _BuilderConfigShape(
    variant: 'Url',
    raw: <String, dynamic>{},
    inner: <String, dynamic>{},
    encoding: _ConfigEncoding.adjacentlyTagged,
  );
}
