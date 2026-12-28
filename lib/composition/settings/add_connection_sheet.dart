import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/api/custom_header.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/theme/app_tokens.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/always_paste_context_menu.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/server_url_warning.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/auth/presentation/providers/connection_draft_provider.dart';
import 'package:komodo_go/features/auth/presentation/utils/connection_input.dart';
import 'package:komodo_go/features/auth/presentation/widgets/advanced_connection_settings_card.dart';
import 'package:komodo_go/features/auth/presentation/widgets/api_key_hint.dart';
import 'package:material_ui/material_ui.dart';

class AddConnectionSheet extends HookConsumerWidget {
  const AddConnectionSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (context) => const AddConnectionSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(connectionDraftProvider);
    final authNotifier = ref.read(authProvider.notifier);
    final draftNotifier = ref.read(connectionDraftProvider.notifier);
    final formKey = useMemoized(GlobalKey<FormState>.new);

    final connectionNameController = useTextEditingController(text: draft.name);
    final baseUrlController = useTextEditingController(text: draft.baseUrl);
    final apiKeyController = useTextEditingController(text: draft.apiKey);
    final apiSecretController = useTextEditingController(text: draft.apiSecret);
    final proxyAuthUsernameController = useTextEditingController(
      text: draft.proxyAuthUsername,
    );
    final proxyAuthPasswordController = useTextEditingController(
      text: draft.proxyAuthPassword,
    );

    final obscureSecret = useState(true);
    final obscureProxyAuthPassword = useState(true);
    final proxyAuthEnabled = useState(draft.proxyAuthEnabled);
    final customHeaders = useState<List<CustomHeader>>(draft.customHeaders);
    final showAdvancedConfig = useState(
      draft.proxyAuthEnabled ||
          draft.proxyAuthUsername.trim().isNotEmpty ||
          draft.proxyAuthPassword.trim().isNotEmpty ||
          draft.customHeaders.isNotEmpty,
    );

    // Once a submit failed, errors go away as the fields are filled.
    final attempted = useState(false);
    final isSaving = useState(false);
    final saveError = useState<Failure?>(null);

    useListenable(baseUrlController);

    useEffect(
      () {
        void syncDraft() {
          draftNotifier.update(
            name: connectionNameController.text,
            baseUrl: baseUrlController.text,
            apiKey: apiKeyController.text,
            apiSecret: apiSecretController.text,
            proxyAuthEnabled: proxyAuthEnabled.value,
            proxyAuthUsername: proxyAuthUsernameController.text,
            proxyAuthPassword: proxyAuthPasswordController.text,
            customHeaders: customHeaders.value,
          );
        }

        connectionNameController.addListener(syncDraft);
        baseUrlController.addListener(syncDraft);
        apiKeyController.addListener(syncDraft);
        apiSecretController.addListener(syncDraft);
        proxyAuthUsernameController.addListener(syncDraft);
        proxyAuthPasswordController.addListener(syncDraft);

        return () {
          connectionNameController.removeListener(syncDraft);
          baseUrlController.removeListener(syncDraft);
          apiKeyController.removeListener(syncDraft);
          apiSecretController.removeListener(syncDraft);
          proxyAuthUsernameController.removeListener(syncDraft);
          proxyAuthPasswordController.removeListener(syncDraft);
        };
      },
      [
        connectionNameController,
        baseUrlController,
        apiKeyController,
        apiSecretController,
        proxyAuthUsernameController,
        proxyAuthPasswordController,
      ],
    );

