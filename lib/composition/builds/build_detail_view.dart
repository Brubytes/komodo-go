import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/builds/build_detail_sections.dart';
import 'package:komodo_go/composition/builds/build_dockerfile_editor_sheet.dart';
import 'package:komodo_go/composition/builds/build_observability_section.dart';
import 'package:komodo_go/composition/builds/build_updates_provider.dart';
import 'package:komodo_go/composition/resources/resource_manage_actions.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/router/resource_routes.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/utils/relative_time.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/detail_skeletons.dart';
import 'package:komodo_go/core/widgets/async/editor_host.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/builders/presentation/providers/builders_provider.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/builds/presentation/providers/builds_provider.dart';
import 'package:komodo_go/features/builds/presentation/widgets/build_card.dart';
import 'package:komodo_go/features/providers/presentation/providers/docker_registry_provider.dart';
import 'package:komodo_go/features/repos/presentation/providers/repos_provider.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_metadata.dart';
import 'package:komodo_go/shared/widgets/active_state_poller.dart';
import 'package:material_ui/material_ui.dart';

/// View displaying detailed build information.
class BuildDetailView extends ConsumerStatefulWidget {
  const BuildDetailView({
    required this.buildId,
    required this.buildName,
    super.key,
  });

  final String buildId;
  final String buildName;

  @override
  ConsumerState<BuildDetailView> createState() => _BuildDetailViewState();
}

