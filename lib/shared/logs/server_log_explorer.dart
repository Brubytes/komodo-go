import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/network/network_status.dart';
import 'package:komodo_go/core/review/app_review_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/shared/logs/server_log_controller.dart';
import 'package:komodo_go/shared/logs/server_log_fullscreen_page.dart';
import 'package:komodo_go/shared/logs/widgets/server_log_toolbar.dart';
import 'package:komodo_go/shared/logs/widgets/server_log_viewer.dart';
import 'package:material_ui/material_ui.dart';

export 'package:komodo_go/shared/logs/server_log_controller.dart'
    show ServerLogLoader;

/// Inline log explorer: compact search/filter header, the log output and a
/// full-screen mode that shares the same state.
class ServerLogExplorer extends ConsumerStatefulWidget {
  const ServerLogExplorer({
    required this.loader,
    this.title = 'Server logs',
    this.autoRefresh = true,
    this.onAutoRefreshChanged,
    this.fillHeight = false,
    super.key,
  });

  final ServerLogLoader loader;
  final String title;
  final bool autoRefresh;

  /// Called when the user toggles live refresh, so parents can keep related
  /// polling (e.g. operation logs) in step.
  final ValueChanged<bool>? onAutoRefreshChanged;

  /// Fill the available height (e.g. a dedicated Logs tab) instead of a
  /// fixed-height card. Requires bounded height constraints.
  final bool fillHeight;

  @override
  ConsumerState<ServerLogExplorer> createState() => _ServerLogExplorerState();
}

class _ServerLogExplorerState extends ConsumerState<ServerLogExplorer> {
  final GlobalKey _toolbarKey = GlobalKey();
  late final _controller = ServerLogController(
    loader: widget.loader,
    autoRefresh: widget.autoRefresh,
    networkStatus: () => ref.read(networkStatusProvider),
  );

  @override
  void initState() {
    super.initState();
    unawaited(_controller.start());
  }

  @override
  void didUpdateWidget(covariant ServerLogExplorer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.loader = widget.loader;
    if (oldWidget.autoRefresh != widget.autoRefresh) {
      _controller.setAutoRefresh(value: widget.autoRefresh);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _refreshButton() => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => IconButton(
      key: const ValueKey('server_log_refresh'),
      tooltip: 'Refresh logs',
      onPressed: _controller.loading ? null : _controller.load,
      icon: const Icon(AppIcons.refresh, size: 20),
    ),
  );

  Future<void> _expand() async {
    final review = ref.read(appReviewServiceProvider);
    final token = review.acquireSuppression();
    try {
      await ServerLogFullscreenPage.open(
        context,
        controller: _controller,
        title: widget.title,
        onAutoRefreshChanged: widget.onAutoRefreshChanged,
      );
    } finally {
      review.releaseSuppression(token);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.fillHeight) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final toolbar = ServerLogToolbar(
              // Stable key: the toolbar moves between layouts below, and the
              // search field must keep focus while the keyboard animates.
              key: _toolbarKey,
              controller: _controller,
              onAutoRefreshChanged: widget.onAutoRefreshChanged,
              onSearchFocused: () =>
                  DetailTabScaffold.maybeOf(context)?.collapseHeader(),
              trailing: [_refreshButton()],
            );
            // Guard against tight transient heights (e.g. while the keyboard
            // rises and an enclosing detail header is still collapsing).
            if (constraints.maxHeight < 96) {
              return SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: toolbar,
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                toolbar,
                const Gap(AppSpacing.sm),
                Expanded(
                  child: ServerLogViewer(
                    controller: _controller,
                    onExpand: _expand,
                  ),
                ),
              ],
            );
          },
        ),
      );
    }
    final screenHeight = MediaQuery.sizeOf(context).height;
    // Decide from the local width: the explorer may sit in a narrow pane.
    return LayoutBuilder(
      builder: (context, constraints) {
        final logHeight = constraints.maxWidth >= 720
            ? 620.0
            : (screenHeight * 0.6).clamp(320.0, 640.0);
        return DetailSection(
          title: widget.title,
          icon: AppIcons.logs,
          trailing: ListenableBuilder(
            listenable: _controller,
            builder: (context, _) => IconButton(
              tooltip: 'Refresh logs',
              onPressed: _controller.loading ? null : _controller.load,
              icon: const Icon(AppIcons.refresh, size: 20),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ServerLogToolbar(
                controller: _controller,
                onAutoRefreshChanged: widget.onAutoRefreshChanged,
              ),
              const Gap(10),
              ServerLogViewer(
                controller: _controller,
                height: logHeight,
                onExpand: () => ServerLogFullscreenPage.open(
                  context,
                  controller: _controller,
                  title: widget.title,
                  onAutoRefreshChanged: widget.onAutoRefreshChanged,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
