import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/router/polling_route_aware_state.dart';

/// Polls while a resource is busy (building, running, syncing).
///
/// Activity pulses stop a few seconds after an action, so longer runs would
/// otherwise look busy until a manual refresh. Runs only while [active] and
/// while the screen is visible. [onSettled] fires once the run has ended.
class ActiveStatePoller extends ConsumerStatefulWidget {
  const ActiveStatePoller({
    required this.active,
    required this.onPoll,
    required this.onSettled,
    required this.child,
    super.key,
  });

  static const interval = Duration(seconds: 3);

  final bool active;
  final Future<void> Function() onPoll;
  final VoidCallback onSettled;
  final Widget child;

  @override
  ConsumerState<ActiveStatePoller> createState() => _ActiveStatePollerState();
}

class _ActiveStatePollerState
    extends PollingRouteAwareState<ActiveStatePoller> {
  Timer? _timer;
  var _polling = false;

  @override
  void didUpdateWidget(covariant ActiveStatePoller oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onSettled();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _tick() async {
    if (_polling || !shouldRunPollTick()) return;
    _polling = true;
    try {
      await widget.onPoll();
    } finally {
      _polling = false;
    }
  }

  void _syncTimer({required bool tabVisible}) {
    if (!shouldPoll(isActiveTab: tabVisible, enabled: widget.active)) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(
      ActiveStatePoller.interval,
      (_) => unawaited(_tick()),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Tickers are off in shell tabs that are not on screen.
    _syncTimer(tabVisible: TickerMode.valuesOf(context).enabled);
    return widget.child;
  }
}
