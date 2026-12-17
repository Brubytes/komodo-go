import 'dart:async';

import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:material_ui/material_ui.dart';

PreferredSizeWidget buildDetailTabBar({
  required BuildContext context,
  required TabController controller,
  required List<Widget> tabs,
  EdgeInsetsGeometry labelPadding = const EdgeInsets.symmetric(horizontal: 8),
  ScrollController? outerScrollController,
  GlobalKey<NestedScrollViewState>? nestedScrollKey,
  double outerScrollTopInset = 12,
  ValueChanged<int>? onTap,
  double bottomGap = 0,
}) {
  final scheme = Theme.of(context).colorScheme;
  final labelStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.1,
  );

  // TabBar calls `controller.animateTo` before `onTap`, and re-selecting the
  // current tab leaves `previousIndex` untouched, so capture the selected
  // index on pointer-down to detect a re-tap reliably.
  int? indexAtPointerDown;
  ValueChanged<int>? resolvedOnTap;
  if (onTap != null ||
      outerScrollController != null ||
      nestedScrollKey != null) {
    resolvedOnTap = (index) {
      final reselected = indexAtPointerDown == index;
      indexAtPointerDown = null;
      onTap?.call(index);
      if (!reselected) return;

      final scrollController =
          outerScrollController ??
          nestedScrollKey?.currentState?.outerController;
      if (scrollController == null || !scrollController.hasClients) return;
      if (scrollController.offset <= 0.5) return;
      unawaited(AppMotion.animateOrJump(scrollController, 0, context));
    };
  }

  const iconSize = 20.0;
  const tabHeight = 56.0;

  // Icon stacked above the label; labels scale down instead of clipping so
  // every tab keeps an equal-width slot.
  final compactTabs = [
    for (final tab in tabs)
      if (tab is Tab &&
          tab.child == null &&
          (tab.icon != null || tab.text != null))
        Tab(
          key: tab.key,
          height: tabHeight,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (tab.icon != null)
                IconTheme.merge(
                  data: const IconThemeData(size: iconSize),
                  child: tab.icon!,
                ),
              if (tab.icon != null && tab.text != null)
                const SizedBox(height: 4),
              if (tab.text != null)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(tab.text!, maxLines: 1, softWrap: false),
                ),
            ],
          ),
        )
      else
        tab,
  ];

  final tabBar = PreferredSize(
    preferredSize: const Size.fromHeight(tabHeight + 2),
    child: Listener(
      onPointerDown: (_) => indexAtPointerDown = controller.index,
      child: TabBar(
        controller: controller,
        tabs: compactTabs,
        onTap: resolvedOnTap,
        labelStyle: labelStyle,
        unselectedLabelStyle: labelStyle,
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(width: 3, color: scheme.primary),
          insets: const EdgeInsets.symmetric(horizontal: 14),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: scheme.outlineVariant,
        labelPadding: labelPadding,
      ),
    ),
  );

  if (bottomGap <= 0) return tabBar;

  return PreferredSize(
    preferredSize: Size.fromHeight(tabBar.preferredSize.height + bottomGap),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        tabBar,
        SizedBox(height: bottomGap),
      ],
    ),
  );
}
