import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/core/network/refresh_in_place.dart';
import 'package:komodo_go/features/notifications/data/models/update_detail.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/notifications/data/repositories/notifications_repository.dart';
import 'package:komodo_go/features/notifications/presentation/providers/notification_filters_provider.dart';
import 'package:komodo_go/shared/resources/providers/resource_activity_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'updates_provider.g.dart';

class UpdatesState {
  const UpdatesState({
    required this.items,
    required this.nextPage,
    this.isLoadingMore = false,
    this.loadMoreFailure,
    this.loadedPages = 1,
  });

  final List<UpdateListItem> items;
  final int? nextPage;
  final bool isLoadingMore;

  /// Why the last attempt to load the next page failed.
  final Failure? loadMoreFailure;

  /// Number of pages merged into [items] (1 after the first page).
  final int loadedPages;

  /// Clears [loadMoreFailure] unless a new one is given.
  UpdatesState copyWith({
    List<UpdateListItem>? items,
    int? nextPage,
    bool? isLoadingMore,
    Failure? loadMoreFailure,
    int? loadedPages,
  }) {
    return UpdatesState(
      items: items ?? this.items,
      nextPage: nextPage ?? this.nextPage,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreFailure: loadMoreFailure,
      loadedPages: loadedPages ?? this.loadedPages,
    );
  }
}

/// Appends [incoming] to [existing], dropping items whose id is already
/// present (first occurrence wins). Used by paginated providers so a page 0
/// merge followed by load-more never shows a row twice.
List<T> appendDedupedById<T>(
  List<T> existing,
  List<T> incoming,
  String Function(T item) idOf,
) {
  final seen = <String>{};
  final result = <T>[];
  for (final item in [...existing, ...incoming]) {
    if (seen.add(idOf(item))) result.add(item);
  }
  return result;
}

/// Merges a fresh first page into [current] for a quiet refresh: fresh items
/// first, then the loaded ones that are not on it.
///
/// With [filtered], items missing from the page they belong to are dropped:
/// they stopped matching (for example a running update that finished).
UpdatesState _mergeFirstPage(
  UpdatesState current,
  UpdatesPage page, {
  bool filtered = false,
}) {
  final loadedMore = current.loadedPages > 1;
  final Iterable<UpdateListItem> kept;
  if (!filtered) {
    kept = current.items;
  } else if (!loadedMore || page.updates.isEmpty) {
    kept = const [];
  } else {
    final oldest = page.updates.last.startTs;
    kept = current.items.where((i) => i.startTs <= oldest);
  }
  return UpdatesState(
    items: appendDedupedById(page.updates, kept.toList(), (i) => i.id),
    // Keep the cursor once older pages were loaded.
    nextPage: loadedMore ? current.nextPage : page.nextPage,
    loadedPages: current.loadedPages,
  );
}

bool _sameUpdates(UpdatesState a, UpdatesState b) {
  if (a.nextPage != b.nextPage || a.items.length != b.items.length) {
    return false;
  }
  for (var i = 0; i < a.items.length; i++) {
    final x = a.items[i];
    final y = b.items[i];
    if (x.id != y.id || x.status != y.status || x.success != y.success) {
      return false;
    }
  }
  return true;
}

@riverpod
class Updates extends _$Updates {
  @override
  Future<UpdatesState> build() async {
    // Activity pulses merge a fresh first page in place (see pollRefresh)
    // instead of rebuilding, so loaded pagination is never discarded.
    ref.listen<int>(resourceAnyActivityProvider, (_, _) => pollRefresh());
    final repository = ref.watch(notificationsRepositoryProvider);
    if (repository == null) {
      return const UpdatesState(items: <UpdateListItem>[], nextPage: null);
    }

    final result = await repository.listUpdates(page: 0, hideNoOps: true);
    final page = unwrapOrThrow(result);
    return UpdatesState(items: page.updates, nextPage: page.nextPage);
  }

  /// Checks for changes in place: no loading state, no rebuild when nothing
  /// changed, and errors keep the shown data.
  Future<void> pollRefresh() async {
    final current = state.value;
    final repository = ref.read(notificationsRepositoryProvider);
    if (repository == null || state.isLoading) return;
    if (current == null) return refresh();
    if (current.isLoadingMore) return;
    await refreshInPlace<UpdatesState>(
      current: current,
      fetch: () async => _mergeFirstPage(
        current,
        unwrapOrThrow(
          await repository.listUpdates(page: 0, hideNoOps: true),
        ),
      ),
      apply: (value) {
        // A refresh or load-more that raced with this fetch owns the state.
        if (state.isLoading || !identical(state.value, current)) return;
        state = AsyncData(value);
      },
      // A success also has to clear an earlier refresh error.
      equals: (a, b) => !state.hasError && _sameUpdates(a, b),
      isMounted: () => ref.mounted,
    );
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Exception {
      // Ignore refresh errors.
    }
  }

