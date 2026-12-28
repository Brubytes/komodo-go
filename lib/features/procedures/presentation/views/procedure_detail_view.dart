import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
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
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/procedures/presentation/providers/procedures_provider.dart';
import 'package:komodo_go/features/procedures/presentation/widgets/procedure_card.dart';
import 'package:komodo_go/features/procedures/presentation/widgets/procedure_stages_timeline.dart';
import 'package:komodo_go/shared/resources/models/resource_option.dart';
import 'package:komodo_go/shared/widgets/active_state_poller.dart';
import 'package:komodo_go/shared/widgets/automation_toggles_block.dart';
import 'package:material_ui/material_ui.dart';

/// View displaying detailed procedure information.
class ProcedureDetailView extends ConsumerStatefulWidget {
  const ProcedureDetailView({
    required this.procedureId,
    required this.procedureName,
    this.appBarActions = const <Widget>[],
    this.manageGroups = const <DetailActionGroup>[],
    this.resourceOptions = const <ResourceOption>[],
    super.key,
  });

  final String procedureId;
  final String procedureName;
  final List<Widget> appBarActions;
  final List<DetailActionGroup> manageGroups;
  final List<ResourceOption> resourceOptions;

  @override
  ConsumerState<ProcedureDetailView> createState() =>
      _ProcedureDetailViewState();
}

