import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

/// Fetches fresh data and applies it only when it differs from [current].
///
/// Unlike `ref.invalidate`, an unchanged poll result causes no state change,
/// so watchers do not rebuild (and no loading -> data flicker). Fetch errors
/// are swallowed: the previous value stays and the next tick is the retry.
///
/// Returns `true` when [apply] was called.
Future<bool> refreshInPlace<T>({
  required T? current,
  required Future<T> Function() fetch,
  required void Function(T value) apply,
  bool Function(T a, T b)? equals,
  bool Function()? isMounted,
}) async {
  final T next;
  try {
    next = await fetch();
  } on Object {
    return false;
  }
  if (isMounted != null && !isMounted()) return false;
  if (current != null && (equals?.call(current, next) ?? current == next)) {
    return false;
  }
  apply(next);
  return true;
}

/// Element-wise list equality (elements compared with `==`).
bool listEq<T>(List<T> a, List<T> b) => listEquals(a, b);

/// Silent refreshes for a provider that loads its data with one [fetch].
///
/// Watchers only rebuild when the data changed, and never see a loading state.
// The base class of generated notifiers has no public name.
// ignore: invalid_use_of_internal_member
mixin QuietRefresh<T> on $AsyncNotifier<T> {
  /// Requests fresh data; null when signed out.
  Future<T>? fetch();

  /// Called after every successful silent refresh.
  @protected
  void onQuietRefresh(T value) {}

  /// Poll tick: a failure is ignored, the next tick is the retry.
  Future<void> pollRefresh() async {
    if (!state.isLoading) await _refresh();
  }

  /// The refresh every minute. A failure becomes a normal refresh, which
  /// retries and reports the error next to the data shown.
  Future<void> quietRefresh() async {
    final ref = this.ref;
    if (!state.isLoading && state.hasValue) {
      if (await _refresh() || !ref.mounted) return;
    }
    if (!state.isLoading) ref.invalidateSelf();
    try {
      await future;
    } on Object {
      // Reported through the state.
    }
  }

  /// Whether fresh data arrived.
  Future<bool> _refresh() async {
    // Belongs to this build: a connection switch meanwhile drops the answer.
    final ref = this.ref;
    final T next;
    try {
      final request = fetch();
      if (request == null) return true;
      next = await request;
    } on Object {
      return false;
    }
    // A refresh that started meanwhile owns the state.
    if (!ref.mounted || state.isLoading) return true;
    // A success also has to clear an earlier error.
    final value = state.value;
    if (state.hasError || value == null || !_same(value, next)) {
      state = AsyncData(next);
    }
    onQuietRefresh(next);
    return true;
  }

  static bool _same(Object? a, Object? b) =>
      a is List && b is List ? listEquals(a, b) : a == b;
}
