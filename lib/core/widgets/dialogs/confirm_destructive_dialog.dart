import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/connection_scope.dart';
import 'package:material_ui/material_ui.dart';

/// Shows a confirmation dialog and resolves to `true` when confirmed.
///
/// With [destructive] (default) the confirm button uses the error colors.
/// Pass `destructive: false` for neutral confirmations such as "Run action?".
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String dismissLabel = 'Cancel',
  bool destructive = true,
}) async {
  final connection = ConnectionScope.nameOf(context);
  final result = await showDialog<bool>(
    context: context,
    animationStyle: AppMotion.dialogStyle(context),
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (connection != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Connection · $connection',
                  style: Theme.of(dialogContext).textTheme.labelLarge
                      ?.copyWith(color: scheme.primary),
                ),
              ),
            Text(message),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dismissLabel),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  )
                : null,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}
