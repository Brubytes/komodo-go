import 'package:komodo_go/core/providers/shared_preferences_provider.dart';
import 'package:komodo_go/core/review/app_review_driver.dart';
import 'package:komodo_go/core/review/app_review_service.dart';
import 'package:komodo_go/core/review/app_review_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_review_provider.g.dart';

@Riverpod(keepAlive: true)
AppReviewDriver appReviewDriver(Ref ref) => InAppReviewDriver();

@Riverpod(keepAlive: true)
AppReviewService appReviewService(Ref ref) {
  final driver = ref.watch(appReviewDriverProvider);
  final storage = SharedPreferencesAppReviewStorage(
    () => ref.read(sharedPreferencesProvider.future),
  );
  final service = AppReviewService(storage: storage, driver: driver);
  ref.onDispose(service.dispose);
  return service;
}
