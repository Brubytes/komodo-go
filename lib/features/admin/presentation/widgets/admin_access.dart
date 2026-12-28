import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/empty_state_view.dart';
import 'package:material_ui/material_ui.dart';

/// Whether [error] means the signed-in user lacks Komodo admin rights.
///
/// Admin-only reads answer 401/403 (or an "admin only" error message) for
/// non-admin users.
bool isAdminPermissionError(Object? error) {
  if (error is! FailureException) return false;
  return switch (error.failure) {
    AuthFailure() => true,
    ServerFailure(:final statusCode, :final message) =>
      statusCode == 401 || statusCode == 403 || _mentionsAdminOnly(message),
    _ => false,
  };
}

bool _mentionsAdminOnly(String message) {
  final lower = message.toLowerCase();
  return lower.contains('admin only') ||
      lower.contains('admin-only') ||
      lower.contains('not admin') ||
      lower.contains('must be admin');
}

/// Returns a "Requires Komodo admin" notice when [value] failed with a
/// permission error and has no cached data, otherwise `null`.
Widget? adminRequiredNoticeFor(AsyncValue<Object?> value) {
  if (value.hasValue || !value.hasError) return null;
  if (!isAdminPermissionError(value.error)) return null;
  return const AdminRequiredNotice();
}

class AdminRequiredNotice extends StatelessWidget {
  const AdminRequiredNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 32),
      child: EmptyStateView.inline(
        icon: AppIcons.lock,
        title: 'Requires Komodo admin',
        message:
            'Your account does not have admin rights on this Komodo Core. '
            'Ask an admin to grant access.',
      ),
    );
  }
}

/// Compact [OutlinedButton] for an action inside a row or card.
ButtonStyle compactActionButtonStyle({Color? color}) {
  return OutlinedButton.styleFrom(
    foregroundColor: color,
    visualDensity: VisualDensity.compact,
    padding: const EdgeInsets.symmetric(horizontal: 14),
  );
}
