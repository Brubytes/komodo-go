import 'dart:async';
import 'dart:math' as math;

import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:material_ui/material_ui.dart';

PreferredSizeWidget buildDetailTabBar({
  required BuildContext context,
  required TabController controller,
  required List<Widget> tabs,
  EdgeInsetsGeometry labelPadding = const EdgeInsets.symmetric(horizontal: 12),
  ScrollController? outerScrollController,
  GlobalKey<NestedScrollViewState>? nestedScrollKey,
  double outerScrollTopInset = 12,
  ValueChanged<int>? onTap,
  double bottomGap = 0,
  Color? indicatorColor,
}) {
  final scheme = Theme.of(context).colorScheme;
  final labelStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
    fontSize: 15,
    fontWeight: FontWeight.w600,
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

  const iconSize = 18.0;
  // Grows with the text size, so labels are never clipped.
  final tabHeight = math.max<double>(
    44,
    MediaQuery.textScalerOf(context).scale(15) * 1.5,
  );
  // TabBar adds its indicator weight (2) to the height of the tabs.
  final barHeight = tabHeight + 2;

  // Icon next to the label as in the web UI. The bar scrolls when the tabs
  // don't fit, so labels are never cut off.
  final compactTabs = [
    for (final tab in tabs)
      if (tab is Tab &&
          tab.child == null &&
          (tab.icon != null || tab.text != null))
        Tab(
          key: tab.key,
          height: tabHeight,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (tab.icon != null)
                IconTheme.merge(
                  data: const IconThemeData(size: iconSize),
                  child: tab.icon!,
                ),
              if (tab.icon != null && tab.text != null)
                const SizedBox(width: 7),
              if (tab.text != null) Text(tab.text!, maxLines: 1),
            ],
          ),
        )
      else
        tab,
  ];

  final tabBar = PreferredSize(
    preferredSize: Size.fromHeight(barHeight),
    child: Listener(
      onPointerDown: (_) => indexAtPointerDown = controller.index,
      child: TabBar(
        controller: controller,
        tabs: compactTabs,
        onTap: resolvedOnTap,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        labelStyle: labelStyle,
        unselectedLabelStyle: labelStyle?.copyWith(
          fontWeight: FontWeight.w500,
        ),
        labelColor: scheme.onSurface,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(
            width: 3,
            color: indicatorColor ?? scheme.primary,
          ),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerHeight: 0,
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
