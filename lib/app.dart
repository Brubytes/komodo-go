import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/session/session_coordinator.dart';
import 'package:komodo_go/composition/widgets/home_widgets_coordinator.dart';
import 'package:komodo_go/core/demo/demo_config.dart';
import 'package:komodo_go/core/platform/vertical_bar_info.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/providers/theme_provider.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/core/theme/app_theme.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/connection_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// The root application widget.
class KomodoApp extends ConsumerWidget {
  const KomodoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref
      ..watch(sessionCoordinatorProvider)
      ..watch(homeWidgetsCoordinatorProvider);
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return ConnectionScope(
      name: ref.watch(
        activeConnectionProvider.select(
          (value) =>
              value?.connectionId == demoConnectionId ? 'Demo' : value?.name,
        ),
      ),
      child: MaterialApp.router(
        title: 'Komodo',
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        routerConfig: router,
        debugShowCheckedModeBanner: false,
        builder: (context, child) => SkeletonizerConfig(
          data: _skeletonConfig(context),
          // Respect horizontal system insets once for the whole app (e.g. the
          // 84pt status/camera strip on the foldable iPhone's inner display).
          child: VerticalBarHost(
            child: Builder(
              builder: (context) {
                // On the side where the system reserves a vertical bar strip
                // the shell owns the inset (it puts the navigation there).
                final strip = verticalBarSides(context);
                return ColoredBox(
                  color: Theme.of(context).colorScheme.surface,
                  child: SafeArea(
                    top: false,
                    bottom: false,
                    left: !strip.left,
                    right: !strip.right,
                    child: child ?? const SizedBox.shrink(),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// App-wide skeleton look: subtle shimmer, a static tint under reduced
  /// motion, and a cross-fade when a Skeletonizer toggles off.
  static SkeletonizerConfigData _skeletonConfig(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = scheme.onSurface.withValues(alpha: 0.08);
    final highlight = scheme.onSurface.withValues(alpha: 0.14);
    final effect = AppMotion.reducedOf(context)
        ? SolidColorEffect(color: base)
        : ShimmerEffect(
            baseColor: base,
            highlightColor: highlight,
            duration: AppMotion.shimmer,
          );
    return SkeletonizerConfigData(
      effectResolver: (_) => effect,
      enableSwitchAnimation: true,
      switchAnimationConfig: const SwitchAnimationConfig(
        duration: AppMotion.base,
        switchInCurve: AppMotion.standard,
        switchOutCurve: AppMotion.standard,
      ),
    );
  }
}
