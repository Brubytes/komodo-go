import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/app.dart';
import 'package:komodo_go/composition/resources/resource_name_resolver_provider.dart';
import 'package:komodo_go/composition/widgets/widget_config_app.dart';
import 'package:komodo_go/core/demo/demo_bootstrap.dart';
import 'package:komodo_go/core/error/provider_error.dart';
import 'package:komodo_go/core/platform/user_certificates.dart';
import 'package:komodo_go/core/syntax_highlight/app_syntax_highlight.dart';
import 'package:komodo_go/core/utils/debug_log.dart';
import 'package:komodo_go/shared/resources/providers/resource_name_resolver_provider.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Independent startup work runs concurrently instead of back to back.
  await Future.wait<void>([
    _optional('Syntax highlighting', AppSyntaxHighlight.ensureInitialized),
    _optional('Demo', DemoBootstrap.ensureInitialized),
    _optional('Certificates', UserCertificates.instance.load),
  ]);

  runApp(
    ProviderScope(
      retry: providerRetry,
      overrides: [
        resourceNameResolverProvider.overrideWith(
          (ref) => ref.watch(composedResourceNameResolverProvider),
        ),
      ],
      child: const KomodoApp(),
    ),
  );
}

/// Runs startup work the app can live without. A failure (keychain not
/// readable, no free port) must not leave the user on the launch screen.
Future<void> _optional(String name, Future<void> Function() start) async {
  try {
    await start();
  } on Object catch (e) {
    debugLog('$name is unavailable', name: 'Startup', error: e);
  }
}

/// The settings page of an Android widget, in its own small app.
@pragma('vm:entry-point')
void widgetConfigMain() => runWidgetConfigApp();
