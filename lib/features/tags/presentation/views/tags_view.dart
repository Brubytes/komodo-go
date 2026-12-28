import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/app_floating_action_button.dart';
import 'package:komodo_go/core/widgets/async/action_busy_overlay.dart';
import 'package:komodo_go/core/widgets/async/async_content.dart';
import 'package:komodo_go/core/widgets/async/refresh_helpers.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/core/widgets/surfaces/app_card_surface.dart';
import 'package:komodo_go/features/tags/data/models/tag.dart';
import 'package:komodo_go/features/tags/presentation/providers/tags_provider.dart';
import 'package:komodo_go/features/tags/presentation/widgets/tag_editor_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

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
      appBar: const MainAppBar(
        title: 'Tags',
        icon: AppIcons.tag,
      ),
      floatingActionButton: AppSecondaryFab.extended(
        key: const ValueKey('tags_add'),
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
        icon: const Icon(AppIcons.add),
        label: const Text('Add'),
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
              skeletonBuilder: (_) => const _TagsSkeletonList(),
              builder: (context, tags) {
                if (tags.isEmpty) {
                  return const _EmptyState();
                }

                return ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  itemCount: tags.length,
                  separatorBuilder: (_, _) => const Gap(AppSpacing.md),
                  itemBuilder: (context, index) => _intro.wrap(
                    index,
                    _TagTile(
                      tag: tags[index],
                      onEdit: () async {
                        final tag = tags[index];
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
                        final tag = tags[index];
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
                    id: tags[index].id,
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
    final scheme = Theme.of(context).colorScheme;

    final cardRadius = BorderRadius.circular(AppTokens.radiusLg);

    return AppCardSurface(
      padding: EdgeInsets.zero,
      child: Consumer(
        builder: (context, ref, _) {
          return Material(
            color: Colors.transparent,
            borderRadius: cardRadius,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              key: ValueKey('tag_tile_${tag.id}'),
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: tag.color.swatch.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                ),
                child: Icon(AppIcons.tag, color: tag.color.swatch, size: 18),
              ),
              title: Text(
                tag.name,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              trailing: PopupMenuButton<_TagAction>(
                key: ValueKey('tag_tile_menu_${tag.id}'),
                onSelected: (action) {
                  switch (action) {
                    case _TagAction.edit:
                      onEdit();
                    case _TagAction.delete:
                      onDelete();
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    key: ValueKey('tag_tile_edit_${tag.id}'),
                    value: _TagAction.edit,
                    child: Row(
                      children: [
                        Icon(AppIcons.edit, color: scheme.primary, size: 18),
                        const Gap(AppSpacing.sm),
                        const Text('Edit'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    key: ValueKey('tag_tile_delete_${tag.id}'),
                    value: _TagAction.delete,
                    child: Row(
                      children: [
                        Icon(AppIcons.delete, color: scheme.error, size: 18),
                        const Gap(AppSpacing.sm),
                        const Text('Delete'),
                      ],
                    ),
                  ),
                ],
              ),
              onTap: onEdit,
            ),
          );
        },
      ),
    );
  }
}

class _TagsSkeletonList extends StatelessWidget {
  const _TagsSkeletonList();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Skeletonizer(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            for (var i = 0; i < 6; i++) ...[
              if (i > 0) const Gap(AppSpacing.md),
              AppCardSurface(
                padding: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const CircleAvatar(radius: 16),
                      const Gap(AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Tag label', style: textTheme.titleSmall),
                            const Gap(AppSpacing.xs),
                            Text('Owner • Usage', style: textTheme.bodySmall),
                          ],
                        ),
                      ),
                      const Gap(AppSpacing.sm),
                      const Chip(label: Text('3')),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _TagAction { edit, delete }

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
