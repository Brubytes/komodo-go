import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'shell_state_provider.g.dart';

@riverpod
class MainShellIndex extends _$MainShellIndex {
  @override
  int build() => 0;

  int get index => state;

  set index(int value) => state = value;
}

/// Broadcasts when the user re-taps the already-active shell tab at its root
/// route so root views can smoothly scroll back to the top.
class ShellTabReselectNotifier extends ChangeNotifier {
  final List<int> _ticks = List<int>.filled(5, 0);

  int tickFor(int branchIndex) =>
      branchIndex >= 0 && branchIndex < _ticks.length ? _ticks[branchIndex] : 0;

  void notifyReselected(int branchIndex) {
    if (branchIndex < 0 || branchIndex >= _ticks.length) return;
    _ticks[branchIndex]++;
    notifyListeners();
  }
}

final shellTabReselectNotifier = ShellTabReselectNotifier();

/// Listens for active-tab reselection on [branchIndex] and scrolls
/// [controller] (or `PrimaryScrollController`) to the top, or calls [onReselect].
class ShellTabScrollToTop extends StatefulWidget {
  const ShellTabScrollToTop({
    required this.branchIndex,
    required this.child,
    this.controller,
    this.onReselect,
    super.key,
  });

  final int branchIndex;
  final ScrollController? controller;
  final VoidCallback? onReselect;
  final Widget child;

  @override
  State<ShellTabScrollToTop> createState() => _ShellTabScrollToTopState();
}

class _ShellTabScrollToTopState extends State<ShellTabScrollToTop> {
  late int _lastTick;

  @override
  void initState() {
    super.initState();
    _lastTick = shellTabReselectNotifier.tickFor(widget.branchIndex);
    shellTabReselectNotifier.addListener(_handleReselect);
  }

  @override
  void didUpdateWidget(covariant ShellTabScrollToTop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.branchIndex != widget.branchIndex) {
      _lastTick = shellTabReselectNotifier.tickFor(widget.branchIndex);
    }
  }

  @override
  void dispose() {
    shellTabReselectNotifier.removeListener(_handleReselect);
    super.dispose();
  }

  void _handleReselect() {
    final tick = shellTabReselectNotifier.tickFor(widget.branchIndex);
    if (tick == _lastTick) return;
    _lastTick = tick;
    if (!mounted) return;
    if (widget.onReselect != null) {
      widget.onReselect!();
      return;
    }
    final scrollController =
        widget.controller ?? PrimaryScrollController.maybeOf(context);
    if (scrollController == null || !scrollController.hasClients) return;
    final reduced = AppMotion.reducedOf(context);
    for (final position in scrollController.positions) {
      if (position.pixels <= 0.5) continue;
      if (reduced) {
        position.jumpTo(0);
      } else {
        unawaited(
          position.animateTo(
            0,
            duration: AppMotion.slow,
            curve: AppMotion.emphasized,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
