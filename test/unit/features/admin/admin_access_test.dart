import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/features/admin/presentation/widgets/admin_access.dart';

void main() {
  test('auth and 403 failures count as missing admin rights', () {
    expect(
      isAdminPermissionError(const FailureException(Failure.auth())),
      isTrue,
    );
    expect(
      isAdminPermissionError(
        const FailureException(
          Failure.server(message: 'Forbidden', statusCode: 403),
        ),
      ),
      isTrue,
    );
  });

  test('other failures are not permission errors', () {
    expect(
      isAdminPermissionError(const FailureException(Failure.network())),
      isFalse,
    );
    expect(
      isAdminPermissionError(
        const FailureException(
          Failure.server(message: 'Database down', statusCode: 500),
        ),
      ),
      isFalse,
    );
    expect(isAdminPermissionError(Exception('x')), isFalse);
  });
}
