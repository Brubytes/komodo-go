import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/detail/detail_action_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_usage_line.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:material_ui/material_ui.dart';

/// State of a [ResourceCard]: shown as an uppercase pill and as the color of
/// the resource icon.
class ResourceStatusSpec {
  const ResourceStatusSpec({
    required this.label,
    required this.icon,
    this.tone = PillTone.neutral,
    this.note,
  });

  final String label;

  /// Used where a state needs an icon of its own, e.g. in dialogs.
  final IconData icon;
  final PillTone tone;

  /// Something to act on besides the state, e.g. "Update available".
  final String? note;
}

/// Small icon + label used in card meta rows.
class ResourceIconLabel extends StatelessWidget {
  const ResourceIconLabel({
    required this.icon,
    required this.label,
    this.tone,
    super.key,
  });

  final IconData icon;
  final String label;

  /// State of the linked resource; colors the icon.
  final PillTone? tone;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final tone = this.tone;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 15,
          color: tone == null
              ? scheme.onSurfaceVariant
              : pillToneAccent(scheme, tone),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// [ResourceCard.trailing] of rows that only open a page.
class RowChevron extends StatelessWidget {
  const RowChevron({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.sm, right: AppSpacing.md),
      child: Icon(
        AppIcons.chevron,
        size: 18,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// Shared list row for resources (stacks, deployments, builds, repos, ...).
///
/// Layout: state-colored type icon, then title + state pill, one line of
/// facts ([subtitle], [meta]), an optional note, tags and bottom slot.
/// Inside a `RowGroup` it is a plain row; elsewhere it draws its own card.
class ResourceCard extends StatelessWidget {
  const ResourceCard({
    required this.title,
    super.key,
    this.titleMaxLines = 1,
    this.icon,
    this.iconColor,
    this.subtitle,
    this.status,
    this.meta = const [],
    this.details,
    this.pills = const [],
    this.bottom,
    this.menu = const [],
    this.menuBuilder,
    this.trailing,
    this.onTap,
    this.menuKey,
    this.selectionMode = false,
    this.selected = false,
    this.selectionEnabled = true,
    this.onSelectionChanged,
    this.onDisabledTap,
  });

  final String title;

  /// More than one for fixed labels, which should never be cut off.
  final int titleMaxLines;

  /// Icon of the resource type, drawn in the state color.
  final IconData? icon;

  /// Replaces the state color, for rows whose color means something else,
  /// e.g. a tag.
  final Color? iconColor;
  final String? subtitle;
  final ResourceStatusSpec? status;

  /// Facts under the title; wraps when they don't fit on one line.
  final List<Widget> meta;

  /// Replaces [subtitle] and [meta] when a row needs its own layout, e.g. a
  /// `ResourceUsageLine`.
  final Widget? details;
  final List<Widget> pills;
  final Widget? bottom;

  /// Grouped actions for the trailing menu and the long-press menu.
  final List<DetailActionGroup> menu;

  /// Lazy alternative to [menu]: evaluated only when the menu is opened, so
  /// list rebuilds don't construct menu items for every card. When set, the
  /// card always shows the menu button.
  final List<DetailActionGroup> Function()? menuBuilder;

  /// Shown at the end of the row, in the place of the menu button.
  final Widget? trailing;
  final VoidCallback? onTap;
  final Key? menuKey;

  /// When true, renders a leading checkbox, hides the action menu, and turns
  /// card taps into selection toggles.
  final bool selectionMode;
  final bool selected;
  final bool selectionEnabled;
  final ValueChanged<bool>? onSelectionChanged;
  final VoidCallback? onDisabledTap;

  bool get _hasMenu =>
      !selectionMode &&
      (menuBuilder != null || menu.any((g) => g.items.isNotEmpty));

  List<DetailActionGroup> _resolveMenu() => menuBuilder?.call() ?? menu;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final groupRadius = RowGroupItem.radiusOf(context);
    final radius = groupRadius ?? BorderRadius.circular(AppTokens.radiusLg);
    final status = this.status;
    final subtitle = this.subtitle;
    final icon = this.icon;
    final note = status?.note;
    final titleStyle = textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    // At accessibility text sizes the badge would leave no room for the name.
    final stacked = usesLargeText(context);

    final effectiveOnTap = selectionMode
        ? (selectionEnabled
              ? () {
                  unawaited(HapticFeedback.selectionClick());
                  onSelectionChanged?.call(!selected);
                }
              : onDisabledTap)
        : onTap;

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (stacked) ...[
          Text(
            title,
            maxLines: math.max(2, titleMaxLines),
            overflow: TextOverflow.ellipsis,
            style: titleStyle,
          ),
          if (status != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: StatePill(label: status.label, tone: status.tone),
            ),
        ] else
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: titleMaxLines,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle,
                ),
              ),
              if (status != null) ...[
                const SizedBox(width: AppSpacing.sm),
                StatePill(label: status.label, tone: status.tone),
              ],
            ],
          ),
        if (details != null)
          Padding(padding: const EdgeInsets.only(top: 3), child: details)
        else if ((subtitle != null && subtitle.isNotEmpty) || meta.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Wrap(
              spacing: 14,
              runSpacing: 3,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ...meta,
              ],
            ),
          ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Row(
              children: [
                Icon(
                  AppIcons.updateAvailable,
                  size: 15,
                  color: pillToneForeground(scheme, PillTone.warning),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    note,
                    style: textTheme.labelMedium?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: pillToneForeground(scheme, PillTone.warning),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (pills.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Wrap(spacing: 6, runSpacing: 6, children: pills),
          ),
        if (bottom != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: bottom,
          ),
      ],
    );

    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        selectionMode ? AppSpacing.xs : 14,
        AppSpacing.md,
        _hasMenu || trailing != null ? AppSpacing.xxs : 14,
        AppSpacing.md,
      ),
      child: Row(
        children: [
          if (selectionMode)
            Checkbox(
              value: selected,
              visualDensity: VisualDensity.compact,
              onChanged: selectionEnabled
                  ? (value) {
                      unawaited(HapticFeedback.selectionClick());
                      onSelectionChanged?.call(value ?? false);
                    }
                  : null,
            ),
          if (icon != null) ...[
            Icon(
              icon,
              size: 22,
              color:
                  iconColor ??
                  pillToneAccent(scheme, status?.tone ?? PillTone.neutral),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Align(
                alignment: Alignment.centerLeft,
                heightFactor: 1,
                child: text,
              ),
            ),
          ),
          if (_hasMenu)
            DetailActionMenuButton(
              key: menuKey,
              groups: menu,
              groupsBuilder: menuBuilder,
              tooltip: 'Actions',
              compact: true,
            )
          else
            ?trailing,
        ],
      ),
    );

    final row = GestureDetector(
      onLongPressStart: _hasMenu
          ? (details) {
              unawaited(HapticFeedback.selectionClick());
              unawaited(
                showDetailActionMenu(
                  context,
                  groups: _resolveMenu(),
                  position: details.globalPosition,
                ),
              );
            }
          : null,
      // No clip: the ink stays inside its radius, and nothing else overflows.
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: effectiveOnTap,
          borderRadius: radius,
          child: selectionMode && !selectionEnabled
              ? Opacity(opacity: 0.65, child: content)
              : content,
        ),
      ),
    );

    if (groupRadius != null) {
      return RepaintBoundary(
        child: SelectionHighlight(
          selected: selectionMode && selected,
          child: row,
        ),
      );
    }

    return RepaintBoundary(
      child: AppPressable(
        enabled: effectiveOnTap != null,
        child: SelectionHighlight(
          selected: selectionMode && selected,
          child: AppCardSurface(padding: EdgeInsets.zero, child: row),
        ),
      ),
    );
  }
}
