import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/async/async_value_x.dart';
import 'package:komodo_go/core/connections/connection_profile.dart';
import 'package:komodo_go/core/demo/demo_config.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/core/providers/connections_provider.dart';
import 'package:komodo_go/core/providers/onboarding_provider.dart';
import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/ui/app_motion.dart';
import 'package:komodo_go/core/widgets/always_paste_context_menu.dart';
import 'package:komodo_go/core/widgets/dialogs/confirm_destructive_dialog.dart';
import 'package:komodo_go/core/widgets/loading/app_skeleton.dart';
import 'package:komodo_go/core/widgets/server_url_warning.dart';
import 'package:komodo_go/features/auth/data/models/auth_state.dart';
import 'package:komodo_go/features/auth/presentation/providers/auth_provider.dart';
import 'package:komodo_go/features/auth/presentation/providers/connection_draft_provider.dart';
import 'package:komodo_go/features/auth/presentation/utils/connection_input.dart';
import 'package:komodo_go/features/auth/presentation/widgets/advanced_connection_settings_card.dart';
import 'package:komodo_go/features/auth/presentation/widgets/api_key_hint.dart';
import 'package:komodo_go/features/auth/presentation/widgets/edit_connection_sheet.dart';
import 'package:material_ui/material_ui.dart';

/// Login screen for entering Komodo API credentials.
class LoginView extends HookConsumerWidget {
  const LoginView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final connectionsAsync = ref.watch(connectionsProvider);
    final selectedConnection = useState<ConnectionProfile?>(null);
    final showSelectionError = useState(true);
    final demo = connectionsAsync.value?.connections
        .where(isDemoConnection)
        .firstOrNull;

    Future<void> select(ConnectionProfile connection) async {
      showSelectionError.value = true;
      selectedConnection.value = connection;
      await ref.read(authProvider.notifier).selectConnection(connection.id);
    }

    ref.listen(authProvider, (previous, next) {
      final nextState = next.value;
      if (nextState is AuthStateAuthenticated) {
        ref.read(connectionDraftProvider.notifier).reset();
        unawaited(ref.read(onboardingProvider.notifier).markCompleted());
      }
    });

