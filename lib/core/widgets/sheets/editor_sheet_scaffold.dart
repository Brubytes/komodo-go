import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a modal bottom sheet configured for editors: scroll controlled,
/// safe-area aware, with a drag handle.
Future<T?> showEditorSheet<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool useRootNavigator = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: useRootNavigator,
    showDragHandle: true,
    builder: builder,
  );
}

/// Saves from inside an editor sheet, so a failed request keeps the input.
///
/// The submit callback returns null on success, which closes the sheet with
/// the result, or the error to show in it.
mixin EditorSheetSubmitMixin<W extends StatefulWidget> on State<W> {
  bool submitting = false;
  String? submitError;

  Future<void> submit<T>(T result, EditorSheetSubmit<T> onSubmit) async {
    if (submitting) return;
    setState(() {
      submitting = true;
      submitError = null;
    });
    final error = await onSubmit(result);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(result);
      return;
    }
    setState(() {
      submitting = false;
      submitError = error;
    });
  }
}

typedef EditorSheetSubmit<T> = Future<String?> Function(T result);

/// Shared layout for modal bottom-sheet editors.
///
/// Title row with Cancel (left) and Save (right), a scrollable body that
/// follows the keyboard, and a discard confirmation when [dirty].
class EditorSheetScaffold extends StatelessWidget {
  const EditorSheetScaffold({
    required this.title,
    required this.child,
    required this.onSave,
    super.key,
    this.saveLabel = 'Save',
    this.canSave = true,
    this.saving = false,
    this.dirty = false,
    this.error,
    this.onCancel,
  });

  final String title;
  final Widget child;

  /// Called when Save is pressed. Null disables the button.
  final VoidCallback? onSave;
  final String saveLabel;

  /// Save is disabled while false (e.g. form invalid).
  final bool canSave;
  final bool saving;

  /// When true, cancelling or dismissing asks to discard first.
  final bool dirty;

  /// Shown above the body, e.g. why saving failed.
  final String? error;

  /// Overrides the default cancel behaviour (pop the sheet).
  final VoidCallback? onCancel;

  Future<void> _cancel(BuildContext context) async {
    final navigator = Navigator.of(context);
    if (dirty) {
      final ok = await confirmDestructive(
        context,
        title: 'Discard changes?',
        message: 'Your unsaved edits will be lost.',
        confirmLabel: 'Discard',
      );
      if (!ok) return;
    }
    if (onCancel != null) {
      onCancel!();
    } else {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final enabled = canSave && !saving && onSave != null;

    return PopScope<Object?>(
      canPop: !dirty && !saving,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || saving) return;
        final navigator = Navigator.of(context);
        final ok = await confirmDestructive(
          context,
          title: 'Discard changes?',
          message: 'Your unsaved edits will be lost.',
          confirmLabel: 'Discard',
        );
        if (ok) navigator.pop(result);
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  0,
                  AppSpacing.sm,
                  AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: saving ? null : () => _cancel(context),
                      child: const Text('Cancel'),
                    ),
                    Expanded(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: enabled ? onSave : null,
                      child: saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(saveLabel),
                    ),
                  ],
                ),
              ),
              if (error case final message?)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.xs,
                  ),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      key: const ValueKey('editor_sheet_error'),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              Flexible(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
