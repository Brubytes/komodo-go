import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/menus/komodo_select_menu_field.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/segmented/app_segmented_control.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/deployments/presentation/widgets/deployment_card.dart';
import 'package:komodo_go/features/providers/data/models/docker_registry_account.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syntax_highlight/syntax_highlight.dart';

/// App bar status line for a deployment: its current state.
MainAppBarStatus deploymentAppBarStatus(Deployment deployment) {
  final state = deployment.info?.state ?? DeploymentState.unknown;
  final hasUpdate =
      state.isRunning && (deployment.info?.updateAvailable ?? false);
  return MainAppBarStatus(
    label: state.displayName,
    detail: hasUpdate ? 'Update available' : null,
    tone: deploymentStateTone(state, hasUpdate: hasUpdate),
  );
}

class DeploymentHeader extends StatelessWidget {
  const DeploymentHeader({
    required this.deployment,
    required this.serverName,
    required this.buildName,
    required this.onAction,
    this.serverTone,
    this.onServerTap,
    this.onBuildTap,
    super.key,
  });

  final Deployment deployment;
  final String? serverName;
  final PillTone? serverTone;
  final String? buildName;
  final ValueChanged<DeploymentAction> onAction;
  final VoidCallback? onServerTap;
  final VoidCallback? onBuildTap;

  @override
  Widget build(BuildContext context) {
    final state = deployment.info?.state ?? DeploymentState.unknown;
    final image = deployment.imageLabel;
    final serverId =
        deployment.config?.serverId ?? deployment.info?.serverId ?? '';
    final buildId = deployment.info?.buildId?.trim() ?? '';

    return DetailResourceHeader(
      banner: _banner(
        state,
        // Core refuses the container actions for a deployment in Swarm mode.
        onSwarm: deployment.info?.swarmId.isNotEmpty ?? false,
      ),
      facts: [
        if (serverId.isNotEmpty)
          DetailFact(
            icon: AppIcons.server,
            label: 'Server',
            value: (serverName ?? '').isNotEmpty ? serverName! : serverId,
            tone: serverTone,
            onTap: onServerTap,
          ),
        if (image.isNotEmpty)
          DetailFact(
            icon: AppIcons.package,
            label: 'Image',
            value: image,
            fullValue: image,
          ),
        if (buildId.isNotEmpty)
          DetailFact(
            icon: AppIcons.builds,
            label: 'Build',
            value: (buildName ?? '').isNotEmpty ? buildName! : buildId,
            onTap: onBuildTap,
          ),
      ],
      tags: deployment.tags,
      description: deployment.description,
    );
  }

  Widget? _banner(DeploymentState state, {required bool onSwarm}) {
    if (state == DeploymentState.dead) {
      return DetailAttentionBanner(
        icon: AppIcons.error,
        message: 'Deployment is dead',
        tone: PillTone.alert,
        actionLabel: 'Redeploy',
        onAction: () => onAction(DeploymentAction.deploy),
      );
    }
    if (state == DeploymentState.unhealthy) {
      return DetailAttentionBanner(
        icon: AppIcons.error,
        message: 'Container healthcheck is failing',
        tone: PillTone.alert,
        actionLabel: onSwarm ? null : 'Restart',
        onAction: onSwarm ? null : () => onAction(DeploymentAction.restart),
      );
    }
    if (state == DeploymentState.restarting) {
      return DetailAttentionBanner(
        icon: AppIcons.error,
        message: 'Container is restarting',
        tone: PillTone.alert,
        actionLabel: 'Redeploy',
        onAction: () => onAction(DeploymentAction.deploy),
      );
    }
    return null;
  }
}

class DeploymentConfigContent extends StatelessWidget {
  const DeploymentConfigContent({
    required this.deployment,
    required this.serverName,
    super.key,
  });

  final Deployment deployment;
  final String? serverName;

