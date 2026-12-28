import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/api/custom_header.dart';
import 'package:komodo_go/core/connections/connection_profile.dart';
import 'package:komodo_go/core/providers/connections_provider.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/always_paste_context_menu.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/server_url_warning.dart';
import 'package:komodo_go/features/auth/presentation/utils/connection_input.dart';
import 'package:komodo_go/features/auth/presentation/widgets/advanced_connection_settings_card.dart';
import 'package:komodo_go/features/auth/presentation/widgets/api_key_hint.dart';
import 'package:material_ui/material_ui.dart';

class EditConnectionSheet extends HookConsumerWidget {
  const EditConnectionSheet({
    required this.connection,
    super.key,
  });

  final ConnectionProfile connection;

  static Future<void> show(
    BuildContext context, {
    required ConnectionProfile connection,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (context) => EditConnectionSheet(connection: connection),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formKey = useMemoized(GlobalKey<FormState>.new);

    final nameController = useTextEditingController(text: connection.name);
    final baseUrlController = useTextEditingController(
      text: connection.baseUrl,
    );
    final apiKeyController = useTextEditingController();
    final apiSecretController = useTextEditingController();
    final proxyAuthUsernameController = useTextEditingController();
    final proxyAuthPasswordController = useTextEditingController();

    final obscureSecret = useState(true);
    final obscureProxyAuthPassword = useState(true);
    final showAdvancedConfig = useState(false);
    final proxyAuthEnabled = useState(false);
    final customHeaders = useState<List<CustomHeader>>(const []);
    // Once a submit failed, errors go away as the fields are filled.
    final attempted = useState(false);
    final isSaving = useState(false);
    final saveError = useState<String?>(null);
    final hasExistingCredentials = useState<bool?>(null);

    useListenable(baseUrlController);

    useEffect(() {
      Future<void> load() async {
        final store = await ref.read(connectionsStoreProvider.future);
        final creds = await store.getCredentials(connection.id);
        hasExistingCredentials.value = creds != null;
        if (creds == null) {
          return;
        }
        if (apiKeyController.text.isEmpty) {
          apiKeyController.text = creds.apiKey;
        }
        if (apiSecretController.text.isEmpty) {
          apiSecretController.text = creds.apiSecret;
        }
        if (proxyAuthUsernameController.text.isEmpty) {
          proxyAuthUsernameController.text = creds.proxyAuth?.username ?? '';
        }
        if (proxyAuthPasswordController.text.isEmpty) {
          proxyAuthPasswordController.text = creds.proxyAuth?.password ?? '';
        }
        proxyAuthEnabled.value = creds.proxyAuth?.enabled ?? false;
        customHeaders.value = creds.customHeaders;
        if ((proxyAuthEnabled.value ||
                proxyAuthUsernameController.text.trim().isNotEmpty ||
                proxyAuthPasswordController.text.trim().isNotEmpty ||
                creds.customHeaders.isNotEmpty) &&
            !showAdvancedConfig.value) {
          showAdvancedConfig.value = true;
        }
        if (baseUrlController.text.isEmpty ||
            baseUrlController.text == connection.baseUrl) {
          baseUrlController.text = creds.baseUrl;
        }
      }

      unawaited(load());
      return null;
    }, [connection.id]);

    Future<void> save() async {
      if (!(formKey.currentState?.validate() ?? false)) {
        attempted.value = true;
        return;
      }

      isSaving.value = true;
      saveError.value = null;
      try {
        await ref
            .read(connectionsProvider.notifier)
            .updateConnectionDetails(
              connectionId: connection.id,
              name: nameController.text,
              baseUrl: normalizeServerUrl(baseUrlController.text),
              apiKey: apiKeyController.text,
              apiSecret: apiSecretController.text,
              proxyAuthEnabled: proxyAuthEnabled.value,
              proxyAuthUsername: proxyAuthUsernameController.text,
              proxyAuthPassword: proxyAuthPasswordController.text,
              customHeaders: customHeaders.value,
            );

        if (!context.mounted) return;
        Navigator.of(context).pop();
      } on Exception catch (error) {
        if (context.mounted) {
          saveError.value = _credentialSaveErrorMessage(error);
        }
      } finally {
        if (context.mounted) {
          isSaving.value = false;
        }
      }
    }

    final canKeepCredentials = hasExistingCredentials.value ?? false;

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
                    'Edit connection',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const Gap(8),
                  Text(
                    'Update the connection details. You can leave API key/secret empty to keep the existing credentials.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const Gap(16),
                  const ApiKeyHint(),
                  const Gap(16),
                  TextFormField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Name (optional)',
                      prefixIcon: Icon(AppIcons.tag),
                    ),
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    enableInteractiveSelection: true,
                    contextMenuBuilder: alwaysPasteContextMenu,
                  ),
                  const Gap(16),
                  TextFormField(
                    controller: baseUrlController,
                    decoration: const InputDecoration(
                      labelText: 'Server URL',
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
                    const Gap(8),
                    ServerUrlWarning(value: baseUrlController.text),
                  ],
                  const Gap(16),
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
                      if (canKeepCredentials) {
                        return null;
                      }
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter your API key';
                      }
                      return null;
                    },
                  ),
                  const Gap(16),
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
                    validator: (value) {
                      if (canKeepCredentials) {
                        return null;
                      }
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter your API secret';
                      }
                      return null;
                    },
                  ),
                  const Gap(24),
                  ConnectionAdvancedSettings(
                    expanded: showAdvancedConfig.value,
                    onToggle: () {
                      showAdvancedConfig.value = !showAdvancedConfig.value;
                    },
                    proxyAuthEnabled: proxyAuthEnabled.value,
                    onProxyAuthEnabledChanged: (value) {
                      proxyAuthEnabled.value = value;
                    },
                    proxyAuthUsernameController: proxyAuthUsernameController,
                    proxyAuthPasswordController: proxyAuthPasswordController,
                    obscureProxyAuthPassword: obscureProxyAuthPassword,
                    customHeaders: customHeaders.value,
                    onCustomHeadersChanged: (headers) {
                      customHeaders.value = headers;
                    },
                    onSubmitted: save,
                  ),
                  const Gap(24),
                  if (saveError.value case final message?) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.error.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            AppIcons.formError,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const Gap(8),
                          Expanded(
                            child: Text(
                              message,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Gap(12),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: isSaving.value ? null : save,
                      child: isSaving.value
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: AppInlineSkeleton(size: 20),
                            )
                          : const Text('Save changes'),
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

String _credentialSaveErrorMessage(Exception error) {
  if (error is PlatformException) {
    return 'iOS could not update the credentials in Keychain. Retry saving. '
        'If the problem continues, delete this connection and add it again.';
  }
  return 'The credentials could not be saved securely. Retry saving. '
      'If the problem continues, delete this connection and add it again.';
}
