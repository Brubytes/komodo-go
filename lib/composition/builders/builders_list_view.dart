import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resource_advanced_menu.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/features/builders/data/models/builder_list_item.dart';
import 'package:komodo_go/features/builders/presentation/providers/builders_provider.dart';
import 'package:komodo_go/features/builders/presentation/views/builders_view.dart';
import 'package:komodo_go/shared/resources/data/resource_management_repository.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_metadata.dart';
import 'package:material_ui/material_ui.dart';

/// Composition wrapper for [BuildersView] that wires metadata editing and
/// copy operations through [ResourceMetadataEditorSheet] and
/// [ResourceManagementRepository].
class CompositionBuildersView extends ConsumerWidget {
  const CompositionBuildersView({this.selectedId, super.key});

  /// Id of the builder open in the detail pane, highlighted in the list.
  final String? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BuildersView(
      selectedId: selectedId,
      onEditMetadata: (item) => _editMetadata(context, ref, item),
      onCopy: (item) => _copyBuilder(context, ref, item),
    );
  }

  Future<void> _editMetadata(
    BuildContext context,
    WidgetRef ref,
    BuilderListItem item,
  ) async {
    Map<String, dynamic>? json;
    try {
      json = await ref.read(builderJsonProvider(item.id).future);
    } on Object {
      // Fall back to the list item's metadata when the detail load fails.
      json = null;
    }
    if (!context.mounted) return;
    final description = (json?['description']?.toString() ?? item.description)
        .trim();
    final template = json?['template'] is bool
        ? json!['template'] as bool
        : item.template;
    final tagsRaw = json?['tags'];
    final tags = tagsRaw is List
        ? tagsRaw.map((e) => e.toString()).toList()
        : item.tags;

    final changed = await ResourceMetadataEditorSheet.show(
      context,
      metadata: ResourceMetadata(
        kind: ResourceKind.builders,
        id: item.id,
        name: item.name,
        description: description,
        template: template,
        tags: tags,
      ),
    );
    if (changed && context.mounted) {
      ref
        ..invalidate(buildersProvider)
        ..invalidate(builderJsonProvider(item.id));
    }
  }

  Future<void> _copyBuilder(
    BuildContext context,
    WidgetRef ref,
    BuilderListItem item,
  ) async {
    final name = await promptResourceName(
      context,
      title: 'Copy Builder',
      actionLabel: 'Copy',
      initialValue: '${item.name} copy',
    );
    if (name == null || !context.mounted) return;
    final repository = ref.read(resourceManagementRepositoryProvider);
    if (repository == null) {
      AppSnackBar.show(
        context,
        'Not authenticated',
        tone: AppSnackBarTone.error,
      );
      return;
    }
    final result = await repository.copy(
      kind: ResourceKind.builders,
      id: item.id,
      name: name,
    );
    if (!context.mounted) return;
    result.fold(
      (failure) => AppSnackBar.show(
        context,
        failure.displayMessage,
        tone: AppSnackBarTone.error,
      ),
      (_) {
        ref.invalidate(buildersProvider);
        AppSnackBar.show(
          context,
          'Created $name',
          tone: AppSnackBarTone.success,
        );
      },
    );
  }
}
