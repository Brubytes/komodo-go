import 'package:gap/gap.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/detail/detail_pill_list.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:material_ui/material_ui.dart';

/// One fact in a [DetailResourceHeader] (server, branch, path…), shown as an
/// icon and its value like in the web UI.
///
/// Facts that link to another resource pass [onTap]. Other facts show [label]
/// and [fullValue] (or [value]) in a dialog when tapped, so the icon is
/// explained and truncated values stay readable.
class DetailFact {
  const DetailFact({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
    this.fullValue,
    this.tone,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final String? fullValue;

  /// State of the linked resource; colors the icon.
  final PillTone? tone;
}

/// Attention banner shown above the facts when something needs action.
///
/// Only build one when the user can or should act; healthy states belong in
/// the app bar status line, not here.
class DetailAttentionBanner extends StatelessWidget {
  const DetailAttentionBanner({
    required this.icon,
    required this.message,
    this.tone = PillTone.warning,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final IconData icon;
  final String message;
  final PillTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final bg = pillToneContainer(scheme, tone);
    final fg = pillToneForeground(scheme, tone);

    final hasAction = actionLabel != null && onAction != null;
    final messageRow = Row(
      children: [
        Icon(icon, size: 18, color: fg),
        const Gap(10),
        Expanded(
          child: Text(
            message,
            style: textTheme.bodyMedium?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
    final button = hasAction
        ? FilledButton(
            onPressed: onAction,
            style: FilledButton.styleFrom(
              backgroundColor: fg,
              foregroundColor: bg,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              textStyle: textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(actionLabel!),
          )
        : null;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (button == null) return messageRow;
          // Stack the button under the message when large text leaves too
          // little room for both on one line.
          final scale = MediaQuery.textScalerOf(context).scale(1);
          if (constraints.maxWidth / scale < 220) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [messageRow, const Gap(6), button],
            );
          }
          return Row(
            children: [
              Expanded(child: messageRow),
              const Gap(8),
              button,
            ],
          );
        },
      ),
    );
  }
}

/// Compact header for resource detail pages.
///
/// Top to bottom: optional [banner], [facts] in a wrapping line, then tags
/// and [description]. Status and recency go in the app bar
/// (`MainAppBar.status`), never in here. Don't repeat config toggles as
/// facts; they already live in the Config tab.
class DetailResourceHeader extends StatelessWidget {
  const DetailResourceHeader({
    this.banner,
    this.facts = const [],
    this.tags = const [],
    this.leadingPills = const [],
    this.description,
    super.key,
  });

  final Widget? banner;
  final List<DetailFact> facts;
  final List<String> tags;

  /// Status pills shown before the tags (e.g. "Project missing").
  final List<Widget> leadingPills;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final trimmedDescription = description?.trim() ?? '';
    final hasPills = tags.isNotEmpty || leadingPills.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (banner != null) ...[banner!, const Gap(6)],
        if (facts.isNotEmpty)
          Wrap(
            spacing: 14,
            children: [for (final fact in facts) _Fact(fact: fact)],
          ),
        if (hasPills) ...[
          const Gap(6),
          DetailPillList(
            items: tags,
            showEmptyLabel: false,
            leading: leadingPills,
          ),
        ],
        if (trimmedDescription.isNotEmpty) ...[
          const Gap(8),
          Text(
            trimmedDescription,
            style: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.fact});

  final DetailFact fact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final fullValue = (fact.fullValue ?? fact.value).trim();
    final onTap =
        fact.onTap ??
        (fullValue.isEmpty
            ? null
            : () => _showFullValueDialog(context, fact.label, fullValue));

    return Semantics(
      label: '${fact.label}: ${fact.value}',
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: ExcludeSemantics(
          child: ConstrainedBox(
            // Comfortable touch target; the lines touch each other.
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  fact.icon,
                  size: 18,
                  color: fact.tone == null
                      ? scheme.onSurfaceVariant
                      : pillToneAccent(scheme, fact.tone!),
                ),
                const Gap(7),
                Flexible(
                  child: Text(
                    fact.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showFullValueDialog(BuildContext context, String title, String value) {
    showDialog<void>(
      context: context,
      animationStyle: AppMotion.dialogStyle(context),
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SelectableText(value),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
