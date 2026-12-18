import 'dart:async';

import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/theme/status_colors.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/shared/logs/log_line.dart';
import 'package:material_ui/material_ui.dart';

/// Shared text styles for log rows, resolved once per build.
class LogRowStyles {
  LogRowStyles.of(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    this.scheme = scheme;
    base = Theme.of(context).textTheme.bodySmall!.copyWith(
      fontFamily: 'monospace',
      height: 1.4,
      color: scheme.onSurface,
    );
    time = base.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.7));
    service = base.copyWith(
      color: scheme.primary,
      fontWeight: FontWeight.w600,
    );
    match = TextStyle(
      backgroundColor: scheme.tertiaryContainer,
      color: scheme.onTertiaryContainer,
      fontWeight: FontWeight.w600,
    );
  }

  late final ColorScheme scheme;
  late final TextStyle base;
  late final TextStyle time;
  late final TextStyle service;
  late final TextStyle match;

  Color? barColor(LogSeverity severity) => switch (severity) {
    LogSeverity.error => scheme.error,
    LogSeverity.warning => scheme.statusWarning,
    LogSeverity.normal => null,
  };
}

class LogLineRow extends StatelessWidget {
  const LogLineRow({
    required this.line,
    required this.terms,
    required this.styles,
    required this.wrap,
    this.highlightPattern,
    super.key,
  });

  final LogLine line;
  final List<String> terms;
  final LogRowStyles styles;
  final bool wrap;

  /// Optional pre-compiled regex from [compileLogHighlightPattern] so the list
  /// compiles the pattern once per query instead of once per visible row.
  final RegExp? highlightPattern;

  @override
  Widget build(BuildContext context) {
    final bar = styles.barColor(line.severity);
    final time = line.time;
    final service = line.service;
    final spans = highlightPattern != null
        ? highlightLogPattern(line.message, highlightPattern, styles.match)
        : highlightLogTerms(line.message, terms, styles.match);
    final message = Text.rich(
      TextSpan(
        children: [
          // Inline so wrapped lines use the full width under the service.
          if (service != null)
            TextSpan(text: '$service  ', style: styles.service),
          ...spans,
        ],
      ),
      style: styles.base,
      softWrap: wrap,
      maxLines: wrap ? null : 1,
      overflow: wrap ? null : TextOverflow.clip,
    );
    return InkWell(
      onTap: () => showLogLineSheet(context, line),
      child: Container(
        decoration: BoxDecoration(
          color: line.severity == LogSeverity.error
              ? styles.scheme.errorContainer.withValues(alpha: 0.25)
              : null,
          border: Border(
            left: BorderSide(color: bar ?? Colors.transparent, width: 3),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(
          9,
          AppSpacing.xxs,
          AppSpacing.md,
          AppSpacing.xxs,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (time != null) ...[
              Text(time, style: styles.time),
              const Gap(AppSpacing.sm),
            ],
            // Expanded gives wrapped continuation lines a hanging indent.
            Expanded(child: message),
          ],
        ),
      ),
    );
  }
}

class LogDateDividerRow extends StatelessWidget {
  const LogDateDividerRow({required this.date, super.key});

  final String date;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          Text(
            date,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const Gap(AppSpacing.sm),
          Expanded(child: Divider(height: 1, color: scheme.outlineVariant)),
        ],
      ),
    );
  }
}

Future<void> showLogLineSheet(BuildContext context, LogLine line) {
  return showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    useSafeArea: true,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _LogLineSheet(line: line),
  );
}

class _LogLineSheet extends StatelessWidget {
  const _LogLineSheet({required this.line});

  final LogLine line;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bottomViewPadding = MediaQuery.viewPaddingOf(context).bottom;
    final date = line.date;
    final time = line.time;
    return ConstrainedBox(
      // Tall enough to sit clear of the home indicator even for short lines.
      constraints: BoxConstraints(minHeight: screenHeight * 0.35),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          AppSpacing.xl + bottomViewPadding,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Log line', style: textTheme.titleLarge),
                ),
                FilledButton.tonalIcon(
                  key: const ValueKey('log_line_copy'),
                  onPressed: () {
                    unawaited(Clipboard.setData(ClipboardData(text: line.raw)));
                    Navigator.pop(context);
                    AppSnackBar.show(context, 'Line copied');
                  },
                  icon: const Icon(AppIcons.copy, size: 16),
                  label: const Text('Copy'),
                ),
              ],
            ),
            const Gap(AppSpacing.md),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (date != null && time != null)
                  TextPill(label: '$date $time', icon: AppIcons.clock),
                if (line.service case final service?)
                  TextPill(label: service, icon: AppIcons.containers),
                switch (line.severity) {
                  LogSeverity.error => const TextPill(
                    label: 'Error',
                    icon: AppIcons.error,
                    tone: PillTone.alert,
                  ),
                  LogSeverity.warning => const TextPill(
                    label: 'Warning',
                    icon: AppIcons.warning,
                    tone: PillTone.warning,
                  ),
                  LogSeverity.normal => const SizedBox.shrink(),
                },
              ],
            ),
            const Gap(AppSpacing.lg),
            SelectableText(
              line.message.isEmpty ? line.raw : line.message,
              style: textTheme.bodyMedium?.copyWith(
                fontFamily: 'monospace',
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compiles a case-insensitive regex matching any non-empty term in [terms],
/// ordered longest-first so overlapping terms prefer the fuller match.
RegExp? compileLogHighlightPattern(List<String> terms) {
  if (terms.isEmpty) return null;
  final patterns = terms.where((term) => term.isNotEmpty).toList();
  if (patterns.isEmpty) return null;
  patterns.sort((a, b) => b.length.compareTo(a.length));
  return RegExp(
    patterns.map(RegExp.escape).join('|'),
    caseSensitive: false,
  );
}

/// Splits [text] into spans using a pre-compiled [pattern].
List<TextSpan> highlightLogPattern(
  String text,
  RegExp? pattern,
  TextStyle matchStyle,
) {
  if (pattern == null) return [TextSpan(text: text)];
  final spans = <TextSpan>[];
  var cursor = 0;
  for (final match in pattern.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, match.start)));
    }
    spans.add(TextSpan(text: match[0], style: matchStyle));
    cursor = match.end;
  }
  if (cursor == 0) return [TextSpan(text: text)];
  if (cursor < text.length) spans.add(TextSpan(text: text.substring(cursor)));
  return spans;
}

/// Splits [text] into spans, styling case-insensitive occurrences of [terms].
List<TextSpan> highlightLogTerms(
  String text,
  List<String> terms,
  TextStyle matchStyle,
) {
  if (terms.isEmpty) return [TextSpan(text: text)];
  return highlightLogPattern(
    text,
    compileLogHighlightPattern(terms),
    matchStyle,
  );
}
