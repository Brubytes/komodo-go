import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/core/network/refresh_in_place.dart';
import 'package:komodo_go/features/notifications/data/models/alert.dart';
import 'package:komodo_go/features/notifications/data/repositories/notifications_repository.dart';
import 'package:komodo_go/features/notifications/presentation/providers/notification_filters_provider.dart';
import 'package:komodo_go/features/notifications/presentation/providers/updates_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'alerts_provider.g.dart';

class AlertsState {
  const AlertsState({
    required this.items,
    required this.nextPage,
    this.isLoadingMore = false,
    this.loadMoreFailure,
    this.loadedPages = 1,
  });

  final List<Alert> items;
  final int? nextPage;
  final bool isLoadingMore;

  /// Why the last attempt to load the next page failed.
  final Failure? loadMoreFailure;

  /// Number of pages merged into [items] (1 after the first page).
  final int loadedPages;

  /// Clears [loadMoreFailure] unless a new one is given.
  AlertsState copyWith({
    List<Alert>? items,
    int? nextPage,
    bool? isLoadingMore,
    Failure? loadMoreFailure,
  }) {
    return AlertsState(
      items: items ?? this.items,
      nextPage: nextPage ?? this.nextPage,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreFailure: loadMoreFailure,
      loadedPages: loadedPages,
    );
  }
}

/// Merges a fresh first page into [current] for a quiet refresh. Loaded older
/// pages stay; alerts that left the first page (resolved meanwhile) go.
AlertsState _mergeFirstPage(
  AlertsState current,
  AlertsPage page,
  List<Alert> Function(List<Alert>) filter,
) {
  if (current.loadedPages == 1 || page.alerts.isEmpty) {
    return AlertsState(items: filter(page.alerts), nextPage: page.nextPage);
  }
  final oldest = page.alerts.last.ts;
  return AlertsState(
    items: filter(
      appendDedupedById(
        page.alerts,
        current.items.where((a) => a.ts <= oldest).toList(),
        (a) => a.id,
      ),
    ),
    nextPage: page.nextPage == null ? null : current.nextPage,
    loadedPages: page.nextPage == null ? 1 : current.loadedPages,
  );
}

bool _sameAlerts(AlertsState a, AlertsState b) {
  if (a.nextPage != b.nextPage || a.items.length != b.items.length) {
    return false;
  }
  for (var i = 0; i < a.items.length; i++) {
    final x = a.items[i];
    final y = b.items[i];
    if (x.id != y.id || x.resolved != y.resolved || x.level != y.level) {
      return false;
    }
  }
  return true;
}

@riverpod
class Alerts extends _$Alerts {
  static const _open = AlertFilters();

  @override
  Future<AlertsState> build() async {
    final repository = ref.watch(notificationsRepositoryProvider);
    if (repository == null) {
      return const AlertsState(items: <Alert>[], nextPage: null);
    }

    final result = await repository.listAlerts(
      page: 0,
      query: _open.toApiQuery(),
    );
    final page = unwrapOrThrow(result);
    return AlertsState(
      items: _open.apply(page.alerts),
      nextPage: page.nextPage,
    );
  }

  /// Checks for changes in place: no loading state, no rebuild when nothing
  /// changed, and errors keep the shown data.
  Future<void> pollRefresh() async {
    final current = state.value;
    final repository = ref.read(notificationsRepositoryProvider);
    if (repository == null || state.isLoading) return;
    if (current == null) return refresh();
    if (current.isLoadingMore) return;
    await refreshInPlace<AlertsState>(
      current: current,
      fetch: () async => _mergeFirstPage(
        current,
        unwrapOrThrow(
          await repository.listAlerts(page: 0, query: _open.toApiQuery()),
        ),
        _open.apply,
      ),
      apply: (value) {
        // A refresh or load-more that raced with this fetch owns the state.
        if (state.isLoading || !identical(state.value, current)) return;
        state = AsyncData(value);
      },
      // A success also has to clear an earlier refresh error.
      equals: (a, b) => !state.hasError && _sameAlerts(a, b),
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

    final result = await repository.listAlerts(
      page: nextPage,
      query: _open.toApiQuery(),
    );
    if (!ref.mounted) return;
    state = result.fold(
      (failure) {
        return AsyncValue.data(current.copyWith(loadMoreFailure: failure));
      },
      (page) {
        return AsyncValue.data(
          AlertsState(
            items: _open.apply(
              appendDedupedById(
                current.items,
                page.alerts,
                (a) => a.id,
              ),
            ),
            nextPage: page.nextPage,
            loadedPages: current.loadedPages + 1,
          ),
        );
      },
    );
  }
}

/// Server-side filtered alerts stream keyed by [AlertFilters].
@riverpod
class FilteredAlerts extends _$FilteredAlerts {
  @override
  Future<AlertsState> build(AlertFilters filters) async {
    final repository = ref.watch(notificationsRepositoryProvider);
    if (repository == null) {
      final fallback = ref.read(alertsProvider).value?.items ?? const <Alert>[];
      return AlertsState(items: filters.apply(fallback), nextPage: null);
    }

    final result = await repository.listAlerts(
      page: 0,
      query: filters.toApiQuery(),
    );
    final page = unwrapOrThrow(result);
    return AlertsState(
      items: filters.apply(page.alerts),
      nextPage: page.nextPage,
    );
  }

