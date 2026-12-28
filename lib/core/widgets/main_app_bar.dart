import 'package:gap/gap.dart';
import 'package:komodo_go/core/widgets/connection_scope.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:material_ui/material_ui.dart';

/// State shown under a detail page title, as on the web: the uppercase state
/// ("RUNNING") in its color, then optional plain [detail] ("Up 3 days").
///
/// Its [tone] also tints the app bar and colors the page icon.
class MainAppBarStatus {
  const MainAppBarStatus({
    required this.label,
    this.detail,
    this.tone = PillTone.neutral,
  });

  final String label;
  final String? detail;
  final PillTone tone;
}

/// App bar for every screen: plain icon and title, or, with a [status], the
/// state-tinted detail header.
class MainAppBar extends StatelessWidget implements PreferredSizeWidget {
  const MainAppBar({
    required this.title,
    this.subtitle,
    this.status,
    this.icon,
    this.actions,
    this.bottom,
    this.onTitleLongPress,
    this.showBottomBorder = true,
    this.tabRoot = false,
    super.key,
  });

  final String title;
  final String? subtitle;

  /// Takes precedence over [subtitle] when set.
  final MainAppBarStatus? status;
  final IconData? icon;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final VoidCallback? onTitleLongPress;

  /// Hairline under the bar. Turn off when the content directly below
  /// continues the header (e.g. a filter row) and draws its own divider.
  final bool showBottomBorder;

  /// The bar belongs to a bottom-navigation tab root. Next to a detail pane
  /// its back arrow would lead nowhere, so it is hidden there.
  final bool tabRoot;

  double get _toolbarHeight => status == null ? 56 : 68;

  @override
  Size get preferredSize =>
      Size.fromHeight(_toolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // In a side-by-side detail pane there is no previous screen to go back
    // to; the pane is closed instead.
    final closesPane = ListDetailScope.isSplitDetailPane(context);
    final hidesBack =
        tabRoot && (ListDetailScope.maybeOf(context)?.split ?? false);
    final hasLeading =
        closesPane ||
        (!hidesBack &&
            (ModalRoute.of(context)?.impliesAppBarDismissal ?? false));
    final tone = status?.tone;

    return AppBar(
      automaticallyImplyLeading: !closesPane && !hidesBack,
      leading: closesPane
          ? IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).maybePop(),
            )
          : null,
      centerTitle: false,
      leadingWidth: 48,
      titleSpacing: hasLeading ? 4 : 18,
      toolbarHeight: _toolbarHeight,
      backgroundColor: tone == null || tone == PillTone.neutral
          ? scheme.surface
          : pillToneContainer(scheme, tone),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: showBottomBorder && (tone == null || tone == PillTone.neutral)
          ? Border(bottom: BorderSide(color: scheme.outlineVariant))
          : null,
      title: GestureDetector(
        onLongPress: onTitleLongPress,
        behavior: HitTestBehavior.opaque,
        child: MainAppBarTitle(
          title: title,
          subtitle: subtitle,
          status: status,
          icon: icon,
        ),
      ),
      actions: actions,
      // Lines the last icon up with the content below.
      actionsPadding: const EdgeInsets.only(right: 4),
      bottom: bottom,
    );
  }
}

class MainAppBarTitle extends StatelessWidget {
  const MainAppBarTitle({
    required this.title,
    this.subtitle,
    this.status,
    this.icon,
    super.key,
  });

  final String title;
  final String? subtitle;
  final MainAppBarStatus? status;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final status = this.status;
    final icon = this.icon;
    final titleStyle = textTheme.titleLarge?.copyWith(
      fontSize: 22,
      fontWeight: status == null ? FontWeight.w600 : FontWeight.w700,
      letterSpacing: -0.3,
      height: 1.2,
    );
    final subtitleStyle = textTheme.labelMedium?.copyWith(
      fontSize: 13,
      color: scheme.onSurfaceVariant,
      letterSpacing: 0.1,
    );

    return Row(
      children: [
        if (icon != null) ...[
          Icon(
            icon,
            size: status == null ? 24 : 30,
            color: status == null
                ? scheme.onSurface
                : pillToneAccent(scheme, status.tone),
          ),
          const Gap(10),
        ],
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: titleStyle, overflow: TextOverflow.ellipsis),
              if (status != null && status.label.trim().isNotEmpty)
                _StatusLine(status: status, style: subtitleStyle)
              else if (subtitle != null && subtitle!.trim().isNotEmpty)
                Text(
                  subtitle!,
                  style: subtitleStyle,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.status, required this.style});

  final MainAppBarStatus status;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final connection = ConnectionScope.nameOf(context);
    final detail = [
      ?status.detail?.trim(),
      ?connection,
    ].where((part) => part.isNotEmpty).join(' · ');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: status.label,
          excludeSemantics: true,
          child: Text(
            status.label.toUpperCase(),
            maxLines: 1,
            style: style?.copyWith(
              color: pillToneForeground(
                Theme.of(context).colorScheme,
                status.tone,
              ),
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
        ),
        if (detail.isNotEmpty) ...[
          const Gap(8),
          Flexible(
            child: Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ],
      ],
    );
  }
}
