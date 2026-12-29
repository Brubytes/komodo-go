import 'dart:async';

import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/providers/theme_provider.dart';
import 'package:komodo_go/core/theme/app_theme.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/empty_error_state.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:material_ui/material_ui.dart';

/// Entry point of `WidgetConfigActivity` (Android). iOS brings its own
/// settings for widgets.
void runWidgetConfigApp() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: WidgetConfigApp()));
}

class WidgetConfigApp extends ConsumerWidget {
  const WidgetConfigApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    theme: AppTheme.lightTheme,
    darkTheme: AppTheme.darkTheme,
    themeMode: ref.watch(themeModeProvider),
    debugShowCheckedModeBanner: false,
    home: const WidgetConfigView(),
  );
}

/// Something that can be picked. Android fills and reads [data].
@immutable
class WidgetConfigOption {
  const WidgetConfigOption({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.type,
    required this.data,
  });

  factory WidgetConfigOption.fromMap(Map<Object?, Object?> map) =>
      WidgetConfigOption(
        id: '${map['id']}',
        title: '${map['title']}',
        subtitle: '${map['subtitle'] ?? ''}',
        type: '${map['type'] ?? ''}',
        data: '${map['data'] ?? ''}',
      );

  final String id;
  final String title;
  final String subtitle;
  final String type;
  final String data;

  IconData get icon => switch (type) {
    'Server' => AppIcons.server,
    'Stack' => AppIcons.stacks,
    'Deployment' => AppIcons.deployments,
    'Build' => AppIcons.builds,
    'Procedure' => AppIcons.procedures,
    'Action' => AppIcons.actions,
    _ => AppIcons.schedules,
  };
}

/// Settings of one Home Screen widget: its connection, and what it shows.
class WidgetConfigView extends StatefulWidget {
  const WidgetConfigView({
    this.channel = const MethodChannel('app.komodo_go/widget_config'),
    super.key,
  });

  final MethodChannel channel;

  @override
  State<WidgetConfigView> createState() => _WidgetConfigViewState();
}

class _WidgetConfigViewState extends State<WidgetConfigView> {
  static const _maxActions = 4;

  String? _kind;
  List<({String id, String name})> _connections = const [];
  String? _connectionId;
  String? _pick;
  List<WidgetConfigOption> _actions = const [];

  /// Null while loading.
  List<WidgetConfigOption>? _options;
  var _failed = false;
  var _query = '';

