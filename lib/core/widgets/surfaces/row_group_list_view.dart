import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group.dart';
import 'package:material_ui/material_ui.dart';

/// Page body with a single lazy [SliverRowGroup].
class RowGroupListView<T> extends StatelessWidget {
  const RowGroupListView({
    required this.items,
    required this.idOf,
    required this.itemBuilder,
    required this.intro,
    this.controller,
    super.key,
  });

  final List<T> items;
  final String Function(T item) idOf;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final AppListIntro intro;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
          ),
          sliver: SliverRowGroup(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final id = idOf(item);
              return KeyedSubtree(
                key: ValueKey(id),
                child: intro.wrap(index, itemBuilder(context, item), id: id),
              );
            },
          ),
        ),
      ],
    );
  }
}
