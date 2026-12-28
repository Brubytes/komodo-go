import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/core/widgets/surfaces/row_group_list_view.dart';
import 'package:komodo_go/features/tags/data/models/tag.dart';
import 'package:komodo_go/features/tags/presentation/providers/tags_provider.dart';
import 'package:komodo_go/features/tags/presentation/widgets/tag_editor_sheet.dart';
import 'package:material_ui/material_ui.dart';

class TagsView extends ConsumerStatefulWidget {
  const TagsView({super.key});

  @override
  ConsumerState<TagsView> createState() => _TagsViewState();
}

class _TagsViewState extends ConsumerState<TagsView> {
  late final _intro = AppListIntro();

  @override
  Widget build(BuildContext context) {
    final tagsAsync = ref.watch(tagsProvider);
    final actionsState = ref.watch(tagActionsProvider);

    return Scaffold(
      appBar: MainAppBar(
        title: 'Tags',
        icon: AppIcons.tag,
        actions: [
          IconButton(
            key: const ValueKey('tags_add'),
            tooltip: 'Add tag',
            icon: const Icon(AppIcons.add),
            onPressed: actionsState.isLoading
                ? null
                : () async {
                    final result = await TagEditorSheet.show(
                      context,

                      onSubmit: (result) async {
                        final ok = await ref
                            .read(tagActionsProvider.notifier)
                            .create(name: result.name, color: result.color);
                        if (ok) return null;
                        return ref
                                .read(tagActionsProvider)
                                .asError
                                ?.error
                                .toString() ??
                            'Failed to create tag';
                      },
                    );
                    if (result == null || !context.mounted) return;
                    AppSnackBar.show(
                      context,
                      'Tag created',
                      tone: AppSnackBarTone.success,
                    );
                  },
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: () => refreshProviders(ref, [tagsProvider.future]),
            child: AsyncContent<List<KomodoTag>>(
              value: tagsAsync,
              fill: true,
              showProgress: false,
              errorTitle: 'Failed to load tags',
              onRetry: () => ref.invalidate(tagsProvider),
              skeletonBuilder: (_) =>
                  const ResourceCardSkeletonList(title: 'Tag label'),
              builder: (context, tags) {
                if (tags.isEmpty) {
                  return const _EmptyState();
                }

                return RowGroupListView<KomodoTag>(
                  items: tags,
                  idOf: (tag) => tag.id,
                  intro: _intro,
                  itemBuilder: (context, tag) => _TagTile(
                    tag: tag,
                    onEdit: () async {
                      final result = await TagEditorSheet.show(
                        context,
                        initial: tag,
                        onSubmit: (result) async {
                          final ok = await ref
                              .read(tagActionsProvider.notifier)
                              .update(
                                original: tag,
                                name: result.name,
                                color: result.color,
                              );
                          if (ok) return null;
                          return ref
                                  .read(tagActionsProvider)
                                  .asError
                                  ?.error
                                  .toString() ??
                              'Failed to update tag';
                        },
                      );
                      if (result == null || !context.mounted) return;
                      AppSnackBar.show(
                        context,
                        'Tag updated',
                        tone: AppSnackBarTone.success,
                      );
                    },
                    onDelete: () async {
                      final confirmed = await confirmDestructive(
                        context,
                        title: 'Delete tag',
                        message:
                            'Delete "${tag.name}"? This removes it from all resources.',
                        confirmLabel: 'Delete',
                      );
                      if (!confirmed) return;
                      if (!context.mounted) return;

                      final ok = await ref
                          .read(tagActionsProvider.notifier)
                          .delete(tag.id);

                      if (!context.mounted) return;
                      AppSnackBar.show(
                        context,
                        ok ? 'Tag deleted' : 'Failed to delete tag',
                        tone: ok
                            ? AppSnackBarTone.success
                            : AppSnackBarTone.error,
                      );
                    },
                  ),
                );
              },
            ),
          ),
          ActionBusyOverlay(busy: actionsState.isLoading),
        ],
      ),
    );
  }
}

class _TagTile extends StatelessWidget {
  const _TagTile({
    required this.tag,
    required this.onEdit,
    required this.onDelete,
  });

  final KomodoTag tag;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return ResourceCard(
      key: ValueKey('tag_tile_${tag.id}'),
      menuKey: ValueKey('tag_tile_menu_${tag.id}'),
      icon: AppIcons.tag,
      iconColor: tag.color.swatch,
      title: tag.name,
      menuBuilder: () => editDeleteMenu(
        editKey: ValueKey('tag_tile_edit_${tag.id}'),
        deleteKey: ValueKey('tag_tile_delete_${tag.id}'),
        onEdit: onEdit,
        onDelete: onDelete,
      ),
      onTap: onEdit,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        const Gap(48),
        Icon(
          AppIcons.tag,
          size: 64,
          color: scheme.primary.withValues(alpha: 0.5),
        ),
        const Gap(AppSpacing.lg),
        Text(
          'No tags found',
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const Gap(AppSpacing.sm),
        Text(
          'Create tags to organize and filter resources.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: scheme.onSurface.withValues(alpha: 0.7),
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
