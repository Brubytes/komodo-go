import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/menus/komodo_popup_menu.dart';
import 'package:material_ui/material_ui.dart';

/// A single entry in an action menu.
class DetailActionItem {
  const DetailActionItem({
    required this.label,
    required this.icon,
    required this.onSelected,
    this.key,
    this.destructive = false,
    this.enabled = true,
  });

  /// Key of the menu entry, for tests.
  final Key? key;
  final String label;
  final IconData icon;
  final VoidCallback? onSelected;
  final bool destructive;
  final bool enabled;
}

/// A labelled group of [DetailActionItem]s.
class DetailActionGroup {
  const DetailActionGroup({
    required this.items,
    this.label,
    this.sheetLabel,
  });

  final String? label;
  final List<DetailActionItem> items;

  /// When set (e.g. "Manage…") and the menu has other groups, the whole group
  /// collapses into a single menu entry that opens [items] in a bottom sheet.
  /// This keeps long menus short enough to reach Danger actions on phones.
  final String? sheetLabel;
}

/// A prominent button used in [DetailActionBar].
class DetailActionButton {
  const DetailActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool loading;
}

/// Builds popup menu entries from grouped actions.
///
/// Destructive items from every group are moved to a trailing group that is
/// separated by a divider and rendered in the error color.
List<PopupMenuEntry<DetailActionItem>> buildDetailActionMenuEntries(
  BuildContext context,
  List<DetailActionGroup> groups,
) {
  final textTheme = Theme.of(context).textTheme;
  final scheme = Theme.of(context).colorScheme;
  final entries = <PopupMenuEntry<DetailActionItem>>[];
  final destructive = <DetailActionItem>[];

  PopupMenuEntry<DetailActionItem> row(DetailActionItem item) {
    return PopupMenuItem<DetailActionItem>(
      key: item.key,
      value: item,
      enabled: item.enabled && item.onSelected != null,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: KomodoPopupMenuItemRow(
        icon: item.icon,
        label: item.label,
        isDestructive: item.destructive,
      ),
    );
  }

  final sheetGroups = <DetailActionGroup>[];
  final hasOtherGroups = groups.any(
    (g) => g.sheetLabel == null && g.items.isNotEmpty,
  );

  for (final group in groups) {
    if (group.sheetLabel != null && hasOtherGroups) {
      if (group.items.isNotEmpty) sheetGroups.add(group);
      continue;
    }
    final normal = group.items.where((i) => !i.destructive).toList();
    destructive.addAll(group.items.where((i) => i.destructive));
    if (normal.isEmpty) continue;
    if (entries.isNotEmpty) entries.add(komodoPopupMenuDivider());
    final label = group.label;
    if (label != null && label.isNotEmpty) {
      entries.add(
        PopupMenuItem<DetailActionItem>(
          enabled: false,
          height: 28,
          child: Text(
            label.toUpperCase(),
            style: textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        ),
      );
    }
    entries.addAll(normal.map(row));
  }

  if (sheetGroups.isNotEmpty) {
    if (entries.isNotEmpty) entries.add(komodoPopupMenuDivider());
    for (final group in sheetGroups) {
      entries.add(
        row(
          DetailActionItem(
            label: group.sheetLabel!,
            icon: AppIcons.settings,
            onSelected: () => showDetailActionSheet(context, group),
          ),
        ),
      );
    }
  }

  if (destructive.isNotEmpty) {
    if (entries.isNotEmpty) entries.add(komodoPopupMenuDivider());
    entries.addAll(destructive.map(row));
  }
  return entries;
}

/// Shows [group]'s items in a compact bottom sheet (used for "Manage…").
Future<void> showDetailActionSheet(
  BuildContext context,
  DetailActionGroup group,
) {
  final title = group.label ?? group.sheetLabel ?? 'Actions';
  return showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    useSafeArea: true,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Text(
              title,
              style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -0.2,
              ),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                for (final item in group.items)
                  ListTile(
                    enabled: item.enabled && item.onSelected != null,
                    leading: Icon(
                      item.icon,
                      color: item.destructive ? scheme.error : null,
                    ),
                    title: Text(
                      item.label,
                      style: item.destructive
                          ? TextStyle(color: scheme.error)
                          : null,
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      item.onSelected?.call();
                    },
                  ),
              ],
            ),
          ),
          SizedBox(
            height: AppSpacing.sm + MediaQuery.paddingOf(sheetContext).bottom,
          ),
        ],
      );
    },
  );
}

