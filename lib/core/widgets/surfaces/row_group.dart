import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_usage_line.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:material_ui/material_ui.dart';

/// Rows sharing one bordered card, separated by hairlines, like the tables of
/// the Komodo web UI.
class RowGroup extends StatelessWidget {
  const RowGroup({required this.children, this.borderColor, super.key});

  final List<Widget> children;

  /// Overrides the hairline border, e.g. for a card about a failure.
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return AppCardSurface(
      padding: EdgeInsets.zero,
      borderColor: borderColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++)
            RowGroupItem(
              key: children[i].key == null ? null : ObjectKey(children[i].key),
              index: i,
              count: children.length,
              child: children[i],
            ),
        ],
      ),
    );
  }
}

/// Lazy variant of [RowGroup] for long lists.
class SliverRowGroup extends StatelessWidget {
  const SliverRowGroup({
    required this.itemCount,
    required this.itemBuilder,
    super.key,
  });

  final int itemCount;
  final NullableIndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(AppTokens.radiusLg);
    return DecoratedSliver(
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? theme.colorScheme.surface,
        borderRadius: radius,
      ),
      sliver: DecoratedSliver(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        sliver: SliverList.builder(
          itemCount: itemCount,
          itemBuilder: (context, index) {
            final child = itemBuilder(context, index);
            if (child == null) return null;
            return RowGroupItem(
              key: child.key == null ? null : ObjectKey(child.key),
              index: index,
              count: itemCount,
              child: child,
            );
          },
        ),
      ),
    );
  }
}

/// Position of a row inside a [RowGroup]. Draws the hairline above every row
/// but the first; rows read [radiusOf] to keep ink inside the rounded card.
class RowGroupItem extends StatelessWidget {
  const RowGroupItem({
    required this.index,
    required this.count,
    required this.child,
    super.key,
  });

  final int index;
  final int count;
  final Widget child;

  /// Corner radius for the enclosing row, or null outside of a group.
  static BorderRadius? radiusOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RowGroupScope>()?.radius;

  @override
  Widget build(BuildContext context) {
    const corner = Radius.circular(AppTokens.radiusLg);
    final first = index == 0;
    return _RowGroupScope(
      radius: BorderRadius.vertical(
        top: first ? corner : Radius.zero,
        bottom: index == count - 1 ? corner : Radius.zero,
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: first
              ? null
              : Border(
                  top: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
        ),
        child: child,
      ),
    );
  }
}

class _RowGroupScope extends InheritedWidget {
  const _RowGroupScope({required this.radius, required super.child});

  final BorderRadius radius;

  @override
  bool updateShouldNotify(_RowGroupScope oldWidget) =>
      oldWidget.radius != radius;
}

/// Muted icon and title above a [RowGroup] or card.
class GroupHeader extends StatelessWidget {
  const GroupHeader({
    required this.title,
    this.icon,
    this.iconColor,
    this.trailing,
    this.onTap,
    this.padding = const EdgeInsets.fromLTRB(4, 0, 0, 10),
    super.key,
  });

  final String title;
  final IconData? icon;
  final Color? iconColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: iconColor ?? scheme.onSurfaceVariant),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: usesLargeText(context) ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
