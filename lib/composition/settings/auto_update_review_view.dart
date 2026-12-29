import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/review/app_review_policy.dart';
import 'package:komodo_go/core/review/app_review_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/refresh_progress_bar.dart';
import 'package:komodo_go/core/widgets/async/stale_data_banner.dart';
import 'package:komodo_go/core/widgets/empty_state_view.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:komodo_go/features/deployments/data/repositories/deployment_repository.dart';
import 'package:komodo_go/features/deployments/presentation/providers/deployments_provider.dart';
import 'package:komodo_go/features/stacks/data/repositories/stack_repository.dart';
import 'package:komodo_go/features/stacks/presentation/providers/stacks_provider.dart';
import 'package:komodo_go/shared/resources/data/update_control_repository.dart';
import 'package:material_ui/material_ui.dart';

class AutoUpdateReviewView extends ConsumerStatefulWidget {
  const AutoUpdateReviewView({super.key});

  @override
  ConsumerState<AutoUpdateReviewView> createState() =>
      _AutoUpdateReviewViewState();
}

class _AutoUpdateReviewViewState extends ConsumerState<AutoUpdateReviewView> {
  List<_UpdateCandidate> _candidates = const [];
  final _selected = <String>{};
  var _loading = true;

  // True once candidates were loaded successfully; from then on a reload or a
  // failed reload keeps the list instead of replacing it.
  var _loaded = false;