  bool get _isQuickRun => _kind == 'QUICK_RUN';
  bool get _hasOptions =>
      _isQuickRun || _kind == 'SERVERS' || _kind == 'SCHEDULES';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final raw = await widget.channel.invokeMapMethod<String, Object?>('load');
    if (raw == null || !mounted) return;
    setState(() {
      _kind = raw['kind'] as String?;
      _connections = [
        for (final item in raw['connections']! as List<Object?>)
          if (item case {'id': final String id, 'name': final String name})
            (id: id, name: name),
      ];
      _connectionId = raw['connectionId'] as String?;
      _pick = raw['pick'] as String?;
      _actions = [
        for (final item in raw['actions']! as List<Object?>)
          WidgetConfigOption.fromMap(item! as Map<Object?, Object?>),
      ];
    });
    await _loadOptions();
  }

  Future<void> _loadOptions() async {
    if (!_hasOptions || _connections.isEmpty) return;
    setState(() {
      _options = null;
      _failed = false;
    });
    final connectionId = _connectionId;
    List<WidgetConfigOption>? options;
    try {
      final raw = await widget.channel.invokeListMethod<Map<Object?, Object?>>(
        'options',
        {'connectionId': connectionId},
      );
      options = [...?raw?.map(WidgetConfigOption.fromMap)];
    } on PlatformException {
      options = null;
    }
    // Another connection was chosen in the meantime.
    if (!mounted || connectionId != _connectionId) return;
    setState(() {
      _options = options;
      _failed = options == null;
    });
  }

  void _selectConnection(String? id) {
    if (id == _connectionId) return;
    setState(() {
      _connectionId = id;
      _pick = null;
    });
    unawaited(_loadOptions());
  }

  void _toggle(WidgetConfigOption option) => setState(() {
    if (!_isQuickRun) {
      _pick = option.id;
    } else if (_actions.any((a) => a.id == option.id)) {
      _actions = [..._actions.where((a) => a.id != option.id)];
    } else if (_actions.length < _maxActions) {
      _actions = [..._actions, option];
    }
  });

  Future<void> _save() => widget.channel.invokeMethod<void>('save', {
    'connectionId': _connectionId,
    'pick': _pick,
    'actions': [for (final action in _actions) action.data],
  });

  @override
  Widget build(BuildContext context) {
    final title = switch (_kind) {
      'ATTENTION' => 'Attention',
      'QUICK_RUN' => 'Quick run',
      'UPDATES' => 'Updates',
      'SERVERS' => 'Servers',
      'SCHEDULES' => 'Schedules',
      _ => '',
    };
    return Scaffold(
      appBar: MainAppBar(title: title),
      body: _kind == null
          ? const SizedBox.shrink()
          : _connections.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Open Komodo Go and add a server first.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                if (_connections.length > 1 || !_hasOptions)
                  _section(_connectionGroup()),
                if (_isQuickRun) _section(_chosenGroup()),
                if (_hasOptions) ..._optionSlivers(),
                const SliverPadding(padding: EdgeInsets.only(bottom: 16)),
              ],
            ),
      bottomNavigationBar: _kind == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.all(16),
              child: FilledButton(
                onPressed:
                    _connections.isEmpty || (_isQuickRun && _actions.isEmpty)
                    ? null
                    : _save,
                child: const Text('Save'),
              ),
            ),
    );
  }

  Widget _section(Widget child) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    sliver: SliverToBoxAdapter(child: child),
  );

  Widget _group(String title, List<Widget> rows) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      GroupHeader(title: title),
      RowGroup(children: rows),
    ],
  );

  Widget? _check(BuildContext context, {required bool selected}) => selected
      ? Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Icon(
            AppIcons.check,
            color: Theme.of(context).colorScheme.primary,
          ),
        )
      : null;

  Widget _connectionGroup() => _group('Connection', [
    ResourceCard(
      title: 'Same as the app',
      icon: AppIcons.plug,
      iconColor: Theme.of(context).colorScheme.primary,
      trailing: _check(context, selected: _connectionId == null),
      onTap: () => _selectConnection(null),
    ),
    for (final connection in _connections)
      ResourceCard(
        title: connection.name,
        icon: AppIcons.server,
        iconColor: Theme.of(context).colorScheme.primary,
        trailing: _check(context, selected: _connectionId == connection.id),
        onTap: () => _selectConnection(connection.id),
      ),
  ]);

  Widget _chosenGroup() {
    if (_actions.isEmpty) {
      return Text(
        'Choose up to $_maxActions actions. On the Home Screen, tap one twice '
        'to run it.',
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }
    return _group('Buttons (${_actions.length} of $_maxActions)', [
      for (final action in _actions)
        ResourceCard(
          title: action.title,
          subtitle: action.subtitle,
          icon: action.icon,
          iconColor: Theme.of(context).colorScheme.primary,
          trailing: IconButton(
            tooltip: 'Remove',
            icon: const Icon(AppIcons.close),
            onPressed: () => _toggle(action),
          ),
        ),
    ]);
  }

  List<Widget> _optionSlivers() {
    final options = _options;
    if (_failed) {
      return [
        SliverToBoxAdapter(
          child: ErrorStateView(
            title: 'No connection',
            message: 'The list could not be loaded. Is your VPN on?',
            onRetry: _loadOptions,
          ),
        ),
      ];
    }
    if (options == null) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ];
    }
    final query = _query.trim().toLowerCase();
    final shown = [
      for (final option in options)
        if (option.title.toLowerCase().contains(query)) option,
    ];
    final automatic = !_isQuickRun && query.isEmpty;
    final full = _isQuickRun && _actions.length >= _maxActions;
    return [
      _section(
        TextField(
          onChanged: (value) => setState(() => _query = value),
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Search',
            prefixIcon: Icon(AppIcons.search),
          ),
        ),
      ),
      if (shown.isEmpty && !automatic)
        _section(const Center(child: Text('Nothing found')))
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverRowGroup(
            itemCount: shown.length + (automatic ? 1 : 0),
            itemBuilder: (context, index) {
              if (automatic && index == 0) {
                return ResourceCard(
                  title: 'Automatic',
                  subtitle: _kind == 'SERVERS'
                      ? 'The fullest disk first'
                      : 'Failures first, then the next run',
                  icon: AppIcons.activity,
                  iconColor: Theme.of(context).colorScheme.primary,
                  trailing: _check(context, selected: _pick == null),
                  onTap: () => setState(() => _pick = null),
                );
              }
              final option = shown[index - (automatic ? 1 : 0)];
              final selected = _isQuickRun
                  ? _actions.any((a) => a.id == option.id)
                  : _pick == option.id;
              return ResourceCard(
                title: option.title,
                subtitle: option.subtitle.isEmpty ? null : option.subtitle,
                icon: option.icon,
                iconColor: Theme.of(context).colorScheme.primary,
                trailing: _check(context, selected: selected),
                onTap: full && !selected ? null : () => _toggle(option),
              );
            },
          ),
        ),
    ];
  }
}