    Future<void> handleSave() async {
      if (isSaving.value) return;
      if (!(formKey.currentState?.validate() ?? false)) {
        attempted.value = true;
        return;
      }

      isSaving.value = true;
      saveError.value = null;
      final failure = await authNotifier.addConnection(
        name: connectionNameController.text,
        baseUrl: normalizeServerUrl(baseUrlController.text),
        apiKey: apiKeyController.text,
        apiSecret: apiSecretController.text,
        proxyAuthEnabled: proxyAuthEnabled.value,
        proxyAuthUsername: proxyAuthUsernameController.text,
        proxyAuthPassword: proxyAuthPasswordController.text,
        customHeaders: customHeaders.value,
      );

      if (failure == null) draftNotifier.reset();
      // Switching to the new connection usually removed this sheet already.
      if (!context.mounted) return;
      isSaving.value = false;
      saveError.value = failure;
      if (failure == null) Navigator.of(context).pop();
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
            constraints: const BoxConstraints(maxWidth: 400),
            child: Form(
              key: formKey,
              autovalidateMode: attempted.value
                  ? AutovalidateMode.onUserInteraction
                  : AutovalidateMode.disabled,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Add connection',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const Gap(AppSpacing.sm),
                  Text(
                    'Add another Komodo instance by providing its URL and API credentials.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const Gap(AppSpacing.lg),
                  const ApiKeyHint(),
                  const Gap(AppSpacing.lg),
                  if (saveError.value case final failure?) ...[
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.error.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            AppIcons.formError,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const Gap(AppSpacing.sm),
                          Expanded(
                            child: Text(
                              failure.displayMessage,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Gap(AppSpacing.lg),
                  ],
                  TextFormField(
                    controller: connectionNameController,
                    decoration: const InputDecoration(
                      labelText: 'Name (optional)',
                      hintText: 'Production',
                      prefixIcon: Icon(AppIcons.tag),
                    ),
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    enableInteractiveSelection: true,
                    contextMenuBuilder: alwaysPasteContextMenu,
                  ),
                  const Gap(AppSpacing.lg),
                  TextFormField(
                    controller: baseUrlController,
                    decoration: const InputDecoration(
                      labelText: 'Server URL',
                      hintText:
                          'https://komodo.example.com or http://100.64.0.5',
                      prefixIcon: Icon(AppIcons.server),
                    ),
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    enableInteractiveSelection: true,
                    contextMenuBuilder: alwaysPasteContextMenu,
                    validator: (value) {
                      final trimmed = normalizeServerUrl(value ?? '');
                      if (trimmed.isEmpty) {
                        return 'Please enter the server URL';
                      }
                      final uri = Uri.tryParse(trimmed);
                      if (uri == null ||
                          !uri.hasScheme ||
                          (uri.scheme != 'http' && uri.scheme != 'https') ||
                          uri.host.isEmpty) {
                        return 'Please enter a valid server URL';
                      }
                      return null;
                    },
                  ),
                  if (baseUrlController.text.trim().isNotEmpty) ...[
                    const Gap(AppSpacing.sm),
                    ServerUrlWarning(value: baseUrlController.text),
                  ],
                  const Gap(AppSpacing.lg),
                  TextFormField(
                    controller: apiKeyController,
                    onChanged: (value) {
                      final pair = splitKeySecret(value);
                      if (pair == null) return;
                      apiKeyController.text = pair.key;
                      apiSecretController.text = pair.secret;
                    },
                    decoration: const InputDecoration(
                      labelText: 'API Key',
                      prefixIcon: Icon(AppIcons.key),
                    ),
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    enableInteractiveSelection: true,
                    contextMenuBuilder: alwaysPasteContextMenu,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter your API key';
                      }
                      return null;
                    },
                  ),
                  const Gap(AppSpacing.lg),
                  TextFormField(
                    controller: apiSecretController,
                    decoration: InputDecoration(
                      labelText: 'API Secret',
                      prefixIcon: const Icon(AppIcons.lock),
                      suffixIcon: IconButton(
                        tooltip: obscureSecret.value
                            ? 'Show API secret'
                            : 'Hide API secret',
                        icon: Icon(
                          obscureSecret.value ? AppIcons.eye : AppIcons.eyeOff,
                        ),
                        onPressed: () {
                          obscureSecret.value = !obscureSecret.value;
                        },
                      ),
                    ),
                    obscureText: obscureSecret.value,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    enableInteractiveSelection: true,
                    contextMenuBuilder: alwaysPasteContextMenu,
                    onFieldSubmitted: (_) => handleSave(),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter your API secret';
                      }
                      return null;
                    },
                  ),
                  const Gap(AppSpacing.xl),
                  ConnectionAdvancedSettings(
                    expanded: showAdvancedConfig.value,
                    onToggle: () {
                      showAdvancedConfig.value = !showAdvancedConfig.value;
                    },
                    proxyAuthEnabled: proxyAuthEnabled.value,
                    onProxyAuthEnabledChanged: (value) {
                      proxyAuthEnabled.value = value;
                      draftNotifier.update(proxyAuthEnabled: value);
                    },
                    proxyAuthUsernameController: proxyAuthUsernameController,
                    proxyAuthPasswordController: proxyAuthPasswordController,
                    obscureProxyAuthPassword: obscureProxyAuthPassword,
                    customHeaders: customHeaders.value,
                    onCustomHeadersChanged: (headers) {
                      customHeaders.value = headers;
                      draftNotifier.update(customHeaders: headers);
                    },
                    onSubmitted: handleSave,
                  ),
                  const Gap(AppSpacing.xl),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: isSaving.value ? null : handleSave,
                      child: isSaving.value
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: AppInlineSkeleton(size: 20),
                            )
                          : const Text('Save'),
                    ),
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
