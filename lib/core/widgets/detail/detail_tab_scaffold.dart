import 'dart:async';

import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/detail/detail_tab_bar.dart';
import 'package:material_ui/material_ui.dart';

/// Describes one tab of a [DetailTabScaffold]. Tabs are addressed by [id].
class DetailTabSpec {
  const DetailTabSpec({
    required this.id,
    required this.label,
    required this.body,
    this.icon,
    this.keepAlive = true,
    this.collapseHeaderOnSelect = false,
  });

  /// Stable identifier (e.g. `'logs'`) used to jump to the tab.
  final String id;
  final String label;
  final IconData? icon;
  final Widget body;

  /// Keep the tab body mounted while another tab is selected.
  final bool keepAlive;

  /// Give a dedicated reader the available height when its tab opens.
  final bool collapseHeaderOnSelect;
}

/// Pinned tab bar header used inside a `NestedScrollView`.
class PinnedTabBarHeaderDelegate extends SliverPersistentHeaderDelegate {
  PinnedTabBarHeaderDelegate({
    required this.tabBar,
    required this.backgroundColor,
  });

  final PreferredSizeWidget tabBar;
  final Color backgroundColor;

  @override
  double get minExtent => tabBar.preferredSize.height + 1;

  @override
  double get maxExtent => tabBar.preferredSize.height + 1;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      child: Align(alignment: Alignment.centerLeft, child: tabBar),
    );
  }

  @override
  bool shouldRebuild(PinnedTabBarHeaderDelegate oldDelegate) =>
      tabBar != oldDelegate.tabBar ||
      backgroundColor != oldDelegate.backgroundColor;
}

/// Reusable detail layout: header slivers, a pinned tab bar and tab bodies in
/// a `NestedScrollView`. Tab bodies should use `DetailTabScrollView`.
///
/// Use a `GlobalKey<DetailTabScaffoldState>` to call
/// [DetailTabScaffoldState.selectTab] with a tab id.
class DetailTabScaffold extends StatefulWidget {
  const DetailTabScaffold({
    required this.headerSlivers,
    required this.tabs,
    super.key,
    this.initialTabId,
    this.onTabChanged,
    this.onRefresh,
    this.backgroundColor,
    this.tone,
  }) : assert(tabs.length > 0, 'At least one tab is required');

  /// Slivers placed above the pinned tab bar (hero panel, action bar, ...).
  final List<Widget> headerSlivers;
  final List<DetailTabSpec> tabs;
  final String? initialTabId;
  final ValueChanged<String>? onTabChanged;

  /// Optional pull-to-refresh handler wired around the entire
  /// `NestedScrollView` so pulling down from either the header or any
  /// scrollable tab triggers a refresh.
  final Future<void> Function()? onRefresh;
  final Color? backgroundColor;

  /// State of the resource; colors the selected tab's underline.
  final PillTone? tone;

  /// Finds the enclosing [DetailTabScaffoldState], if any.
  static DetailTabScaffoldState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<DetailTabScaffoldState>();

  @override
  State<DetailTabScaffold> createState() => DetailTabScaffoldState();
}