  @override
  Widget build(BuildContext context) {
    final config = deployment.config;
    if (config == null) {
      return const Text('Configuration not available');
    }

    final serverId = config.serverId;
    final isHostNetwork = config.network.trim().toLowerCase() == 'host';
    final ports = config.ports.trim();
    final volumes = config.volumes.trim();
    final environment = config.environment.trim();
    final labels = config.labels.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (serverId.isNotEmpty) ...[
          DetailSubCard(
            title: 'Server',
            icon: AppIcons.server,
            child: DetailKeyValueRow(
              label: 'Server',
              value: serverName ?? serverId,
              bottomPadding: 0,
            ),
          ),
          const Gap(12),
        ],
        DetailSubCard(
          title: 'Image',
          icon: AppIcons.deployments,
          child: Column(
            children: [
              DetailKeyValueRow(
                label: 'Image',
                value: deployment.imageLabel.isNotEmpty
                    ? deployment.imageLabel
                    : '—',
              ),
              DetailKeyValueRow(
                label: 'Registry account',
                value: config.imageRegistryAccount.trim().isNotEmpty
                    ? config.imageRegistryAccount.trim()
                    : '—',
                bottomPadding: 0,
              ),
            ],
          ),
        ),
        if (config.network.trim().isNotEmpty ||
            config.links.isNotEmpty ||
            (!isHostNetwork && ports.isNotEmpty)) ...[
          const Gap(12),
          DetailSubCard(
            title: 'Network',
            icon: AppIcons.network,
            child: Column(
              children: [
                DetailKeyValueRow(
                  label: 'Network mode',
                  value: config.network.trim().isNotEmpty
                      ? config.network.trim()
                      : '—',
                ),
                if (!isHostNetwork && ports.isNotEmpty) ...[
                  const DetailKeyValueRow(
                    label: 'Ports',
                    value: '',
                  ),
                  DetailCodeBlock(code: ports),
                  if (config.links.isNotEmpty) const Gap(10),
                ],
                if (config.links.isNotEmpty)
                  const DetailKeyValueRow(
                    label: 'Links',
                    value: '',
                  ),
                if (config.links.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: DetailPillList(
                      items: config.links,
                      emptyLabel: 'No links',
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (environment.isNotEmpty) ...[
          const Gap(12),
          DetailSubCard(
            title: 'Environment',
            icon: AppIcons.settings,
            child: DetailCodeBlock(code: environment),
          ),
        ],
        if (volumes.isNotEmpty) ...[
          const Gap(12),
          DetailSubCard(
            title: 'Volumes',
            icon: AppIcons.package,
            child: DetailCodeBlock(code: volumes),
          ),
        ],
        if (config.restart != null) ...[
          const Gap(12),
          DetailSubCard(
            title: 'Restart Mode',
            icon: AppIcons.settings,
            child: DetailKeyValueRow(
              label: 'Restart',
              value: config.restart.toString(),
              bottomPadding: 0,
            ),
          ),
        ],
        const Gap(12),
        DetailSubCard(
          title: 'Auto Update',
          icon: AppIcons.updateAvailable,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              StatusPill.onOff(
                isOn: config.pollForUpdates,
                onLabel: 'Polling on',
                offLabel: 'Polling off',
                onIcon: AppIcons.ok,
                offIcon: AppIcons.pause,
              ),
              StatusPill.onOff(
                isOn: config.autoUpdate,
                onLabel: 'Auto update',
                offLabel: 'Manual update',
                onIcon: AppIcons.ok,
                offIcon: AppIcons.pause,
              ),
              StatusPill.onOff(
                isOn: config.redeployOnBuild,
                onLabel: 'Redeploy on build',
                offLabel: 'Manual redeploy',
                onIcon: AppIcons.ok,
                offIcon: AppIcons.pause,
              ),
              StatusPill.onOff(
                isOn: config.sendAlerts,
                onLabel: 'Alerts on',
                offLabel: 'Alerts off',
                onIcon: AppIcons.ok,
                offIcon: AppIcons.notifications,
              ),
            ],
          ),
        ),
        if (config.command.isNotEmpty) ...[
          const Gap(12),
          DetailSubCard(
            title: 'Command',
            icon: AppIcons.activity,
            child: DetailKeyValueRow(
              label: 'Command',
              value: config.command,
              bottomPadding: 0,
            ),
          ),
        ],
        if (labels.isNotEmpty) ...[
          const Gap(12),
          DetailSubCard(
            title: 'Labels',
            icon: AppIcons.tag,
            child: DetailCodeBlock(code: labels),
          ),
        ],
        if (config.extraArgs.isNotEmpty) ...[
          const Gap(12),
          DetailSubCard(
            title: 'Extra Args',
            icon: AppIcons.settings,
            child: DetailPillList(
              items: config.extraArgs,
              emptyLabel: 'No args',
            ),
          ),
        ],
        if (config.terminationSignal != null ||
            config.terminationTimeout > 0 ||
            config.termSignalLabels.isNotEmpty) ...[
          const Gap(12),
          DetailSubCard(
            title: 'Termination',
            icon: AppIcons.warning,
            child: Column(
              children: [
                if (config.terminationSignal != null)
                  DetailKeyValueRow(
                    label: 'Default signal',
                    value: config.terminationSignal.toString(),
                  ),
                if (config.terminationTimeout > 0)
                  DetailKeyValueRow(
                    label: 'Timeout',
                    value: '${config.terminationTimeout}s',
                  ),
                if (config.termSignalLabels.isNotEmpty)
                  DetailKeyValueRow(
                    label: 'Signal labels',
                    value: config.termSignalLabels,
                    bottomPadding: 0,
                  )
                else
                  const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

enum DeploymentImageMode { image, build }

class DeploymentConfigEditorContent extends ConsumerStatefulWidget {
  const DeploymentConfigEditorContent({
    required this.initialConfig,
    required this.imageLabel,
    this.servers = const [],
    this.registryAccounts = const [],
    this.onDirtyChanged,
    super.key,
  });

  final DeploymentConfig initialConfig;
  final String imageLabel;
  final List<Server> servers;
  final List<DockerRegistryAccount> registryAccounts;
  final ValueChanged<bool>? onDirtyChanged;

  @override
  ConsumerState<DeploymentConfigEditorContent> createState() =>
      DeploymentConfigEditorContentState();
}

class DeploymentConfigEditorContentState
    extends ConsumerState<DeploymentConfigEditorContent> {
  static const _builtinNetworkOptions = <String>['bridge', 'host'];

  // Komodo expects docker-style restart strings:
  //   no | on-failure | always | unless-stopped
  static const _restartOptions = <String>[
    'no',
    'on-failure',
    'always',
    'unless-stopped',
  ];

  static const _restartLabels = <String, String>{
    'no': 'No',
    'on-failure': 'On failure',
    'always': 'Always',
    'unless-stopped': 'Unless stopped',
  };

  static const _terminationSignalOptions = <String>[
    'SigHup',
    'SigInt',
    'SigQuit',
    'SigTerm',
  ];

  late DeploymentConfig _initial;

  var _lastDirty = false;
  var _suppressDirtyNotify = false;

  late final TextEditingController _serverId;
  late final TextEditingController _customName;
  late final TextEditingController _imageRegistryAccount;
  late final TextEditingController _network;
  late final TextEditingController _command;
  late final TextEditingController _terminationTimeout;
  late final TextEditingController _termSignalLabels;
  late final TextEditingController _image;
  late final TextEditingController _buildId;
  DeploymentImageMode _imageMode = DeploymentImageMode.image;
  BuildVersion _buildVersion = const BuildVersion();

  final List<TextEditingController> _linkControllers = [];
  final List<TextEditingController> _extraArgControllers = [];

  var _networkOptions = <String>['', ..._builtinNetworkOptions];
  var _loadingNetworkOptions = false;
  String _networkOptionsForServer = '';

  late CodeEditorController _portsController;
  late CodeEditorController _volumesController;
  late CodeEditorController _environmentController;
  late CodeEditorController _labelsController;

  bool _skipSecretInterp = false;
  bool _redeployOnBuild = false;
  bool _pollForUpdates = false;
  bool _autoUpdate = false;
  bool _sendAlerts = false;
  bool _sendUnhealthyAlerts = true;

  String? _restart;
  String? _terminationSignal;

  @override
  void initState() {
    super.initState();
    _initial = widget.initialConfig;

    _serverId = TextEditingController(text: _initial.serverId);
    _customName = TextEditingController(text: _initial.customName);
    _imageRegistryAccount = TextEditingController(
      text: _initial.imageRegistryAccount,
    );
    _network = TextEditingController(text: _initial.network);
    _command = TextEditingController(text: _initial.command);
    _terminationTimeout = TextEditingController(
      text: _initial.terminationTimeout.toString(),
    );
    _termSignalLabels = TextEditingController(text: _initial.termSignalLabels);

    _setRowControllers(_linkControllers, _initial.links);
    _setRowControllers(_extraArgControllers, _initial.extraArgs);

    final parsedImage = _parseImageSpec(_initial.image);
    _imageMode = parsedImage.mode;
    _image = TextEditingController(text: parsedImage.image);
    _buildId = TextEditingController(text: parsedImage.buildId);
    _buildVersion = parsedImage.buildVersion;

    _skipSecretInterp = _initial.skipSecretInterp;
    _redeployOnBuild = _initial.redeployOnBuild;
    _pollForUpdates = _initial.pollForUpdates;
    _autoUpdate = _initial.autoUpdate;
    _sendAlerts = _initial.sendAlerts;
    _sendUnhealthyAlerts = _initial.sendUnhealthyAlerts;

    _restart = _normalizeRestart(_initial.restart);
    _terminationSignal = _stringOrNull(_initial.terminationSignal);

    _portsController = _createCodeController(
      language: 'yaml',
      text: _initial.ports,
    );
    _volumesController = _createCodeController(
      language: 'yaml',
      text: _initial.volumes,
    );
    _environmentController = _createCodeController(
      language: 'yaml',
      text: _initial.environment,
    );
    _labelsController = _createCodeController(
      language: 'yaml',
      text: _initial.labels,
    );

    for (final c in <ChangeNotifier>[
      _serverId,
      _customName,
      _imageRegistryAccount,
      _network,
      _command,
      _terminationTimeout,
      _termSignalLabels,
      _image,
      _buildId,
      _portsController,
      _volumesController,
      _environmentController,
      _labelsController,
    ]) {
      c.addListener(_notifyDirtyIfChanged);
    }

    _serverId.addListener(_maybeRefreshNetworkOptions);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refreshNetworkOptions(_serverId.text.trim());
    });
  }

  @override
  void didUpdateWidget(covariant DeploymentConfigEditorContent oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.initialConfig != oldWidget.initialConfig) {
      final dirty = buildPartialConfigParams().isNotEmpty;
      if (!dirty) {
        resetTo(widget.initialConfig);
      }
    }
  }

  @override
  void dispose() {
    for (final c in <ChangeNotifier>[
      _serverId,
      _customName,
      _imageRegistryAccount,
      _network,
      _command,
      _terminationTimeout,
      _termSignalLabels,
      _image,
      _buildId,
      _portsController,
      _volumesController,
      _environmentController,
      _labelsController,
    ]) {
      c.removeListener(_notifyDirtyIfChanged);
    }

    _serverId
      ..removeListener(_maybeRefreshNetworkOptions)
      ..dispose();
    _customName.dispose();
    _imageRegistryAccount.dispose();
    _network.dispose();
    _command.dispose();
    _terminationTimeout.dispose();
    _termSignalLabels.dispose();
    _image.dispose();
    _buildId.dispose();

    _disposeRowControllers(_linkControllers);
    _disposeRowControllers(_extraArgControllers);

    _portsController.dispose();
    _volumesController.dispose();
    _environmentController.dispose();
    _labelsController.dispose();
    super.dispose();
  }

  CodeEditorController _createCodeController({
    required String language,
    required String text,
  }) {
    return AppSyntaxHighlight.createController(
      language: language,
      text: text,
    );
  }

  static ({
    DeploymentImageMode mode,
    String image,
    String buildId,
    BuildVersion buildVersion,
  })
  _parseImageSpec(Object? image) {
    if (image is Map) {
      final type = image['type']?.toString();
      if (type == 'Build') {
        final params = image['params'] is Map
            ? Map<String, dynamic>.from(image['params'] as Map)
            : Map<String, dynamic>.from(image);
        final id = (params['build_id'] ?? params['id'] ?? '').toString().trim();
        final versionRaw = params['version'];
        final version = versionRaw is Map
            ? BuildVersion.fromJson(Map<String, dynamic>.from(versionRaw))
            : const BuildVersion();
        return (
          mode: DeploymentImageMode.build,
          image: '',
          buildId: id,
          buildVersion: version,
        );
      }
      final buildVariant = image['Build'];
      if (buildVariant is Map) {
        final id = (buildVariant['build_id'] ?? buildVariant['id'] ?? '')
            .toString()
            .trim();
        final versionRaw = buildVariant['version'];
        final version = versionRaw is Map
            ? BuildVersion.fromJson(Map<String, dynamic>.from(versionRaw))
            : const BuildVersion();
        return (
          mode: DeploymentImageMode.build,
          image: '',
          buildId: id,
          buildVersion: version,
        );
      }
    }
    return (
      mode: DeploymentImageMode.image,
      image: _imageTextFromDynamic(image),
      buildId: '',
      buildVersion: const BuildVersion(),
    );
  }

  static String _imageTextFromDynamic(Object? image) {
    if (image == null) return '';
    if (image is String) return image;
    if (image is Map) {
      final params = image['params'];
      if (params is Map) {
        final nested = params['image'];
        if (nested is String) return nested;
      }

      final direct = image['image'];
      if (direct is String) return direct;

      final variant = image['Image'];
      if (variant is Map) {
        final nested = variant['image'];
        if (nested is String) return nested;
      }
    }
    return '';
  }

  void _disposeRowControllers(List<TextEditingController> controllers) {
    for (final c in controllers) {
      c
        ..removeListener(_notifyDirtyIfChanged)
        ..dispose();
    }
    controllers.clear();
  }

  void _setRowControllers(
    List<TextEditingController> target,
    List<String> values,
  ) {
    _disposeRowControllers(target);

    final cleaned = values.map((e) => e.trim()).where((e) => e.isNotEmpty);
    target.addAll(cleaned.map((e) => TextEditingController(text: e)).toList());
    for (final c in target) {
      c.addListener(_notifyDirtyIfChanged);
    }
  }

  void _addRow(List<TextEditingController> target) {
    setState(() {
      final c = TextEditingController()..addListener(_notifyDirtyIfChanged);
      target.add(c);
    });
    _notifyDirtyIfChanged();
  }

  void _removeRow(List<TextEditingController> target, int index) {
    if (index < 0 || index >= target.length) return;
    setState(() {
      target.removeAt(index)
        ..removeListener(_notifyDirtyIfChanged)
        ..dispose();
    });
    _notifyDirtyIfChanged();
  }

  void _maybeRefreshNetworkOptions() {
    final serverId = _serverId.text.trim();
    if (serverId == _networkOptionsForServer) return;
    _refreshNetworkOptions(serverId);
  }

  void _refreshNetworkOptions(String serverId) {
    final trimmed = serverId.trim();
    if (!mounted) return;

    if (trimmed.isEmpty) {
      setState(() {
        _networkOptionsForServer = '';
        _loadingNetworkOptions = false;
        _networkOptions = <String>['', ..._builtinNetworkOptions];
      });
      return;
    }

    setState(() {
      _networkOptionsForServer = trimmed;
      _loadingNetworkOptions = true;
    });

    // Invalidate the provider to trigger a fresh fetch and listen for updates.
    ref.invalidate(dockerNetworksProvider(trimmed));
  }

  static bool _listsEqual(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static String? _stringOrNull(Object? value) {
    if (value is String && value.trim().isNotEmpty) return value.trim();
    return null;
  }

  static String? _normalizeRestart(Object? value) {
    final raw = _stringOrNull(value);
    if (raw == null) return null;

    final lower = raw.toLowerCase();
    if (_restartOptions.contains(lower)) return lower;

    // Legacy values used by the UI previously / rust-style enum variant names.
    switch (raw) {
      case 'NoRestart':
        return 'no';
      case 'OnFailure':
        return 'on-failure';
      case 'Always':
        return 'always';
      case 'UnlessStopped':
        return 'unless-stopped';
    }

    // Best-effort normalization of other common shapes.
    switch (lower.replaceAll('_', '').replaceAll('-', '')) {
      case 'norestart':
        return 'no';
      case 'onfailure':
        return 'on-failure';
      case 'unlessstopped':
        return 'unless-stopped';
    }

    return null;
  }

  void resetTo(DeploymentConfig config) {
    _suppressDirtyNotify = true;

    _setRowControllers(_linkControllers, config.links);
    _setRowControllers(_extraArgControllers, config.extraArgs);

    final parsedImage = _parseImageSpec(config.image);
    setState(() {
      _initial = config;
      _serverId.text = config.serverId;
      _customName.text = config.customName;
      _imageRegistryAccount.text = config.imageRegistryAccount;
      _network.text = config.network;
      _command.text = config.command;
      _terminationTimeout.text = config.terminationTimeout.toString();
      _termSignalLabels.text = config.termSignalLabels;
      _imageMode = parsedImage.mode;
      _image.text = parsedImage.image;
      _buildId.text = parsedImage.buildId;
      _buildVersion = parsedImage.buildVersion;

      _skipSecretInterp = config.skipSecretInterp;
      _redeployOnBuild = config.redeployOnBuild;
      _pollForUpdates = config.pollForUpdates;
      _autoUpdate = config.autoUpdate;
      _sendAlerts = config.sendAlerts;
      _sendUnhealthyAlerts = config.sendUnhealthyAlerts;

      _restart = _normalizeRestart(config.restart);
      _terminationSignal = _stringOrNull(config.terminationSignal);

      _portsController.text = config.ports;
      _volumesController.text = config.volumes;
      _environmentController.text = config.environment;
      _labelsController.text = config.labels;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refreshNetworkOptions(_serverId.text.trim());
    });

    _suppressDirtyNotify = false;
    _lastDirty = false;
    widget.onDirtyChanged?.call(false);
  }

  void _notifyDirtyIfChanged() {
    if (_suppressDirtyNotify) return;

    final dirty = buildPartialConfigParams().isNotEmpty;
    if (dirty == _lastDirty) return;
    _lastDirty = dirty;
    widget.onDirtyChanged?.call(dirty);
  }

  String? validateDraft() {
    final timeoutText = _terminationTimeout.text.trim();
    if (timeoutText.isNotEmpty && int.tryParse(timeoutText) == null) {
      return 'Termination timeout must be an integer.';
    }
    if (_imageMode == DeploymentImageMode.build &&
        _buildId.text.trim().isEmpty) {
      return 'Select a build to link, or switch the image source back to Image.';
    }
    return null;
  }

  Map<String, dynamic> buildPartialConfigParams() {
    final partial = <String, dynamic>{};

    void setIfChanged(String key, Object? value, Object? initialValue) {
      if (value == null) return;
      if (value is String) {
        final v = value.trim();
        final i = (initialValue is String) ? initialValue.trim() : '';
        if (v != i) partial[key] = v;
        return;
      }
      if (value != initialValue) partial[key] = value;
    }

    void setListIfChanged(String key, List<String> list, List<String> initial) {
      final cleaned = list
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final initCleaned = initial
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (cleaned.length != initCleaned.length) {
        partial[key] = cleaned;
        return;
      }
      for (var i = 0; i < cleaned.length; i++) {
        if (cleaned[i] != initCleaned[i]) {
          partial[key] = cleaned;
          return;
        }
      }
    }

    setIfChanged('server_id', _serverId.text, _initial.serverId);
    if (ref.read(komodoApiCapabilitiesProvider).supportsDeploymentCustomName) {
      setIfChanged('custom_name', _customName.text, _initial.customName);
    }
    setIfChanged(
      'image_registry_account',
      _imageRegistryAccount.text,
      _initial.imageRegistryAccount,
    );

    setIfChanged(
      'skip_secret_interp',
      _skipSecretInterp,
      _initial.skipSecretInterp,
    );
    setIfChanged(
      'redeploy_on_build',
      _redeployOnBuild,
      _initial.redeployOnBuild,
    );
    setIfChanged('poll_for_updates', _pollForUpdates, _initial.pollForUpdates);
    setIfChanged('auto_update', _autoUpdate, _initial.autoUpdate);
    setIfChanged('send_alerts', _sendAlerts, _initial.sendAlerts);
    setIfChanged(
      'send_unhealthy_alerts',
      _sendUnhealthyAlerts,
      _initial.sendUnhealthyAlerts,
    );

    setIfChanged('network', _network.text, _initial.network);
    setIfChanged('command', _command.text, _initial.command);

    final timeoutText = _terminationTimeout.text.trim();
    final timeout = int.tryParse(timeoutText);
    if (timeout != null && timeout != _initial.terminationTimeout) {
      partial['termination_timeout'] = timeout;
    }

    setIfChanged(
      'term_signal_labels',
      _termSignalLabels.text,
      _initial.termSignalLabels,
    );

    final ports = _portsController.text.trim();
    if (ports != _initial.ports.trim()) partial['ports'] = ports;

    final volumes = _volumesController.text.trim();
    if (volumes != _initial.volumes.trim()) partial['volumes'] = volumes;

    final environment = _environmentController.text.trim();
    if (environment != _initial.environment.trim()) {
      partial['environment'] = environment;
    }

    final labels = _labelsController.text.trim();
    if (labels != _initial.labels.trim()) partial['labels'] = labels;

    final links = _linkControllers.map((c) => c.text).toList();
    setListIfChanged('links', links, _initial.links);

    final extraArgs = _extraArgControllers.map((c) => c.text).toList();
    setListIfChanged('extra_args', extraArgs, _initial.extraArgs);

    final initialImage = _parseImageSpec(_initial.image);
    if (_imageMode == DeploymentImageMode.build) {
      final buildId = _buildId.text.trim();
      final changed =
          initialImage.mode != DeploymentImageMode.build ||
          buildId != initialImage.buildId ||
          _buildVersion != initialImage.buildVersion;
      if (changed) {
        partial['image'] = {
          'type': 'Build',
          'params': {
            'build_id': buildId,
            'version': {
              'major': _buildVersion.major,
              'minor': _buildVersion.minor,
              'patch': _buildVersion.patch,
            },
          },
        };
      }
    } else {
      final imageText = _image.text.trim();
      final changed =
          initialImage.mode != DeploymentImageMode.image ||
          imageText != initialImage.image.trim();
      if (changed) {
        partial['image'] = {
          'type': 'Image',
          'params': {'image': imageText},
        };
      }
    }

    if (_restart != null && _restart!.trim().isNotEmpty) {
      final initialRestart = _normalizeRestart(_initial.restart) ?? '';
      setIfChanged('restart', _restart, initialRestart);
    }

    if (_terminationSignal != null && _terminationSignal!.trim().isNotEmpty) {
      final initialSignal = _stringOrNull(_initial.terminationSignal);
      setIfChanged(
        'termination_signal',
        _terminationSignal,
        initialSignal ?? '',
      );
    }

    return partial;
  }

  Widget _buildDeploymentBuildSelector(
    BuildContext context,
    ColorScheme scheme,
  ) {
    final builds = List<BuildListItem>.from(
      ref.watch(buildsProvider).value ?? const <BuildListItem>[],
    )..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final selectedBuildId = _buildId.text.trim();
    final buildInList =
        selectedBuildId.isEmpty || builds.any((b) => b.id == selectedBuildId);
    final versionsAsync = selectedBuildId.isEmpty
        ? const AsyncValue<List<BuildVersionEntry>>.data([])
        : ref.watch(buildVersionsProvider(selectedBuildId));
    final versions = versionsAsync.value ?? const <BuildVersionEntry>[];

    final currentVersionKey = _buildVersion.label;
    final versionItems = <KomodoSelectMenuItem<String>>[
      const KomodoSelectMenuItem(value: '0.0.0', label: 'Latest (0.0.0)'),
      for (final entry in versions)
        if (entry.version.label != '0.0.0')
          KomodoSelectMenuItem(
            value: entry.version.label,
            label: 'v${entry.version.label}',
          ),
    ];
    final versionInItems = versionItems.any(
      (i) => i.value == currentVersionKey,
    );
    if (!versionInItems && currentVersionKey != '0.0.0') {
      versionItems.add(
        KomodoSelectMenuItem(
          value: currentVersionKey,
          label: 'v$currentVersionKey',
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (builds.isNotEmpty)
          KomodoSelectMenuField<String>(
            key: ValueKey(
              'deployment_build_select_${builds.length}_$selectedBuildId',
            ),
            value: buildInList ? selectedBuildId : null,
            decoration: InputDecoration(
              labelText: 'Linked Build',
              prefixIcon: const Icon(AppIcons.builds),
              helperStyle: TextStyle(color: scheme.onSurfaceVariant),
              helperText: 'Deploy the image built by a Komodo Build.',
            ),
            items: [
              const KomodoSelectMenuItem(value: '', label: 'Select build…'),
              for (final b in builds)
                KomodoSelectMenuItem(value: b.id, label: b.name),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                _buildId.text = value;
                _buildVersion = const BuildVersion();
              });
              _notifyDirtyIfChanged();
            },
          )
        else
          TextFormField(
            key: const ValueKey('deployment_build_id_field'),
            controller: _buildId,
            decoration: InputDecoration(
              labelText: 'Build ID',
              prefixIcon: const Icon(AppIcons.builds),
              helperStyle: TextStyle(color: scheme.onSurfaceVariant),
              helperText: 'Enter the target Build ID.',
            ),
          ),
        if (builds.isNotEmpty && !buildInList) ...[
          const Gap(8),
          TextFormField(
            controller: _buildId,
            decoration: const InputDecoration(
              labelText: 'Build ID (manual)',
              prefixIcon: Icon(AppIcons.tag),
              helperText: 'Current build ID was not found in the builds list.',
            ),
          ),
        ],
        const Gap(12),
        KomodoSelectMenuField<String>(
          key: ValueKey(
            'deployment_build_version_${selectedBuildId}_${versionItems.length}_$currentVersionKey',
          ),
          value: currentVersionKey,
          decoration: InputDecoration(
            labelText: 'Build version',
            prefixIcon: const Icon(AppIcons.tag),
            helperStyle: TextStyle(color: scheme.onSurfaceVariant),
            helperText: versionsAsync.isLoading
                ? 'Loading built versions…'
                : versions.isEmpty
                ? 'Defaults to Latest (0.0.0) when no versions exist yet.'
                : '${versions.length} built ${versions.length == 1 ? 'version' : 'versions'} available.',
          ),
          items: versionItems,
          onChanged: selectedBuildId.isEmpty
              ? null
              : (value) {
                  if (value == null) return;
                  final parts = value.split('.');
                  if (parts.length == 3) {
                    setState(() {
                      _buildVersion = BuildVersion(
                        major: int.tryParse(parts[0]) ?? 0,
                        minor: int.tryParse(parts[1]) ?? 0,
                        patch: int.tryParse(parts[2]) ?? 0,
                      );
                    });
                    _notifyDirtyIfChanged();
                  }
                },
        ),
      ],
    );
  }

  String _summaryServer() {
    final id = _serverId.text.trim();
    if (id.isEmpty) return 'Not set';
    for (final server in widget.servers) {
      if (server.id == id) return server.name;
    }
    return id;
  }

  String _summaryLines(String text, String noun) {
    final count = text.split('\n').where((l) => l.trim().isNotEmpty).length;
    if (count == 0) return 'None';
    return '$count $noun${count == 1 ? '' : 's'}';
  }

  String _summaryCount(List<TextEditingController> controllers, String noun) {
    final count = controllers.where((c) => c.text.trim().isNotEmpty).length;
    if (count == 0) return 'None';
    return '$count $noun${count == 1 ? '' : 's'}';
  }

  String _summaryAutoUpdate() {
    final on = [
      if (_pollForUpdates) 'Polling',
      if (_autoUpdate) 'Auto update',
    ];
    return on.isEmpty ? 'All off' : on.join(' · ');
  }

  String _summaryAdvanced() {
    final on = [
      if (_sendAlerts) 'Alerts',
      if (_redeployOnBuild) 'Redeploy on build',
      if (_skipSecretInterp) 'Skip secrets',
    ];
    return on.isEmpty ? 'Defaults' : on.join(' · ');
  }

  String _summaryTermination() {
    final signal = _terminationSignal;
    final timeout = _terminationTimeout.text.trim();
    final parts = [
      if (signal != null && signal.isNotEmpty) signal,
      if (timeout.isNotEmpty) '${timeout}s',
    ];
    return parts.isEmpty ? 'Defaults' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    // Watch Docker networks provider and update local state when it changes.
    final serverId = _serverId.text.trim();
    if (serverId.isNotEmpty) {
      ref.watch(dockerNetworksProvider(serverId)).whenData((networks) {
        final options = <String>['', ...networks];
        if (_loadingNetworkOptions || !_listsEqual(options, _networkOptions)) {
          // Use a post-frame callback to avoid calling setState during build.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (_serverId.text.trim() != serverId) return;
            setState(() {
              _loadingNetworkOptions = false;
              _networkOptions = options;
            });
          });
        }
      });
    }

    final sortedServers = [...widget.servers]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final serverIdInList = sortedServers.any((s) => s.id == _serverId.text);

    final sortedRegistries = [...widget.registryAccounts]
      ..sort(
        (a, b) => a.domain.toLowerCase().compareTo(b.domain.toLowerCase()) != 0
            ? a.domain.toLowerCase().compareTo(b.domain.toLowerCase())
            : a.username.toLowerCase().compareTo(b.username.toLowerCase()),
      );
    // Core stores the username and takes the domain from the image, so
    // accounts sharing a username are one choice.
    final registryDomains = <String, List<String>>{};
    for (final registry in sortedRegistries) {
      (registryDomains[registry.username] ??= []).add(registry.domain);
    }
    final registryInList = registryDomains.containsKey(
      _imageRegistryAccount.text,
    );

    final networkInList = _networkOptions.contains(_network.text);
    final networkIsHost = _network.text.trim().toLowerCase() == 'host';

    final changedKeys = buildPartialConfigParams().keys.toSet();
    bool modified(List<String> keys) => keys.any(changedKeys.contains);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Server
        DetailSubCard(
          key: const ValueKey('deployment_cfg_server'),
          title: 'Server',
          collapsible: true,
          initiallyExpanded: false,
          summary: _summaryServer(),
          modified: modified(const ['server_id', 'custom_name']),
          icon: AppIcons.server,
          child: Column(
            children: [
              if (sortedServers.isNotEmpty)
                KomodoSelectMenuField<String>(
                  key: ValueKey(sortedServers.length),
                  value: serverIdInList ? _serverId.text : null,
                  decoration: InputDecoration(
                    labelText: 'Server',
                    prefixIcon: const Icon(AppIcons.server),
                    helperStyle: TextStyle(color: scheme.onSurfaceVariant),
                    helperText: 'Select the server to deploy on.',
                  ),
                  items: [
                    for (final server in sortedServers)
                      KomodoSelectMenuItem(
                        value: server.id,
                        label: server.name,
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _serverId.text = value);
                  },
                )
              else
                TextFormField(
                  controller: _serverId,
                  decoration: InputDecoration(
                    labelText: 'Server ID',
                    prefixIcon: const Icon(AppIcons.server),
                    helperStyle: TextStyle(color: scheme.onSurfaceVariant),
                    helperText: 'Select the server to deploy on.',
                  ),
                ),
              if (sortedServers.isNotEmpty && !serverIdInList) ...[
                const Gap(8),
                TextFormField(
                  controller: _serverId,
                  decoration: const InputDecoration(
                    labelText: 'Server ID (manual)',
                    prefixIcon: Icon(AppIcons.tag),
                    helperText: 'Current value not found in server list.',
                  ),
                ),
              ],
              if (ref
                  .watch(komodoApiCapabilitiesProvider)
                  .supportsDeploymentCustomName) ...[
                const Gap(12),
                TextFormField(
                  controller: _customName,
                  decoration: const InputDecoration(
                    labelText: 'Container or service name',
                    prefixIcon: Icon(AppIcons.tag),
                    helperText: 'Leave empty to use the deployment name.',
                  ),
                ),
              ],
            ],
          ),
        ),
        const Gap(12),

        // Image + Build + Account
        DetailSubCard(
          title: 'Image',
          icon: AppIcons.deployments,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DetailKeyValueRow(
                label: 'Current image',
                value: widget.imageLabel.isNotEmpty ? widget.imageLabel : '—',
              ),
              const Gap(8),
              AppSegmentedControl<DeploymentImageMode>(
                key: const ValueKey('deployment_image_mode'),
                segments: const [
                  AppSegmentOption(
                    value: DeploymentImageMode.image,
                    icon: AppIcons.deployments,
                    label: 'Image',
                  ),
                  AppSegmentOption(
                    value: DeploymentImageMode.build,
                    icon: AppIcons.builds,
                    label: 'Build',
                  ),
                ],
                value: _imageMode,
                onChanged: (mode) {
                  setState(() => _imageMode = mode);
                  _notifyDirtyIfChanged();
                },
              ),
              const Gap(12),
              if (_imageMode == DeploymentImageMode.image)
                TextFormField(
                  key: const ValueKey('deployment_direct_image_field'),
                  controller: _image,
                  decoration: InputDecoration(
                    labelText: 'Image (optional)',
                    prefixIcon: const Icon(AppIcons.deployments),
                    helperStyle: TextStyle(color: scheme.onSurfaceVariant),
                    helperText:
                        'Pass a Docker image directly (e.g. nginx:latest).',
                  ),
                )
              else
                _buildDeploymentBuildSelector(context, scheme),
              const Gap(12),
              KomodoSelectMenuField<String>(
                key: ValueKey(sortedRegistries.length),
                value: sortedRegistries.isNotEmpty
                    ? (registryInList
                          ? _imageRegistryAccount.text
                          : (_imageRegistryAccount.text.trim().isEmpty
                                ? ''
                                : null))
                    : '',
                decoration: InputDecoration(
                  labelText: 'Registry account',
                  prefixIcon: const Icon(AppIcons.package),
                  helperStyle: TextStyle(color: scheme.onSurfaceVariant),
                  helperText:
                      'Select the account used to log in to the provider.',
                ),
                items: sortedRegistries.isNotEmpty
                    ? [
                        const KomodoSelectMenuItem(value: '', label: '—'),
                        for (final MapEntry(key: username, value: domains)
                            in registryDomains.entries)
                          KomodoSelectMenuItem(
                            value: username,
                            label: '$username@${domains.join(', ')}',
                          ),
                      ]
                    : const [
                        KomodoSelectMenuItem(
                          value: '',
                          label: 'No registry accounts',
                        ),
                      ],
                onChanged: sortedRegistries.isNotEmpty
                    ? (value) {
                        if (value == null) return;
                        setState(() => _imageRegistryAccount.text = value);
                      }
                    : null,
              ),
              if ((sortedRegistries.isEmpty &&
                      _imageRegistryAccount.text.trim().isNotEmpty) ||
                  (sortedRegistries.isNotEmpty &&
                      !registryInList &&
                      _imageRegistryAccount.text.trim().isNotEmpty)) ...[
                const Gap(8),
                TextFormField(
                  controller: _imageRegistryAccount,
                  decoration: const InputDecoration(
                    labelText: 'Registry account (manual)',
                    prefixIcon: Icon(AppIcons.tag),
                    helperText: 'Current value not found in registry accounts.',
                  ),
                ),
              ],
            ],
          ),
        ),
        const Gap(12),

        // Network + Ports + Links
        DetailSubCard(
          title: 'Network',
          icon: AppIcons.network,
          child: Column(
            children: [
              KomodoSelectMenuField<String>(
                key: ValueKey(_networkOptions.length),
                value: networkInList ? _network.text : null,
                decoration: InputDecoration(
                  labelText: 'Network mode',
                  prefixIcon: const Icon(AppIcons.network),
                  helperStyle: TextStyle(color: scheme.onSurfaceVariant),
                  helperText: _loadingNetworkOptions
                      ? 'Loading networks…'
                      : 'Choose the --network attached to container.',
                ),
                items: [
                  const KomodoSelectMenuItem(value: '', label: '—'),
                  for (final v in _networkOptions.where((e) => e.isNotEmpty))
                    KomodoSelectMenuItem(value: v, label: v),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _network.text = value);
                },
              ),
              if (!networkInList && _network.text.trim().isNotEmpty) ...[
                const Gap(8),
                TextFormField(
                  controller: _network,
                  decoration: const InputDecoration(
                    labelText: 'Network mode (manual)',
                    prefixIcon: Icon(AppIcons.tag),
                    helperText: 'Current value not found in network list.',
                  ),
                ),
              ],
              if (!networkIsHost) ...[
                const Gap(12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Ports',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                const Gap(6),
                DetailCodeEditor(controller: _portsController, maxHeight: 180),
              ],
              const Gap(12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Links',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const Gap(4),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Add quick links in the resource header.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Gap(8),
              if (_linkControllers.isEmpty)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _addRow(_linkControllers),
                    icon: const Icon(AppIcons.add),
                    label: const Text('Link'),
                  ),
                )
              else
                Column(
                  children: [
                    for (var i = 0; i < _linkControllers.length; i++) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _linkControllers[i],
                              decoration: InputDecoration(
                                hintText: 'Link',
                                prefixIcon: i == 0
                                    ? const Icon(AppIcons.network)
                                    : null,
                              ),
                            ),
                          ),
                          const Gap(8),
                          Align(
                            child: IconButton(
                              tooltip: 'Remove',
                              icon: const Icon(AppIcons.delete),
                              onPressed: () => _removeRow(_linkControllers, i),
                            ),
                          ),
                        ],
                      ),
                      const Gap(8),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _addRow(_linkControllers),
                        icon: const Icon(AppIcons.add),
                        label: const Text('Add link'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const Gap(12),

        // Environment
        DetailSubCard(
          title: 'Environment',
          icon: AppIcons.settings,
          child: DetailCodeEditor(
            controller: _environmentController,
            maxHeight: 220,
          ),
        ),
        const Gap(12),

        // Volumes
        DetailSubCard(
          title: 'Volumes',
          icon: AppIcons.package,
          child: DetailCodeEditor(
            controller: _volumesController,
            maxHeight: 180,
          ),
        ),
        const Gap(12),

        // Restart mode
        DetailSubCard(
          title: 'Restart Mode',
          icon: AppIcons.settings,
          child: KomodoSelectMenuField<String>(
            value: (_restartOptions.contains(_restart) ? _restart : null),
            decoration: const InputDecoration(
              labelText: 'Restart',
              prefixIcon: Icon(AppIcons.settings),
              helperText: 'Configure the --restart behavior.',
            ),
            items: [
              for (final v in _restartOptions)
                KomodoSelectMenuItem(value: v, label: _restartLabels[v] ?? v),
            ],
            onChanged: (v) {
              setState(() => _restart = v);
              _notifyDirtyIfChanged();
            },
          ),
        ),
        const Gap(12),

        // Auto update (web-style ordering)
        DetailSubCard(
          key: const ValueKey('deployment_cfg_auto_update'),
          title: 'Auto Update',
          collapsible: true,
          initiallyExpanded: false,
          summary: _summaryAutoUpdate(),
          modified: modified(const ['poll_for_updates', 'auto_update']),
          icon: AppIcons.updateAvailable,
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _pollForUpdates,
                title: const Text('Poll for updates'),
                subtitle: const Text(
                  'Check for updates to the image on an interval.',
                ),
                onChanged: (v) {
                  setState(() => _pollForUpdates = v);
                  _notifyDirtyIfChanged();
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _autoUpdate,
                title: const Text('Auto update'),
                subtitle: const Text(
                  'Trigger a redeploy if a newer image is found.',
                ),
                onChanged: (v) {
                  setState(() => _autoUpdate = v);
                  _notifyDirtyIfChanged();
                },
              ),
            ],
          ),
        ),
        const Gap(12),

        // Advanced
        DetailSubCard(
          key: const ValueKey('deployment_cfg_command'),
          title: 'Command',
          icon: AppIcons.activity,
          collapsible: true,
          initiallyExpanded: false,
          summary: _command.text.trim().isEmpty
              ? 'Default'
              : _command.text.trim(),
          modified: modified(const ['command']),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _command,
                decoration: const InputDecoration(
                  labelText: 'Command',
                  prefixIcon: Icon(AppIcons.activity),
                  helperText: 'Replace the CMD, or extend the ENTRYPOINT.',
                ),
              ),
            ],
          ),
        ),
        const Gap(12),

