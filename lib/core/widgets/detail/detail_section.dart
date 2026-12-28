import 'package:gap/gap.dart';
import 'package:komodo_go/core/widgets/detail/detail_surface.dart';
import 'package:material_ui/material_ui.dart';

class DetailSection extends StatelessWidget {
  const DetailSection({
    required this.title,
    required this.icon,
    required this.child,
    super.key,
    this.tintColor,
    this.trailing,
    this.baseColor,
    this.showBorder = true,
    this.enableShadow = false,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Color? tintColor;
  final Widget? trailing;
  final Color? baseColor;
  final bool showBorder;
  final bool enableShadow;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return DetailSurface(
      tintColor: tintColor,
      baseColor: baseColor,
      showBorder: showBorder,
      enableShadow: enableShadow,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Row(
              children: [
                Icon(icon, size: 20, color: scheme.onSurfaceVariant),
                const Gap(10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          const Gap(12),
          child,
        ],
      ),
    );
  }
}
