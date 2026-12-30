import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/widgets/filters/tag_filter_sheet.dart';
import 'package:komodo_go/shared/resources/models/resource_batch.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:material_ui/material_ui.dart';

/// A resource-specific on/off filter (e.g. "Update available") shown as a chip
/// in the filters panel and as a removable chip in the active-filters row.
class ResourceToggleFilter<T> {
  const ResourceToggleFilter({
    required this.label,
    required this.activeLabel,
    required this.icon,
    required this.watchEnabled,
    required this.setEnabled,
    required this.matches,
    this.showCount = false,
  });

  /// Filter chip label in the filters panel.
  final String label;

  /// Label of the removable chip summarising the active filter.
  final String activeLabel;

  final IconData icon;

  /// Watches whether the filter is currently on.
  final bool Function(WidgetRef ref) watchEnabled;

  final void Function(WidgetRef ref, {required bool enabled}) setEnabled;

  /// Whether an item passes the filter while it is on.
  final bool Function(T item) matches;

  /// Whether to render the count of matching items on the filter chip.
  final bool showCount;
}

/// An extra action rendered inside a resource list's page-level overflow menu.
class ResourceListMenuAction {
  const ResourceListMenuAction({
    required this.label,
    required this.icon,
    required this.onSelected,
    this.enabled = true,
    this.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback onSelected;
  final bool enabled;
  final Key? key;
}

/// Per-resource configuration consumed by `ResourceListView<T>`.
///
/// Everything that differs between resource list screens lives here; the
/// shared view renders identical chrome and refresh/loading behaviour around
/// it.
class ResourceListConfig<T> {
  const ResourceListConfig({
    required this.kind,
    required this.title,
    required this.resourceName,
    required this.icon,
    required this.searchFieldKey,
    required this.skeletonTitle,
    required this.skeletonSubtitle,
    required this.skeletonChipLeft,
    required this.watchList,
    required this.watchTagOptions,
    required this.refreshList,
    required this.quietRefreshList,
    required this.invalidateList,
    required this.watchActionsState,
    required this.isTemplate,
    required this.tagsOf,
    required this.searchFieldsOf,
    required this.cardBuilder,
    required this.nameOf,
    required this.severityOf,
    this.skeletonChipRight,
    this.idOf,
    this.stateLabelOf,
    this.serverNameOf,
    this.updatedAtOf,
    this.batchItemOf,
    this.onCreate,
    this.extraFilters = const [],
    this.extraMenuActions,
    this.appBarBuilder,
    this.listHeaderBuilder,
    this.bottomBarBuilder,
    this.derivationKey,
    this.emptyStateHint,
  });

  /// Keys the shared filter providers.
  final ResourceKind kind;

  /// App bar title, e.g. `'Builds'`.
  final String title;

  /// Lowercase plural used in user-facing copy.
  final String resourceName;

  /// App bar and empty-state icon.
  final IconData icon;

  /// App bar mark color.

  /// Search `TextField` key. Must stay identical to the pre-refactor key.
  final Key searchFieldKey;

  /// Skeleton placeholder title.
  final String skeletonTitle;

  /// Skeleton placeholder subtitle.
  final String skeletonSubtitle;

  /// Left skeleton chip label.
  final String skeletonChipLeft;

  /// Right skeleton chip label; none when null.
  final String? skeletonChipRight;

  /// Watches the list provider.
  final AsyncValue<List<T>> Function(WidgetRef ref) watchList;

  /// Watches globally configured tag options for this list.
  final AsyncValue<List<TagOption>> Function(WidgetRef ref) watchTagOptions;

  /// Pull-to-refresh target.
  final Future<void> Function(WidgetRef ref) refreshList;

  /// Refresh every minute: silent, and without a rebuild for unchanged data.
  final Future<void> Function(WidgetRef ref) quietRefreshList;

  /// Error-state retry target.
  final void Function(WidgetRef ref) invalidateList;

  /// Watches the actions notifier that drives the busy overlay.
  final AsyncValue<void> Function(WidgetRef ref) watchActionsState;

  /// Whether the item is a template.
  final bool Function(T item) isTemplate;

  /// Raw tag values of the item.
  final List<String> Function(T item) tagsOf;

  /// Search haystack for the item.
  final List<String> Function(T item) searchFieldsOf;

  /// Builds the resource card, including navigation and action handling.
  final Widget Function(
    BuildContext context,
    WidgetRef ref,
    T item,
    List<String> displayTags,
  )
  cardBuilder;

  /// Display name, used as the sort tie-breaker.
  final String Function(T item) nameOf;

  /// Resource id, used to highlight the item open in a side-by-side detail
  /// pane. Null disables the highlight.
  final String Function(T item)? idOf;

  /// Severity bucket, see `ResourceSeverity`: 0 = needs attention
  /// (failed/unhealthy/dead/unreachable), 1 = warning (update available,
  /// restarting, building/pending, out of date), 2 = healthy/running,
  /// 3 = stopped/inactive/unknown.
  final int Function(T item) severityOf;

  /// State label used by the state filter chips. Null hides state filtering.
  final String Function(T item)? stateLabelOf;

  /// Server name used by the server filter chips. Null hides the filter.
  final String? Function(T item)? serverNameOf;

  /// Epoch timestamp for "Recently updated" sorting. Null hides that mode.
  final int Function(T item)? updatedAtOf;

  final ResourceBatchItem Function(T item)? batchItemOf;

  final void Function(BuildContext context)? onCreate;

  /// Resource-specific on/off filters, applied before search and sorting.
  final List<ResourceToggleFilter<T>> extraFilters;

  /// Optional resource-specific actions added to the page overflow menu.
  final List<ResourceListMenuAction> Function(
    BuildContext context,
    WidgetRef ref,
    List<T> loadedItems,
    List<T> filteredItems,
  )?
  extraMenuActions;

  /// Optional custom app bar (for example while selection mode is active).
  /// When null or returning null, the default `MainAppBar` is rendered.
  final PreferredSizeWidget? Function(
    BuildContext context,
    WidgetRef ref,
    List<T> loadedItems,
    List<T> filteredItems,
    Widget filterToggleButton,
  )?
  appBarBuilder;

  /// Optional widget rendered directly above the list items once data loads.
  final Widget? Function(
    BuildContext context,
    WidgetRef ref,
    List<T> loadedItems,
    List<T> filteredItems,
  )?
  listHeaderBuilder;

  /// Optional bottom bar rendered in the list scaffold (e.g. bulk actions).
  final Widget? Function(
    BuildContext context,
    WidgetRef ref,
    List<T> loadedItems,
    List<T> filteredItems,
  )?
  bottomBarBuilder;

  /// Changes whenever data captured by this config's callbacks changes (for
  /// example a server-name lookup used by [serverNameOf] or
  /// [searchFieldsOf]). The view re-filters and re-sorts when it changes;
  /// compared with `==`.
  final Object? derivationKey;

  /// Empty-state hint shown when no item exists and no filter is active.
  /// Defaults to a generic "create in the Komodo web interface" message.
  final String? emptyStateHint;
}
