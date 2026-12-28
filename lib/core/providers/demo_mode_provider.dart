import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/demo/demo_bootstrap.dart';
import 'package:komodo_go/core/demo/demo_config.dart';
import 'package:komodo_go/core/demo/demo_preferences.dart';
import 'package:komodo_go/core/providers/connections_provider.dart';
import 'package:komodo_go/core/providers/shared_preferences_provider.dart';

final demoModeProvider = AsyncNotifierProvider<DemoModeNotifier, bool>(
  DemoModeNotifier.new,
);

class DemoModeNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final prefs = await ref.watch(sharedPreferencesProvider.future);
    return prefs.getBool(demoEnabledKey) ?? true;
  }

  Future<void> setEnabled({required bool enabled}) async {
    final prefs = await ref.read(sharedPreferencesProvider.future);
    await prefs.setBool(demoEnabledKey, enabled);
    state = AsyncValue.data(enabled);

    final store = await ref.read(connectionsStoreProvider.future);
    final connections = await store.listConnections();
    final demoConnections = connections.where(isDemoConnection).toList();

    if (!enabled) {
      // Also clears the active connection if it was the demo.
      for (final connection in demoConnections) {
        await store.deleteConnection(connection.id);
      }
      await ref.read(connectionsProvider.notifier).reload();
      return;
    }

    if (demoAvailable) {
      await DemoBootstrap.ensureInitialized();
      await ref.read(connectionsProvider.notifier).reload();
    }
  }
}
