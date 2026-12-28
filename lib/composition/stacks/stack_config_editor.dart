import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/menus/komodo_select_menu_field.dart';
import 'package:komodo_go/features/providers/data/models/docker_registry_account.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syntax_highlight/syntax_highlight.dart';

/// Source mode controlling where a stack's compose files live.
enum StackSourceMode { uiDefined, filesOnHost, gitRepo }

/// Registry login of a stack, the way Core identifies it.
typedef _Registry = ({String domain, String username});

const _Registry _noRegistry = (domain: '', username: '');

class StackConfigEditorContent extends StatefulWidget {
  const StackConfigEditorContent({
    required this.stackIdOrName,
    required this.initialConfig,
    this.webhookBaseUrl = '',
    this.gitProvider = '',
    this.servers = const [],
    this.repos = const [],
    this.registryAccounts = const [],
    this.onDirtyChanged,
    this.showKomodo24Options = false,
    super.key,
  });

  final String stackIdOrName;
  final StackConfig initialConfig;
  final String webhookBaseUrl;

  /// Git host of the stack's repo; selects the webhook listener.
  final String gitProvider;
  final List<Server> servers;
  final List<RepoListItem> repos;
  final List<DockerRegistryAccount> registryAccounts;
  final ValueChanged<bool>? onDirtyChanged;

  /// Show the options added in Komodo Core 2.4 (force recreate, unhealthy
  /// alerts). Older Cores don't know these fields.
  final bool showKomodo24Options;

  @override
  State<StackConfigEditorContent> createState() =>
      StackConfigEditorContentState();
}

class StackConfigEditorContentState extends State<StackConfigEditorContent> {
  late StackConfig _initial;

  var _lastDirty = false;
  var _suppressDirtyNotify = false;

  late final TextEditingController _serverId;
  late final TextEditingController _repo;
  late final TextEditingController _branch;
  late final TextEditingController _commit;
  late final TextEditingController _linkedRepo;
  late final TextEditingController _projectName;
  late final TextEditingController _clonePath;
  late final TextEditingController _runDirectory;
  late final TextEditingController _envFilePath;
  late final TextEditingController _webhookSecret;
  late final TextEditingController _webhookDeployUrlDisplay;

  late final TextEditingController _registryAccount;
  late String _registryProvider;

  final List<TextEditingController> _linkControllers = [];
  final List<TextEditingController> _additionalEnvFileControllers = [];
  final List<TextEditingController> _filePathControllers = [];
  final List<TextEditingController> _ignoreServiceControllers = [];
  final List<TextEditingController> _extraArgControllers = [];
  final List<TextEditingController> _buildExtraArgControllers = [];

  final List<TextEditingController> _configFilePathControllers = [];
  final List<TextEditingController> _configFileServicesControllers = [];
  final List<StackFileRequires> _configFileRequires = [];

  late final TextEditingController _preDeployPath;
  late final TextEditingController _preDeployCommand;
  late final TextEditingController _postDeployPath;
  late final TextEditingController _postDeployCommand;

  late CodeEditorController _composeController;
  late CodeEditorController _environmentController;

  late StackSourceMode _sourceMode;

  late bool _autoPull;
  late bool _autoUpdate;
  late bool _pollForUpdates;
  late bool _sendAlerts;
  late bool _sendUnhealthyAlerts;

  late bool _runBuild;
  late bool _destroyBeforeDeploy;
  late bool _forceRecreate;
  late bool _skipSecretInterp;

  late bool _reclone;

  late bool _webhookEnabled;
  late bool _webhookForceDeploy;
  bool _obscureWebhookSecret = true;

  static StackSourceMode _sourceModeFor(StackConfig config) {
    if (config.filesOnHost) return StackSourceMode.filesOnHost;
    if (config.linkedRepo.trim().isNotEmpty || config.repo.trim().isNotEmpty) {
      return StackSourceMode.gitRepo;
    }
    return StackSourceMode.uiDefined;
  }

  @override
  void initState() {
    super.initState();
    _initial = widget.initialConfig;
    _webhookDeployUrlDisplay = TextEditingController(
      text: _computeDeployWebhookUrl(baseUrl: widget.webhookBaseUrl),
    );

    _serverId = TextEditingController(text: _initial.serverId);
    _repo = TextEditingController(text: _initial.repo);
    _branch = TextEditingController(text: _initial.branch);
    _commit = TextEditingController(text: _initial.commit);
    _linkedRepo = TextEditingController(text: _initial.linkedRepo);
    _projectName = TextEditingController(text: _initial.projectName);
    _clonePath = TextEditingController(text: _initial.clonePath);
    _runDirectory = TextEditingController(text: _initial.runDirectory);
    _envFilePath = TextEditingController(text: _initial.envFilePath);
    _webhookSecret = TextEditingController(text: _initial.webhookSecret);

    _registryAccount = TextEditingController(text: _initial.registryAccount);
    _registryProvider = _initial.registryProvider;

    _setRowControllers(_linkControllers, _initial.links);
    _setRowControllers(
      _additionalEnvFileControllers,
      _initial.additionalEnvFiles.map((e) => e.path).toList(),
    );
    _setRowControllers(_filePathControllers, _initial.filePaths);
    _setRowControllers(_ignoreServiceControllers, _initial.ignoreServices);
    _setRowControllers(_extraArgControllers, _initial.extraArgs);
    _setRowControllers(_buildExtraArgControllers, _initial.buildExtraArgs);
    _setConfigFileControllers(_initial.configFiles);

    _preDeployPath = TextEditingController(text: _initial.preDeploy.path);
    _preDeployCommand = TextEditingController(text: _initial.preDeploy.command);
    _postDeployPath = TextEditingController(text: _initial.postDeploy.path);
    _postDeployCommand = TextEditingController(
      text: _initial.postDeploy.command,
    );

    _sourceMode = _sourceModeFor(_initial);

    _autoPull = _initial.autoPull;
    _autoUpdate = _initial.autoUpdate;
    _pollForUpdates = _initial.pollForUpdates;
    _sendAlerts = _initial.sendAlerts;
    _sendUnhealthyAlerts = _initial.sendUnhealthyAlerts;

    _runBuild = _initial.runBuild;
    _destroyBeforeDeploy = _initial.destroyBeforeDeploy;
    _forceRecreate = _initial.forceRecreate;
    _skipSecretInterp = _initial.skipSecretInterp;

    _reclone = _initial.reclone;

    _webhookEnabled = _initial.webhookEnabled;
    _webhookForceDeploy = _initial.webhookForceDeploy;

    _composeController = _createCodeController(
      language: 'yaml',
      text: _initial.fileContents,
    );
    _environmentController = _createCodeController(
      // No native dotenv language is registered in app highlight init.
      // We still use a CodeEditor as requested.
      language: 'yaml',
      text: _initial.environment,
    );

    for (final c in <ChangeNotifier>[
      _serverId,
      _repo,
      _branch,
      _commit,
      _linkedRepo,
      _projectName,
      _clonePath,
      _runDirectory,
      _envFilePath,
      _registryAccount,
      _webhookSecret,
      _preDeployPath,
      _preDeployCommand,
      _postDeployPath,
      _postDeployCommand,
      _composeController,
      _environmentController,
    ]) {
      c.addListener(_notifyDirtyIfChanged);
    }
  }