/// Opens the grouped action menu at [position] (global coordinates) and runs
/// the selected item's callback.
Future<void> showDetailActionMenu(
  BuildContext context, {
  required List<DetailActionGroup> groups,
  required Offset position,
}) async {
  final entries = buildDetailActionMenuEntries(context, groups);
  if (entries.isEmpty) return;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final selected = await showMenu<DetailActionItem>(
    context: context,
    position: RelativeRect.fromRect(
      Rect.fromLTWH(position.dx, position.dy, 0, 0),
      Offset.zero & overlay.size,
    ),
    items: entries,
  );
  selected?.onSelected?.call();
}

/// A "More" / overflow button that opens a grouped action menu.
class DetailActionMenuButton extends StatelessWidget {
  const DetailActionMenuButton({
    required this.groups,
    super.key,
    this.groupsBuilder,
    this.child,
    this.tooltip = 'More',
    this.icon = AppIcons.moreVertical,
    this.compact = false,
  });

  final List<DetailActionGroup> groups;

  /// When set, evaluated lazily each time the menu opens instead of [groups].
  final List<DetailActionGroup> Function()? groupsBuilder;
  final Widget? child;
  final String tooltip;
  final IconData icon;

  /// Narrower button with a small, muted icon for list rows.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<DetailActionItem>(
      tooltip: tooltip,
      iconSize: compact ? 18 : null,
      iconColor: compact
          ? Theme.of(context).colorScheme.onSurfaceVariant
          : null,
      padding: compact ? EdgeInsets.zero : const EdgeInsets.all(8),
      style: compact
          ? IconButton.styleFrom(
              minimumSize: const Size(40, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            )
          : null,
      icon: child == null ? Icon(icon) : null,
      child: child,
      onSelected: (item) => item.onSelected?.call(),
      itemBuilder: (context) => buildDetailActionMenuEntries(
        context,
        groupsBuilder?.call() ?? groups,
      ),
    );
  }
}

/// Bar at the bottom of a detail screen: one filled primary action, outlined
/// secondary actions and a "More" menu built from grouped entries.
///
/// Belongs in the detail `Scaffold.bottomNavigationBar`; the app's bottom
/// navigation is hidden on detail routes. Hidden while the keyboard is open
/// so editors keep the height.
class DetailActionBar extends StatefulWidget {
  const DetailActionBar({
    required this.primary,
    super.key,
    this.secondary = const [],
    this.moreGroups = const [],
  });

  final DetailActionButton primary;

  /// At most two fit next to the primary action on a phone.
  final List<DetailActionButton> secondary;
  final List<DetailActionGroup> moreGroups;

  /// Buttons stop growing here on wide panes.
  static const double maxContentWidth = 640;

  /// Height above the bottom safe area.
  static const double height = 59;

  @override
  State<DetailActionBar> createState() => _DetailActionBarState();
}

class _DetailActionBarState extends State<DetailActionBar>
    with WidgetsBindingObserver {
  var _keyboardOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The shell strips the keyboard inset from MediaQuery, so ask the view.
  @override
  void didChangeMetrics() {
    final open = View.of(context).viewInsets.bottom > 0;
    if (open != _keyboardOpen) setState(() => _keyboardOpen = open);
  }

  @override
  Widget build(BuildContext context) {
    if (_keyboardOpen) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final hasMore = widget.moreGroups.any((g) => g.items.isNotEmpty);
    const size = Size(0, 48);
    const padding = EdgeInsets.symmetric(horizontal: 10);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
    );

    Widget content(DetailActionButton button) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (button.loading)
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.onSurface.withValues(alpha: 0.5),
              ),
            )
          else
            Icon(button.icon, size: 18),
          const SizedBox(width: 8),
          Text(button.label, maxLines: 1, softWrap: false),
        ],
      ),
    );

    VoidCallback? onPressed(DetailActionButton button) =>
        button.loading ? null : button.onPressed;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 10),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: DetailActionBar.maxContentWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: onPressed(widget.primary),
                      style: FilledButton.styleFrom(
                        minimumSize: size,
                        padding: padding,
                        shape: shape,
                      ),
                      child: content(widget.primary),
                    ),
                  ),
                  for (final button in widget.secondary) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onPressed(button),
                        style: OutlinedButton.styleFrom(
                          minimumSize: size,
                          padding: padding,
                          shape: shape,
                          foregroundColor: scheme.onSurface,
                          backgroundColor: scheme.surfaceContainerLow,
                          side: BorderSide(color: scheme.outlineVariant),
                        ),
                        child: content(button),
                      ),
                    ),
                  ],
                  if (hasMore) ...[
                    const SizedBox(width: AppSpacing.sm),
                    DetailActionMenuButton(
                      groups: widget.moreGroups,
                      tooltip: 'More actions',
                      child: Container(
                        key: const ValueKey('detail_action_bar_more'),
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusLg,
                          ),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Icon(
                          AppIcons.moreVertical,
                          size: 20,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
