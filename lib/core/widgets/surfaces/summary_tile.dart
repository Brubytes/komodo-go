import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:gap/gap.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/layout/list_detail_layout.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:material_ui/material_ui.dart';

/// Card with an icon and title above a short live summary, like the dashboard
/// cards of the web UI. Used wherever a tile opens a part of the app
/// (Dashboard, Resources, Settings). Lay several out with [SummaryTileGrid].
class SummaryTile extends StatelessWidget {
  const SummaryTile({
    required this.icon,
    required this.title,
    required this.onTap,
    required this.child,
    this.selected = false,
    super.key,
  });

  static const double _iconSize = 19;
  static const double _iconSpace = 28;
  static const double _horizontalPadding = 12;

  /// Space the [child] leaves free at the bottom.
  static const double bottomPadding = 11;

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  /// Shown in the detail pane of a split layout.
  final bool selected;

  /// Fills the tile below the heading.
  final Widget child;

  static TextStyle _titleStyle(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium!.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
      );

  /// Small muted text of the summary lines.
  static TextStyle? lineStyle(BuildContext context) {
    final theme = Theme.of(context);
    return theme.textTheme.bodyMedium?.copyWith(
      fontSize: 13,
      height: 1.4,
      color: theme.colorScheme.onSurfaceVariant,
    );
  }

  /// Heading plus three lines, scaled together for accessibility.
  static double heightOf(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return 34 +
        math.max(19, scaler.scale(17) * 1.5) +
        scaler.scale(13) * 1.4 * 3;
  }

  /// Width that shows the longest heading completely.
  static double minWidthOf(BuildContext context) =>
      _horizontalPadding * 2 +
      _iconSpace +
      8 +
      TextPainter.computeWidth(
        text: TextSpan(text: 'Deployments', style: _titleStyle(context)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(AppTokens.radiusLg);

    return SelectionHighlight(
      selected: selected,
      child: AppPressable(
        child: AppCardSurface(
          padding: EdgeInsets.zero,
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  _horizontalPadding,
                  11,
                  _horizontalPadding,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(icon, color: scheme.primary, size: _iconSize),
                        const Gap(_iconSpace - _iconSize),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _titleStyle(context),
                          ),
                        ),
                      ],
                    ),
                    const Gap(6),
                    Expanded(child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Text in place of the summary, e.g. "None yet".
class SummaryTileNote extends StatelessWidget {
  const SummaryTileNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: SummaryTile.bottomPadding),
        child: Text(text, style: SummaryTile.lineStyle(context)),
      ),
    );
  }
}

/// Up to three lines next to a donut of the same numbers.
class SummaryTileBreakdown extends StatelessWidget {
  const SummaryTileBreakdown({
    required this.lines,
    required this.slices,
    super.key,
  });

  final List<Widget> lines;
  final List<(Color, int)> slices;

  static const double donutSize = 46;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: SummaryTile.bottomPadding),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: lines,
            ),
          ),
          const Gap(8),
          ExcludeSemantics(
            child: CustomPaint(
              size: const Size.square(donutSize),
              painter: _DonutPainter(
                slices.where((slice) => slice.$2 > 0).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter(this.slices);

  final List<(Color, int)> slices;

  static const double _stroke = 8;
  static const double _gap = 0.07;

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold(0, (sum, slice) => sum + slice.$2);
    if (total == 0) return;
    final rect = (Offset.zero & size).deflate(_stroke / 2);
    final gap = slices.length > 1 ? _gap : 0.0;
    var start = -math.pi / 2;
    for (final (color, count) in slices) {
      final sweep = count / total * 2 * math.pi;
      canvas.drawArc(
        rect,
        start + gap / 2,
        // Tiny shares stay visible between their gaps.
        math.max(sweep - gap, 0.05),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = _stroke,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter oldDelegate) =>
      !listEquals(oldDelegate.slices, slices);
}

/// Equal-height [SummaryTile]s with as many columns as fit.
class SummaryTileGrid extends StatelessWidget {
  const SummaryTileGrid({
    required this.children,
    this.maxColumns = 3,
    this.spacing = 10,
    super.key,
  });

  final List<Widget> children;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final minWidth = SummaryTile.minWidthOf(context);
    final height = SummaryTile.heightOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            ((constraints.maxWidth + spacing) / (minWidth + spacing))
                .floor()
                .clamp(1, maxColumns);

        return Column(
          spacing: spacing,
          children: [
            for (var row = 0; row < children.length; row += columns)
              SizedBox(
                height: height,
                child: Row(
                  spacing: spacing,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = row; i < row + columns; i++)
                      Expanded(
                        child: i < children.length
                            ? children[i]
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