        DetailSubCard(
          key: const ValueKey('deployment_cfg_labels'),
          title: 'Labels',
          icon: AppIcons.tag,
          collapsible: true,
          initiallyExpanded: false,
          summary: _summaryLines(_labelsController.text, 'label'),
          modified: modified(const ['labels']),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Docker labels to apply to the container.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Gap(8),
              DetailCodeEditor(controller: _labelsController, maxHeight: 180),
            ],
          ),
        ),
        const Gap(12),

        DetailSubCard(
          key: const ValueKey('deployment_cfg_extra_args'),
          title: 'Extra Args',
          icon: AppIcons.settings,
          collapsible: true,
          initiallyExpanded: false,
          summary: _summaryCount(_extraArgControllers, 'arg'),
          modified: modified(const ['extra_args']),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "Pass extra arguments to 'docker run'.",
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Gap(8),
              if (_extraArgControllers.isEmpty)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _addRow(_extraArgControllers),
                    icon: const Icon(AppIcons.add),
                    label: const Text('Arg'),
                  ),
                )
              else
                Column(
                  children: [
                    for (var i = 0; i < _extraArgControllers.length; i++) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _extraArgControllers[i],
                              decoration: InputDecoration(
                                hintText: 'Arg',
                                prefixIcon: i == 0
                                    ? const Icon(AppIcons.settings)
                                    : null,
                              ),
                            ),
                          ),
                          const Gap(8),
                          Align(
                            child: IconButton(
                              tooltip: 'Remove',
                              icon: const Icon(AppIcons.delete),
                              onPressed: () =>
                                  _removeRow(_extraArgControllers, i),
                            ),
                          ),
                        ],
                      ),
                      const Gap(8),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _addRow(_extraArgControllers),
                        icon: const Icon(AppIcons.add),
                        label: const Text('Add arg'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const Gap(12),

        DetailSubCard(
          key: const ValueKey('deployment_cfg_advanced'),
          title: 'Advanced',
          icon: AppIcons.settings,
          collapsible: true,
          initiallyExpanded: false,
          summary: _summaryAdvanced(),
          modified: modified(const [
            'send_alerts',
            'send_unhealthy_alerts',
            'redeploy_on_build',
            'skip_secret_interp',
          ]),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _sendAlerts,
                title: const Text('Send alerts'),
                onChanged: (v) {
                  setState(() => _sendAlerts = v);
                  _notifyDirtyIfChanged();
                },
              ),
              // Komodo Core 2.4+: older Cores don't know the field.
              if (ref.watch(komodoApiCapabilitiesProvider).isAtLeastV24)
                SwitchListTile.adaptive(
                  key: const ValueKey('deployment_cfg_send_unhealthy_alerts'),
                  contentPadding: EdgeInsets.zero,
                  value: _sendUnhealthyAlerts,
                  title: const Text('Send unhealthy alerts'),
                  subtitle: const Text(
                    'Alert when the container fails its healthcheck.',
                  ),
                  onChanged: (v) {
                    setState(() => _sendUnhealthyAlerts = v);
                    _notifyDirtyIfChanged();
                  },
                ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _redeployOnBuild,
                title: const Text('Redeploy on build'),
                onChanged: (v) {
                  setState(() => _redeployOnBuild = v);
                  _notifyDirtyIfChanged();
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _skipSecretInterp,
                title: const Text('Skip secret interpolation'),
                onChanged: (v) {
                  setState(() => _skipSecretInterp = v);
                  _notifyDirtyIfChanged();
                },
              ),
            ],
          ),
        ),
        const Gap(12),

        // Termination
        DetailSubCard(
          key: const ValueKey('deployment_cfg_termination'),
          title: 'Termination',
          collapsible: true,
          initiallyExpanded: false,
          summary: _summaryTermination(),
          modified: modified(const [
            'termination_signal',
            'termination_timeout',
            'term_signal_labels',
          ]),
          icon: AppIcons.warning,
          child: Column(
            children: [
              KomodoSelectMenuField<String>(
                value: (_terminationSignalOptions.contains(_terminationSignal)
                    ? _terminationSignal
                    : null),
                decoration: const InputDecoration(
                  labelText: 'Default termination signal',
                  prefixIcon: Icon(AppIcons.warning),
                  helperText:
                      'Configure the signals used to stop the container.',
                ),
                items: [
                  for (final v in _terminationSignalOptions)
                    KomodoSelectMenuItem(value: v, label: v),
                ],
                onChanged: (v) {
                  setState(() => _terminationSignal = v);
                  _notifyDirtyIfChanged();
                },
              ),
              const Gap(12),
              TextFormField(
                controller: _terminationTimeout,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Termination timeout (seconds)',
                  prefixIcon: Icon(AppIcons.clock),
                ),
              ),
              const Gap(12),
              TextFormField(
                controller: _termSignalLabels,
                decoration: const InputDecoration(
                  labelText: 'Termination signal labels',
                  prefixIcon: Icon(AppIcons.tag),
                  helperText: 'Choose between multiple signals when stopping.',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class DeploymentMessageSurface extends StatelessWidget {
  const DeploymentMessageSurface({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return DetailSurface(child: Text(message));
  }
}

/// State-aware action bar for the deployment detail screen.
///
/// Deploy leads, with Restart and Stop next to it while the container runs.
/// The "More" menu only lists actions valid for the current state.
class DeploymentActionBar extends StatelessWidget {
  const DeploymentActionBar({
    required this.deployment,
    required this.onAction,
    this.manageGroup,
    this.canCancelDeploy = false,
    super.key,
  });

  final Deployment deployment;
  final ValueChanged<DeploymentAction> onAction;

  /// Whether Core supports canceling a deploy (Komodo 2.4+). The Cancel
  /// button only shows while a deploy is in progress.
  final bool canCancelDeploy;

  /// Metadata/copy/rename/delete group, collapsed into a "Manage…" sheet.
  final DetailActionGroup? manageGroup;

  @override
  Widget build(BuildContext context) {
    final state = deployment.info?.state ?? DeploymentState.unknown;
    final updateAvailable = deployment.info?.updateAvailable ?? false;
    final hasImage = deployment.imageLabel.isNotEmpty;

    final notDeployed =
        state == DeploymentState.notDeployed ||
        state == DeploymentState.unknown ||
        state == DeploymentState.dead;
    final canStart =
        state == DeploymentState.created || state == DeploymentState.exited;
    // Core refuses the container actions for a deployment in Swarm mode.
    final onSwarm = deployment.info?.swarmId.isNotEmpty ?? false;
    final running = state.isRunning || state == DeploymentState.restarting;
    final paused = state.isPaused;

    if (state == DeploymentState.deploying) {
      return DetailActionBar(
        primary: const DetailActionButton(
          label: 'Deploying',
          icon: AppIcons.deployments,
          loading: true,
          onPressed: null,
        ),
        secondary: [
          if (canCancelDeploy)
            DetailActionButton(
              label: 'Cancel deploy',
              icon: AppIcons.canceled,
              onPressed: () => onAction(DeploymentAction.cancelDeploy),
            ),
        ],
        moreGroups: [?manageGroup],
      );
    }

    VoidCallback call(DeploymentAction action) =>
        () => onAction(action);

    final restart = DetailActionButton(
      label: 'Restart',
      icon: AppIcons.restart,
      onPressed: call(DeploymentAction.restart),
    );

    // A deploy replaces the container, so it is only the first choice when it
    // changes something. Otherwise the everyday action leads.
    final deploy = DetailActionButton(
      label: notDeployed ? 'Deploy' : 'Redeploy',
      icon: AppIcons.deployments,
      onPressed: call(DeploymentAction.deploy),
    );

    if (onSwarm) {
      return DetailActionBar(
        primary: deploy,
        moreGroups: [
          ...resourceMenuGroups(
            maintenance: [
              if (hasImage)
                ResourceMenuItems.checkUpdates(
                  call(DeploymentAction.checkUpdates),
                ),
            ],
            danger: [
              if (state != DeploymentState.notDeployed)
                ResourceMenuItems.destroy(call(DeploymentAction.destroy)),
            ],
          ),
          ?manageGroup,
        ],
      );
    }

    return DetailActionBar(
      primary: paused
          ? DetailActionButton(
              label: 'Resume',
              icon: AppIcons.play,
              onPressed: call(DeploymentAction.unpause),
            )
          : running && !updateAvailable
          ? restart
          : canStart && !updateAvailable
          ? DetailActionButton(
              label: 'Start',
              icon: AppIcons.play,
              onPressed: call(DeploymentAction.start),
            )
          : deploy,
      secondary: [
        if (canStart && updateAvailable)
          DetailActionButton(
            label: 'Start',
            icon: AppIcons.play,
            onPressed: call(DeploymentAction.start),
          ),
        if (paused || ((running || canStart) && !updateAvailable)) deploy,
        if (running && updateAvailable) restart,
        if (running || paused)
          DetailActionButton(
            label: 'Stop',
            icon: AppIcons.stop,
            onPressed: call(DeploymentAction.stop),
          ),
      ],
      moreGroups: [
        ...resourceMenuGroups(
          lifecycle: [
            if (state.isRunning)
              ResourceMenuItems.pause(call(DeploymentAction.pause)),
            if (paused)
              ResourceMenuItems.restart(call(DeploymentAction.restart)),
          ],
          maintenance: [
            if (hasImage)
              ResourceMenuItems.pullImages(call(DeploymentAction.pullImages)),
            if (hasImage)
              ResourceMenuItems.checkUpdates(
                call(DeploymentAction.checkUpdates),
              ),
          ],
          danger: [
            if (state != DeploymentState.notDeployed)
              ResourceMenuItems.destroy(call(DeploymentAction.destroy)),
          ],
        ),
        ?manageGroup,
      ],
    );
  }
}