  // A pull-to-refresh is running (its spinner replaces the progress bar).
  var _pulling = false;
  var _checking = false;
  var _deploying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCandidates());
  }

  @override
  Widget build(BuildContext context) {
    final busy = _checking || _deploying;
    return Scaffold(
      appBar: const MainAppBar(
        title: 'Auto-update review',
        icon: AppIcons.updateAvailable,
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          setState(() => _pulling = true);
          try {
            await _loadCandidates();
          } finally {
            if (mounted) setState(() => _pulling = false);
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            28,
          ),
          children: [
            AppCardSurface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Review before updating',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Gap(AppSpacing.xs),
                  const Text(
                    'Check every Stack and Deployment configured for image '
                    'polling. Auto-deploy is suppressed until you review the '
                    'candidates below.',
                  ),
                  const Gap(AppSpacing.md),
                  FilledButton.icon(
                    key: const ValueKey('global_check_now'),
                    onPressed: busy ? null : _runGlobalCheck,
                    icon: _checking
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(AppIcons.refresh),
                    label: Text(
                      _checking ? 'Checking images…' : 'Check all now',
                    ),
                  ),
                ],
              ),
            ),
            RefreshProgressBar(active: _loading && _loaded && !_pulling),
            StaleDataBanner(
              visible: _loaded && _error != null,
              message: _error,
              onRetry: _loadCandidates,
            ),
            const Gap(AppSpacing.lg),
            if (_error != null && !_loaded)
              AppCardSurface(
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              )
            else if (_loading && !_loaded)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.xxl),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_candidates.isEmpty)
              const EmptyStateView.inline(
                icon: AppIcons.ok,
                title: 'Everything is up to date',
                message: 'Run a global check to refresh image status.',
              )
            else ...[
              GroupHeader(
                title:
                    '${_candidates.length} candidate${_candidates.length == 1 ? '' : 's'}',
                trailing: TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          if (_selected.length == _candidates.length) {
                            _selected.clear();
                          } else {
                            _selected
                              ..clear()
                              ..addAll(_candidates.map((item) => item.key));
                          }
                        }),
                  child: Text(
                    _selected.length == _candidates.length
                        ? 'Clear all'
                        : 'Select all',
                  ),
                ),
              ),
              RowGroup(
                children: [
                  for (final candidate in _candidates)
                    CheckboxListTile(
                      key: ValueKey('update_candidate_${candidate.key}'),
                      value: _selected.contains(candidate.key),
                      onChanged: busy
                          ? null
                          : (selected) => setState(() {
                              if (selected ?? false) {
                                _selected.add(candidate.key);
                              } else {
                                _selected.remove(candidate.key);
                              }
                            }),
                      secondary: Icon(candidate.icon),
                      title: Text(candidate.name),
                      subtitle: Text(candidate.summary),
                    ),
                ],
              ),
              const Gap(AppSpacing.lg),
              FilledButton.icon(
                key: const ValueKey('deploy_selected_updates'),
                onPressed: busy || _selected.isEmpty ? null : _deploySelected,
                icon: _deploying
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(AppIcons.deployments),
                label: Text(
                  _deploying
                      ? 'Deploying…'
                      : 'Deploy selected (${_selected.length})',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _runGlobalCheck() async {
    final repository = ref.read(updateControlRepositoryProvider);
    if (repository == null) {
      setState(() => _error = 'No active Komodo connection.');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final result = await repository.checkGlobalCandidates();
    if (!mounted) return;
    final failure = result.fold<Failure?>((value) => value, (_) => null);
    if (failure != null) {
      ref.read(appReviewServiceProvider).recordSessionError();
      setState(() {
        _checking = false;
        _error = failure.displayMessage;
      });
      return;
    }
    await _loadCandidates();
    if (!mounted) return;
    setState(() => _checking = false);
  }

  Future<void> _loadCandidates() async {
    final deployments = ref.read(deploymentRepositoryProvider);
    final stacks = ref.read(stackRepositoryProvider);
    if (deployments == null || stacks == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'No active Komodo connection.';
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final deploymentResult = await deployments.listUpdateCandidates();
    final stackResult = await stacks.listUpdateCandidates();
    if (!mounted) return;
    Failure? failure;
    final candidates = <_UpdateCandidate>[];
    deploymentResult.fold(
      (value) => failure = value,
      (items) => candidates.addAll(
        items.map(
          (item) => _UpdateCandidate(
            id: item.id,
            name: item.name,
            kind: _CandidateKind.deployment,
            summary: item.imageLabel.isEmpty
                ? 'Deployment image update available'
                : item.imageLabel,
          ),
        ),
      ),
    );
    stackResult.fold(
      (value) => failure ??= value,
      (items) => candidates.addAll(
        items.map((item) {
          final services = [
            for (final service in item.info.services)
              if (service.updateAvailable) service.service,
          ];
          final count = services.length;
          // Same rule as Core's own auto update: swarm stacks can only be
          // deployed as a whole, others when they are set up that way.
          final wholeStack =
              item.info.swarmId.isNotEmpty || item.info.autoUpdateAllServices;
          return _UpdateCandidate(
            id: item.id,
            name: item.name,
            kind: _CandidateKind.stack,
            summary:
                '$count service image${count == 1 ? '' : 's'} available'
                '${wholeStack ? ' · Redeploys the whole stack' : ''}',
            services: wholeStack ? const [] : services,
          );
        }),
      ),
    );
    if (failure != null && _loaded) {
      // Failed reload: keep the loaded list and selection, tell the user.
      setState(() {
        _loading = false;
        _error = failure!.displayMessage;
      });
      return;
    }
    // Preselect only candidates that are new, so a reload keeps the choices
    // the user already made.
    final knownKeys = {for (final candidate in _candidates) candidate.key};
    final keys = {for (final candidate in candidates) candidate.key};
    setState(() {
      _loading = false;
      _loaded = failure == null;
      _error = failure?.displayMessage;
      _candidates = candidates;
      _selected
        ..retainAll(keys)
        ..addAll(keys.difference(knownKeys));
    });
  }

  Future<void> _deploySelected() async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (context) => AlertDialog(
        title: const Text('Deploy selected updates?'),
        content: Text(
          'This will deploy ${_selected.length} selected resource'
          '${_selected.length == 1 ? '' : 's'}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Deploy'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final deployments = ref.read(deploymentRepositoryProvider);
    final stacks = ref.read(stackRepositoryProvider);
    if (deployments == null || stacks == null) return;
    // Still readable after this screen is gone.
    final container = ProviderScope.containerOf(context, listen: false);
    final connectionId = container.read(activeConnectionProvider)?.connectionId;
    setState(() => _deploying = true);
    var succeeded = 0;
    for (final candidate in _candidates) {
      if (!_selected.contains(candidate.key)) continue;
      // The candidates belong to the connection they were loaded from.
      if (container.read(activeConnectionProvider)?.connectionId !=
          connectionId) {
        return;
      }
      // DeployStackIfChanged only compares compose files, so it skips stacks
      // whose images changed. Deploy the outdated services like Core's own
      // auto update does.
      final result = candidate.kind == _CandidateKind.stack
          ? await stacks.deployStack(
              candidate.id,
              services: candidate.services,
            )
          : await deployments.deploy(candidate.id);
      if (result.isRight()) succeeded++;
    }
    if (!mounted) return;
    ref
      ..invalidate(stacksProvider)
      ..invalidate(deploymentsProvider);
    final selectedCount = _selected.length;
    setState(() => _deploying = false);
    AppSnackBar.show(
      context,
      '$succeeded of $selectedCount deployments started.',
      tone: succeeded == selectedCount
          ? AppSnackBarTone.success
          : AppSnackBarTone.warning,
    );
    await _loadCandidates();
    if (!mounted) return;
    final review = ref.read(appReviewServiceProvider);
    if (succeeded == selectedCount && succeeded > 0 && _error == null) {
      unawaited(
        review.recordPositiveAction(
          trigger: ReviewPromptTrigger.autoUpdateDeploy,
        ),
      );
    } else if (succeeded < selectedCount) {
      review.recordSessionError();
    }
  }
}

enum _CandidateKind { stack, deployment }

class _UpdateCandidate {
  const _UpdateCandidate({
    required this.id,
    required this.name,
    required this.kind,
    required this.summary,
    this.services = const [],
  });

  final String id;
  final String name;
  final _CandidateKind kind;
  final String summary;

  /// Stack services to deploy; empty deploys the whole stack.
  final List<String> services;

  String get key => '${kind.name}:$id';
  IconData get icon => switch (kind) {
    _CandidateKind.stack => AppIcons.stacks,
    _CandidateKind.deployment => AppIcons.deployments,
  };
}
