import 'dart:async';

import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Sticky bar shown while a detail screen has unsaved edits.
///
/// Shows "N changes" (or [message]), a Discard button (confirmed through
/// [confirmDestructive]) and a Save button with a saving state.
class DetailUnsavedChangesBar extends StatelessWidget {
  const DetailUnsavedChangesBar({
    required this.onDiscard,
    required this.onSave,
    super.key,
    this.changeCount,
    this.message = 'Unsaved changes',
    this.saving = false,
    this.saveEnabled = true,
    this.confirmDiscard = true,
  });

  final VoidCallback onDiscard;
  final VoidCallback onSave;

  /// When > 0 the label reads "N changes" / "1 change".
  final int? changeCount;
  final String message;
  final bool saving;
  final bool saveEnabled;

  /// Ask for confirmation before invoking [onDiscard].
  final bool confirmDiscard;

  String get _label {
    final count = changeCount;
    if (count == null || count <= 0) return message;
    return count == 1 ? '1 change' : '$count changes';
  }

  Future<void> _handleDiscard(BuildContext context) async {
    if (saving) return;
    if (confirmDiscard) {
      final ok = await confirmDestructive(
        context,
        title: 'Discard changes?',
        message: 'Your unsaved edits will be lost.',
        confirmLabel: 'Discard',
      );
      if (!ok) return;
    }
    onDiscard();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      key: const ValueKey('detail_unsaved_changes_bar'),
      color: scheme.inverseSurface,
      elevation: 6,
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 6,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _label,
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onInverseSurface,
                ),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: scheme.onInverseSurface,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: saving ? null : () => _handleDiscard(context),
              child: const Text('Discard'),
            ),
            const SizedBox(width: AppSpacing.xs),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.secondary,
                foregroundColor: scheme.onSecondary,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: (saveEnabled && !saving) ? onSave : null,
              child: saving
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.onSecondary,
                      ),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks "Discard changes?" when the user navigates back while [dirty].
///
/// Because `PopScope(canPop: false)` disables Cupertino's built-in left-edge
/// swipe-back gesture, this also intercepts left-edge right-swipes while
/// [dirty] and triggers the same discard confirmation instead of letting the
/// gesture silently fall through to an inner `TabBarView`.
class UnsavedChangesGuard extends StatefulWidget {
  const UnsavedChangesGuard({
    required this.dirty,
    required this.child,
    super.key,
    this.title = 'Discard changes?',
    this.message = 'Your unsaved edits will be lost.',
    this.onDiscarded,
  });

  final bool dirty;
  final Widget child;
  final String title;
  final String message;

  /// Called after the user confirmed discarding, right before popping.
  final VoidCallback? onDiscarded;

  @override
  State<UnsavedChangesGuard> createState() => _UnsavedChangesGuardState();
}

class _UnsavedChangesGuardState extends State<UnsavedChangesGuard> {
  static const double _edgeSwipeWidth = 20;
  static const double _swipeTriggerDistance = 48;
  static const double _swipeTriggerVelocity = 250;

  bool _confirming = false;
  double _dragDistance = 0;

  Future<void> _confirmAndPop([Object? result]) async {
    if (_confirming || !mounted) return;
    _confirming = true;
    try {
      final navigator = Navigator.of(context);
      final ok = await confirmDestructive(
        context,
        title: widget.title,
        message: widget.message,
        confirmLabel: 'Discard',
      );
      if (!ok || !mounted) return;
      widget.onDiscarded?.call();
      navigator.pop(result);
    } finally {
      _confirming = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final canPopRoute = Navigator.maybeOf(context)?.canPop() ?? false;
    // Always keep `widget.child` at the same tree position so toggling
    // [dirty] never remounts (and resets) the guarded subtree.
    final guardBody = Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        if (widget.dirty && canPopRoute)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: _edgeSwipeWidth,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (_) => _dragDistance = 0,
              onHorizontalDragUpdate: (details) {
                _dragDistance += details.primaryDelta ?? 0;
              },
              onHorizontalDragEnd: (details) {
                final velocity = details.primaryVelocity ?? 0;
                if (_dragDistance >= _swipeTriggerDistance ||
                    velocity >= _swipeTriggerVelocity) {
                  unawaited(_confirmAndPop());
                }
                _dragDistance = 0;
              },
              onHorizontalDragCancel: () => _dragDistance = 0,
            ),
          ),
      ],
    );

    return PopScope<Object?>(
      canPop: !widget.dirty,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_confirmAndPop(result));
      },
      child: guardBody,
    );
  }
}