  @override
  void didUpdateWidget(covariant StackConfigEditorContent oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.webhookBaseUrl != oldWidget.webhookBaseUrl ||
        widget.gitProvider != oldWidget.gitProvider ||
        widget.stackIdOrName != oldWidget.stackIdOrName) {
      _webhookDeployUrlDisplay.text = _computeDeployWebhookUrl(
        baseUrl: widget.webhookBaseUrl,
      );
    }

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
      _repo,
      _branch,
      _commit,
      _linkedRepo,
      _projectName,
      _clonePath,
      _runDirectory,
      _envFilePath,
      _registryAccount,
      _webhookSecret,
      _preDeployPath,
      _preDeployCommand,
      _postDeployPath,
      _postDeployCommand,
      _composeController,
      _environmentController,
    ]) {
      c.removeListener(_notifyDirtyIfChanged);
    }

    _serverId.dispose();
    _repo.dispose();
    _branch.dispose();
    _commit.dispose();
    _linkedRepo.dispose();
    _projectName.dispose();
    _clonePath.dispose();
    _runDirectory.dispose();
    _envFilePath.dispose();
    _registryAccount.dispose();
    _webhookSecret.dispose();
    _webhookDeployUrlDisplay.dispose();
    _preDeployPath.dispose();
    _preDeployCommand.dispose();
    _postDeployPath.dispose();
    _postDeployCommand.dispose();

    _disposeRowControllers(_linkControllers);
    _disposeRowControllers(_additionalEnvFileControllers);
    _disposeRowControllers(_filePathControllers);
    _disposeRowControllers(_ignoreServiceControllers);
    _disposeRowControllers(_extraArgControllers);
    _disposeRowControllers(_buildExtraArgControllers);

    _disposeConfigFileControllers();

    _composeController.dispose();
    _environmentController.dispose();
    super.dispose();
  }

  String _computeDeployWebhookUrl({required String baseUrl}) {
    final trimmed = baseUrl.trim();
    if (trimmed.isEmpty) return '';
    final normalized = trimmed.replaceAll(RegExp(r'/+$'), '');
    final stack = Uri.encodeComponent(widget.stackIdOrName);
    // Same default as the web UI: GitHub format unless the host is a GitLab.
    final listener = widget.gitProvider.toLowerCase().contains('gitlab')
        ? 'gitlab'
        : 'github';
    return '$normalized/listener/$listener/stack/$stack/deploy';
  }

  Future<void> _copyToClipboard(String value) async {
    if (value.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    AppSnackBar.show(context, 'Copied to clipboard');
  }

  void _disposeConfigFileControllers() {
    for (final c in _configFilePathControllers) {
      c
        ..removeListener(_notifyDirtyIfChanged)
        ..dispose();
    }
    for (final c in _configFileServicesControllers) {
      c
        ..removeListener(_notifyDirtyIfChanged)
        ..dispose();
    }
    _configFilePathControllers.clear();
    _configFileServicesControllers.clear();
    _configFileRequires.clear();
  }

  void _setConfigFileControllers(List<StackFileDependency> values) {
    _disposeConfigFileControllers();

    final cleaned = values.where((e) => e.path.trim().isNotEmpty);
    for (final dep in cleaned) {
      final path = TextEditingController(text: dep.path.trim())
        ..addListener(_notifyDirtyIfChanged);
      final services = TextEditingController(text: dep.services.join(', '))
        ..addListener(_notifyDirtyIfChanged);
      _configFilePathControllers.add(path);
      _configFileServicesControllers.add(services);
      _configFileRequires.add(dep.requires);
    }
  }

  void _addConfigFileRow() {
    setState(() {
      final path = TextEditingController()..addListener(_notifyDirtyIfChanged);
      final services = TextEditingController()
        ..addListener(_notifyDirtyIfChanged);
      _configFilePathControllers.add(path);
      _configFileServicesControllers.add(services);
      _configFileRequires.add(StackFileRequires.none);
    });
    _notifyDirtyIfChanged();
  }

  void _removeConfigFileRow(int index) {
    if (index < 0 || index >= _configFilePathControllers.length) return;
    setState(() {
      final path = _configFilePathControllers.removeAt(index);
      final services = _configFileServicesControllers.removeAt(index);
      _configFileRequires.removeAt(index);
      path
        ..removeListener(_notifyDirtyIfChanged)
        ..dispose();
      services
        ..removeListener(_notifyDirtyIfChanged)
        ..dispose();
    });
    _notifyDirtyIfChanged();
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

  void resetTo(StackConfig config) {
    _suppressDirtyNotify = true;

    _setRowControllers(_linkControllers, config.links);
    _setRowControllers(
      _additionalEnvFileControllers,
      config.additionalEnvFiles.map((e) => e.path).toList(),
    );
    _setRowControllers(_filePathControllers, config.filePaths);
    _setRowControllers(_ignoreServiceControllers, config.ignoreServices);
    _setRowControllers(_extraArgControllers, config.extraArgs);
    _setRowControllers(_buildExtraArgControllers, config.buildExtraArgs);
    _setConfigFileControllers(config.configFiles);

    setState(() {
      _initial = config;
      _sourceMode = _sourceModeFor(config);
      _serverId.text = config.serverId;
      _repo.text = config.repo;
      _branch.text = config.branch;
      _commit.text = config.commit;
      _linkedRepo.text = config.linkedRepo;
      _projectName.text = config.projectName;
      _clonePath.text = config.clonePath;
      _runDirectory.text = config.runDirectory;
      _envFilePath.text = config.envFilePath;
      _registryAccount.text = config.registryAccount;
      _registryProvider = config.registryProvider;
      _preDeployPath.text = config.preDeploy.path;
      _preDeployCommand.text = config.preDeploy.command;
      _postDeployPath.text = config.postDeploy.path;
      _postDeployCommand.text = config.postDeploy.command;
      _autoPull = config.autoPull;
      _autoUpdate = config.autoUpdate;
      _pollForUpdates = config.pollForUpdates;
      _sendAlerts = config.sendAlerts;
      _sendUnhealthyAlerts = config.sendUnhealthyAlerts;

      _runBuild = config.runBuild;
      _destroyBeforeDeploy = config.destroyBeforeDeploy;
      _forceRecreate = config.forceRecreate;
      _skipSecretInterp = config.skipSecretInterp;

      _reclone = config.reclone;

      _webhookEnabled = config.webhookEnabled;
      _webhookForceDeploy = config.webhookForceDeploy;
      _webhookSecret.text = config.webhookSecret;

      _composeController.removeListener(_notifyDirtyIfChanged);
      _environmentController.removeListener(_notifyDirtyIfChanged);
      _composeController.dispose();
      _environmentController.dispose();
      _composeController = _createCodeController(
        language: 'yaml',
        text: config.fileContents,
      );
      _environmentController = _createCodeController(
        language: 'yaml',
        text: config.environment,
      );

      _composeController.addListener(_notifyDirtyIfChanged);
      _environmentController.addListener(_notifyDirtyIfChanged);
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

  @visibleForTesting
  List<TextEditingController> get debugAdditionalEnvFileControllers =>
      _additionalEnvFileControllers;

  Map<String, dynamic> buildPartialConfigParams() {
    final params = <String, dynamic>{};

    void setIfChanged<T>(String key, T current, T initial) {
      if (current != initial) params[key] = current;
    }

    void setListIfChanged(
      String key,
      List<TextEditingController> controllers,
      List<String> initial,
    ) {
      final cleaned = controllers
          .map((c) => c.text.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final initCleaned = initial
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (!_listEquals(cleaned, initCleaned)) {
        params[key] = cleaned;
      }
    }

    void setConfigFilesIfChanged(
      String key,
      List<StackFileDependency> initial,
    ) {
      final current = <Map<String, dynamic>>[];
      for (var i = 0; i < _configFilePathControllers.length; i++) {
        final path = _configFilePathControllers[i].text.trim();
        if (path.isEmpty) continue;
        final services = _configFileServicesControllers[i].text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        current.add(<String, dynamic>{
          'path': path,
          'services': services,
          'requires': _stackFileRequiresToWire(_configFileRequires[i]),
        });
      }

      final init = initial
          .where((e) => e.path.trim().isNotEmpty)
          .map(
            (e) => <String, dynamic>{
              'path': e.path.trim(),
              'services': e.services
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList(),
              'requires': _stackFileRequiresToWire(e.requires),
            },
          )
          .toList();

      if (!_deepListEquals(current, init)) {
        params[key] = current;
      }
    }

    setIfChanged('server_id', _serverId.text.trim(), _initial.serverId);

    final isFilesOnHost = _sourceMode == StackSourceMode.filesOnHost;
    setIfChanged('files_on_host', isFilesOnHost, _initial.filesOnHost);

    // The web UI keeps the repo when a stack is switched to files on host, so
    // only drop it here when the source was changed in this editor.
    final isGitRepo = _sourceMode == StackSourceMode.gitRepo;
    final sourceChanged = _sourceMode != _sourceModeFor(_initial);
    final effectiveRepo = isGitRepo
        ? _repo.text.trim()
        : sourceChanged
        ? ''
        : _initial.repo;
    final effectiveLinkedRepo = isGitRepo
        ? _linkedRepo.text.trim()
        : sourceChanged
        ? ''
        : _initial.linkedRepo;
    setIfChanged('repo', effectiveRepo, _initial.repo);
    setIfChanged('branch', _branch.text.trim(), _initial.branch);
    setIfChanged('commit', _commit.text.trim(), _initial.commit);
    setIfChanged('linked_repo', effectiveLinkedRepo, _initial.linkedRepo);
    setIfChanged(
      'project_name',
      _projectName.text.trim(),
      _initial.projectName,
    );
    setIfChanged('clone_path', _clonePath.text.trim(), _initial.clonePath);
    setIfChanged(
      'run_directory',
      _runDirectory.text.trim(),
      _initial.runDirectory,
    );
    setIfChanged(
      'env_file_path',
      _envFilePath.text.trim(),
      _initial.envFilePath,
    );

    // Core looks registry tokens up by domain + username, not by account id.
    final registry = _registry;
    if (registry !=
        _registryOf(_initial.registryProvider, _initial.registryAccount)) {
      params['registry_provider'] = registry.domain;
      params['registry_account'] = registry.username;
    }

    setIfChanged('auto_pull', _autoPull, _initial.autoPull);
    setIfChanged('run_build', _runBuild, _initial.runBuild);
    setIfChanged('auto_update', _autoUpdate, _initial.autoUpdate);
    setIfChanged('poll_for_updates', _pollForUpdates, _initial.pollForUpdates);
    setIfChanged('send_alerts', _sendAlerts, _initial.sendAlerts);
    setIfChanged(
      'send_unhealthy_alerts',
      _sendUnhealthyAlerts,
      _initial.sendUnhealthyAlerts,
    );
    setIfChanged('force_recreate', _forceRecreate, _initial.forceRecreate);

    setIfChanged(
      'destroy_before_deploy',
      _destroyBeforeDeploy,
      _initial.destroyBeforeDeploy,
    );

    setIfChanged('reclone', _reclone, _initial.reclone);

    setIfChanged('webhook_enabled', _webhookEnabled, _initial.webhookEnabled);
    setIfChanged(
      'webhook_force_deploy',
      _webhookForceDeploy,
      _initial.webhookForceDeploy,
    );
    setIfChanged('webhook_secret', _webhookSecret.text, _initial.webhookSecret);

    setListIfChanged('links', _linkControllers, _initial.links);
    final currentEnvPaths = _additionalEnvFileControllers
        .map((c) => c.text.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final initialEnvPaths = _initial.additionalEnvFiles
        .map((e) => e.path.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (!_listEquals(currentEnvPaths, initialEnvPaths)) {
      // Keep the existing `track` value for paths that were already present.
      final trackByPath = {
        for (final f in _initial.additionalEnvFiles) f.path.trim(): f.track,
      };
      params['additional_env_files'] = [
        for (final path in currentEnvPaths)
          <String, dynamic>{'path': path, 'track': trackByPath[path] ?? true},
      ];
    }
    setListIfChanged('file_paths', _filePathControllers, _initial.filePaths);
    setConfigFilesIfChanged('config_files', _initial.configFiles);
    setListIfChanged(
      'ignore_services',
      _ignoreServiceControllers,
      _initial.ignoreServices,
    );

    setListIfChanged('extra_args', _extraArgControllers, _initial.extraArgs);
    setListIfChanged(
      'build_extra_args',
      _buildExtraArgControllers,
      _initial.buildExtraArgs,
    );
    setIfChanged(
      'skip_secret_interp',
      _skipSecretInterp,
      _initial.skipSecretInterp,
    );

    final preDeployPath = _preDeployPath.text.trim();
    final preDeployCommand = _preDeployCommand.text.trim();
    if (preDeployPath != _initial.preDeploy.path.trim() ||
        preDeployCommand != _initial.preDeploy.command.trim()) {
      params['pre_deploy'] = <String, dynamic>{
        'path': preDeployPath,
        'command': preDeployCommand,
      };
    }

    final postDeployPath = _postDeployPath.text.trim();
    final postDeployCommand = _postDeployCommand.text.trim();
    if (postDeployPath != _initial.postDeploy.path.trim() ||
        postDeployCommand != _initial.postDeploy.command.trim()) {
      params['post_deploy'] = <String, dynamic>{
        'path': postDeployPath,
        'command': postDeployCommand,
      };
    }

    final compose = _composeController.text;
    if (compose != _initial.fileContents) params['file_contents'] = compose;

    final env = _environmentController.text;
    if (env != _initial.environment) params['environment'] = env;

    return params;
  }

  _Registry get _registry =>
      _registryOf(_registryProvider, _registryAccount.text);

  static _Registry _registryOf(String domain, String username) {
    final name = username.trim();
    return name.isEmpty ? _noRegistry : (domain: domain.trim(), username: name);
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  bool _deepListEquals(
    List<Map<String, dynamic>> a,
    List<Map<String, dynamic>> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final left = a[i];
      final right = b[i];
      if (left.length != right.length) return false;
      for (final key in left.keys) {
        if (!right.containsKey(key)) return false;
        final lv = left[key];
        final rv = right[key];
        if (lv is List<String> && rv is List<String>) {
          if (!_listEquals(lv, rv)) return false;
        } else if (lv != rv) {
          return false;
        }
      }
    }
    return true;
  }

  String _requiresLabel(StackFileRequires value) {
    return switch (value) {
      StackFileRequires.none => 'None',
      StackFileRequires.restart => 'Restart',
      StackFileRequires.redeploy => 'Redeploy',
    };
  }

  String _stackFileRequiresToWire(StackFileRequires value) {
    return switch (value) {
      StackFileRequires.redeploy => 'Redeploy',
      StackFileRequires.restart => 'Restart',
      StackFileRequires.none => 'None',
    };
  }

  String _summaryServer(List<Server> servers) {
    final id = _serverId.text.trim();
    if (id.isEmpty) return 'Not set';
    for (final server in servers) {
      if (server.id == id) return server.name;
    }
    return id;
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
      if (_sendAlerts) 'Alerts',
    ];
    return on.isEmpty ? 'All off' : on.join(' · ');
  }

  String _summaryHooks() {
    final active = [
      if (_preDeployCommand.text.trim().isNotEmpty) 'Pre-deploy',
      if (_postDeployCommand.text.trim().isNotEmpty) 'Post-deploy',
    ];
    return active.isEmpty ? 'None' : active.join(' · ');
  }

  String _summaryAdvanced() {
    final parts = [
      if (_projectName.text.trim().isNotEmpty) _projectName.text.trim(),
      if (_autoPull) 'Pre-pull',
      if (_runBuild) 'Pre-build',
      if (_destroyBeforeDeploy) 'Destroy before deploy',
      if (widget.showKomodo24Options && _forceRecreate) 'Force recreate',
      if (_registryAccount.text.trim().isNotEmpty) 'Registry',
      if (_extraArgControllers.any((c) => c.text.trim().isNotEmpty))
        'Extra args',
      if (_buildExtraArgControllers.any((c) => c.text.trim().isNotEmpty))
        'Build args',
    ];
    return parts.isEmpty ? 'Defaults' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final servers = widget.servers;
    final repos = widget.repos;
    final registries = widget.registryAccounts;

    final sortedServers = [...servers]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final sortedRepos = [...repos]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final sortedRegistries = [...registries]
      ..sort(
        (a, b) => a.domain.toLowerCase().compareTo(b.domain.toLowerCase()) != 0
            ? a.domain.toLowerCase().compareTo(b.domain.toLowerCase())
            : a.username.toLowerCase().compareTo(b.username.toLowerCase()),
      );

    final serverIdInList = sortedServers.any((s) => s.id == _serverId.text);
    final linkedRepoInList = sortedRepos.any((r) => r.id == _linkedRepo.text);
    final registry = _registry;
    final registryInList =
        registry == _noRegistry ||
        sortedRegistries.any(
          (r) => _registryOf(r.domain, r.username) == registry,
        );

    final isUiDefined = _sourceMode == StackSourceMode.uiDefined;
    final isFilesOnHost = _sourceMode == StackSourceMode.filesOnHost;
    final isGitDefined = _sourceMode == StackSourceMode.gitRepo;

    // Track if a linked repo is currently selected
    final hasLinkedRepo = _linkedRepo.text.trim().isNotEmpty;

    final changedKeys = buildPartialConfigParams().keys.toSet();
    bool modified(List<String> keys) => keys.any(changedKeys.contains);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Server
        DetailSubCard(
          key: const ValueKey('stack_cfg_server'),
          title: 'Server',
          collapsible: true,
          initiallyExpanded: false,
          summary: _summaryServer(sortedServers),
          modified: modified(const ['server_id']),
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
              if (sortedServers.isNotEmpty &&
                  _serverId.text.isNotEmpty &&
                  !serverIdInList) ...[
                const Gap(AppSpacing.sm),
                TextFormField(
                  controller: _serverId,
                  decoration: const InputDecoration(
                    labelText: 'Server ID (manual)',
                    prefixIcon: Icon(AppIcons.tag),
                    helperText: 'Current value not found in server list.',
                  ),
                ),
              ],
            ],
          ),
        ),
        const Gap(AppSpacing.md),

        // 1b. Source mode switcher
        DetailSubCard(
          key: const ValueKey('stack_cfg_source_mode'),
          title: 'Compose Source',
          modified: modified(const ['files_on_host', 'linked_repo', 'repo']),
          icon: AppIcons.stacks,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<StackSourceMode>(
                  key: const ValueKey('stack_source_mode_selector'),
                  segments: const [
                    ButtonSegment(
                      value: StackSourceMode.uiDefined,
                      label: Text('UI Defined'),
                    ),
                    ButtonSegment(
                      value: StackSourceMode.filesOnHost,
                      label: Text('Files on Host'),
                    ),
                    ButtonSegment(
                      value: StackSourceMode.gitRepo,
                      label: Text('Git Repo'),
                    ),
                  ],
                  selected: {_sourceMode},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) {
                    setState(() => _sourceMode = selection.first);
                    _notifyDirtyIfChanged();
                  },
                ),
              ),
              const Gap(AppSpacing.xs),
              Text(
                switch (_sourceMode) {
                  StackSourceMode.uiDefined =>
                    'Write the compose file directly in Komodo.',
                  StackSourceMode.filesOnHost => 'Use existing compose files on the target server (configure Run directory and File paths below).',
                  StackSourceMode.gitRepo =>
                    'Clone a Git repository containing the compose files.',
                },
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const Gap(AppSpacing.md),

        // 2. Compose (file contents)
        // Only for UI-defined stacks (not git-defined, not files-on-host).
        if (isUiDefined && !isFilesOnHost) ...[
          DetailSubCard(
            title: 'Compose',
            icon: AppIcons.stacks,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DetailCodeEditor(
                  controller: _composeController,
                  maxHeight: 320,
                ),
              ],
            ),
          ),
          const Gap(AppSpacing.md),
        ],

        // 3. Source (repo section)
        if (isGitDefined) ...[
          DetailSubCard(
            title: 'Source',
            icon: AppIcons.repos,
            child: Column(
              children: [
                // Linked repo selector (always shown in this section)
                if (sortedRepos.isNotEmpty)
                  KomodoSelectMenuField<String>(
                    key: ValueKey(sortedRepos.length),
                    value: linkedRepoInList || !hasLinkedRepo
                        ? _linkedRepo.text
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Repo',
                      prefixIcon: Icon(AppIcons.repos),
                      helperText: 'Select an existing Repo to attach, or configure below.',
                    ),
                    items: [
                      const KomodoSelectMenuItem(value: '', label: 'None'),
                      for (final repo in sortedRepos)
                        KomodoSelectMenuItem(
                          value: repo.id,
                          label: repo.info.repo.trim().isNotEmpty
                              ? '${repo.name} · ${repo.info.repo.trim()}'
                              : repo.name,
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _linkedRepo.text = value);
                      _notifyDirtyIfChanged();
                    },
                  )
                else
                  TextFormField(
                    controller: _linkedRepo,
                    decoration: const InputDecoration(
                      labelText: 'Linked repo',
                      prefixIcon: Icon(AppIcons.repos),
                    ),
                  ),
                if (sortedRepos.isNotEmpty &&
                    _linkedRepo.text.isNotEmpty &&
                    !linkedRepoInList) ...[
                  const Gap(AppSpacing.sm),
                  TextFormField(
                    controller: _linkedRepo,
                    decoration: const InputDecoration(
                      labelText: 'Linked repo ID (manual)',
                      prefixIcon: Icon(AppIcons.tag),
                      helperText: 'Current value not found in repo list.',
                    ),
                  ),
                ],

                // Only show manual git config fields when NO linked repo is selected
                if (!hasLinkedRepo) ...[
                  const Gap(AppSpacing.md),
                  TextFormField(
                    controller: _repo,
                    decoration: const InputDecoration(
                      labelText: 'Repo path',
                      prefixIcon: Icon(AppIcons.repos),
                      helperText: 'The repo path: {namespace}/{repo_name}',
                    ),
                  ),
                  const Gap(AppSpacing.md),
                  TextFormField(
                    controller: _branch,
                    decoration: const InputDecoration(
                      labelText: 'Branch',
                      prefixIcon: Icon(AppIcons.repos),
                      helperText: "Custom branch, or defaults to 'main'.",
                    ),
                  ),
                  const Gap(AppSpacing.md),
                  TextFormField(
                    controller: _commit,
                    decoration: const InputDecoration(
                      labelText: 'Commit hash',
                      prefixIcon: Icon(AppIcons.tag),
                      helperText: 'Optional. Switch to a specific commit after cloning.',
                    ),
                  ),
                  const Gap(AppSpacing.md),
                  TextFormField(
                    controller: _clonePath,
                    decoration: const InputDecoration(
                      labelText: 'Clone path',
                      prefixIcon: Icon(AppIcons.package),
                      helperText: 'Folder on the host to clone the repo in.',
                    ),
                  ),
                ],

                const Gap(AppSpacing.md),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _reclone,
                  title: const Text('Reclone'),
                  subtitle: const Text(
                    "Delete the repo folder and clone it again, instead of using 'git pull'.",
                  ),
                  onChanged: (v) {
                    setState(() => _reclone = v);
                    _notifyDirtyIfChanged();
                  },
                ),
              ],
            ),
          ),
          const Gap(AppSpacing.md),
        ],

        // 3. Files
        DetailSubCard(
          title: 'Files',
          icon: AppIcons.package,
          child: Column(
            children: [
              TextFormField(
                controller: _runDirectory,
                decoration: const InputDecoration(
                  labelText: 'Run directory',
                  prefixIcon: Icon(AppIcons.package),
                  helperText: 'Working directory for compose up, relative to repo root.',
                ),
              ),
              const Gap(AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'File paths',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const Gap(AppSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "Files for 'docker compose -f'. Relative to run directory.",
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Gap(AppSpacing.sm),
              if (_filePathControllers.isEmpty)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _addRow(_filePathControllers),
                    icon: const Icon(AppIcons.add),
                    label: const Text('File path'),
                  ),
                )
              else
                Column(
                  children: [
                    for (var i = 0; i < _filePathControllers.length; i++) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _filePathControllers[i],
                              decoration: InputDecoration(
                                hintText: 'File path',
                                prefixIcon: i == 0
                                    ? const Icon(AppIcons.package)
                                    : null,
                              ),
                            ),
                          ),
                          const Gap(AppSpacing.sm),
                          IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(AppIcons.delete),
                            onPressed: () =>
                                _removeRow(_filePathControllers, i),
                          ),
                        ],
                      ),
                      const Gap(AppSpacing.sm),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _addRow(_filePathControllers),
                        icon: const Icon(AppIcons.add),
                        label: const Text('Add file path'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const Gap(AppSpacing.md),

        // 4. Environment
        DetailSubCard(
          title: 'Environment',
          icon: AppIcons.settings,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Environment variables',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Gap(AppSpacing.sm),
              DetailCodeEditor(
                controller: _environmentController,
                maxHeight: 240,
              ),
              const Gap(AppSpacing.md),
              SwitchListTile.adaptive(
                key: const ValueKey('stack_skip_secret_interp'),
                contentPadding: EdgeInsets.zero,
                value: _skipSecretInterp,
                title: const Text('Skip secret interpolation'),
                subtitle: const Text(
                  'Do not interpolate [[SECRET]] placeholders in compose or env files.',
                ),
                onChanged: (v) {
                  setState(() => _skipSecretInterp = v);
                  _notifyDirtyIfChanged();
                },
              ),
              const Gap(AppSpacing.md),
              TextFormField(
                controller: _envFilePath,
                decoration: const InputDecoration(
                  labelText: 'Env file path',
                  prefixIcon: Icon(AppIcons.package),
                  helperText:
                      'Path to write env file, relative to run directory.',
                ),
              ),
              const Gap(AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Additional env files',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const Gap(AppSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "Extra env files for '--env-file'. Relative to run directory.",
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Gap(AppSpacing.sm),
              if (_additionalEnvFileControllers.isEmpty)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _addRow(_additionalEnvFileControllers),
                    icon: const Icon(AppIcons.add),
                    label: const Text('Env file'),
                  ),
                )
              else
                Column(
                  children: [
                    for (
                      var i = 0;
                      i < _additionalEnvFileControllers.length;
                      i++
                    ) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _additionalEnvFileControllers[i],
                              decoration: InputDecoration(
                                hintText: 'Env file path',
                                prefixIcon: i == 0
                                    ? const Icon(AppIcons.package)
                                    : null,
                              ),
                            ),
                          ),
                          const Gap(AppSpacing.sm),
                          IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(AppIcons.delete),
                            onPressed: () =>
                                _removeRow(_additionalEnvFileControllers, i),
                          ),
                        ],
                      ),
                      const Gap(AppSpacing.sm),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _addRow(_additionalEnvFileControllers),
                        icon: const Icon(AppIcons.add),
                        label: const Text('Add env file'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const Gap(AppSpacing.md),

        // 5. Config Files
        DetailSubCard(
          key: const ValueKey('stack_cfg_config_files'),
          title: 'Config Files',
          collapsible: true,
          initiallyExpanded: false,
          summary: _summaryCount(_configFilePathControllers, 'file'),
          modified: modified(const ['config_files']),
          icon: AppIcons.package,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Add other config files to associate with the Stack, and edit in the UI. Relative to Run Directory.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Gap(AppSpacing.sm),
              if (_configFilePathControllers.isEmpty)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _addConfigFileRow,
                    icon: const Icon(AppIcons.add),
                    label: const Text('Config file'),
                  ),
                )
              else
                Column(
                  children: [
                    for (
                      var i = 0;
                      i < _configFilePathControllers.length;
                      i++
                    ) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _configFilePathControllers[i],
                              decoration: InputDecoration(
                                labelText: i == 0 ? 'Path' : null,
                                hintText:
                                    'Relative path (e.g. config/app.yaml)',
                                prefixIcon: i == 0
                                    ? const Icon(AppIcons.package)
                                    : null,
                              ),
                            ),
                          ),
                          const Gap(AppSpacing.sm),
                          IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(AppIcons.delete),
                            onPressed: () => _removeConfigFileRow(i),
                          ),
                        ],
                      ),
                      const Gap(AppSpacing.sm),
                      DropdownButtonFormField<StackFileRequires>(
                        initialValue: _configFileRequires[i],
                        decoration: const InputDecoration(
                          labelText: 'Requires',
                          prefixIcon: Icon(AppIcons.refresh),
                          helperText:
                              'What should happen when this file changes.',
                        ),
                        items: [
                          for (final v in StackFileRequires.values)
                            DropdownMenuItem(
                              value: v,
                              child: Text(_requiresLabel(v)),
                            ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() => _configFileRequires[i] = v);
                          _notifyDirtyIfChanged();
                        },
                      ),
                      const Gap(AppSpacing.sm),
                      TextFormField(
                        controller: _configFileServicesControllers[i],
                        decoration: const InputDecoration(
                          labelText: 'Services (optional)',
                          prefixIcon: Icon(AppIcons.widgets),
                          helperText: 'Comma-separated list of services this file applies to.',
                        ),
                      ),
                      const Gap(AppSpacing.md),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _addConfigFileRow,
                        icon: const Icon(AppIcons.add),
                        label: const Text('Add config file'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const Gap(AppSpacing.md),

        // 6. Auto Update
        DetailSubCard(
          key: const ValueKey('stack_cfg_auto_update'),
          title: 'Auto Update',
          collapsible: true,
          initiallyExpanded: false,
          summary: _summaryAutoUpdate(),
          modified: modified(const [
            'auto_update',
            'poll_for_updates',
            'send_alerts',
            'send_unhealthy_alerts',
          ]),
          icon: AppIcons.refresh,
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _pollForUpdates,
                title: const Text('Poll for updates'),
                subtitle: const Text('Check for image updates on an interval.'),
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
                  'Trigger redeploy if newer image is found.',
                ),
                onChanged: (v) {
                  setState(() => _autoUpdate = v);
                  _notifyDirtyIfChanged();
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _sendAlerts,
                title: const Text('Send alerts'),
                onChanged: (v) {
                  setState(() => _sendAlerts = v);
                  _notifyDirtyIfChanged();
                },
              ),
              if (widget.showKomodo24Options)
                SwitchListTile.adaptive(
                  key: const ValueKey('stack_cfg_send_unhealthy_alerts'),
                  contentPadding: EdgeInsets.zero,
                  value: _sendUnhealthyAlerts,
                  title: const Text('Send unhealthy alerts'),
                  subtitle: const Text(
                    "Alert when a service's container fails its healthcheck.",
                  ),
                  onChanged: (v) {
                    setState(() => _sendUnhealthyAlerts = v);
                    _notifyDirtyIfChanged();
                  },
                ),
            ],
          ),
        ),
        const Gap(AppSpacing.md),

        // 7. Links
        DetailSubCard(
          key: const ValueKey('stack_cfg_links'),
          title: 'Links',
          collapsible: true,
          initiallyExpanded: false,
          summary: _summaryCount(_linkControllers, 'link'),
          modified: modified(const ['links']),
          icon: AppIcons.network,
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Quick links',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const Gap(AppSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Add quick links in the resource header.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Gap(AppSpacing.sm),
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
                          const Gap(AppSpacing.sm),
                          IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(AppIcons.delete),
                            onPressed: () => _removeRow(_linkControllers, i),
                          ),
                        ],
                      ),
                      const Gap(AppSpacing.sm),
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
        const Gap(AppSpacing.md),

        // 7. Webhooks
        DetailSubCard(
          key: const ValueKey('stack_cfg_webhooks'),
          title: 'Webhooks',
          collapsible: true,
          initiallyExpanded: false,
          summary: _webhookEnabled ? 'Enabled' : 'Disabled',
          modified: modified(const [
            'webhook_enabled',
            'webhook_force_deploy',
            'webhook_secret',
          ]),
          icon: AppIcons.plug,
          child: Column(
            children: [
              if (_webhookDeployUrlDisplay.text.trim().isNotEmpty) ...[
                TextFormField(
                  controller: _webhookDeployUrlDisplay,
                  readOnly: true,
                  decoration: InputDecoration(
                    labelText: 'Webhook URL – Deploy',
                    helperText:
                        'Derived from the Komodo core webhook_base_url.',
                    prefixIcon: const Icon(AppIcons.network),
                    suffixIcon: IconButton(
                      tooltip: 'Copy',
                      icon: const Icon(AppIcons.copy),
                      onPressed: () =>
                          _copyToClipboard(_webhookDeployUrlDisplay.text),
                    ),
                  ),
                ),
                const Gap(AppSpacing.md),
              ],
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _webhookEnabled,
                title: const Text('Webhook enabled'),
                subtitle: const Text('Allow git provider webhooks to deploy.'),
                onChanged: (v) {
                  setState(() => _webhookEnabled = v);
                  _notifyDirtyIfChanged();
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _webhookForceDeploy,
                title: const Text('Webhook force deploy'),
                subtitle: const Text(
                  "Force deploy even if Komodo doesn't detect file changes.",
                ),
                onChanged: (v) {
                  setState(() => _webhookForceDeploy = v);
                  _notifyDirtyIfChanged();
                },
              ),
              TextFormField(
                controller: _webhookSecret,
                obscureText: _obscureWebhookSecret,
                decoration: InputDecoration(
                  labelText: 'Webhook secret',
                  helperText:
                      'Leave empty to use the global default (if configured).',
                  prefixIcon: const Icon(AppIcons.lock),
                  suffixIcon: IconButton(
                    tooltip: _obscureWebhookSecret
                        ? 'Show secret'
                        : 'Hide secret',
                    icon: Icon(
                      _obscureWebhookSecret ? AppIcons.eye : AppIcons.eyeOff,
                    ),
                    onPressed: () {
                      setState(
                        () => _obscureWebhookSecret = !_obscureWebhookSecret,
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        const Gap(AppSpacing.md),

        // 7b. Deploy Hooks (pre_deploy / post_deploy)
        DetailSubCard(
          key: const ValueKey('stack_cfg_hooks'),
          title: 'Deploy Hooks',
          collapsible: true,
          initiallyExpanded: false,
          summary: _summaryHooks(),
          modified: modified(const ['pre_deploy', 'post_deploy']),
          icon: AppIcons.terminal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pre-deploy command',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const Gap(AppSpacing.xs),
              TextFormField(
                key: const ValueKey('stack_pre_deploy_path'),
                controller: _preDeployPath,
                decoration: const InputDecoration(
                  labelText: 'Working directory (optional)',
                  hintText: 'Relative to run directory',
                  prefixIcon: Icon(AppIcons.package),
                ),
              ),
              const Gap(AppSpacing.sm),
              TextFormField(
                key: const ValueKey('stack_pre_deploy_command'),
                controller: _preDeployCommand,
                minLines: 2,
                maxLines: 5,
                style: const TextStyle(fontFamily: 'monospace'),
                decoration: const InputDecoration(
                  labelText: 'Command',
                  hintText: 'e.g. ./scripts/migrate.sh',
                  alignLabelWithHint: true,
                ),
              ),
              const Gap(AppSpacing.md),
              Text(
                'Post-deploy command',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const Gap(AppSpacing.xs),
              TextFormField(
                key: const ValueKey('stack_post_deploy_path'),
                controller: _postDeployPath,
                decoration: const InputDecoration(
                  labelText: 'Working directory (optional)',
                  hintText: 'Relative to run directory',
                  prefixIcon: Icon(AppIcons.package),
                ),
              ),
              const Gap(AppSpacing.sm),
              TextFormField(
                key: const ValueKey('stack_post_deploy_command'),
                controller: _postDeployCommand,
                minLines: 2,
                maxLines: 5,
                style: const TextStyle(fontFamily: 'monospace'),
                decoration: const InputDecoration(
                  labelText: 'Command',
                  hintText: 'e.g. ./scripts/smoke-test.sh',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        const Gap(AppSpacing.md),

        // 8. Advanced
        DetailSubCard(
          key: const ValueKey('stack_cfg_advanced'),
          title: 'Advanced',
          collapsible: true,
          initiallyExpanded: false,
          summary: _summaryAdvanced(),
          modified: modified(const [
            'project_name',
            'auto_pull',
            'run_build',
            'destroy_before_deploy',
            'force_recreate',
            'registry_account',
            'extra_args',
            'build_extra_args',
            'ignore_services',
          ]),
          icon: AppIcons.settings,
          child: Column(
            children: [
              TextFormField(
                controller: _projectName,
                decoration: const InputDecoration(
                  labelText: 'Project name',
                  prefixIcon: Icon(AppIcons.package),
                  helperText:
                      'Compose project name. Match existing name if importing.',
                ),
              ),
              const Gap(AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Deployment behavior',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const Gap(AppSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Advanced switches that affect deploy behavior.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Gap(AppSpacing.sm),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _autoPull,
                title: const Text('Pre-pull images'),
                subtitle: const Text('Pull images before deploying.'),
                onChanged: (v) {
                  setState(() => _autoPull = v);
                  _notifyDirtyIfChanged();
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _runBuild,
                title: const Text('Pre-build images'),
                subtitle: const Text('Build images before deploying.'),
                onChanged: (v) {
                  setState(() => _runBuild = v);
                  _notifyDirtyIfChanged();
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _destroyBeforeDeploy,
                title: const Text('Destroy before deploy'),
                subtitle: const Text(
                  'Destroy existing resources before deploying.',
                ),
                onChanged: (v) {
                  setState(() => _destroyBeforeDeploy = v);
                  _notifyDirtyIfChanged();
                },
              ),
              if (widget.showKomodo24Options)
                SwitchListTile.adaptive(
                  key: const ValueKey('stack_cfg_force_recreate'),
                  contentPadding: EdgeInsets.zero,
                  value: _forceRecreate,
                  title: const Text('Force recreate'),
                  subtitle: const Text(
                    'Recreate all containers on deploy, even unchanged ones.',
                  ),
                  onChanged: (v) {
                    setState(() => _forceRecreate = v);
                    _notifyDirtyIfChanged();
                  },
                ),
              const Gap(AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Image registry',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const Gap(AppSpacing.sm),
              if (sortedRegistries.isNotEmpty || !registryInList)
                KomodoSelectMenuField<_Registry>(
                  key: ValueKey(sortedRegistries.length),
                  value: registry,
                  decoration: const InputDecoration(
                    labelText: 'Registry account',
                    prefixIcon: Icon(AppIcons.package),
                    helperText:
                        'Select a Docker registry account for private images.',
                  ),
                  items: [
                    const KomodoSelectMenuItem(
                      value: _noRegistry,
                      label: 'None',
                    ),
                    if (!registryInList)
                      KomodoSelectMenuItem(
                        value: registry,
                        label: [
                          if (registry.domain.isNotEmpty) registry.domain,
                          registry.username,
                        ].join(' · '),
                      ),
                    for (final account in sortedRegistries)
                      KomodoSelectMenuItem(
                        value: _registryOf(account.domain, account.username),
                        label: '${account.domain} · ${account.username}',
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _registryProvider = value.domain;
                      _registryAccount.text = value.username;
                    });
                    _notifyDirtyIfChanged();
                  },
                )
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'No registry accounts configured.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (!registryInList)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Current registry account is not in the account list.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              const Gap(AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Extra args',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const Gap(AppSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Extra args for deploy (one argument per row).',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Gap(AppSpacing.sm),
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
                                hintText: 'Argument',
                                prefixIcon: i == 0
                                    ? const Icon(AppIcons.tag)
                                    : null,
                              ),
                            ),
                          ),
                          const Gap(AppSpacing.sm),
                          IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(AppIcons.delete),
                            onPressed: () =>
                                _removeRow(_extraArgControllers, i),
                          ),
                        ],
                      ),
                      const Gap(AppSpacing.sm),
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
              const Gap(AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Build extra args',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const Gap(AppSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Extra args for docker compose build (one argument per row).',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Gap(AppSpacing.sm),
              if (_buildExtraArgControllers.isEmpty)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const ValueKey('stack_add_build_arg'),
                    onPressed: () => _addRow(_buildExtraArgControllers),
                    icon: const Icon(AppIcons.add),
                    label: const Text('Build arg'),
                  ),
                )
              else
                Column(
                  children: [
                    for (
                      var i = 0;
                      i < _buildExtraArgControllers.length;
                      i++
                    ) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _buildExtraArgControllers[i],
                              decoration: InputDecoration(
                                hintText: 'Build argument (e.g. --no-cache)',
                                prefixIcon: i == 0
                                    ? const Icon(AppIcons.tag)
                                    : null,
                              ),
                            ),
                          ),
                          const Gap(AppSpacing.sm),
                          IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(AppIcons.delete),
                            onPressed: () =>
                                _removeRow(_buildExtraArgControllers, i),
                          ),
                        ],
                      ),
                      const Gap(AppSpacing.sm),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _addRow(_buildExtraArgControllers),
                        icon: const Icon(AppIcons.add),
                        label: const Text('Add build arg'),
                      ),
                    ),
                  ],
                ),
              const Gap(AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Ignore services',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const Gap(AppSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Init services that exit early, so stack reports correct health.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Gap(AppSpacing.sm),
              if (_ignoreServiceControllers.isEmpty)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _addRow(_ignoreServiceControllers),
                    icon: const Icon(AppIcons.add),
                    label: const Text('Service'),
                  ),
                )
              else
                Column(
                  children: [
                    for (
                      var i = 0;
                      i < _ignoreServiceControllers.length;
                      i++
                    ) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _ignoreServiceControllers[i],
                              decoration: InputDecoration(
                                hintText: 'Service name',
                                prefixIcon: i == 0
                                    ? const Icon(AppIcons.warning)
                                    : null,
                              ),
                            ),
                          ),
                          const Gap(AppSpacing.sm),
                          IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(AppIcons.delete),
                            onPressed: () =>
                                _removeRow(_ignoreServiceControllers, i),
                          ),
                        ],
                      ),
                      const Gap(AppSpacing.sm),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _addRow(_ignoreServiceControllers),
                        icon: const Icon(AppIcons.add),
                        label: const Text('Add service'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const Gap(AppSpacing.md),
      ],
    );
  }
}