class _BuildDetailViewState extends ConsumerState<BuildDetailView>
    with DetailDirtySnackBarMixin<BuildDetailView> {
  final _tabsKey = GlobalKey<DetailTabScaffoldState>();
  final _configEditorKey = GlobalKey<BuildConfigEditorContentState>();
  var _configSaveInFlight = false;
  var _dirty = false;

  /// A pull-to-refresh is running; its spinner replaces the thin progress bars.
  var _pulling = false;

  void _setDirty(bool dirty) {
    if (_dirty == dirty) return;
    _dirty = dirty;
    // Lets the config EditorHost adopt data it held back while dirty.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  void _retry() => ref.invalidate(buildDetailProvider(widget.buildId));

  Future<void> _pullAll() async {
    setState(() => _pulling = true);
    try {
      await refreshProviders(ref, [
        buildDetailProvider(widget.buildId).future,
        buildsProvider.future,
        buildUpdatesProvider(widget.buildId).future,
      ]);
    } finally {
      if (mounted) setState(() => _pulling = false);
    }
  }

  void _onDirtyChanged(bool dirty, KomodoBuild build) {
    _setDirty(dirty);
    syncDirtySnackBar(
      dirty: dirty,
      onDiscard: () => _discardConfig(build),
      onSave: () => _saveConfig(build: build),
      saving: _configSaveInFlight,
    );
  }

  Future<void> _confirmAndCancel(String buildId) async {
    final ok = await confirmDestructive(
      context,
      title: 'Cancel build?',
      message: 'The running build will be cancelled.',
      confirmLabel: 'Cancel build',
    );
    if (!ok || !mounted) return;
    await _handleAction(buildId, BuildAction.cancel);
  }

  @override
  Widget build(BuildContext context) {
    final buildId = widget.buildId;
    final buildAsync = ref.watch(buildDetailProvider(buildId));
    final buildsListAsync = ref.watch(buildsProvider);
    final actionsState = ref.watch(buildActionsProvider);
    final buildersAsync = ref.watch(buildersProvider);
    final reposAsync = ref.watch(reposProvider);
    final registriesAsync = ref.watch(dockerRegistryAccountsProvider);
    final build = buildAsync.value;
    final builderId = build?.config.builderId ?? '';
    final builderNameAsync = builderId.isEmpty
        ? const AsyncValue<String?>.data(null)
        : ref.watch(builderNameProvider(builderId));
    // Falls back to the id while the name is unknown, never to a loading text.
    final builderName = builderNameAsync.value?.trim() ?? '';
    final builderLabel = builderName.isNotEmpty
        ? builderName
        : (builderId.isNotEmpty ? builderId : null);
    BuildListItem? listItem;
    final list = buildsListAsync.value;
    if (list != null) {
      for (final item in list) {
        if (item.id == buildId) {
          listItem = item;
          break;
        }
      }
    }
    final isBuilding = listItem?.info.state == BuildState.building;
    final failed = listItem?.info.state == BuildState.failed;
    final status = buildAppBarStatus(listItem: listItem, build: build);

    return ActiveStatePoller(
      active: isBuilding,
      onPoll: () => ref.read(buildsProvider.notifier).pollRefresh(),
      onSettled: () => ref
        ..invalidate(buildDetailProvider(buildId))
        ..invalidate(buildUpdatesProvider(buildId)),
      child: UnsavedChangesGuard(
        dirty: _dirty,
        onDiscarded: hideDirtySnackBar,
        child: Scaffold(
          appBar: MainAppBar(
            title: widget.buildName,
            icon: AppIcons.builds,
            status: status,
          ),
          bottomNavigationBar: build == null
              ? null
              : DetailActionBar(
                  primary: isBuilding
                      ? DetailActionButton(
                          label: 'Cancel build',
                          icon: AppIcons.stop,
                          onPressed: () => _confirmAndCancel(buildId),
                        )
                      : DetailActionButton(
                          label: 'Run build',
                          icon: AppIcons.play,
                          onPressed: () =>
                              _handleAction(buildId, BuildAction.run),
                        ),
                  moreGroups: [
                    buildResourceManageGroup(
                      context: context,
                      ref: ref,
                      metadata: ResourceMetadata(
                        kind: ResourceKind.builds,
                        id: build.id,
                        name: build.name,
                        description: build.description,
                        template: build.template,
                        tags: build.tags,
                      ),
                      onMutated: () {
                        ref
                          ..invalidate(buildsProvider)
                          ..invalidate(buildDetailProvider(buildId));
                      },
                    ),
                  ],
                ),
          body: Stack(
            children: [
              DetailTabScaffold(
                key: _tabsKey,
                initialTabId: 'updates',
                tone: status?.tone,
                onRefresh: _pullAll,
                headerSlivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.md,
                        AppSpacing.lg,
                        AppSpacing.sm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AsyncContent<KomodoBuild?>(
                            value: buildAsync,
                            errorTitle: 'Failed to load build',
                            onRetry: _retry,
                            showProgress: !_pulling,
                            bannerPadding: const EdgeInsets.only(
                              bottom: AppSpacing.sm,
                            ),
                            skeletonBuilder: (_) => const DetailHeaderSkeleton(
                              facts: 2,
                              showActions: false,
                            ),
                            builder: (context, build) {
                              if (build == null) {
                                return const BuildMessageSurface(
                                  message: 'Build not found',
                                );
                              }

                              final linkedRepo = build.config.linkedRepo.trim();
                              return BuildHeader(
                                buildResource: build,
                                listItem: listItem,
                                builderLabel: builderLabel,
                                onBuilderTap: builderId.isEmpty
                                    ? null
                                    : () => context.push(
                                        AppRoutes.komodoBuilders,
                                      ),
                                onRepoTap: linkedRepo.isEmpty
                                    ? null
                                    : () => context.push(
                                        resourceDetailRoute(
                                          AppRoutes.repos,
                                          linkedRepo,
                                        ),
                                      ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                tabs: [
                  DetailTabSpec(
                    id: 'updates',
                    label: 'Updates',
                    icon: AppIcons.notifications,
                    body: DetailTabScrollView.box(
                      scrollKey: PageStorageKey(
                        'build_${widget.buildId}_updates',
                      ),
                      child: BuildExecutionLogsSection(
                        buildId: widget.buildId,
                        failed: failed,
                      ),
                    ),
                  ),
                  DetailTabSpec(
                    id: 'info',
                    label: 'Info',
                    icon: AppIcons.info,
                    body: DetailTabScrollView.box(
                      scrollKey: PageStorageKey('build_${widget.buildId}_info'),
                      maxContentWidth: 1100,
                      child: AsyncContent<KomodoBuild?>(
                        value: buildAsync,
                        errorTitle: 'Failed to load build',
                        onRetry: _retry,
                        showProgress: false,
                        showStaleBanner: false,
                        skeletonBuilder: (_) =>
                            const DetailTabSkeleton(count: 2),
                        builder: (context, build) {
                          if (build == null) {
                            return const BuildMessageSurface(
                              message: 'Build not found',
                            );
                          }

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              RowGroup(
                                children: [
                                  DetailValueRow(
                                    label: 'Version',
                                    value: build.config.version.label,
                                  ),
                                  if (build.info.lastBuiltAt > 0)
                                    DetailValueRow(
                                      label: 'Last built',
                                      value: formatTimeAgo(
                                        build.info.lastBuiltAt,
                                      ),
                                    ),
                                ],
                              ),
                              const Gap(AppSpacing.md),
                              BuildObservabilityCard(buildId: build.id),
                              if (build.info.latestHash != null ||
                                  build.info.builtHash != null) ...[
                                const Gap(AppSpacing.md),
                                BuildHashesContent(buildResource: build),
                              ],
                              const Gap(AppSpacing.lg),
                              BuildLogsContent(
                                buildResource: build,
                                onEditDockerfile: () => _editDockerfile(build),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                  DetailTabSpec(
                    id: 'config',
                    label: 'Config',
                    icon: AppIcons.config,
                    body: DetailTabScrollView.box(
                      scrollKey: PageStorageKey(
                        'build_${widget.buildId}_config',
                      ),
                      // The header already shows this provider's progress and
                      // stale-error banner.
                      child: EditorHost<KomodoBuild>(
                        value: buildAsync,
                        isDirty: () => _dirty,
                        errorTitle: 'Failed to load build',
                        onRetry: _retry,
                        showProgress: false,
                        showStaleBanner: false,
                        skeletonBuilder: (_) => const DetailTabSkeleton(),
                        emptyBuilder: (_) => const BuildMessageSurface(
                          message: 'Build not found',
                        ),
                        builder: (context, build) {
                          final builders = buildersAsync.value ?? const [];
                          final repos = reposAsync.value ?? const [];
                          final registries = registriesAsync.value ?? const [];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              BuildConfigEditorContent(
                                key: _configEditorKey,
                                initialConfig: build.config,
                                builders: builders,
                                repos: repos,
                                registryAccounts: registries,
                                onDirtyChanged: (dirty) =>
                                    _onDirtyChanged(dirty, build),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
              ActionBusyOverlay(busy: actionsState.isLoading),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editDockerfile(KomodoBuild build) async {
    final isRemote =
        build.config.filesOnHost ||
        build.config.repo.trim().isNotEmpty ||
        build.config.linkedRepo.trim().isNotEmpty;
    final initial = isRemote
        ? build.info.remoteContents
        : build.config.dockerfile;
    if (initial == null) {
      // Saving an empty editor would overwrite the real file.
      AppSnackBar.show(
        context,
        'The remote Dockerfile could not be loaded. '
        'Pull to refresh and try again.',
        tone: AppSnackBarTone.warning,
      );
      return;
    }
    final saved = await BuildDockerfileEditorSheet.show(
      context,
      initialContents: initial,
      isRemoteFile: isRemote,
      remotePath: build.info.remotePath,
      onSubmit: (contents) => _saveDockerfile(
        build,
        contents,
        isRemote: isRemote,
      ),
    );
    if (saved == null || !mounted) return;
    ref
      ..invalidate(buildDetailProvider(build.id))
      ..invalidate(buildUpdatesProvider(build.id));
    AppSnackBar.show(
      context,
      'Dockerfile saved',
      tone: AppSnackBarTone.success,
    );
  }

  /// Returns the error to show in the editor, or null when saved.
  Future<String?> _saveDockerfile(
    KomodoBuild build,
    String contents, {
    required bool isRemote,
  }) async {
    final actions = ref.read(buildActionsProvider.notifier);
    final ok = isRemote
        ? await actions.writeBuildFileContents(
            buildIdOrName: build.id,
            contents: contents,
          )
        : await actions.updateBuildConfig(
                buildId: build.id,
                partialConfig: <String, dynamic>{'dockerfile': contents},
              ) !=
              null;
    if (ok || !mounted) return null;
    return ref.read(buildActionsProvider).asError?.error.toString() ??
        'Failed to save Dockerfile';
  }

  Future<void> _handleAction(String buildId, BuildAction action) async {
    final actions = ref.read(buildActionsProvider.notifier);
    final success = await switch (action) {
      BuildAction.run => actions.run(buildId),
      BuildAction.cancel => actions.cancel(buildId),
    };

    if (!mounted) return;

    if (success) {
      ref
        ..invalidate(buildDetailProvider(buildId))
        ..invalidate(buildUpdatesProvider(buildId));
    }

    if (!mounted) return;

    AppSnackBar.show(
      context,
      success
          ? 'Action submitted. Check updates for the result.'
          : 'Action failed. Please try again.',
      tone: success ? AppSnackBarTone.success : AppSnackBarTone.error,
    );
  }

  void _discardConfig(KomodoBuild build) {
    final latest = ref.read(buildDetailProvider(widget.buildId)).value ?? build;
    _configEditorKey.currentState?.resetTo(latest.config);
    hideDirtySnackBar();
  }

  Future<void> _saveConfig({required KomodoBuild build}) async {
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

    final actions = ref.read(buildActionsProvider.notifier);
    _configSaveInFlight = true;
    syncDirtySnackBar(
      dirty: true,
      onDiscard: () => _discardConfig(build),
      onSave: () => _saveConfig(build: build),
      saving: true,
    );
    final updated = await actions.updateBuildConfig(
      buildId: build.id,
      partialConfig: partialConfig,
    );
    _configSaveInFlight = false;

    if (!mounted) return;

    if (updated != null) {
      ref
        ..invalidate(buildDetailProvider(build.id))
        ..invalidate(buildsProvider);

      _configEditorKey.currentState?.resetTo(updated.config);
      _setDirty(false);
      hideDirtySnackBar();
    }

    if (!mounted) return;

    if (updated == null) {
      final err = ref.read(buildActionsProvider).asError?.error;
      AppSnackBar.show(
        context,
        err != null ? 'Failed: $err' : 'Failed to update build',
        tone: AppSnackBarTone.error,
      );

      // AppSnackBar replaces the current snackbar; re-show the persistent
      // Save/Discard bar if we are still dirty.
      reShowDirtySnackBarIfStillDirty(
        isStillDirty: () {
          return _configEditorKey.currentState
                  ?.buildPartialConfigParams()
                  .isNotEmpty ??
              false;
        },
        onDiscard: () => _discardConfig(build),
        onSave: () => _saveConfig(build: build),
      );

      return;
    }

    AppSnackBar.show(context, 'Build updated', tone: AppSnackBarTone.success);
  }
}