  Future<void> fetchNextPage() async {
    final current = state.value;
    if (current == null) return;
    final nextPage = current.nextPage;
    if (nextPage == null) return;
    if (current.isLoadingMore) return;

    final repository = ref.read(notificationsRepositoryProvider);
    if (repository == null) return;

    state = AsyncValue.data(current.copyWith(isLoadingMore: true));

    final result = await repository.listUpdates(
      page: nextPage,
      hideNoOps: true,
    );
    if (!ref.mounted) return;
    state = result.fold(
      (failure) {
        return AsyncValue.data(current.copyWith(loadMoreFailure: failure));
      },
      (page) {
        return AsyncValue.data(
          UpdatesState(
            items: appendDedupedById(
              current.items,
              page.updates,
              (i) => i.id,
            ),
            nextPage: page.nextPage,
            loadedPages: current.loadedPages + 1,
          ),
        );
      },
    );
  }
}

/// Server-side filtered updates stream keyed by [UpdateFilters].
@riverpod
class FilteredUpdates extends _$FilteredUpdates {
  @override
  Future<UpdatesState> build(UpdateFilters filters) async {
    final repository = ref.watch(notificationsRepositoryProvider);
    if (repository == null) {
      final fallback =
          ref.read(updatesProvider).value?.items ?? const <UpdateListItem>[];
      return UpdatesState(items: filters.apply(fallback), nextPage: null);
    }

    final result = await repository.listUpdates(
      page: 0,
      query: filters.toApiQuery(),
      hideNoOps: true,
    );
    final page = unwrapOrThrow(result);
    return UpdatesState(items: page.updates, nextPage: page.nextPage);
  }

  /// Checks for changes in place: no loading state, no rebuild when nothing
  /// changed, and errors keep the shown data.
  Future<void> pollRefresh() async {
    final current = state.value;
    final repository = ref.read(notificationsRepositoryProvider);
    if (repository == null || state.isLoading) return;
    if (current == null) return refresh();
    if (current.isLoadingMore) return;
    await refreshInPlace<UpdatesState>(
      current: current,
      fetch: () async => _mergeFirstPage(
        current,
        unwrapOrThrow(
          await repository.listUpdates(
            page: 0,
            query: filters.toApiQuery(),
            hideNoOps: true,
          ),
        ),
        filtered: true,
      ),
      apply: (value) {
        // A refresh or load-more that raced with this fetch owns the state.
        if (state.isLoading || !identical(state.value, current)) return;
        state = AsyncData(value);
      },
      // A success also has to clear an earlier refresh error.
      equals: (a, b) => !state.hasError && _sameUpdates(a, b),
      isMounted: () => ref.mounted,
    );
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Exception {
      // Ignore refresh errors.
    }
  }

  Future<void> fetchNextPage() async {
    final current = state.value;
    if (current == null) return;
    final nextPage = current.nextPage;
    if (nextPage == null) return;
    if (current.isLoadingMore) return;

    final repository = ref.read(notificationsRepositoryProvider);
    if (repository == null) return;

    state = AsyncValue.data(current.copyWith(isLoadingMore: true));

    final result = await repository.listUpdates(
      page: nextPage,
      query: filters.toApiQuery(),
      hideNoOps: true,
    );
    if (!ref.mounted) return;
    state = result.fold(
      (failure) => AsyncValue.data(current.copyWith(loadMoreFailure: failure)),
      (page) => AsyncValue.data(
        UpdatesState(
          items: appendDedupedById(current.items, page.updates, (i) => i.id),
          nextPage: page.nextPage,
          loadedPages: current.loadedPages + 1,
        ),
      ),
    );
  }
}

@riverpod
Future<UpdateDetail?> updateDetail(Ref ref, String id) async {
  final repository = ref.watch(notificationsRepositoryProvider);
  if (repository == null || id.trim().isEmpty) return null;
  final result = await repository.getUpdate(id);
  return unwrapOrThrow(result);
}
