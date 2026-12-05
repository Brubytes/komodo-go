import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_review/in_app_review.dart';

/// Platform adapter around the native store review sheet and store listing.
abstract interface class AppReviewDriver {
  bool get isSupportedPlatform;

  Future<bool> isAvailable();

  Future<void> requestReview();

  Future<bool> openStoreListing({required String appStoreId});
}

/// Default [AppReviewDriver] backed by `in_app_review`.
class InAppReviewDriver implements AppReviewDriver {
  InAppReviewDriver({InAppReview? instance})
    : _instance = instance ?? InAppReview.instance;

  final InAppReview _instance;

  @override
  bool get isSupportedPlatform =>
      !kIsWeb &&
      switch (defaultTargetPlatform) {
        TargetPlatform.iOS ||
        TargetPlatform.android ||
        TargetPlatform.macOS => true,
        TargetPlatform.fuchsia ||
        TargetPlatform.linux ||
        TargetPlatform.windows => false,
      };

  @override
  Future<bool> isAvailable() async {
    if (!isSupportedPlatform) return false;
    try {
      return await _instance.isAvailable();
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> requestReview() async {
    if (!isSupportedPlatform) return;
    try {
      await _instance.requestReview();
    } on MissingPluginException {
      // Ignore in environments without a platform plugin channel.
    } on PlatformException {
      // Native review requests are best-effort and must never surface errors.
    }
  }

  @override
  Future<bool> openStoreListing({required String appStoreId}) async {
    if (!isSupportedPlatform) return false;
    try {
      await _instance.openStoreListing(appStoreId: appStoreId);
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
