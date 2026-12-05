import 'dart:convert';

import 'package:komodo_go/core/review/app_review_policy.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistence boundary for [AppReviewMetrics].
abstract interface class AppReviewStorage {
  Future<AppReviewMetrics> load();

  Future<void> save(AppReviewMetrics metrics);
}

/// Stores [AppReviewMetrics] as JSON inside [SharedPreferences].
class SharedPreferencesAppReviewStorage implements AppReviewStorage {
  SharedPreferencesAppReviewStorage(this._loadPrefs);

  static const String storageKey = 'komodo_app_review_metrics_v1';

  final Future<SharedPreferences> Function() _loadPrefs;

  @override
  Future<AppReviewMetrics> load() async {
    try {
      final prefs = await _loadPrefs();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return AppReviewMetrics.empty;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return AppReviewMetrics.empty;
      return AppReviewMetrics.fromJson(decoded);
    } on Object {
      return AppReviewMetrics.empty;
    }
  }

  @override
  Future<void> save(AppReviewMetrics metrics) async {
    try {
      final prefs = await _loadPrefs();
      await prefs.setString(storageKey, jsonEncode(metrics.toJson()));
    } on Object {
      // Best-effort persistence: review tracking must never break app flows.
    }
  }
}