  /// Checks for changes in place: no loading state, no rebuild when nothing
  /// changed, and errors keep the shown data.
  Future<void> pollRefresh() async {
    final current = state.value;
    final repository = ref.read(notificationsRepositoryProvider);
    if (repository == null || state.isLoading) return;
    if (current == null) return refresh();
    if (current.isLoadingMore) return;
    await refreshInPlace<AlertsState>(
      current: current,
      fetch: () async => _mergeFirstPage(
        current,
        unwrapOrThrow(
          await repository.listAlerts(page: 0, query: filters.toApiQuery()),
        ),
        filters.apply,
      ),
      apply: (value) {
        // A refresh or load-more that raced with this fetch owns the state.
        if (state.isLoading || !identical(state.value, current)) return;
        state = AsyncData(value);
      },
      // A success also has to clear an earlier refresh error.
      equals: (a, b) => !state.hasError && _sameAlerts(a, b),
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

    final result = await repository.listAlerts(
      page: nextPage,
      query: filters.toApiQuery(),
    );
    if (!ref.mounted) return;
    state = result.fold(
      (failure) => AsyncValue.data(current.copyWith(loadMoreFailure: failure)),
      (page) => AsyncValue.data(
        AlertsState(
          items: filters.apply(
            appendDedupedById(current.items, page.alerts, (a) => a.id),
          ),
          nextPage: page.nextPage,
          loadedPages: current.loadedPages + 1,
        ),
      ),
    );
  }
}

/// Fetches a single alert by id via `GetAlert` (used as fallback when the
/// alert is not in the currently loaded list pages).
@riverpod
Future<Alert?> alertDetail(Ref ref, String alertId) async {
  final repository = ref.watch(notificationsRepositoryProvider);
  if (repository == null || alertId.trim().isEmpty) return null;
  final result = await repository.getAlert(alertId);
  return unwrapOrThrow(result);
}

/// Mutation actions for alerts (`CloseAlert`, `SendAlert`).
@riverpod
class AlertActions extends _$AlertActions {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  Future<bool> closeAlert(String id) async {
    final repository = ref.read(notificationsRepositoryProvider);
    if (repository == null) {
      state = AsyncValue.error('Not authenticated', StackTrace.current);
      return false;
    }

    state = const AsyncValue.loading();
    final result = await repository.closeAlert(id);
    if (!ref.mounted) return false;

    return result.fold(
      (failure) {
        state = AsyncValue.error(failure.displayMessage, StackTrace.current);
        return false;
      },
      (_) {
        state = const AsyncValue.data(null);
        ref
          ..invalidate(alertsProvider)
          ..invalidate(filteredAlertsProvider)
          ..invalidate(alertDetailProvider(id));
        return true;
      },
    );
  }

  Future<bool> sendAlert({
    required SeverityLevel level,
    required String message,
    String details = '',
    List<String> alerters = const <String>[],
  }) async {
    final repository = ref.read(notificationsRepositoryProvider);
    if (repository == null) {
      state = AsyncValue.error('Not authenticated', StackTrace.current);
      return false;
    }

    state = const AsyncValue.loading();
    final result = await repository.sendAlert(
      level: level,
      message: message,
      details: details,
      alerters: alerters,
    );
    if (!ref.mounted) return false;

    return result.fold(
      (failure) {
        state = AsyncValue.error(failure.displayMessage, StackTrace.current);
        return false;
      },
      (_) {
        state = const AsyncValue.data(null);
        ref
          ..invalidate(alertsProvider)
          ..invalidate(filteredAlertsProvider);
        return true;
      },
    );
  }
}
