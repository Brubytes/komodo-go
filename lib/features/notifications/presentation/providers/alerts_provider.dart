import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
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
  });

  final List<Alert> items;
  final int? nextPage;
  final bool isLoadingMore;

  AlertsState copyWith({
    List<Alert>? items,
    int? nextPage,
    bool? isLoadingMore,
  }) {
    return AlertsState(
      items: items ?? this.items,
      nextPage: nextPage ?? this.nextPage,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    );
  }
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
      (_) {
        return AsyncValue.data(current.copyWith(isLoadingMore: false));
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
      (_) => AsyncValue.data(current.copyWith(isLoadingMore: false)),
      (page) => AsyncValue.data(
        AlertsState(
          items: filters.apply(
            appendDedupedById(current.items, page.alerts, (a) => a.id),
          ),
          nextPage: page.nextPage,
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
