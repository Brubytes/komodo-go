import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:material_ui/material_ui.dart';

/// Colors of the Komodo tags by lowercase name, so tag chips anywhere in the
/// app match the web UI without passing tag objects around.
class TagColorScope extends InheritedWidget {
  const TagColorScope({required this.colors, required super.child, super.key});

  final Map<String, Color> colors;

  static Color? colorOf(BuildContext context, String tag) => context
      .dependOnInheritedWidgetOfExactType<TagColorScope>()
      ?.colors[tag.trim().toLowerCase()];

  @override
  bool updateShouldNotify(TagColorScope oldWidget) =>
      oldWidget.colors != colors;
}

/// Chip for one tag, tinted in the tag's own color when it is known.
class TagPill extends StatelessWidget {
  const TagPill({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final color = TagColorScope.colorOf(context, label);
    if (color == null) return TextPill(label: label);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          color.withValues(
            alpha: scheme.brightness == Brightness.dark ? 0.42 : 0.24,
          ),
          scheme.surfaceContainerLow,
        ),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
