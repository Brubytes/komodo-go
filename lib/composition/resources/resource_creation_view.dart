import 'dart:async';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/builds/build_detail_sections.dart';
import 'package:komodo_go/composition/deployments/deployment_detail_sections.dart';
import 'package:komodo_go/composition/repos/repo_detail_sections.dart';
import 'package:komodo_go/composition/stacks/stack_config_editor.dart';
import 'package:komodo_go/composition/syncs/sync_detail_sections.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/review/app_review_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_surface.dart';
import 'package:komodo_go/core/widgets/detail/detail_unsaved_changes.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/menus/komodo_select_menu_field.dart';
import 'package:komodo_go/core/widgets/segmented/app_segmented_control.dart';
import 'package:komodo_go/features/actions/data/models/action.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/actions/presentation/views/action_detail_view.dart';
import 'package:komodo_go/features/alerters/data/models/alerter.dart';
import 'package:komodo_go/features/alerters/presentation/providers/alerters_provider.dart';
import 'package:komodo_go/features/builders/data/builder_config_compatibility.dart';
import 'package:komodo_go/features/builders/data/models/builder_list_item.dart';
import 'package:komodo_go/features/builders/presentation/providers/builders_provider.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_provider.dart';
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/procedures/presentation/providers/procedures_provider.dart';
import 'package:komodo_go/features/procedures/presentation/views/procedure_detail_view.dart';
import 'package:komodo_go/features/providers/data/models/git_provider_account.dart';
import 'package:komodo_go/features/providers/presentation/providers/docker_registry_provider.dart';
import 'package:komodo_go/features/providers/presentation/providers/git_providers_provider.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/servers/presentation/views/server_detail/server_detail_sections.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';
import 'package:komodo_go/features/syncs/presentation/providers/syncs_provider.dart';
import 'package:komodo_go/shared/resources/data/resource_management_repository.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:material_ui/material_ui.dart';

enum ResourceCreationMode { template, copy, blank }

const _alerterEndpointTypes = <String>[
  'Custom',
  'Slack',
  'Discord',
  'Ntfy',
  'Pushover',
];

const _builderTypes = <String>['Server', 'Url', 'Aws'];

class ResourceCreationView extends ConsumerStatefulWidget {
  const ResourceCreationView({required this.kind, super.key});

  final ResourceKind kind;

  @override
  ConsumerState<ResourceCreationView> createState() =>
      _ResourceCreationViewState();
}

class _ResourceCreationViewState extends ConsumerState<ResourceCreationView> {
  final _nameController = TextEditingController();
  final _stackKey = GlobalKey<StackConfigEditorContentState>();
  final _deploymentKey = GlobalKey<DeploymentConfigEditorContentState>();
  final _serverKey = GlobalKey<ServerConfigEditorContentState>();
  final _actionKey = GlobalKey<ActionConfigEditorContentState>();
  final _procedureKey = GlobalKey<ProcedureConfigEditorContentState>();
  final _buildKey = GlobalKey<BuildConfigEditorContentState>();
  final _repoKey = GlobalKey<RepoConfigEditorContentState>();
  final _syncKey = GlobalKey<SyncConfigEditorContentState>();

  // Alerter inline creation fields
  var _alerterEnabled = false;
  String _alerterEndpointType = _alerterEndpointTypes.first;
  final _alerterUrlController = TextEditingController();
  final _alerterEmailController = TextEditingController();

  // Builder inline creation fields
  String _builderType = _builderTypes.first;
  final _builderServerIdController = TextEditingController();
  final _builderUrlAddressController = TextEditingController();
  final _builderUrlPasskeyController = TextEditingController();
  final _builderAwsRegionController = TextEditingController(text: 'us-east-1');
  final _builderAwsInstanceTypeController = TextEditingController(
    text: 'c5.2xlarge',
  );
  final _builderAwsVolumeGbController = TextEditingController(text: '20');

  ResourceCreationMode _mode = ResourceCreationMode.blank;
  var _advancedExpanded = false;

