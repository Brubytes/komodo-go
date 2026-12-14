import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/ui/app_snack_bar.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/segmented/app_segmented_control.dart';
import 'package:komodo_go/features/notifications/data/models/alert.dart';
import 'package:komodo_go/features/notifications/presentation/providers/alerts_provider.dart';
import 'package:material_ui/material_ui.dart';

/// Bottom sheet to trigger `SendAlert` with a custom level, message, and
/// optional details.
class SendAlertSheet extends HookConsumerWidget {
  const SendAlertSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (context) => const SendAlertSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formKey = useMemoized(GlobalKey<FormState>.new);
    final messageController = useTextEditingController();
    final detailsController = useTextEditingController();
    final level = useState(SeverityLevel.warning);
    final actionsState = ref.watch(alertActionsProvider);

    Future<void> handleSend() async {
      if (!(formKey.currentState?.validate() ?? false)) return;

      final ok = await ref
          .read(alertActionsProvider.notifier)
          .sendAlert(
            level: level.value,
            message: messageController.text.trim(),
            details: detailsController.text.trim(),
          );
      if (!context.mounted) return;
      if (ok) {
        Navigator.of(context).pop();
        AppSnackBar.show(
          context,
          'Custom alert sent',
          tone: AppSnackBarTone.success,
        );
        return;
      }

      final err = ref.read(alertActionsProvider).asError?.error;
      AppSnackBar.show(
        context,
        err != null ? 'Failed to send alert: $err' : 'Failed to send alert',
        tone: AppSnackBarTone.error,
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        top: 8,
        right: 24,
        bottom: 24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Send custom alert',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const Gap(AppSpacing.xs),
                  Text(
                    'Dispatches a custom alert to configured alerters.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const Gap(AppSpacing.lg),
                  AppSegmentedControl<SeverityLevel>(
                    key: const ValueKey('send_alert_level_selector'),
                    segments: const [
                      AppSegmentOption(value: SeverityLevel.ok, label: 'OK'),
                      AppSegmentOption(
                        value: SeverityLevel.warning,
                        label: 'Warning',
                      ),
                      AppSegmentOption(
                        value: SeverityLevel.critical,
                        label: 'Critical',
                      ),
                    ],
                    value: level.value,
                    onChanged: (next) => level.value = next,
                  ),
                  const Gap(AppSpacing.lg),
                  TextFormField(
                    key: const ValueKey('send_alert_message'),
                    controller: messageController,
                    decoration: const InputDecoration(
                      labelText: 'Message',
                      hintText: 'Brief alert summary',
                      prefixIcon: Icon(AppIcons.notifications),
                    ),
                    textInputAction: TextInputAction.next,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter a message';
                      }
                      return null;
                    },
                  ),
                  const Gap(AppSpacing.md),
                  TextFormField(
                    key: const ValueKey('send_alert_details'),
                    controller: detailsController,
                    decoration: const InputDecoration(
                      labelText: 'Details (optional)',
                      hintText: 'Additional context for recipients',
                      alignLabelWithHint: true,
                    ),
                    maxLines: 4,
                    minLines: 2,
                  ),
                  const Gap(AppSpacing.xl),
                  FilledButton.icon(
                    key: const ValueKey('send_alert_submit'),
                    onPressed: actionsState.isLoading ? null : handleSend,
                    icon: actionsState.isLoading
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: AppInlineSkeleton(size: 18),
                          )
                        : const Icon(AppIcons.send, size: 18),
                    label: const Text('Send alert'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