class DetailTabScaffoldState extends State<DetailTabScaffold>
    with SingleTickerProviderStateMixin {
  final _nestedScrollKey = GlobalKey<NestedScrollViewState>();
  late TabController _controller;
  bool _reduced = false;
  late String _selectedTabId;

  /// Id of the currently selected tab.
  String get currentTabId => widget.tabs[_controller.index].id;

  int _indexOf(String? id) {
    if (id == null) return 0;
    final index = widget.tabs.indexWhere((t) => t.id == id);
    return index < 0 ? 0 : index;
  }

  @override
  void initState() {
    super.initState();
    _controller = _createController(_indexOf(widget.initialTabId));
    _selectedTabId = currentTabId;
  }

  TabController _createController(int index) {
    return TabController(
      length: widget.tabs.length,
      vsync: this,
      initialIndex: index,
      animationDuration: _reduced ? Duration.zero : AppMotion.slow,
    )..addListener(_handleChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = AppMotion.reducedOf(context);
    if (reduced == _reduced) return;
    _reduced = reduced;
    // animationDuration is final, so swap the controller (keeping the tab).
    final index = _controller.index;
    _controller
      ..removeListener(_handleChange)
      ..dispose();
    _controller = _createController(index);
  }

  void _handleChange() {
    if (_controller.indexIsChanging) return;
    if (_selectedTabId != currentTabId) {
      _selectedTabId = currentTabId;
      if (widget.tabs[_controller.index].collapseHeaderOnSelect) {
        collapseHeader();
      }
    }
    widget.onTabChanged?.call(currentTabId);
  }

  ScrollController? get headerController =>
      _nestedScrollKey.currentState?.outerController;

  /// Exposes the summary again from a fill-height tab with its own scrolling.
  void expandHeader() {
    final outer = _nestedScrollKey.currentState?.outerController;
    if (outer == null || !outer.hasClients) return;
    unawaited(AppMotion.animateOrJump(outer, 0, context));
  }

  /// Scrolls the header slivers away so the tab body gets the full height.
  void collapseHeader() {
    final outer = _nestedScrollKey.currentState?.outerController;
    if (outer == null || !outer.hasClients) return;
    final position = outer.position;
    final max = position.maxScrollExtent;
    if ((position.pixels - max).abs() < 0.5) return;
    unawaited(AppMotion.animateOrJump(outer, max, context));
  }

  /// Selects the tab with [id] (no-op for unknown ids).
  ///
  /// With [collapseHeader] the header slivers are scrolled away so the tab
  /// body gets the full height (useful for logs).
  void selectTab(
    String id, {
    bool animate = true,
    bool collapseHeader = false,
  }) {
    final index = widget.tabs.indexWhere((t) => t.id == id);
    if (index < 0) return;
    if (collapseHeader) {
      this.collapseHeader();
    }
    if (animate) {
      _controller.animateTo(
        index,
        duration: AppMotion.durationOf(context, AppMotion.slow),
        curve: AppMotion.emphasized,
      );
    } else {
      _controller.index = index;
    }
  }

  @override
  void didUpdateWidget(DetailTabScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldIds = oldWidget.tabs.map((t) => t.id).toList();
    final newIds = widget.tabs.map((t) => t.id).toList();
    if (oldIds.length != newIds.length || !_listEquals(oldIds, newIds)) {
      final keepId = oldIds.isEmpty ? null : oldIds[_controller.index];
      _controller
        ..removeListener(_handleChange)
        ..dispose();
      _controller = _createController(_indexOf(keepId));
      _selectedTabId = currentTabId;
    }
  }

  bool _listEquals(List<String> a, List<String> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_handleChange)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final background =
        widget.backgroundColor ?? Theme.of(context).colorScheme.surface;

    final nested = NestedScrollView(
      key: _nestedScrollKey,
      headerSliverBuilder: (context, innerBoxIsScrolled) {
        return [
          ...widget.headerSlivers,
          SliverOverlapAbsorber(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
            sliver: SliverPersistentHeader(
              pinned: true,
              delegate: PinnedTabBarHeaderDelegate(
                backgroundColor: background,
                tabBar: buildDetailTabBar(
                  context: context,
                  controller: _controller,
                  indicatorColor: widget.tone == null
                      ? null
                      : pillToneAccent(
                          Theme.of(context).colorScheme,
                          widget.tone!,
                        ),
                  nestedScrollKey: _nestedScrollKey,
                  tabs: [
                    for (final tab in widget.tabs)
                      Tab(
                        key: ValueKey('detail_tab_${tab.id}'),
                        icon: tab.icon == null ? null : Icon(tab.icon),
                        text: tab.label,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ];
      },
      body: TabBarView(
        controller: _controller,
        children: [
          for (final tab in widget.tabs)
            _TabBody(key: ValueKey('detail_tab_body_${tab.id}'), spec: tab),
        ],
      ),
    );

    final onRefresh = widget.onRefresh;
    if (onRefresh == null) return nested;
    return RefreshIndicator(
      onRefresh: onRefresh,
      notificationPredicate: (notification) =>
          notification.metrics.axis == Axis.vertical &&
          (notification.depth == 0 ||
              (notification.depth == 2 &&
                  notification.metrics.axisDirection == AxisDirection.down)),
      child: nested,
    );
  }
}

class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin<_KeepAlive> {
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }

  @override
  bool get wantKeepAlive => true;
}

class _TabBody extends StatelessWidget {
  const _TabBody({required this.spec, super.key});

  final DetailTabSpec spec;

  @override
  Widget build(BuildContext context) {
    return spec.keepAlive ? _KeepAlive(child: spec.body) : spec.body;
  }
}
