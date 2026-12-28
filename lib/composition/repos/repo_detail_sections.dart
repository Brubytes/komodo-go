import 'package:gap/gap.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/inputs/literal_text_form_field.dart';
import 'package:komodo_go/core/widgets/menus/komodo_select_menu_field.dart';
import 'package:komodo_go/features/builders/data/models/builder_list_item.dart';
import 'package:komodo_go/features/providers/data/models/git_provider_account.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:material_ui/material_ui.dart';

class RepoConfigEditorContent extends StatefulWidget {
  const RepoConfigEditorContent({
    required this.initialConfig,
    this.servers = const [],
    this.builders = const [],
    this.gitProviders = const [],
    this.onDirtyChanged,
    super.key,
  });

  final RepoConfig initialConfig;
  final List<Server> servers;
  final List<BuilderListItem> builders;
  final List<GitProviderAccount> gitProviders;
  final ValueChanged<bool>? onDirtyChanged;

  @override
  State<RepoConfigEditorContent> createState() =>
      RepoConfigEditorContentState();
}

class RepoConfigEditorContentState extends State<RepoConfigEditorContent> {
  late RepoConfig _initial;

  var _lastDirty = false;
  var _suppressDirtyNotify = false;
  Set<String> _changedKeys = const {};

  late final TextEditingController _serverId;
  late final TextEditingController _builderId;
  late final TextEditingController _gitProvider;
  late final TextEditingController _gitAccount;
  late final TextEditingController _repo;
  late final TextEditingController _branch;
  late final TextEditingController _commit;
  late final TextEditingController _path;
  late final TextEditingController _onClonePath;
  late final TextEditingController _onCloneCommand;
  late final TextEditingController _onPullPath;
  late final TextEditingController _onPullCommand;
  late final TextEditingController _envFilePath;
  late final TextEditingController _environment;

  var _webhookEnabled = false;
  var _gitHttps = false;
  var _skipSecretInterp = false;

  @override
  void initState() {
    super.initState();
    _initial = widget.initialConfig;

    _serverId = TextEditingController(text: _initial.serverId);
    _builderId = TextEditingController(text: _initial.builderId);
    _gitProvider = TextEditingController(text: _initial.gitProvider);
    _gitAccount = TextEditingController(text: _initial.gitAccount);
    _repo = TextEditingController(text: _initial.repo);
    _branch = TextEditingController(text: _initial.branch);
    _commit = TextEditingController(text: _initial.commit);
    _path = TextEditingController(text: _initial.path);
    _onClonePath = TextEditingController(text: _initial.onClone.path);
    _onCloneCommand = TextEditingController(text: _initial.onClone.command);
    _onPullPath = TextEditingController(text: _initial.onPull.path);
    _onPullCommand = TextEditingController(text: _initial.onPull.command);
    _envFilePath = TextEditingController(text: _initial.envFilePath);
    _environment = TextEditingController(text: _initial.environment);

    _webhookEnabled = _initial.webhookEnabled;
    _gitHttps = _initial.gitHttps;
    _skipSecretInterp = _initial.skipSecretInterp;

    for (final c in <TextEditingController>[
      _serverId,
      _builderId,
      _gitProvider,
      _gitAccount,
      _repo,
      _branch,
      _commit,
      _path,
      _onClonePath,
      _onCloneCommand,
      _onPullPath,
      _onPullCommand,
      _envFilePath,
      _environment,
    ]) {
      c.addListener(_notifyDirtyIfChanged);
    }
  }

  @override
  void didUpdateWidget(covariant RepoConfigEditorContent oldWidget) {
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
    for (final c in <TextEditingController>[
      _serverId,
      _builderId,
      _gitProvider,
      _gitAccount,
      _repo,
      _branch,
      _commit,
      _path,
      _onClonePath,
      _onCloneCommand,
      _onPullPath,
      _onPullCommand,
      _envFilePath,
      _environment,
    ]) {
      c.removeListener(_notifyDirtyIfChanged);
    }

    _serverId.dispose();
    _builderId.dispose();
    _gitProvider.dispose();
    _gitAccount.dispose();
    _repo.dispose();
    _branch.dispose();
    _commit.dispose();
    _path.dispose();
    _onClonePath.dispose();
    _onCloneCommand.dispose();
    _onPullPath.dispose();
    _onPullCommand.dispose();
    _envFilePath.dispose();
    _environment.dispose();
    super.dispose();
  }