  /// The form was opened once: its values count even when it is collapsed.
  var _advancedOpened = false;
  String? _sourceId;
  String? _error;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _alerterUrlController.dispose();
    _alerterEmailController.dispose();
    _builderServerIdController.dispose();
    _builderUrlAddressController.dispose();
    _builderUrlPasskeyController.dispose();
    _builderAwsRegionController.dispose();
    _builderAwsInstanceTypeController.dispose();
    _builderAwsVolumeGbController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sources = _watchSources();
    final filteredSources = _mode == ResourceCreationMode.template
        ? sources.where((source) => source.template).toList()
        : sources;
    if (_sourceId != null &&
        !filteredSources.any((source) => source.id == _sourceId)) {
      _sourceId = null;
    }

    final scheme = Theme.of(context).colorScheme;

    return UnsavedChangesGuard(
      dirty: _nameController.text.trim().isNotEmpty || _advancedOpened,
      child: Scaffold(
        appBar: MainAppBar(
          title: 'Create ${widget.kind.singularLabel}',
          icon: widget.kind.icon,
        ),
        body: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            TextField(
              key: const ValueKey('resource_name'),
              autocorrect: false,
              enableSuggestions: false,
              smartQuotesType: SmartQuotesType.disabled,
              smartDashesType: SmartDashesType.disabled,
              controller: _nameController,
              enabled: !_saving,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'Unique resource name',
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Start from',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppSegmentedControl<ResourceCreationMode>(
              key: const ValueKey('creation_mode'),
              segments: const [
                AppSegmentOption(
                  value: ResourceCreationMode.blank,
                  icon: Icons.note_add_outlined,
                  label: 'Empty',
                ),
                AppSegmentOption(
                  value: ResourceCreationMode.template,
                  icon: Icons.auto_awesome_outlined,
                  label: 'Template',
                ),
                AppSegmentOption(
                  value: ResourceCreationMode.copy,
                  icon: Icons.copy_outlined,
                  label: 'Copy',
                ),
              ],
              value: _mode,
              onChanged: _saving
                  ? null
                  : (mode) => setState(() {
                      _mode = mode;
                      _sourceId = null;
                      _error = null;
                    }),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_mode != ResourceCreationMode.blank)
              DropdownButtonFormField<String>(
                key: const ValueKey('creation_source'),
                initialValue: _sourceId,
                decoration: InputDecoration(
                  labelText: _mode == ResourceCreationMode.template
                      ? 'Template'
                      : 'Resource to copy',
                  helperText: filteredSources.isEmpty
                      ? _mode == ResourceCreationMode.template
                            ? 'No templates are available.'
                            : 'No resources are available.'
                      : null,
                ),
                items: [
                  for (final source in filteredSources)
                    DropdownMenuItem(
                      value: source.id,
                      child: Text(source.name),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _sourceId = value),
              )
            else ...[
              if (widget.kind == ResourceKind.builders) ...[
                Text(
                  'Builder type',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppSegmentedControl<String>(
                  key: const ValueKey('builder_creation_type'),
                  segments: const [
                    AppSegmentOption(
                      value: 'Server',
                      icon: AppIcons.server,
                      label: 'Server',
                    ),
                    AppSegmentOption(
                      value: 'Url',
                      icon: AppIcons.network,
                      label: 'URL',
                    ),
                    AppSegmentOption(
                      value: 'Aws',
                      icon: AppIcons.factory,
                      label: 'AWS',
                    ),
                  ],
                  value: _builderType,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _builderType = value),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              if (_hasFullForm)
                Theme(
                  data: Theme.of(
                    context,
                  ).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    key: const ValueKey('configure_now'),
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: EdgeInsets.zero,
                    initiallyExpanded: _advancedExpanded,
                    maintainState: _advancedOpened,
                    onExpansionChanged: (v) => setState(() {
                      _advancedExpanded = v;
                      _advancedOpened = true;
                    }),
                    title: const Text('Configure now (advanced)'),
                    subtitle: const Text(
                      'Optional. You can also configure everything after creating.',
                    ),
                    children: [_buildFullForm()],
                  ),
                ),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(
                _error!,
                key: const ValueKey('creation_error'),
                style: TextStyle(color: scheme.error),
              ),
            ],
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: FilledButton.icon(
              key: const ValueKey('create_resource'),
              onPressed: _saving ? null : _create,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add),
              label: Text(_saving ? 'Creating…' : 'Create resource'),
            ),
          ),
        ),
      ),
    );
  }

  bool get _hasFullForm => switch (widget.kind) {
    ResourceKind.stacks ||
    ResourceKind.deployments ||
    ResourceKind.servers ||
    ResourceKind.actions ||
    ResourceKind.procedures ||
    ResourceKind.builds ||
    ResourceKind.repos ||
    ResourceKind.syncs ||
    ResourceKind.alerters ||
    ResourceKind.builders => true,
    _ => false,
  };

  List<_CreationSource> _watchSources() => switch (widget.kind) {
    ResourceKind.stacks => [
      ...?ref
          .watch(stacksProvider)
          .value
          ?.map(
            (item) => _CreationSource(
              id: item.id,
              name: item.name,
              template: item.template,
            ),
          ),
    ],
    ResourceKind.deployments => [
      ...?ref
          .watch(deploymentsProvider)
          .value
          ?.map(
            (item) => _CreationSource(
              id: item.id,
              name: item.name,
              template: item.template,
            ),
          ),
    ],
    ResourceKind.servers => [
      ...?ref
          .watch(serversProvider)
          .value
          ?.map(
            (item) => _CreationSource(
              id: item.id,
              name: item.name,
              template: item.template,
            ),
          ),
    ],
    ResourceKind.actions => [
      ...?ref
          .watch(actionsProvider)
          .value
          ?.map(
            (item) => _CreationSource(
              id: item.id,
              name: item.name,
              template: item.template,
            ),
          ),
    ],
    ResourceKind.procedures => [
      ...?ref
          .watch(proceduresProvider)
          .value
          ?.map(
            (item) => _CreationSource(
              id: item.id,
              name: item.name,
              template: item.template,
            ),
          ),
    ],
    ResourceKind.builds => [
      ...?ref
          .watch(buildsProvider)
          .value
          ?.map(
            (item) => _CreationSource(
              id: item.id,
              name: item.name,
              template: item.template,
            ),
          ),
    ],
    ResourceKind.repos => [
      ...?ref
          .watch(reposProvider)
          .value
          ?.map(
            (item) => _CreationSource(
              id: item.id,
              name: item.name,
              template: item.template,
            ),
          ),
    ],
    ResourceKind.syncs => [
      ...?ref
          .watch(syncsProvider)
          .value
          ?.map(
            (item) => _CreationSource(
              id: item.id,
              name: item.name,
              template: item.template,
            ),
          ),
    ],
    ResourceKind.alerters => [
      ...?ref
          .watch(alertersProvider)
          .value
          ?.map(
            (item) => _CreationSource(
              id: item.id,
              name: item.name,
              template: item.template,
            ),
          ),
    ],
    ResourceKind.builders => [
      ...?ref
          .watch(buildersProvider)
          .value
          ?.map(
            (item) => _CreationSource(
              id: item.id,
              name: item.name,
              template: item.template,
            ),
          ),
    ],
    _ => const [],
  };

  Widget _buildFullForm() {
    final servers = ref.watch(serversProvider).value ?? const <Server>[];
    final repos = ref.watch(reposProvider).value ?? const <RepoListItem>[];
    final builders =
        ref.watch(buildersProvider).value ?? const <BuilderListItem>[];
    final gitProviders =
        ref.watch(gitProvidersProvider).value ?? const <GitProviderAccount>[];
    final registries =
        ref.watch(dockerRegistryAccountsProvider).value ?? const [];
    return switch (widget.kind) {
      ResourceKind.stacks => StackConfigEditorContent(
        key: _stackKey,
        stackIdOrName: 'new',
        initialConfig: const StackConfig(),
        servers: servers,
        repos: repos,
        registryAccounts: registries,
        showKomodo24Options: ref
            .watch(komodoApiCapabilitiesProvider)
            .isAtLeastV24,
      ),
      ResourceKind.deployments => DeploymentConfigEditorContent(
        key: _deploymentKey,
        initialConfig: const DeploymentConfig(),
        imageLabel: 'Image',
        servers: servers,
        registryAccounts: registries,
      ),
      ResourceKind.servers => ServerConfigEditorContent(
        key: _serverKey,
        initialConfig: const ServerConfig(),
      ),
      ResourceKind.actions => ActionConfigEditorContent(
        key: _actionKey,
        initialConfig: const ActionConfig(),
      ),
      ResourceKind.procedures => ProcedureConfigEditorContent(
        key: _procedureKey,
        initialConfig: const ProcedureConfig(),
      ),
      ResourceKind.builds => BuildConfigEditorContent(
        key: _buildKey,
        initialConfig: const BuildConfig(),
        builders: builders,
        repos: repos,
      ),
      ResourceKind.repos => RepoConfigEditorContent(
        key: _repoKey,
        initialConfig: const RepoConfig(),
        servers: servers,
        builders: builders,
        gitProviders: gitProviders,
      ),
      ResourceKind.syncs => SyncConfigEditorContent(
        key: _syncKey,
        initialConfig: const ResourceSyncConfig(),
        repos: repos,
        gitProviders: gitProviders,
      ),
      ResourceKind.alerters => _buildAlerterForm(),
      ResourceKind.builders => _buildBuilderForm(servers),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _buildAlerterForm() {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: DetailSurface(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Enabled'),
              subtitle: const Text('Send alerts immediately after creation.'),
              value: _alerterEnabled,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _alerterEnabled = value),
            ),
            const Gap(8),
            KomodoSelectMenuField<String>(
              key: ValueKey('alerter_create_endpoint_$_alerterEndpointType'),
              value: _alerterEndpointType,
              decoration: const InputDecoration(
                labelText: 'Endpoint type',
                prefixIcon: Icon(AppIcons.plug),
              ),
              items: [
                for (final t in _alerterEndpointTypes)
                  KomodoSelectMenuItem(value: t, label: t),
              ],
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _alerterEndpointType = value);
                      }
                    },
            ),
            const Gap(12),
            TextField(
              key: const ValueKey('alerter_create_url'),
              controller: _alerterUrlController,
              enabled: !_saving,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Endpoint URL',
                hintText: 'https://...',
                prefixIcon: Icon(AppIcons.network),
              ),
            ),
            if (_alerterEndpointType == 'Ntfy') ...[
              const Gap(12),
              TextField(
                key: const ValueKey('alerter_create_email'),
                controller: _alerterEmailController,
                enabled: !_saving,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email (optional)',
                  prefixIcon: Icon(AppIcons.user),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBuilderForm(List<Server> servers) {
    final multiServer = ref
        .watch(komodoApiCapabilitiesProvider)
        .supportsMultipleServerBuilders;
    final selectedServerIds = _builderServerIdController.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: DetailSurface(
        padding: const EdgeInsets.all(14),
        child: switch (_builderType) {
          'Server' => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (servers.isNotEmpty) ...[
                KomodoSelectMenuField<String>(
                  key: const ValueKey('builder_create_server_select'),
                  value: multiServer
                      ? null
                      : servers.any(
                          (s) => s.id == selectedServerIds.firstOrNull,
                        )
                      ? selectedServerIds.first
                      : null,
                  decoration: InputDecoration(
                    labelText: multiServer ? 'Add server' : 'Target server',
                    prefixIcon: const Icon(AppIcons.server),
                  ),
                  items: [
                    for (final server in servers)
                      KomodoSelectMenuItem(
                        value: server.id,
                        label: server.name,
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) {
                          if (value == null) return;
                          setState(() {
                            if (!multiServer) {
                              _builderServerIdController.text = value;
                            } else if (!selectedServerIds.contains(value)) {
                              _builderServerIdController.text = [
                                ...selectedServerIds,
                                value,
                              ].join(', ');
                            }
                          });
                        },
                ),
                const Gap(12),
              ],
              TextField(
                key: const ValueKey('builder_create_server_ids'),
                controller: _builderServerIdController,
                enabled: !_saving,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: multiServer ? 'Server IDs' : 'Server ID',
                  hintText: multiServer
                      ? 'Comma-separated server IDs'
                      : 'Server ID',
                  prefixIcon: const Icon(AppIcons.server),
                ),
              ),
            ],
          ),
          'Url' => Column(
            children: [
              TextField(
                key: const ValueKey('builder_create_url_address'),
                controller: _builderUrlAddressController,
                enabled: !_saving,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Periphery address',
                  hintText: 'https://periphery:8120',
                  prefixIcon: Icon(AppIcons.network),
                ),
              ),
              const Gap(12),
              TextField(
                key: const ValueKey('builder_create_url_passkey'),
                controller: _builderUrlPasskeyController,
                enabled: !_saving,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Passkey (optional)',
                  prefixIcon: Icon(AppIcons.lock),
                ),
              ),
            ],
          ),
          'Aws' => Column(
            children: [
              TextField(
                key: const ValueKey('builder_create_aws_region'),
                controller: _builderAwsRegionController,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'AWS region',
                  hintText: 'us-east-1',
                  prefixIcon: Icon(AppIcons.factory),
                ),
              ),
              const Gap(12),
              TextField(
                key: const ValueKey('builder_create_aws_instance_type'),
                controller: _builderAwsInstanceTypeController,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Instance type',
                  hintText: 'c5.2xlarge',
                  prefixIcon: Icon(AppIcons.cpu),
                ),
              ),
              const Gap(12),
              TextField(
                key: const ValueKey('builder_create_aws_volume_gb'),
                controller: _builderAwsVolumeGbController,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Volume (GB)',
                  hintText: '20',
                  prefixIcon: Icon(AppIcons.hardDrive),
                ),
              ),
            ],
          ),
          _ => const SizedBox.shrink(),
        },
      ),
    );
  }

  Map<String, dynamic>? _buildConfig() {
    switch (widget.kind) {
      case ResourceKind.stacks:
        return _stackKey.currentState?.buildPartialConfigParams();
      case ResourceKind.deployments:
        final state = _deploymentKey.currentState;
        final validation = state?.validateDraft();
        if (validation != null) {
          _error = validation;
          return null;
        }
        return state?.buildPartialConfigParams();
      case ResourceKind.servers:
        return _serverKey.currentState?.buildPartialConfigParams();
      case ResourceKind.actions:
        return _actionKey.currentState?.buildPartialConfigParams();
      case ResourceKind.procedures:
        return _procedureKey.currentState?.buildPartialConfigParams();
      case ResourceKind.builds:
        return _buildKey.currentState?.buildPartialConfigParams();
      case ResourceKind.repos:
        return _repoKey.currentState?.buildPartialConfigParams();
      case ResourceKind.syncs:
        return _syncKey.currentState?.buildPartialConfigParams();
      case ResourceKind.alerters:
        final url = _alerterUrlController.text.trim();
        final email = _alerterEmailController.text.trim();
        return <String, dynamic>{
          'enabled': _alerterEnabled,
          if (url.isNotEmpty)
            'endpoint': AlerterEndpoint(
              type: _alerterEndpointType,
              url: url,
              email: email.isEmpty ? null : email,
            ).toApiPayload(),
        };
      case ResourceKind.builders:
        return _buildBuilderConfig();
      case ResourceKind.system:
      case ResourceKind.unknown:
        return null;
    }
  }

  Map<String, dynamic> _buildBuilderConfig({bool includeFields = true}) {
    if (!includeFields) {
      return <String, dynamic>{
        'type': _builderType,
        'params': <String, dynamic>{},
      };
    }
    final capabilities = ref.read(komodoApiCapabilitiesProvider);
    final params = switch (_builderType) {
      'Server' => serializeServerBuilderConfig(
        current: const <String, dynamic>{},
        serverIdsText: _builderServerIdController.text,
        capabilities: capabilities,
      ),
      'Url' => <String, dynamic>{
        if (_builderUrlAddressController.text.trim().isNotEmpty)
          'address': _builderUrlAddressController.text.trim(),
        if (_builderUrlPasskeyController.text.trim().isNotEmpty)
          'passkey': _builderUrlPasskeyController.text.trim(),
      },
      'Aws' => <String, dynamic>{
        if (_builderAwsRegionController.text.trim().isNotEmpty)
          'region': _builderAwsRegionController.text.trim(),
        if (_builderAwsInstanceTypeController.text.trim().isNotEmpty)
          'instance_type': _builderAwsInstanceTypeController.text.trim(),
        if (int.tryParse(_builderAwsVolumeGbController.text.trim()) != null)
          'volume_gb': int.parse(_builderAwsVolumeGbController.text.trim()),
      },
      _ => <String, dynamic>{},
    };
    return <String, dynamic>{'type': _builderType, 'params': params};
  }

  Future<void> _create() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a resource name.');
      return;
    }
    if (_mode != ResourceCreationMode.blank && _sourceId == null) {
      setState(() => _error = 'Select a source resource.');
      return;
    }
    final useConfig = _mode == ResourceCreationMode.blank;
    Map<String, dynamic>? config;
    if (useConfig) {
      if (_advancedOpened) {
        config = _buildConfig();
      } else if (widget.kind == ResourceKind.builders) {
        config = _buildBuilderConfig(includeFields: false);
      } else {
        config = <String, dynamic>{};
      }
      if (config == null) {
        setState(() => _error ??= 'The config editor is not ready.');
        return;
      }
    }
    final repository = ref.read(resourceManagementRepositoryProvider);
    if (repository == null) {
      setState(() => _error = 'No active Komodo connection.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = _mode == ResourceCreationMode.blank
        ? await repository.create(
            kind: widget.kind,
            name: name,
            config: config!,
          )
        : await repository.copyAndReturn(
            kind: widget.kind,
            id: _sourceId!,
            name: name,
          );
    if (!mounted) return;
    result.fold(
      (failure) {
        ref.read(appReviewServiceProvider).recordSessionError();
        setState(() {
          _saving = false;
          _error = failure.displayMessage;
        });
      },
      (created) {
        _invalidateList();
        unawaited(ref.read(appReviewServiceProvider).recordPositiveAction());
        AppSnackBar.show(
          context,
          '${widget.kind.singularLabel} created.',
          tone: AppSnackBarTone.success,
        );
        final destination = _detailLocation(created);
        if (destination == null) {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          } else {
            context.go(AppRoutes.komodoBuilders);
          }
        } else {
          context.replace(destination);
        }
      },
    );
  }

  void _invalidateList() {
    switch (widget.kind) {
      case ResourceKind.stacks:
        ref.invalidate(stacksProvider);
      case ResourceKind.deployments:
        ref.invalidate(deploymentsProvider);
      case ResourceKind.servers:
        ref.invalidate(serversProvider);
      case ResourceKind.actions:
        ref.invalidate(actionsProvider);
      case ResourceKind.procedures:
        ref.invalidate(proceduresProvider);
      case ResourceKind.builds:
        ref.invalidate(buildsProvider);
      case ResourceKind.repos:
        ref.invalidate(reposProvider);
      case ResourceKind.syncs:
        ref.invalidate(syncsProvider);
      case ResourceKind.alerters:
        ref.invalidate(alertersProvider);
      case ResourceKind.builders:
        ref.invalidate(buildersProvider);
      case ResourceKind.system:
      case ResourceKind.unknown:
        return;
    }
  }

  String? _detailLocation(CreatedResource resource) {
    if (widget.kind == ResourceKind.builders) {
      return null;
    }
    if (widget.kind == ResourceKind.alerters) {
      return '${AppRoutes.komodoAlerters}/${resource.id}';
    }
    final base = switch (widget.kind) {
      ResourceKind.stacks => AppRoutes.stacks,
      ResourceKind.deployments => AppRoutes.deployments,
      ResourceKind.servers => AppRoutes.servers,
      ResourceKind.actions => AppRoutes.actions,
      ResourceKind.procedures => AppRoutes.procedures,
      ResourceKind.builds => AppRoutes.builds,
      ResourceKind.repos => AppRoutes.repos,
      ResourceKind.syncs => AppRoutes.syncs,
      _ => AppRoutes.resources,
    };
    return '$base/${resource.id}?name=${Uri.encodeComponent(resource.name)}';
  }
}

class _CreationSource {
  const _CreationSource({
    required this.id,
    required this.name,
    required this.template,
  });

  final String id;
  final String name;
  final bool template;
}
