import 'dart:async';

import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/providers/connections_provider.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:material_ui/material_ui.dart';

/// Splash while a connection is restored or switched.
///
/// Most connects are instant, so the explanation and the way out only appear
/// when it takes longer.
class AuthLoadingView extends ConsumerStatefulWidget {
  const AuthLoadingView({super.key});

  static const loadingKey = Key('auth_loading_view');
  static const detailsDelay = Duration(seconds: 1);

  @override
  ConsumerState<AuthLoadingView> createState() => _AuthLoadingViewState();
}

class _AuthLoadingViewState extends ConsumerState<AuthLoadingView> {
  Timer? _detailsTimer;
  var _showDetails = false;

  @override
  void initState() {
    super.initState();
    _detailsTimer = Timer(
      AuthLoadingView.detailsDelay,
      () => setState(() => _showDetails = true),
    );
  }

  @override
  void dispose() {
    _detailsTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = _showDetails
        ? ref.watch(
            connectionsProvider.select((c) => c.value?.activeConnection?.name),
          )
        : null;

    return Scaffold(
      body: SafeArea(
        child: Center(
          key: AuthLoadingView.loadingKey,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  height: 28,
                  width: 28,
                  child: AppInlineSkeleton(size: 28),
                ),
                if (name != null) ...[
                  const Gap(AppSpacing.lg),
                  Text(
                    'Connecting to $name…',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Gap(AppSpacing.sm),
                  TextButton(
                    onPressed: () =>
                        unawaited(ref.read(authProvider.notifier).logout()),
                    child: const Text('Switch connection'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
