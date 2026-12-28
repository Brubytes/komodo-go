import 'package:dio/dio.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_exception.dart';
import 'package:komodo_go/core/api/parse_error.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/utils/debug_log.dart';

typedef ApiAction<T> = Future<T> Function();
typedef ApiExceptionMapper = Failure Function(ApiException error);
typedef DioExceptionMapper = Failure Function(DioException error);

Future<Either<Failure, T>> apiCall<T>(
  ApiAction<T> action, {
  ApiExceptionMapper? onApiException,
  DioExceptionMapper? onDioException,
  Failure Function(Object error)? onUnknown,
}) async {
  try {
    final result = await action();
    return Right(result);
  } on ApiException catch (e) {
    if (e.isTransient) return Left(Failure.network(message: e.message));
    if (onApiException != null) {
      return Left(onApiException(e));
    }
    if (e.isUnauthorized) {
      return const Left(Failure.auth());
    }
    return Left(Failure.server(message: e.message, statusCode: e.statusCode));
  } on DioException catch (e) {
    if (onDioException != null) {
      return Left(onDioException(e));
    }
    return const Left(
      Failure.network(
        message: 'Cannot reach the server. Check your connection and server address.',
      ),
    );
  } on Object catch (e) {
    if (e is Failure) {
      return Left(e);
    }
    final parseFailure = parseFailureFrom(e);
    if (parseFailure != null) {
      debugLog(
        'Unreadable response: ${parseFailure.displayMessage}',
        name: 'API',
        error: e,
      );
      return Left(parseFailure);
    }
    if (onUnknown != null) {
      return Left(onUnknown(e));
    }
    return Left(Failure.unknown(message: e.toString()));
  }
}