  void resetTo(RepoConfig config) {
    _suppressDirtyNotify = true;
    setState(() {
      _initial = config;

      _serverId.text = config.serverId;
      _builderId.text = config.builderId;
      _gitProvider.text = config.gitProvider;
      _gitAccount.text = config.gitAccount;
      _repo.text = config.repo;
      _branch.text = config.branch;
      _commit.text = config.commit;
      _path.text = config.path;
      _onClonePath.text = config.onClone.path;
      _onCloneCommand.text = config.onClone.command;
      _onPullPath.text = config.onPull.path;
      _onPullCommand.text = config.onPull.command;
      _envFilePath.text = config.envFilePath;
      _environment.text = config.environment;

      _webhookEnabled = config.webhookEnabled;
      _gitHttps = config.gitHttps;
      _skipSecretInterp = config.skipSecretInterp;
    });

    _suppressDirtyNotify = false;
    _lastDirty = false;
    _changedKeys = const {};
    widget.onDirtyChanged?.call(false);
  }

  void _notifyDirtyIfChanged() {
    if (_suppressDirtyNotify) return;
    final keys = buildPartialConfigParams().keys.toSet();
    if (keys.length != _changedKeys.length || !keys.containsAll(_changedKeys)) {
      setState(() => _changedKeys = keys);
    }
    final dirty = keys.isNotEmpty;
    if (dirty == _lastDirty) return;
    _lastDirty = dirty;
    widget.onDirtyChanged?.call(dirty);
  }

  bool _modified(List<String> keys) => keys.any(_changedKeys.contains);

  String _flagsSummary() {
    final on = [
      if (_webhookEnabled) 'Webhook',
      if (_gitHttps) 'HTTPS',
      if (_skipSecretInterp) 'Skip secrets',
    ];
    return on.isEmpty ? 'All off' : on.join(' · ');
  }

