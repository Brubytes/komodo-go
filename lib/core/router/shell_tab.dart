import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Index of the shell tab whose navigator hosts [context].
///
/// `context.push` keeps a detail page in the tab it was opened from (Home,
/// Alerts, ...), so polling has to follow that tab instead of the tab the
/// resource usually lives in. [fallback] applies outside the shell.
int hostShellTab(BuildContext context, {required int fallback}) =>
    StatefulNavigationShell.maybeOf(context)?.currentIndex ?? fallback;
