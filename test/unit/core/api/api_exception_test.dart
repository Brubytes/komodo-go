import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/api/api_exception.dart';

void main() {
  group('ApiException.fromDioException', () {
    test('maps auth redirects to a proxy guidance message', () {
      final requestOptions = RequestOptions(path: '/execute');
      final response = Response<dynamic>(
        requestOptions: requestOptions,
        statusCode: 302,
        statusMessage: 'Found',
        headers: Headers.fromMap(<String, List<String>>{
          'location': <String>['https://auth.example.com/auth/resource/abc'],
        }),
        data: '<html>redirect</html>',
      );

      final error = DioException(
        requestOptions: requestOptions,
        response: response,
        type: DioExceptionType.badResponse,
      );

      final exception = ApiException.fromDioException(error);

      expect(exception.statusCode, 302);
      expect(
        exception.message,
        contains('redirected to an authentication page'),
      );
      expect(exception.message, contains('/read, /write, and /execute'));
    });

    test('uses server error messages for non-redirect bad responses', () {
      final requestOptions = RequestOptions(path: '/read');
      final response = Response<dynamic>(
        requestOptions: requestOptions,
        statusCode: 400,
        statusMessage: 'Bad Request',
        data: <String, dynamic>{'message': 'Invalid payload'},
      );

      final error = DioException(
        requestOptions: requestOptions,
        response: response,
        type: DioExceptionType.badResponse,
      );

      final exception = ApiException.fromDioException(error);

      expect(exception.statusCode, 400);
      expect(exception.message, 'Invalid payload');
    });

    ApiException badResponse(Object? data) {
      final requestOptions = RequestOptions(path: '/read');
      return ApiException.fromDioException(
        DioException.badResponse(
          statusCode: 502,
          requestOptions: requestOptions,
          response: Response<dynamic>(
            requestOptions: requestOptions,
            statusCode: 502,
            statusMessage: 'Bad Gateway',
            data: data,
          ),
        ),
      );
    }

    test('reports the status instead of an HTML error page', () {
      expect(
        badResponse('<html><body>502 Bad Gateway</body></html>').message,
        'HTTP 502 Bad Gateway',
      );
      expect(badResponse('upstream is down').message, 'upstream is down');
    });

    test('explains failed TLS handshakes', () {
      String message(String cause) => ApiException.fromDioException(
        DioException(
          requestOptions: RequestOptions(path: '/read'),
          error: cause,
        ),
      ).message;

      expect(
        message('HandshakeException: WRONG_VERSION_NUMBER(tls_record.cc:242)'),
        contains('http://'),
      );
      expect(
        message('HandshakeException: CERTIFICATE_VERIFY_FAILED: self signed'),
        contains('does not trust'),
      );
    });
  });
}