  Map<String, dynamic> buildPartialConfigParams() {
    final params = <String, dynamic>{};

    void setIfChanged(String key, Object value, Object initialValue) {
      if (value != initialValue) params[key] = value;
    }

    setIfChanged('server_id', _serverId.text.trim(), _initial.serverId);
    setIfChanged('builder_id', _builderId.text.trim(), _initial.builderId);
    setIfChanged(
      'git_provider',
      _gitProvider.text.trim(),
      _initial.gitProvider,
    );
    setIfChanged('git_account', _gitAccount.text.trim(), _initial.gitAccount);

    setIfChanged('repo', _repo.text.trim(), _initial.repo);
    setIfChanged('branch', _branch.text.trim(), _initial.branch);
    setIfChanged('commit', _commit.text.trim(), _initial.commit);
    setIfChanged('path', _path.text.trim(), _initial.path);

    setIfChanged('webhook_enabled', _webhookEnabled, _initial.webhookEnabled);
    setIfChanged('git_https', _gitHttps, _initial.gitHttps);
    setIfChanged(
      'skip_secret_interp',
      _skipSecretInterp,
      _initial.skipSecretInterp,
    );

    final onClonePath = _onClonePath.text.trim();
    final onCloneCommand = _onCloneCommand.text;
    if (onClonePath != _initial.onClone.path ||
        onCloneCommand != _initial.onClone.command) {
      params['on_clone'] = <String, dynamic>{
        'path': onClonePath,
        'command': onCloneCommand,
      };
    }

    final onPullPath = _onPullPath.text.trim();
    final onPullCommand = _onPullCommand.text;
    if (onPullPath != _initial.onPull.path ||
        onPullCommand != _initial.onPull.command) {
      params['on_pull'] = <String, dynamic>{
        'path': onPullPath,
        'command': onPullCommand,
      };
    }

    setIfChanged(
      'env_file_path',
      _envFilePath.text.trim(),
      _initial.envFilePath,
    );
    setIfChanged('environment', _environment.text, _initial.environment);

    return params;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final sortedServers = [...widget.servers]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final sortedBuilders = [...widget.builders]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final sortedAccounts = [...widget.gitProviders]
      ..sort((a, b) {
        final d = a.domain.toLowerCase().compareTo(b.domain.toLowerCase());
        if (d != 0) return d;
        return a.username.toLowerCase().compareTo(b.username.toLowerCase());
      });

    final gitProviderDomains =
        <String>{
            for (final a in sortedAccounts)
              if (a.domain.trim().isNotEmpty) a.domain.trim(),
          }.toList(growable: false)
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    final serverIdInList = sortedServers.any((s) => s.id == _serverId.text);
    final builderIdInList =
        _builderId.text.isEmpty ||
        sortedBuilders.any((b) => b.id == _builderId.text);

    final providerDomainInList =
        _gitProvider.text.isEmpty ||
        gitProviderDomains.contains(_gitProvider.text.trim());

    final selectedDomain = _gitProvider.text.trim();
    final accountsForDomain = selectedDomain.isEmpty
        ? <GitProviderAccount>[]
        : sortedAccounts
              .where((a) => a.domain.trim() == selectedDomain)
              .toList(growable: false);

    final accountInList =
        _gitAccount.text.isEmpty ||
        accountsForDomain.any((a) => a.username == _gitAccount.text.trim());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DetailSubCard(
          key: const ValueKey('repo_flags_card'),
          title: 'Flags',
          icon: AppIcons.settings,
          collapsible: true,
          initiallyExpanded: false,
          summary: _flagsSummary(),
          modified: _modified(const [
            'webhook_enabled',
            'git_https',
            'skip_secret_interp',
          ]),
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _webhookEnabled,
                title: const Text('Webhook enabled'),
                onChanged: (v) {
                  setState(() => _webhookEnabled = v);
                  _notifyDirtyIfChanged();
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _gitHttps,
                title: const Text('Git HTTPS'),
                onChanged: (v) {
                  setState(() => _gitHttps = v);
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
        DetailSubCard(
          title: 'Repository',
          icon: AppIcons.repos,
          child: Column(
            children: [
              if (gitProviderDomains.isNotEmpty)
                KomodoSelectMenuField<String>(
                  key: ValueKey(gitProviderDomains.length),
                  value: providerDomainInList ? _gitProvider.text.trim() : null,
                  decoration: const InputDecoration(
                    labelText: 'Git provider',
                    prefixIcon: Icon(AppIcons.repos),
                  ),
                  items: [
                    const KomodoSelectMenuItem(value: '', label: '—'),
                    for (final domain in gitProviderDomains)
                      KomodoSelectMenuItem(value: domain, label: domain),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _gitProvider.text = value;
                      // Reset account if it no longer matches the new domain options.
                      final newDomain = value.trim();
                      final options = sortedAccounts
                          .where((a) => a.domain.trim() == newDomain)
                          .map((a) => a.username)
                          .toSet();
                      if (!options.contains(_gitAccount.text.trim())) {
                        _gitAccount.text = '';
                      }
                    });
                  },
                )
              else
                LiteralTextFormField(
                  controller: _gitProvider,
                  decoration: const InputDecoration(
                    labelText: 'Git provider',
                    prefixIcon: Icon(AppIcons.repos),
                  ),
                ),
              if (gitProviderDomains.isNotEmpty && !providerDomainInList) ...[
                const Gap(8),
                LiteralTextFormField(
                  controller: _gitProvider,
                  decoration: const InputDecoration(
                    labelText: 'Git provider (manual)',
                    prefixIcon: Icon(AppIcons.tag),
                    helperText: 'Current value not found in provider list.',
                  ),
                ),
              ],
              const Gap(12),
              if (accountsForDomain.isNotEmpty)
                KomodoSelectMenuField<String>(
                  key: ValueKey(
                    '${selectedDomain}_${accountsForDomain.length}',
                  ),
                  value: accountInList ? _gitAccount.text.trim() : null,
                  decoration: const InputDecoration(
                    labelText: 'Git account',
                    prefixIcon: Icon(AppIcons.user),
                  ),
                  items: [
                    const KomodoSelectMenuItem(value: '', label: '—'),
                    for (final account in accountsForDomain)
                      KomodoSelectMenuItem(
                        value: account.username,
                        label: account.username,
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _gitAccount.text = value);
                  },
                )
              else
                LiteralTextFormField(
                  controller: _gitAccount,
                  decoration: InputDecoration(
                    labelText: 'Git account',
                    prefixIcon: const Icon(AppIcons.user),
                    helperStyle: TextStyle(color: scheme.onSurfaceVariant),
                    helperText: selectedDomain.isEmpty
                        ? 'Select a git provider to see accounts.'
                        : 'No accounts for this provider; enter manually.',
                  ),
                ),
              if (accountsForDomain.isNotEmpty && !accountInList) ...[
                const Gap(8),
                LiteralTextFormField(
                  controller: _gitAccount,
                  decoration: const InputDecoration(
                    labelText: 'Git account (manual)',
                    prefixIcon: Icon(AppIcons.tag),
                    helperText: 'Current value not found in account list.',
                  ),
                ),
              ],
              const Gap(12),
              LiteralTextFormField(
                controller: _repo,
                decoration: const InputDecoration(
                  labelText: 'Repo',
                  prefixIcon: Icon(AppIcons.repos),
                ),
              ),
              const Gap(12),
              LiteralTextFormField(
                controller: _branch,
                decoration: const InputDecoration(
                  labelText: 'Branch',
                  prefixIcon: Icon(AppIcons.repos),
                ),
              ),
              const Gap(12),
              LiteralTextFormField(
                controller: _commit,
                decoration: const InputDecoration(
                  labelText: 'Commit',
                  prefixIcon: Icon(AppIcons.tag),
                ),
              ),
            ],
          ),
        ),
        const Gap(12),
        DetailSubCard(
          key: const ValueKey('repo_paths_card'),
          title: 'Paths',
          icon: AppIcons.package,
          collapsible: true,
          initiallyExpanded: false,
          summary: _path.text.trim().isEmpty ? 'Default' : _path.text.trim(),
          modified: _modified(const ['path']),
          child: Column(
            children: [
              LiteralTextFormField(
                controller: _path,
                decoration: const InputDecoration(
                  labelText: 'Path',
                  prefixIcon: Icon(AppIcons.package),
                ),
              ),
            ],
          ),
        ),
        const Gap(12),
        DetailSubCard(
          title: 'Deployment',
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
                    helperText: 'Changing server may cleanup the repo on the old server.',
                  ),
                  items: [
                    const KomodoSelectMenuItem(value: '', label: '—'),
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
                LiteralTextFormField(
                  controller: _serverId,
                  decoration: InputDecoration(
                    labelText: 'Server ID',
                    prefixIcon: const Icon(AppIcons.server),
                    helperStyle: TextStyle(color: scheme.onSurfaceVariant),
                    helperText: 'Changing server may cleanup the repo on the old server.',
                  ),
                ),
              if (sortedServers.isNotEmpty && !serverIdInList) ...[
                const Gap(8),
                LiteralTextFormField(
                  controller: _serverId,
                  decoration: const InputDecoration(
                    labelText: 'Server ID (manual)',
                    prefixIcon: Icon(AppIcons.tag),
                    helperText: 'Current value not found in server list.',
                  ),
                ),
              ],
              const Gap(12),
              if (sortedBuilders.isNotEmpty)
                KomodoSelectMenuField<String>(
                  key: ValueKey(sortedBuilders.length),
                  value: builderIdInList ? _builderId.text : null,
                  decoration: const InputDecoration(
                    labelText: 'Builder',
                    prefixIcon: Icon(AppIcons.factory),
                  ),
                  items: [
                    const KomodoSelectMenuItem(value: '', label: '—'),
                    for (final builder in sortedBuilders)
                      KomodoSelectMenuItem(
                        value: builder.id,
                        label: builder.name,
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _builderId.text = value);
                  },
                )
              else
                LiteralTextFormField(
                  controller: _builderId,
                  decoration: const InputDecoration(
                    labelText: 'Builder ID',
                    prefixIcon: Icon(AppIcons.factory),
                  ),
                ),
              if (sortedBuilders.isNotEmpty && !builderIdInList) ...[
                const Gap(8),
                LiteralTextFormField(
                  controller: _builderId,
                  decoration: const InputDecoration(
                    labelText: 'Builder ID (manual)',
                    prefixIcon: Icon(AppIcons.tag),
                    helperText: 'Current value not found in builder list.',
                  ),
                ),
              ],
            ],
          ),
        ),
        const Gap(12),
        DetailSubCard(
          key: const ValueKey('repo_hooks_card'),
          title: 'Hooks',
          icon: AppIcons.config,
          collapsible: true,
          initiallyExpanded: false,
          summary: _hooksSummary(),
          modified: _modified(const ['on_clone', 'on_pull']),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'On clone',
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const Gap(8),
              LiteralTextFormField(
                key: const ValueKey('repo_on_clone_path'),
                controller: _onClonePath,
                decoration: const InputDecoration(
                  labelText: 'Working path',
                  hintText: '.',
                  prefixIcon: Icon(AppIcons.package),
                ),
              ),
              const Gap(8),
              LiteralTextFormField(
                key: const ValueKey('repo_on_clone_command'),
                controller: _onCloneCommand,
                minLines: 2,
                maxLines: 5,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                decoration: const InputDecoration(
                  labelText: 'Command',
                  hintText: 'Shell command to run after clone',
                  alignLabelWithHint: true,
                ),
              ),
              const Gap(14),
              Text(
                'On pull',
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const Gap(8),
              LiteralTextFormField(
                key: const ValueKey('repo_on_pull_path'),
                controller: _onPullPath,
                decoration: const InputDecoration(
                  labelText: 'Working path',
                  hintText: '.',
                  prefixIcon: Icon(AppIcons.package),
                ),
              ),
              const Gap(8),
              LiteralTextFormField(
                key: const ValueKey('repo_on_pull_command'),
                controller: _onPullCommand,
                minLines: 2,
                maxLines: 5,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                decoration: const InputDecoration(
                  labelText: 'Command',
                  hintText: 'Shell command to run after pull',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        const Gap(12),
        DetailSubCard(
          key: const ValueKey('repo_environment_card'),
          title: 'Environment',
          icon: AppIcons.settings,
          collapsible: true,
          initiallyExpanded: false,
          summary: _environmentSummary(),
          modified: _modified(const ['environment', 'env_file_path']),
          child: Column(
            children: [
              LiteralTextFormField(
                key: const ValueKey('repo_env_file_path'),
                controller: _envFilePath,
                decoration: const InputDecoration(
                  labelText: 'Env file path',
                  hintText: '.env',
                  prefixIcon: Icon(AppIcons.package),
                ),
              ),
              const Gap(12),
              LiteralTextFormField(
                key: const ValueKey('repo_environment_field'),
                controller: _environment,
                minLines: 3,
                maxLines: 10,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                decoration: const InputDecoration(
                  labelText: 'Environment variables',
                  hintText: 'KEY=value',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _hooksSummary() {
    final active = [
      if (_onCloneCommand.text.trim().isNotEmpty) 'on_clone',
      if (_onPullCommand.text.trim().isNotEmpty) 'on_pull',
    ];
    return active.isEmpty ? 'None' : active.join(' · ');
  }

  String _environmentSummary() {
    final lines = _environment.text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .length;
    final path = _envFilePath.text.trim();
    if (lines == 0) return path.isEmpty ? 'Empty' : path;
    return '$lines ${lines == 1 ? 'var' : 'vars'}'
        '${path.isNotEmpty ? ' · $path' : ''}';
  }
}