class _ProcedureDetailViewState extends ConsumerState<ProcedureDetailView>
    with
        SingleTickerProviderStateMixin,
        DetailDirtySnackBarMixin<ProcedureDetailView> {
  late final TabController _tabController;
  final _nestedScrollKey = GlobalKey<NestedScrollViewState>();
  final _configEditorKey = GlobalKey<ProcedureConfigEditorContentState>();
  final _stagesEditorKey = GlobalKey<ProcedureStagesEditorState>();
  var _configSaveInFlight = false;
  var _pulling = false;
  var _configDirty = false;
  var _stagesDirty = false;

  bool get _dirty => _configDirty || _stagesDirty;

  void _updateDirty({
    required KomodoProcedure procedure,
    bool? configDirty,
    bool? stagesDirty,
  }) {
    final nextConfig = configDirty ?? _configDirty;
    final nextStages = stagesDirty ?? _stagesDirty;
    final changed = nextConfig != _configDirty || nextStages != _stagesDirty;
    _configDirty = nextConfig;
    _stagesDirty = nextStages;
    syncDirtySnackBar(
      dirty: _dirty,
      onDiscard: () => _discardConfig(procedure),
      onSave: () => _saveConfig(procedure: procedure),
      saveEnabled: !_configSaveInFlight,
    );
    if (changed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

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
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final procedureId = widget.procedureId;
    final procedureAsync = ref.watch(procedureDetailProvider(procedureId));
    final proceduresListAsync = ref.watch(proceduresProvider);
    final actionsState = ref.watch(procedureActionsProvider);
    final capabilities = ref.watch(komodoApiCapabilitiesProvider);
    final scheme = Theme.of(context).colorScheme;

    ProcedureListItem? listItem;
    final list = proceduresListAsync.value;
    if (list != null) {
      for (final item in list) {
        if (item.id == procedureId) {
          listItem = item;
          break;
        }
      }
    }

    final procedure = procedureAsync.value;
    final running = listItem?.info.state == ProcedureState.running;
    final canCancel = running && capabilities.supportsActionCancellation;
    final onRun = procedure == null || actionsState.isLoading || running
        ? null
        : () => unawaited(_runProcedure(context, procedure));
    final status = procedureAppBarStatus(listItem: listItem);

    return ActiveStatePoller(
      active: running,
      onPoll: () => ref.read(proceduresProvider.notifier).pollRefresh(),
      onSettled: () => ref.invalidate(procedureDetailProvider(procedureId)),
      child: UnsavedChangesGuard(
        dirty: _dirty,
        onDiscarded: hideDirtySnackBar,
        child: Scaffold(
          appBar: MainAppBar(
            title: widget.procedureName,
            icon: AppIcons.procedures,
            status: status,
            actions: widget.appBarActions,
          ),
          bottomNavigationBar: procedure == null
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
                                _cancelProcedure(
                                  context,
                                  procedure,
                                ),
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
                        child: AsyncContent<KomodoProcedure?>(
                          value: procedureAsync,
                          errorTitle: 'Failed to load procedure',
                          onRetry: _reloadProcedure,
                          showProgress: !_pulling,
                          bannerPadding: const EdgeInsets.only(
                            bottom: AppSpacing.sm,
                          ),
                          skeletonBuilder: (_) => const DetailHeaderSkeleton(
                            facts: 2,
                          ),
                          builder: (context, procedure) {
                            if (procedure == null) {
                              return const EmptyStateView.inline(
                                icon: AppIcons.procedures,
                                title: 'Procedure not found',
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _ProcedureHeader(
                                  procedure: procedure,
                                  listItem: listItem,
                                  onRun: onRun,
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
                              Tab(icon: Icon(AppIcons.config), text: 'Config'),
                              Tab(
                                icon: Icon(AppIcons.procedures),
                                text: 'Stages',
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
                            'procedure_${widget.procedureId}_config',
                          ),
                          child: EditorHost<KomodoProcedure>(
                            value: procedureAsync,
                            isDirty: () => _dirty,
                            errorTitle: 'Failed to load procedure',
                            onRetry: _reloadProcedure,
                            showProgress: false,
                            showStaleBanner: false,
                            skeletonBuilder: (_) => const DetailTabSkeleton(),
                            emptyBuilder: (_) => const EmptyStateView.inline(
                              icon: AppIcons.procedures,
                              title: 'Procedure not found',
                            ),
                            builder: (context, procedure) {
                              return ProcedureConfigEditorContent(
                                key: _configEditorKey,
                                initialConfig: procedure.config,
                                onDirtyChanged: (dirty) => _updateDirty(
                                  configDirty: dirty,
                                  procedure: procedure,
                                ),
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
                            'procedure_${widget.procedureId}_stages',
                          ),
                          child: EditorHost<KomodoProcedure>(
                            value: procedureAsync,
                            isDirty: () => _stagesDirty,
                            errorTitle: 'Failed to load procedure',
                            onRetry: _reloadProcedure,
                            showProgress: false,
                            showStaleBanner: false,
                            skeletonBuilder: (_) => const DetailTabSkeleton(),
                            emptyBuilder: (_) => const EmptyStateView.inline(
                              icon: AppIcons.procedures,
                              title: 'Procedure not found',
                            ),
                            builder: (context, procedure) {
                              return ProcedureStagesEditor(
                                key: _stagesEditorKey,
                                initialStages: procedure.config.stages,
                                resourceOptions: widget.resourceOptions,
                                onDirtyChanged: (dirty) => _updateDirty(
                                  stagesDirty: dirty,
                                  procedure: procedure,
                                ),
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

  void _reloadProcedure() {
    ref.invalidate(procedureDetailProvider(widget.procedureId));
  }

  Future<void> _refresh() async {
    setState(() => _pulling = true);
    try {
      await refreshProviders(ref, [
        procedureDetailProvider(widget.procedureId).future,
        proceduresProvider.future,
      ]);
    } finally {
      if (mounted) setState(() => _pulling = false);
    }
  }

  Future<void> _runProcedure(
    BuildContext context,
    KomodoProcedure procedure,
  ) async {
    final stages = procedure.config.stages.length;
    final confirmed = await confirmDestructive(
      context,
      title: 'Run ${procedure.name}?',
      message:
          'Executes all $stages ${stages == 1 ? 'stage' : 'stages'} in order.',
      confirmLabel: 'Run',
      destructive: false,
    );
    if (!confirmed || !mounted) return;

    final actions = ref.read(procedureActionsProvider.notifier);
    final success = await actions.run(procedure.id);

    if (!mounted) return;

    if (success) {
      ref
        ..invalidate(procedureDetailProvider(widget.procedureId))
        ..invalidate(proceduresProvider);
    }

    if (context.mounted) {
      AppSnackBar.show(
        context,
        success ? 'Procedure started' : 'Action failed. Please try again.',
        tone: success ? AppSnackBarTone.success : AppSnackBarTone.error,
      );
    }
  }

  Future<void> _cancelProcedure(
    BuildContext context,
    KomodoProcedure procedure,
  ) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Cancel ${procedure.name}?',
      message: 'Stops the currently running execution of "${procedure.name}".',
      confirmLabel: 'Cancel run',
    );
    if (!confirmed || !mounted) return;

    final success = await ref
        .read(procedureActionsProvider.notifier)
        .cancel(procedure.id);
    if (!mounted) return;

    if (success) {
      ref
        ..invalidate(procedureDetailProvider(widget.procedureId))
        ..invalidate(proceduresProvider);
    }

    if (context.mounted) {
      final err = ref.read(procedureActionsProvider).asError?.error;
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

  void _discardConfig(KomodoProcedure procedure) {
    final latest =
        ref.read(procedureDetailProvider(widget.procedureId)).value ??
        procedure;
    _configEditorKey.currentState?.resetTo(latest.config);
    _stagesEditorKey.currentState?.resetTo(latest.config.stages);
    _configDirty = false;
    _stagesDirty = false;
    hideDirtySnackBar();
    setState(() {});
  }

  Future<void> _saveConfig({required KomodoProcedure procedure}) async {
    if (_configSaveInFlight) return;

    final configDraft = _configEditorKey.currentState;
    final stagesDraft = _stagesEditorKey.currentState;
    if (configDraft == null && stagesDraft == null) {
      AppSnackBar.show(
        context,
        'Editor not ready',
        tone: AppSnackBarTone.error,
      );
      return;
    }

    final partialConfig = <String, dynamic>{
      ...?configDraft?.buildPartialConfigParams(),
      if (stagesDraft?.isDirty ?? false)
        'stages': stagesDraft!.buildStagesPayload(),
    };
    if (partialConfig.isEmpty) {
      hideDirtySnackBar();
      return;
    }

    setState(() => _configSaveInFlight = true);
    final updated = await ref
        .read(procedureActionsProvider.notifier)
        .updateProcedureConfig(
          procedureId: procedure.id,
          partialConfig: partialConfig,
        );
    if (!mounted) return;
    setState(() => _configSaveInFlight = false);

    if (updated != null) {
      ref
        ..invalidate(procedureDetailProvider(widget.procedureId))
        ..invalidate(procedureDetailProvider(procedure.id))
        ..invalidate(proceduresProvider);

      _configEditorKey.currentState?.resetTo(updated.config);
      _stagesEditorKey.currentState?.resetTo(updated.config.stages);
      _configDirty = false;
      _stagesDirty = false;
      hideDirtySnackBar();
      AppSnackBar.show(
        context,
        'Procedure updated',
        tone: AppSnackBarTone.success,
      );
      return;
    }

    final err = ref.read(procedureActionsProvider).asError?.error;
    AppSnackBar.show(
      context,
      err != null ? 'Failed: $err' : 'Failed to update procedure',
      tone: AppSnackBarTone.error,
    );

    reShowDirtySnackBarIfStillDirty(
      isStillDirty: () {
        final configStillDirty =
            _configEditorKey.currentState
                ?.buildPartialConfigParams()
                .isNotEmpty ??
            false;
        final stagesStillDirty =
            _stagesEditorKey.currentState?.isDirty ?? false;
        return configStillDirty || stagesStillDirty;
      },
      onDiscard: () => _discardConfig(procedure),
      onSave: () => _saveConfig(procedure: procedure),
      saveEnabled: !_configSaveInFlight,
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

class ProcedureConfigEditorContent extends StatefulWidget {
  const ProcedureConfigEditorContent({
    required this.initialConfig,
    this.onDirtyChanged,
    super.key,
  });

  final ProcedureConfig initialConfig;
  final ValueChanged<bool>? onDirtyChanged;

  @override
  State<ProcedureConfigEditorContent> createState() =>
      ProcedureConfigEditorContentState();
}

class ProcedureConfigEditorContentState
    extends State<ProcedureConfigEditorContent> {
  late ProcedureConfig _initial;

  var _lastDirty = false;
  var _suppressDirtyNotify = false;

  late final TextEditingController _schedule;
  late final TextEditingController _scheduleTimezone;
  late final TextEditingController _webhookSecret;

  var _scheduleEnabled = false;
  var _webhookEnabled = false;
  var _scheduleAlert = false;
  var _failureAlert = false;
  ScheduleFormat _scheduleFormat = ScheduleFormat.english;

  @override
  void initState() {
    super.initState();
    _initial = widget.initialConfig;

    _schedule = TextEditingController(text: _initial.schedule);
    _scheduleTimezone = TextEditingController(text: _initial.scheduleTimezone);
    _webhookSecret = TextEditingController(text: _initial.webhookSecret);

    _scheduleEnabled = _initial.scheduleEnabled;
    _webhookEnabled = _initial.webhookEnabled;
    _scheduleAlert = _initial.scheduleAlert;
    _failureAlert = _initial.failureAlert;
    _scheduleFormat = _initial.scheduleFormat;

    for (final c in <TextEditingController>[
      _schedule,
      _scheduleTimezone,
      _webhookSecret,
    ]) {
      c.addListener(_notifyDirtyIfChanged);
    }
  }

  @override
  void didUpdateWidget(covariant ProcedureConfigEditorContent oldWidget) {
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
      _schedule,
      _scheduleTimezone,
      _webhookSecret,
    ]) {
      c.removeListener(_notifyDirtyIfChanged);
    }

    _schedule.dispose();
    _scheduleTimezone.dispose();
    _webhookSecret.dispose();
    super.dispose();
  }

  void resetTo(ProcedureConfig config) {
    _suppressDirtyNotify = true;
    setState(() {
      _initial = config;

      _schedule.text = config.schedule;
      _scheduleTimezone.text = config.scheduleTimezone;
      _webhookSecret.text = config.webhookSecret;

      _scheduleEnabled = config.scheduleEnabled;
      _webhookEnabled = config.webhookEnabled;
      _scheduleAlert = config.scheduleAlert;
      _failureAlert = config.failureAlert;
      _scheduleFormat = config.scheduleFormat;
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

    setIfChanged(
      'schedule_enabled',
      _scheduleEnabled,
      _initial.scheduleEnabled,
    );
    setIfChanged('webhook_enabled', _webhookEnabled, _initial.webhookEnabled);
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
      params['schedule_format'] = _scheduleFormat == ScheduleFormat.cron
          ? 'Cron'
          : 'English';
    }

    return params;
  }

  void _toggle(void Function() update) {
    setState(update);
    _notifyDirtyIfChanged();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AutomationTogglesBlock(
          primary: [
            AutomationToggle(
              label: 'Schedule enabled',
              icon: AppIcons.clock,
              value: _scheduleEnabled,
              onChanged: (v) => _toggle(() => _scheduleEnabled = v),
            ),
            AutomationToggle(
              label: 'Failure alerts',
              icon: AppIcons.warning,
              value: _failureAlert,
              onChanged: (v) => _toggle(() => _failureAlert = v),
            ),
          ],
          rare: [
            AutomationToggle(
              label: 'Schedule alerts',
              icon: AppIcons.notifications,
              value: _scheduleAlert,
              onChanged: (v) => _toggle(() => _scheduleAlert = v),
            ),
          ],
          webhookEnabled: AutomationToggle(
            label: 'Webhook enabled',
            icon: AppIcons.network,
            value: _webhookEnabled,
            onChanged: (v) => _toggle(() => _webhookEnabled = v),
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
                key: const ValueKey('procedure_schedule_format'),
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
                  setState(() => _scheduleFormat = v);
                  _notifyDirtyIfChanged();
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

/// App bar status line: state plus time since the last run.
MainAppBarStatus? procedureAppBarStatus({
  required ProcedureListItem? listItem,
}) {
  final info = listItem?.info;
  final state = info?.state;
  if (info == null || state == null) return null;
  final lastRun = info.lastRunAt;
  return MainAppBarStatus(
    label: state.displayName,
    detail: state == ProcedureState.running || lastRun == null
        ? null
        : 'Ran ${formatTimeAgo(lastRun)}',
    tone: procedureStateTone(state),
  );
}

class _ProcedureHeader extends StatelessWidget {
  const _ProcedureHeader({
    required this.procedure,
    required this.listItem,
    required this.onRun,
  });

  final KomodoProcedure procedure;
  final ProcedureListItem? listItem;
  final VoidCallback? onRun;

  @override
  Widget build(BuildContext context) {
    final schedule = procedure.config.schedule.trim();
    final nextRun = listItem?.info.nextScheduledRun;
    final failed = listItem?.info.state == ProcedureState.failed;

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
        DetailFact(
          icon: AppIcons.procedures,
          label: 'Stages',
          value: procedure.config.stages.length == 1
              ? '1 stage'
              : '${procedure.config.stages.length} stages',
        ),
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
      tags: procedure.tags,
      description: procedure.description,
    );
  }
}

/// Timestamps from the API are unix milliseconds.
