import 'dart:async';

import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/utils/relative_time.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/async/editor_host.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/empty_state_view.dart';
import 'package:komodo_go/core/widgets/inputs/literal_text_form_field.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/menus/komodo_select_menu_field.dart';
import 'package:komodo_go/features/actions/data/models/action.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/actions/presentation/utils/action_args_parser.dart';
import 'package:komodo_go/features/actions/presentation/widgets/action_card.dart';
import 'package:komodo_go/shared/widgets/active_state_poller.dart';
import 'package:komodo_go/shared/widgets/automation_toggles_block.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syntax_highlight/syntax_highlight.dart';

/// View displaying detailed action information.
class ActionDetailView extends ConsumerStatefulWidget {
  const ActionDetailView({
    required this.actionId,
    required this.actionName,
    this.appBarActions = const <Widget>[],
    this.manageGroups = const <DetailActionGroup>[],
    super.key,
  });

  final String actionId;
  final String actionName;
  final List<Widget> appBarActions;
  final List<DetailActionGroup> manageGroups;

  @override
  ConsumerState<ActionDetailView> createState() => _ActionDetailViewState();
}

class _ActionDetailViewState extends ConsumerState<ActionDetailView>
    with
        SingleTickerProviderStateMixin,
        DetailDirtySnackBarMixin<ActionDetailView> {
  late final TabController _tabController;
  final _nestedScrollKey = GlobalKey<NestedScrollViewState>();
  CodeEditorController? _fileContentsController;
  final _configEditorKey = GlobalKey<ActionConfigEditorContentState>();
  var _configSaveInFlight = false;
  var _pulling = false;
  var _dirty = false;

  void _setDirty(bool dirty) {
    if (_dirty == dirty) return;
    _dirty = dirty;
    // Lets the config EditorHost adopt data it held back while dirty.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  String? _lastUpdateId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      animationDuration: AppMotion.slow,
    );
  }

  @override
  void dispose() {
    _fileContentsController?.dispose();
    _fileContentsController = null;
    _tabController.dispose();
    super.dispose();
  }

  CodeEditorController _ensureFileContentsController(String text) {
    if (_fileContentsController != null) {
      return _fileContentsController!;
    }

    _fileContentsController = AppSyntaxHighlight.createController(
      language: 'typescript',
      text: text,
    );
    return _fileContentsController!;
  }

  @override
  Widget build(BuildContext context) {
    final actionId = widget.actionId;
    final actionAsync = ref.watch(actionDetailProvider(actionId));
    final actionsListAsync = ref.watch(actionsProvider);
    final actionsState = ref.watch(actionActionsProvider);
    final capabilities = ref.watch(komodoApiCapabilitiesProvider);
    final scheme = Theme.of(context).colorScheme;

    ActionListItem? listItem;
    final list = actionsListAsync.value;
    if (list != null) {
      for (final item in list) {
        if (item.id == actionId) {
          listItem = item;
          break;
        }
      }
    }

    final action = actionAsync.value;
    final running = listItem?.info.state == ActionState.running;
    final canCancel = running && capabilities.supportsActionCancellation;
    final onRun = action == null || actionsState.isLoading || running
        ? null
        : () => unawaited(_runAction(context, action));
    final status = actionAppBarStatus(listItem: listItem);

    return ActiveStatePoller(
      active: running,
      onPoll: () => ref.read(actionsProvider.notifier).pollRefresh(),
      onSettled: () => ref.invalidate(actionDetailProvider(actionId)),
      child: UnsavedChangesGuard(
        dirty: _dirty,
        onDiscarded: hideDirtySnackBar,
        child: Scaffold(
          appBar: MainAppBar(
            title: widget.actionName,
            icon: AppIcons.actions,
            status: status,
            actions: widget.appBarActions,
          ),
          bottomNavigationBar: action == null
              ? null
              : DetailActionBar(
                  primary: DetailActionButton(
                    label: running ? 'Running…' : 'Run',
                    icon: AppIcons.play,
                    loading: running || actionsState.isLoading,
                    onPressed: onRun,
                  ),
                  secondary: [
                    if (canCancel)
                      DetailActionButton(
                        label: 'Cancel',
                        icon: AppIcons.canceled,
                        onPressed: actionsState.isLoading
                            ? null
                            : () => unawaited(
                                _cancelAction(context, action),
                              ),
                      ),
                  ],
                  moreGroups: widget.manageGroups,
                ),
          body: Stack(
            children: [
              NestedScrollView(
                key: _nestedScrollKey,
                headerSliverBuilder: (context, innerBoxIsScrolled) {
                  return [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: AsyncContent<KomodoAction?>(
                          value: actionAsync,
                          errorTitle: 'Failed to load action',
                          onRetry: _reloadAction,
                          showProgress: !_pulling,
                          bannerPadding: const EdgeInsets.only(
                            bottom: AppSpacing.sm,
                          ),
                          skeletonBuilder: (_) => const DetailHeaderSkeleton(
                            facts: 2,
                          ),
                          builder: (context, action) {
                            if (action == null) {
                              return const EmptyStateView.inline(
                                icon: AppIcons.actions,
                                title: 'Action not found',
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _ActionHeader(
                                  action: action,
                                  listItem: listItem,
                                  onRun: onRun,
                                ),

                                if (_lastUpdateId != null &&
                                    _lastUpdateId!.isNotEmpty)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      key: const ValueKey('action_view_update'),
                                      onPressed: () => unawaited(
                                        context.push(
                                          '${AppRoutes.updateDetails}/'
                                          '${Uri.encodeComponent(_lastUpdateId!)}',
                                        ),
                                      ),
                                      icon: const Icon(AppIcons.notepadText),
                                      label: const Text('View update'),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                    SliverOverlapAbsorber(
                      handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                        context,
                      ),
                      sliver: SliverPersistentHeader(
                        pinned: true,
                        delegate: _PinnedTabBarHeaderDelegate(
                          backgroundColor: scheme.surface,
                          tabBar: buildDetailTabBar(
                            context: context,
                            controller: _tabController,
                            nestedScrollKey: _nestedScrollKey,
                            indicatorColor: status == null
                                ? null
                                : pillToneAccent(
                                    Theme.of(context).colorScheme,
                                    status.tone,
                                  ),
                            tabs: const [
                              Tab(
                                icon: Icon(AppIcons.config),
                                text: 'Config',
                              ),
                              Tab(
                                icon: Icon(AppIcons.notepadText),
                                text: 'Script',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ];
                },
                body: TabBarView(
                  controller: _tabController,
                  children: [
                    _KeepAlive(
                      child: RefreshIndicator(
                        onRefresh: _refresh,
                        child: DetailTabScrollView.box(
                          scrollKey: PageStorageKey(
                            'action_${widget.actionId}_config',
                          ),
                          child: EditorHost<KomodoAction>(
                            value: actionAsync,
                            isDirty: () => _dirty,
                            errorTitle: 'Failed to load action',
                            onRetry: _reloadAction,
                            showProgress: false,
                            showStaleBanner: false,
                            skeletonBuilder: (_) => const DetailTabSkeleton(),
                            emptyBuilder: (_) => const EmptyStateView.inline(
                              icon: AppIcons.actions,
                              title: 'Action not found',
                            ),
                            builder: (context, action) {
                              final fileController =
                                  _ensureFileContentsController(
                                    action.config.fileContents,
                                  );
                              return ActionConfigEditorContent(
                                key: _configEditorKey,
                                initialConfig: action.config,
                                fileContentsController: fileController,
                                onDirtyChanged: (dirty) {
                                  _setDirty(dirty);
                                  syncDirtySnackBar(
                                    dirty: dirty,
                                    onDiscard: () => _discardConfig(action),
                                    onSave: () => _saveConfig(action: action),
                                    saveEnabled: !_configSaveInFlight,
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    _KeepAlive(
                      child: RefreshIndicator(
                        onRefresh: _refresh,
                        child: DetailTabScrollView.box(
                          scrollKey: PageStorageKey(
                            'action_${widget.actionId}_file_content',
                          ),
                          child: AsyncContent<KomodoAction?>(
                            value: actionAsync,
                            errorTitle: 'Failed to load action',
                            onRetry: _reloadAction,
                            showProgress: false,
                            showStaleBanner: false,
                            skeletonBuilder: (_) => const DetailTabSkeleton(),
                            builder: (context, action) {
                              if (action == null) {
                                return const EmptyStateView.inline(
                                  icon: AppIcons.actions,
                                  title: 'Action not found',
                                );
                              }

                              final fileController =
                                  _ensureFileContentsController(
                                    action.config.fileContents,
                                  );
                              return DetailCodeEditor(
                                controller: fileController,
                                maxHeight: 420,
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ActionBusyOverlay(busy: actionsState.isLoading),
            ],
          ),
        ),
      ),
    );
  }

  void _reloadAction() {
    ref.invalidate(actionDetailProvider(widget.actionId));
  }

  Future<void> _refresh() async {
    setState(() => _pulling = true);
    try {
      await refreshProviders(ref, [
        actionDetailProvider(widget.actionId).future,
        actionsProvider.future,
      ]);
    } finally {
      if (mounted) setState(() => _pulling = false);
    }
  }

  Future<void> _runAction(BuildContext context, KomodoAction action) async {
    final runResult = await _showRunActionDialog(context, action);
    if (runResult == null || !mounted) return;

    final updateId = await ref
        .read(actionActionsProvider.notifier)
        .runWithUpdate(action.id, args: runResult.args);
    final success = updateId != null;

    if (!mounted) return;

    if (success) {
      setState(() => _lastUpdateId = updateId);
      ref
        ..invalidate(actionDetailProvider(widget.actionId))
        ..invalidate(actionsProvider);
    }

    if (context.mounted) {
      AppSnackBar.show(
        context,
        success ? 'Action started' : 'Action failed. Please try again.',
        tone: success ? AppSnackBarTone.success : AppSnackBarTone.error,
      );
    }
  }

  Future<void> _cancelAction(BuildContext context, KomodoAction action) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Cancel ${action.name}?',
      message: 'Stops the currently running execution of "${action.name}".',
      confirmLabel: 'Cancel run',
    );
    if (!confirmed || !mounted) return;

    final success = await ref
        .read(actionActionsProvider.notifier)
        // No update id: Core then cancels the active run, which may have been
        // started by a schedule or another user.
        .cancel(action.id);
    if (!mounted) return;

    if (success) {
      ref
        ..invalidate(actionDetailProvider(widget.actionId))
        ..invalidate(actionsProvider);
    }

    if (context.mounted) {
      final err = ref.read(actionActionsProvider).asError?.error;
      AppSnackBar.show(
        context,
        success
            ? 'Cancel requested'
            : err != null
            ? 'Cancel failed: $err'
            : 'Cancel failed. Please try again.',
        tone: success ? AppSnackBarTone.success : AppSnackBarTone.error,
      );
    }
  }

  Future<_RunActionDialogResult?> _showRunActionDialog(
    BuildContext context,
    KomodoAction action,
  ) {
    return showDialog<_RunActionDialogResult>(
      context: context,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (dialogContext) => _RunActionDialog(
        actionName: action.name,
        defaultArgs: action.config.arguments.trim(),
      ),
    );
  }

  static String _previewLines(String text, int max) {
    final lines = text.split('\n');
    if (lines.length <= max) return text;
    return '${lines.take(max).join('\n')}\n… (+${lines.length - max} more)';
  }

  void _discardConfig(KomodoAction action) {
    final latest =
        ref.read(actionDetailProvider(widget.actionId)).value ?? action;
    _configEditorKey.currentState?.resetTo(latest.config);
    hideDirtySnackBar();
  }

  Future<void> _saveConfig({required KomodoAction action}) async {
    if (_configSaveInFlight) return;

    final draft = _configEditorKey.currentState;
    if (draft == null) {
      AppSnackBar.show(
        context,
        'Editor not ready',
        tone: AppSnackBarTone.error,
      );
      return;
    }

    final partialConfig = draft.buildPartialConfigParams();
    if (partialConfig.isEmpty) {
      hideDirtySnackBar();
      return;
    }

    setState(() => _configSaveInFlight = true);
    final updated = await ref
        .read(actionActionsProvider.notifier)
        .updateActionConfig(actionId: action.id, partialConfig: partialConfig);
    if (!mounted) return;
    setState(() => _configSaveInFlight = false);

    if (updated != null) {
      ref
        ..invalidate(actionDetailProvider(widget.actionId))
        ..invalidate(actionDetailProvider(action.id))
        ..invalidate(actionsProvider);

      _configEditorKey.currentState?.resetTo(updated.config);
      hideDirtySnackBar();
      AppSnackBar.show(
        context,
        'Action updated',
        tone: AppSnackBarTone.success,
      );
      return;
    }

    final err = ref.read(actionActionsProvider).asError?.error;
    AppSnackBar.show(
      context,
      err != null ? 'Failed: $err' : 'Failed to update action',
      tone: AppSnackBarTone.error,
    );

    reShowDirtySnackBarIfStillDirty(
      isStillDirty: () {
        return _configEditorKey.currentState
                ?.buildPartialConfigParams()
                .isNotEmpty ??
            false;
      },
      onDiscard: () => _discardConfig(action),
      onSave: () => _saveConfig(action: action),
      saveEnabled: !_configSaveInFlight,
    );
  }
}

class ActionConfigEditorContent extends StatefulWidget {
  const ActionConfigEditorContent({
    required this.initialConfig,
    this.onDirtyChanged,
    this.fileContentsController,
    super.key,
  });

  final ActionConfig initialConfig;
  final ValueChanged<bool>? onDirtyChanged;
  final CodeEditorController? fileContentsController;

  @override
  State<ActionConfigEditorContent> createState() =>
      ActionConfigEditorContentState();
}

class ActionConfigEditorContentState extends State<ActionConfigEditorContent> {
  late ActionConfig _initial;

  var _lastDirty = false;
  var _suppressDirtyNotify = false;

  late final TextEditingController _schedule;
  late final TextEditingController _scheduleTimezone;
  late final TextEditingController _webhookSecret;

  late final TextEditingController _arguments;
  late CodeEditorController _fileContentsController;
  CodeEditorController get fileContentsController => _fileContentsController;
  late final bool _ownsFileContentsController;

  var _runAtStartup = false;
  var _scheduleEnabled = false;
  var _webhookEnabled = false;
  var _reloadDenoDeps = false;
  var _scheduleAlert = false;
  var _failureAlert = false;
  ScheduleFormat _scheduleFormat = ScheduleFormat.english;
  FileFormat _argumentsFormat = FileFormat.keyValue;

  @override
  void initState() {
    super.initState();
    _initial = widget.initialConfig;

    _schedule = TextEditingController(text: _initial.schedule);
    _scheduleTimezone = TextEditingController(text: _initial.scheduleTimezone);
    _webhookSecret = TextEditingController(text: _initial.webhookSecret);
    _arguments = TextEditingController(text: _initial.arguments);
    final externalController = widget.fileContentsController;
    if (externalController != null) {
      _fileContentsController = externalController;
      _ownsFileContentsController = false;
    } else {
      _fileContentsController = _createCodeController(
        language: 'typescript',
        text: _initial.fileContents,
      );
      _ownsFileContentsController = true;
    }

    _runAtStartup = _initial.runAtStartup;
    _scheduleEnabled = _initial.scheduleEnabled;
    _webhookEnabled = _initial.webhookEnabled;
    _reloadDenoDeps = _initial.reloadDenoDeps;
    _scheduleAlert = _initial.scheduleAlert;
    _failureAlert = _initial.failureAlert;
    _scheduleFormat = _initial.scheduleFormat;
    _argumentsFormat = _initial.argumentsFormat;

    for (final c in <ChangeNotifier>[
      _schedule,
      _scheduleTimezone,
      _webhookSecret,
      _arguments,
      _fileContentsController,
    ]) {
      c.addListener(_notifyDirtyIfChanged);
    }
  }

  @override
  void didUpdateWidget(covariant ActionConfigEditorContent oldWidget) {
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
      _schedule,
      _scheduleTimezone,
      _webhookSecret,
      _arguments,
      _fileContentsController,
    ]) {
      c.removeListener(_notifyDirtyIfChanged);
    }

    _schedule.dispose();
    _scheduleTimezone.dispose();
    _webhookSecret.dispose();
    _arguments.dispose();
    if (_ownsFileContentsController) {
      _fileContentsController.dispose();
    }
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

  void resetTo(ActionConfig config) {
    _suppressDirtyNotify = true;
    setState(() {
      _initial = config;

      _schedule.text = config.schedule;
      _scheduleTimezone.text = config.scheduleTimezone;
      _webhookSecret.text = config.webhookSecret;
      _arguments.text = config.arguments;

      _fileContentsController.removeListener(_notifyDirtyIfChanged);
      if (_ownsFileContentsController) {
        _fileContentsController.dispose();
        _fileContentsController = _createCodeController(
          language: 'typescript',
          text: config.fileContents,
        );
      } else {
        _fileContentsController.text = config.fileContents;
      }
      _fileContentsController.addListener(_notifyDirtyIfChanged);

      _runAtStartup = config.runAtStartup;
      _scheduleEnabled = config.scheduleEnabled;
      _webhookEnabled = config.webhookEnabled;
      _reloadDenoDeps = config.reloadDenoDeps;
      _scheduleAlert = config.scheduleAlert;
      _failureAlert = config.failureAlert;
      _scheduleFormat = config.scheduleFormat;
      _argumentsFormat = config.argumentsFormat;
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

  Map<String, dynamic> buildPartialConfigParams() {
    final params = <String, dynamic>{};

    void setIfChanged(String key, Object value, Object initialValue) {
      if (value != initialValue) {
        params[key] = value;
      }
    }

    setIfChanged('run_at_startup', _runAtStartup, _initial.runAtStartup);
    setIfChanged(
      'schedule_enabled',
      _scheduleEnabled,
      _initial.scheduleEnabled,
    );
    setIfChanged('webhook_enabled', _webhookEnabled, _initial.webhookEnabled);
    setIfChanged('reload_deno_deps', _reloadDenoDeps, _initial.reloadDenoDeps);
    setIfChanged('schedule_alert', _scheduleAlert, _initial.scheduleAlert);
    setIfChanged('failure_alert', _failureAlert, _initial.failureAlert);

    final schedule = _schedule.text;
    setIfChanged('schedule', schedule, _initial.schedule);

    final scheduleTimezone = _scheduleTimezone.text.trim();
    setIfChanged(
      'schedule_timezone',
      scheduleTimezone,
      _initial.scheduleTimezone,
    );

    final webhookSecret = _webhookSecret.text;
    setIfChanged('webhook_secret', webhookSecret, _initial.webhookSecret);

    if (_scheduleFormat != _initial.scheduleFormat) {
      params['schedule_format'] = switch (_scheduleFormat) {
        ScheduleFormat.cron => 'Cron',
        ScheduleFormat.english => 'English',
      };
    }

    if (_argumentsFormat != _initial.argumentsFormat) {
      params['arguments_format'] = _argumentsFormat.apiValue;
    }

    final arguments = _arguments.text;
    setIfChanged('arguments', arguments, _initial.arguments);

    final fileContents = _fileContentsController.text;
    setIfChanged('file_contents', fileContents, _initial.fileContents);

    return params;
  }

  String _argumentsFormatLabel(FileFormat f) => switch (f) {
    FileFormat.keyValue => 'KeyValue',
    FileFormat.toml => 'TOML',
    FileFormat.yaml => 'YAML',
    FileFormat.json => 'JSON',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    void toggle(void Function() update) {
      setState(update);
      _notifyDirtyIfChanged();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DetailSubCard(
          title: 'Arguments',
          icon: AppIcons.tag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: PopupMenuButton<FileFormat>(
                  key: const ValueKey('action_arguments_format'),
                  tooltip: 'Arguments format',
                  initialValue: _argumentsFormat,
                  onSelected: (v) => toggle(() => _argumentsFormat = v),
                  itemBuilder: (context) => [
                    for (final f in FileFormat.values)
                      PopupMenuItem(
                        value: f,
                        child: Text(_argumentsFormatLabel(f)),
                      ),
                  ],
                  child: Chip(
                    avatar: const Icon(AppIcons.tag, size: 16),
                    label: Text(
                      'Format: ${_argumentsFormatLabel(_argumentsFormat)}',
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              LiteralTextFormField(
                controller: _arguments,
                minLines: 2,
                maxLines: 10,
                decoration: InputDecoration(
                  labelText: 'Arguments',
                  prefixIcon: const Icon(AppIcons.package),
                  labelStyle: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AutomationTogglesBlock(
          primary: [
            AutomationToggle(
              label: 'Run at startup',
              icon: AppIcons.play,
              value: _runAtStartup,
              onChanged: (v) => toggle(() => _runAtStartup = v),
            ),
            AutomationToggle(
              label: 'Schedule enabled',
              icon: AppIcons.clock,
              value: _scheduleEnabled,
              onChanged: (v) => toggle(() => _scheduleEnabled = v),
            ),
            AutomationToggle(
              label: 'Failure alerts',
              icon: AppIcons.warning,
              value: _failureAlert,
              onChanged: (v) => toggle(() => _failureAlert = v),
            ),
          ],
          rare: [
            AutomationToggle(
              label: 'Reload Deno deps',
              icon: AppIcons.refresh,
              value: _reloadDenoDeps,
              onChanged: (v) => toggle(() => _reloadDenoDeps = v),
            ),
            AutomationToggle(
              label: 'Schedule alerts',
              icon: AppIcons.notifications,
              value: _scheduleAlert,
              onChanged: (v) => toggle(() => _scheduleAlert = v),
            ),
          ],
          webhookEnabled: AutomationToggle(
            label: 'Webhook enabled',
            icon: AppIcons.network,
            value: _webhookEnabled,
            onChanged: (v) => toggle(() => _webhookEnabled = v),
          ),
          webhookSecret: _webhookSecret,
        ),
        const SizedBox(height: AppSpacing.md),
        DetailSubCard(
          title: 'Schedule',
          icon: AppIcons.clock,
          child: Column(
            children: [
              KomodoSelectMenuField<ScheduleFormat>(
                key: const ValueKey('action_schedule_format'),
                value: _scheduleFormat,
                items: const [
                  KomodoSelectMenuItem(
                    value: ScheduleFormat.english,
                    label: 'English',
                  ),
                  KomodoSelectMenuItem(
                    value: ScheduleFormat.cron,
                    label: 'Cron',
                  ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  toggle(() => _scheduleFormat = v);
                },
                decoration: const InputDecoration(
                  labelText: 'Schedule format',
                  prefixIcon: Icon(AppIcons.clock),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              LiteralTextFormField(
                controller: _scheduleTimezone,
                decoration: InputDecoration(
                  labelText: 'Timezone',
                  prefixIcon: const Icon(AppIcons.clock),
                  labelStyle: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              LiteralTextFormField(
                controller: _schedule,
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Schedule expression',
                  prefixIcon: const Icon(AppIcons.tag),
                  helperText: _scheduleFormat == ScheduleFormat.cron
                      ? 'Cron (e.g. 0 0 * * *)'
                      : 'English (e.g. every day at 01:00)',
                  labelStyle: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PinnedTabBarHeaderDelegate extends SliverPersistentHeaderDelegate {
  _PinnedTabBarHeaderDelegate({
    required this.tabBar,
    required this.backgroundColor,
  });

  final PreferredSizeWidget tabBar;
  final Color backgroundColor;

  @override
  double get minExtent => tabBar.preferredSize.height + 1;

  @override
  double get maxExtent => tabBar.preferredSize.height + 1;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
          ),
        ),
      ),
      child: Align(alignment: Alignment.centerLeft, child: tabBar),
    );
  }

  @override
  bool shouldRebuild(_PinnedTabBarHeaderDelegate oldDelegate) =>
      tabBar != oldDelegate.tabBar ||
      backgroundColor != oldDelegate.backgroundColor;
}

class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin<_KeepAlive> {
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }

  @override
  bool get wantKeepAlive => true;
}

/// App bar status line: state plus time since the last run.
MainAppBarStatus? actionAppBarStatus({required ActionListItem? listItem}) {
  final info = listItem?.info;
  final state = info?.state;
  if (info == null || state == null) return null;
  final lastRun = info.lastRunAt;
  return MainAppBarStatus(
    label: state.displayName,
    detail: state == ActionState.running || lastRun == null
        ? null
        : 'Ran ${formatTimeAgo(lastRun)}',
    tone: actionStateTone(state),
  );
}

class _ActionHeader extends StatelessWidget {
  const _ActionHeader({
    required this.action,
    required this.listItem,
    required this.onRun,
  });

  final KomodoAction action;
  final ActionListItem? listItem;
  final VoidCallback? onRun;

  @override
  Widget build(BuildContext context) {
    final schedule = action.config.schedule.trim();
    final nextRun = listItem?.info.nextScheduledRun;
    final failed = listItem?.info.state == ActionState.failed;

    return DetailResourceHeader(
      banner: failed
          ? DetailAttentionBanner(
              icon: AppIcons.error,
              message: 'Last run failed',
              tone: PillTone.alert,
              actionLabel: onRun == null ? null : 'Run',
              onAction: onRun,
            )
          : null,
      facts: [
        if (schedule.isNotEmpty)
          DetailFact(
            icon: AppIcons.clock,
            label: 'Schedule',
            value: schedule,
          ),
        if (nextRun != null)
          DetailFact(
            icon: AppIcons.waiting,
            label: 'Next run',
            value: formatTimeUntil(nextRun),
            fullValue: DateTime.fromMillisecondsSinceEpoch(
              nextRun,
            ).toLocal().toString(),
          ),
      ],
      tags: action.tags,
      description: action.description,
    );
  }
}

/// Timestamps from the API are unix milliseconds.

class _RunActionDialogResult {
  const _RunActionDialogResult({this.args});

  final Map<String, dynamic>? args;
}

class _RunActionDialog extends StatefulWidget {
  const _RunActionDialog({required this.actionName, required this.defaultArgs});

  final String actionName;
  final String defaultArgs;

  @override
  State<_RunActionDialog> createState() => _RunActionDialogState();
}

class _RunActionDialogState extends State<_RunActionDialog> {
  final _controller = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final defaultArgs = widget.defaultArgs;
    return AlertDialog(
      title: Text('Run ${widget.actionName}?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (defaultArgs.isNotEmpty) ...[
              Text(
                'Default arguments:',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const Gap(AppSpacing.xs),
              Text(
                _ActionDetailViewState._previewLines(defaultArgs, 6),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
              ),
              const Gap(AppSpacing.md),
            ],
            LiteralTextFormField(
              key: const ValueKey('action_run_args_input'),
              controller: _controller,
              maxLines: 5,
              minLines: 2,
              decoration: InputDecoration(
                labelText: 'Override arguments (optional)',
                hintText: 'KEY=value (one per line) or {"key": "value"}',
                errorText: _errorText,
                alignLabelWithHint: true,
              ),
              onChanged: (_) {
                if (_errorText != null) {
                  setState(() => _errorText = null);
                }
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('action_run_confirm'),
          onPressed: () {
            try {
              final parsed = parseActionRuntimeArgs(_controller.text);
              Navigator.of(context).pop(_RunActionDialogResult(args: parsed));
            } on FormatException catch (error) {
              setState(() => _errorText = error.message);
            }
          },
          child: const Text('Run'),
        ),
      ],
    );
  }
}