    Future<void> showConnectionActions(ConnectionProfile connection) async {
      final action = await showModalBottomSheet<_ConnectionAction>(
        context: context,
        useSafeArea: true,
        useRootNavigator: true,
        showDragHandle: true,
        sheetAnimationStyle: AppMotion.sheetStyle(context),
        builder: (context) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(AppIcons.edit),
              title: const Text('Edit'),
              onTap: () => Navigator.of(context).pop(_ConnectionAction.edit),
            ),
            ListTile(
              leading: const Icon(AppIcons.delete),
              title: const Text('Delete'),
              textColor: Theme.of(context).colorScheme.error,
              iconColor: Theme.of(context).colorScheme.error,
              onTap: () => Navigator.of(context).pop(_ConnectionAction.delete),
            ),
            const Gap(8),
          ],
        ),
      );

      if (!context.mounted) {
        return;
      }

      if (action == null) {
        return;
      }

      switch (action) {
        case _ConnectionAction.edit:
          await EditConnectionSheet.show(context, connection: connection);
        case _ConnectionAction.delete:
          final confirmed = await confirmDestructive(
            context,
            title: 'Delete connection',
            message: 'Remove "${connection.name}"?',
            confirmLabel: 'Delete',
          );

          if (!context.mounted) return;
          if (confirmed) {
            await ref
                .read(connectionsProvider.notifier)
                .deleteConnection(connection.id);
          }
      }
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Logo/Title
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        width: 2,
                      ),
                    ),
                    child: Image.asset(
                      'assets/komodo-go-logo_circle_small.png',
                      width: 88,
                      height: 88,
                      cacheWidth: (88 * MediaQuery.devicePixelRatioOf(context))
                          .round(),
                      cacheHeight: (88 * MediaQuery.devicePixelRatioOf(context))
                          .round(),
                    ),
                  ),
                  const Gap(16),
                  RichText(
                    textAlign: TextAlign.center,
                    text: TextSpan(
                      style: Theme.of(context).textTheme.headlineLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                      children: const [
                        TextSpan(text: 'Komodo '),
                        TextSpan(
                          text: 'Go',
                          style: TextStyle(fontStyle: FontStyle.italic),
                        ),
                      ],
                    ),
                  ),
                  const Gap(32),
                  // Existing connections
                  connectionsAsync.whenStale(
                    data: (connectionsState) {
                      final connections = connectionsState.connections
                          .where((profile) => !isDemoConnection(profile))
                          .toList();
                      if (connections.isEmpty) {
                        return const SizedBox.shrink();
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Saved connections',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const Gap(8),
                          Card(
                            margin: EdgeInsets.zero,
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                for (final connection in connections)
                                  ListTile(
                                    title: Text(connection.name),
                                    subtitle: Text(connection.baseUrl),
                                    leading: Icon(
                                      AppIcons.server,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                    ),
                                    onTap: authState.isLoading
                                        ? null
                                        : () => select(connection),
                                    onLongPress: authState.isLoading
                                        ? null
                                        : () => showConnectionActions(
                                            connection,
                                          ),
                                    trailing:
                                        authState.isLoading &&
                                            selectedConnection.value?.id ==
                                                connection.id
                                        ? const SizedBox.square(
                                            dimension: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : null,
                                  ),
                              ],
                            ),
                          ),
                          const Gap(12),
                        ],
                      );
                    },
                    loading: () => const SizedBox.shrink(),
                    error: (error, stackTrace) => const _InlineErrorCard(
                      title: 'Saved connections unavailable',
                      message: 'The saved connection list could not be loaded. Restart the app and try again.',
                    ),
                  ),

                  // Error message
                  if (showSelectionError.value && !authState.isLoading)
                    if (_authErrorMessage(authState) case final message?) ...[
                      _InlineErrorCard(
                        title: selectedConnection.value == null
                            ? 'Connection failed'
                            : 'Could not connect to ${selectedConnection.value!.name}',
                        message: message,
                        actionLabel:
                            selectedConnection.value?.id == demoConnectionId ||
                                selectedConnection.value == null
                            ? null
                            : 'Edit credentials',
                        onAction: selectedConnection.value == null
                            ? null
                            : () => EditConnectionSheet.show(
                                context,
                                connection: selectedConnection.value!,
                              ),
                      ),
                      const Gap(16),
                    ],

                  FilledButton(
                    key: const Key('login_connect'),
                    onPressed: authState.isLoading
                        ? null
                        : () {
                            showSelectionError.value = false;
                            selectedConnection.value = null;
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const _ConnectionSetupPage(),
                              ),
                            );
                          },
                    child: const Text('Connect to Komodo'),
                  ),
                  if (demo != null) ...[
                    const Gap(12),
                    OutlinedButton(
                      onPressed: authState.isLoading
                          ? null
                          : () => select(demo),
                      child:
                          authState.isLoading &&
                              selectedConnection.value?.id == demo.id
                          ? const AppInlineSkeleton(size: 20)
                          : const Text('Explore demo'),
                    ),
                    const Gap(8),
                    Text(
                      'Sample data on this device. No credentials needed.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectionSetupPage extends HookConsumerWidget {
  const _ConnectionSetupPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final submitted = useState(false);
    // Once a submit failed, errors go away as the fields are filled.
    final attempted = useState(false);
    final scroll = useScrollController();
    final draft = ref.watch(connectionDraftProvider);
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
    final showAdvancedConfig = useState(
      draft.proxyAuthEnabled ||
          draft.proxyAuthUsername.trim().isNotEmpty ||
          draft.proxyAuthPassword.trim().isNotEmpty ||
          draft.customHeaders.isNotEmpty,
    );

    useListenable(baseUrlController);

    useEffect(
      () {
        void syncDraft() {
          draftNotifier.update(
            name: connectionNameController.text,
            baseUrl: baseUrlController.text,
            apiKey: apiKeyController.text,
            apiSecret: apiSecretController.text,
            proxyAuthUsername: proxyAuthUsernameController.text,
            proxyAuthPassword: proxyAuthPasswordController.text,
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

    Future<void> handleLogin() async {
      if (ref.read(authProvider).isLoading) return;
      if (formKey.currentState?.validate() ?? false) {
        FocusScope.of(context).unfocus();
        submitted.value = true;
        await ref
            .read(authProvider.notifier)
            .login(
              name: connectionNameController.text,
              baseUrl: normalizeServerUrl(baseUrlController.text),
              apiKey: apiKeyController.text,
              apiSecret: apiSecretController.text,
              proxyAuthEnabled: draft.proxyAuthEnabled,
              proxyAuthUsername: proxyAuthUsernameController.text,
              proxyAuthPassword: proxyAuthPasswordController.text,
              customHeaders: draft.customHeaders,
            );
        // Keep feedback and the retry button in view after the form grows.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted &&
              scroll.hasClients &&
              _authErrorMessage(ref.read(authProvider)) != null) {
            scroll.jumpTo(scroll.position.maxScrollExtent);
          }
        });
      } else {
        attempted.value = true;
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Connect to Komodo')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            controller: scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: formKey,
                autovalidateMode: attempted.value
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Server URL
                    TextFormField(
                      key: const Key('login_serverUrl'),
                      controller: baseUrlController,
                      decoration: const InputDecoration(
                        labelText: 'Server URL',
                        hintText: 'https://komodo.example.com',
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
                        final hasValidScheme =
                            uri != null &&
                            (uri.scheme == 'http' || uri.scheme == 'https');
                        final hasHost = uri != null && uri.host.isNotEmpty;

                        if (!hasValidScheme || !hasHost) {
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

                    // API Key
                    TextFormField(
                      key: const Key('login_apiKey'),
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
                        if (value == null || value.isEmpty) {
                          return 'Please enter your API key';
                        }
                        return null;
                      },
                    ),
                    const Gap(16),

                    // API Secret
                    TextFormField(
                      key: const Key('login_apiSecret'),
                      controller: apiSecretController,
                      decoration: InputDecoration(
                        labelText: 'API Secret',
                        prefixIcon: const Icon(AppIcons.lock),
                        suffixIcon: IconButton(
                          tooltip: obscureSecret.value
                              ? 'Show API secret'
                              : 'Hide API secret',
                          icon: Icon(
                            obscureSecret.value
                                ? AppIcons.eye
                                : AppIcons.eyeOff,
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
                        if (value == null || value.isEmpty) {
                          return 'Please enter your API secret';
                        }
                        return null;
                      },
                    ),
                    const Gap(4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (context) => AlertDialog(
                            content: const SingleChildScrollView(
                              child: ApiKeyHint(),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        ),
                        child: const Text('Where do I get a key?'),
                      ),
                    ),
                    const Gap(8),
                    // Connection name (optional)
                    TextFormField(
                      controller: connectionNameController,
                      decoration: const InputDecoration(
                        labelText: 'Name (optional)',
                        helperText: 'Defaults to the server host',
                        hintText: 'Production',
                        prefixIcon: Icon(AppIcons.tag),
                      ),
                      textInputAction: TextInputAction.done,
                      autocorrect: false,
                      enableInteractiveSelection: true,
                      contextMenuBuilder: alwaysPasteContextMenu,
                    ),
                    const Gap(16),

                    ConnectionAdvancedSettings(
                      expanded: showAdvancedConfig.value,
                      onToggle: () {
                        showAdvancedConfig.value = !showAdvancedConfig.value;
                      },
                      proxyAuthEnabled: draft.proxyAuthEnabled,
                      onProxyAuthEnabledChanged: (value) {
                        draftNotifier.update(proxyAuthEnabled: value);
                      },
                      proxyAuthUsernameController: proxyAuthUsernameController,
                      proxyAuthPasswordController: proxyAuthPasswordController,
                      obscureProxyAuthPassword: obscureProxyAuthPassword,
                      customHeaders: draft.customHeaders,
                      onCustomHeadersChanged: (headers) {
                        draftNotifier.update(customHeaders: headers);
                      },
                      onSubmitted: handleLogin,
                    ),
                    const Gap(24),

                    if (submitted.value && !authState.isLoading)
                      if (_authErrorMessage(authState) case final message?) ...[
                        _InlineErrorCard(
                          title: 'Connection failed',
                          message: message,
                        ),
                        const Gap(12),
                      ],
                    // Save Button
                    FilledButton(
                      key: const Key('login_saveConnection'),
                      onPressed: authState.isLoading ? null : handleLogin,
                      child: authState.isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: AppInlineSkeleton(size: 20),
                            )
                          : const Text('Save connection'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String? _authErrorMessage(AsyncValue<AuthState> authState) {
  return authState.when(
    data: (state) => switch (state) {
      AuthStateError(:final failure) => failure.displayMessage,
      _ => null,
    },
    error: (error, stackTrace) => switch (error) {
      FailureException(:final failure) => failure.displayMessage,
      _ =>
        'The connection could not be opened because its saved data could not be read. '
            'Edit the connection and save its credentials again, then retry.',
    },
    loading: () => null,
  );
}

class _InlineErrorCard extends StatelessWidget {
  const _InlineErrorCard({
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.error.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(AppIcons.formError, color: colorScheme.error),
          const Gap(8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Gap(4),
                Text(message, style: TextStyle(color: colorScheme.error)),
                if (actionLabel case final label? when onAction != null) ...[
                  const Gap(4),
                  TextButton(
                    onPressed: onAction,
                    style: TextButton.styleFrom(
                      foregroundColor: colorScheme.error,
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text(label),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _ConnectionAction { edit, delete }
