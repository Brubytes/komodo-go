import 'package:flutter/foundation.dart';
import 'package:komodo_go/core/api/custom_header.dart';
import 'package:komodo_go/core/api/proxy_auth.dart';
import 'package:komodo_go/core/connections/connection_profile.dart';
import 'package:komodo_go/core/connections/connections_store.dart';
import 'package:komodo_go/core/demo/demo_config.dart';
import 'package:komodo_go/core/onboarding/onboarding_storage.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/core/providers/shared_preferences_provider.dart';
import 'package:komodo_go/core/providers/storage_provider.dart';
import 'package:komodo_go/core/storage/secure_storage_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'connections_provider.g.dart';

class ConnectionsState {
  const ConnectionsState({
    required this.connections,
    required this.activeConnectionId,
    this.sessionRevision = 0,
  });

  final List<ConnectionProfile> connections;
  final String? activeConnectionId;

  /// Bumped when the active connection must be validated again although its id
  /// and address did not change (reconnect, new credentials).
  final int sessionRevision;

  /// Identifies the session. Edits that leave it unchanged (renames, changes
  /// to other connections) need no new validation.
  ({String? id, String? baseUrl, int revision}) get session => (
    id: activeConnectionId,
    baseUrl: activeConnection?.baseUrl,
    revision: sessionRevision,
  );

  ConnectionProfile? get activeConnection {
    final id = activeConnectionId;
    if (id == null) {
      return null;
    }
    for (final c in connections) {
      if (c.id == id) {
        return c;
      }
    }
    return null;
  }
}

ApiCredentials mergeConnectionCredentialsForUpdate({
  required ApiCredentials currentCredentials,
  required String baseUrl,
  String? apiKey,
  String? apiSecret,
  bool? proxyAuthEnabled,
  String? proxyAuthUsername,
  String? proxyAuthPassword,
  List<CustomHeader>? customHeaders,
}) {
  final nextApiKeyTrimmed = apiKey?.trim();
  final nextApiSecretTrimmed = apiSecret?.trim();
  final currentProxyAuth = currentCredentials.proxyAuth;
  final nextProxyAuthEnabled =
      proxyAuthEnabled ?? currentProxyAuth?.enabled ?? false;
  final nextProxyAuthUsernameTrimmed = proxyAuthUsername?.trim();
  final nextProxyAuthPasswordTrimmed = proxyAuthPassword?.trim();
  final effectiveProxyAuthUsername =
      nextProxyAuthUsernameTrimmed ?? currentProxyAuth?.username;
  final effectiveProxyAuthPassword =
      nextProxyAuthPasswordTrimmed ?? currentProxyAuth?.password;
  final nextCustomHeaders = customHeaders == null
      ? currentCredentials.customHeaders
      : sanitizeCustomHeaders(customHeaders);
  final hasKey = nextApiKeyTrimmed != null && nextApiKeyTrimmed.isNotEmpty;
  final hasSecret =
      nextApiSecretTrimmed != null && nextApiSecretTrimmed.isNotEmpty;
  final hasProxyAuthUsername =
      effectiveProxyAuthUsername != null &&
      effectiveProxyAuthUsername.isNotEmpty;
  final hasProxyAuthPassword =
      effectiveProxyAuthPassword != null &&
      effectiveProxyAuthPassword.isNotEmpty;

  return ApiCredentials(
    baseUrl: baseUrl,
    apiKey: hasKey ? nextApiKeyTrimmed : currentCredentials.apiKey,
    apiSecret: hasSecret ? nextApiSecretTrimmed : currentCredentials.apiSecret,
    proxyAuth: hasProxyAuthUsername && hasProxyAuthPassword
        ? ProxyAuthConfig(
            scheme: ProxyAuthScheme.basic,
            username: effectiveProxyAuthUsername,
            password: effectiveProxyAuthPassword,
            enabled: nextProxyAuthEnabled,
          )
        : null,
    customHeaders: nextCustomHeaders,
  );
}

bool _sameCredentials(ApiCredentials a, ApiCredentials b) =>
    a.baseUrl == b.baseUrl &&
    a.apiKey == b.apiKey &&
    a.apiSecret == b.apiSecret &&
    mapEquals(a.additionalHeaders(), b.additionalHeaders());

@riverpod
Future<ConnectionsStore> connectionsStore(Ref ref) async {
  final prefs = await ref.watch(sharedPreferencesProvider.future);
  return ConnectionsStore(
    prefs: prefs,
    secureStorage: ref.watch(secureStorageProvider),
  );
}

@Riverpod(keepAlive: true)
class Connections extends _$Connections {
  @override
  Future<ConnectionsState> build() async {
    final store = await ref.watch(connectionsStoreProvider.future);
    final prefs = await ref.watch(sharedPreferencesProvider.future);

    final connections = await store.listConnections();
    var activeId = await store.getActiveConnectionId();
    final hasChosenConnection = prefs.getBool(onboardingSeenKey) ?? false;

    // The demo is only ever opened by an explicit choice.
    if (activeId == null &&
        connections.length == 1 &&
        !isDemoConnection(connections.first) &&
        hasChosenConnection &&
        !store.isLoggedOut) {
      activeId = connections.first.id;
      await store.setActiveConnectionId(activeId);
    }

    return ConnectionsState(
      connections: connections,
      activeConnectionId: activeId,
      sessionRevision: _revision,
    );
  }

  int get _revision => state.value?.sessionRevision ?? 0;

  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }

  /// Activates [connectionId] and starts a new session, also when it is active
  /// already.
  Future<void> setActiveConnection(String connectionId) async {
    final store = await ref.read(connectionsStoreProvider.future);
    await store.setActiveConnectionId(connectionId);
    state = AsyncValue.data(
      ConnectionsState(
        connections: state.value?.connections ?? await store.listConnections(),
        activeConnectionId: connectionId,
        sessionRevision: _revision + 1,
      ),
    );
  }

  /// Leaves the active connection and remembers that this was on purpose, so
  /// the next app start does not connect automatically.
  Future<void> logOut() async {
    final store = await ref.read(connectionsStoreProvider.future);
    await store.markLoggedOut();
    await store.setActiveConnectionId(null);
    state = AsyncValue.data(
      ConnectionsState(
        connections: state.value?.connections ?? await store.listConnections(),
        activeConnectionId: null,
        sessionRevision: _revision + 1,
      ),
    );
  }

  Future<ConnectionProfile> addConnection({
    required String name,
    required ApiCredentials credentials,
  }) async {
    final store = await ref.read(connectionsStoreProvider.future);
    final profile = await store.addConnection(
      name: name,
      credentials: credentials,
    );
    await store.setActiveConnectionId(profile.id);
    final connections = await store.listConnections();
    state = AsyncValue.data(
      ConnectionsState(
        connections: connections,
        activeConnectionId: profile.id,
        sessionRevision: _revision,
      ),
    );
    return profile;
  }

  Future<void> renameConnection({
    required String connectionId,
    required String name,
  }) async {
    final store = await ref.read(connectionsStoreProvider.future);
    final connections = await store.listConnections();
    final current = connections.where((c) => c.id == connectionId).toList();
    if (current.isEmpty) {
      return;
    }
    await store.updateConnection(current.first.copyWith(name: name));
    state = AsyncValue.data(
      ConnectionsState(
        connections: await store.listConnections(),
        activeConnectionId: state.value?.activeConnectionId,
        sessionRevision: _revision,
      ),
    );
  }

  Future<void> deleteConnection(String connectionId) async {
    final store = await ref.read(connectionsStoreProvider.future);
    await store.deleteConnection(connectionId);
    state = AsyncValue.data(
      ConnectionsState(
        connections: await store.listConnections(),
        activeConnectionId: await store.getActiveConnectionId(),
        sessionRevision: _revision,
      ),
    );
  }

  Future<void> updateConnectionDetails({
    required String connectionId,
    String? name,
    String? baseUrl,
    String? apiKey,
    String? apiSecret,
    bool? proxyAuthEnabled,
    String? proxyAuthUsername,
    String? proxyAuthPassword,
    List<CustomHeader>? customHeaders,
  }) async {
    final store = await ref.read(connectionsStoreProvider.future);

    final connections = await store.listConnections();
    final matches = connections.where((c) => c.id == connectionId).toList();
    if (matches.isEmpty) {
      return;
    }

    final currentProfile = matches.first;
    final currentCredentials = await store.getCredentials(connectionId);

    final nextNameTrimmed = name?.trim();
    final nextName = (nextNameTrimmed == null || nextNameTrimmed.isEmpty)
        ? currentProfile.name
        : nextNameTrimmed;

    final nextBaseUrlTrimmed = baseUrl?.trim();
    final nextBaseUrl =
        (nextBaseUrlTrimmed == null || nextBaseUrlTrimmed.isEmpty)
        ? currentProfile.baseUrl
        : nextBaseUrlTrimmed;

    final updatedProfile = currentProfile.copyWith(
      name: nextName,
      baseUrl: nextBaseUrl,
    );

    await store.updateConnection(updatedProfile);

    var credentialsChanged = false;
    if (currentCredentials != null) {
      final mergedCredentials = mergeConnectionCredentialsForUpdate(
        currentCredentials: currentCredentials,
        baseUrl: nextBaseUrl,
        apiKey: apiKey,
        apiSecret: apiSecret,
        proxyAuthEnabled: proxyAuthEnabled,
        proxyAuthUsername: proxyAuthUsername,
        proxyAuthPassword: proxyAuthPassword,
        customHeaders: customHeaders,
      );
      await store.saveCredentials(connectionId, mergedCredentials);

      final active = ref.read(activeConnectionProvider);
      final usedCredentials = active?.connectionId == connectionId
          ? active!.credentials
          : currentCredentials;
      credentialsChanged = !_sameCredentials(
        usedCredentials,
        mergedCredentials,
      );
      // Keeping the instance keeps the HTTP client and all loaded data.
      final updatedCredentials = credentialsChanged
          ? mergedCredentials
          : usedCredentials;
      if (active?.connectionId == connectionId) {
        ref
            .read(activeConnectionProvider.notifier)
            .active = ActiveConnectionData(
          connectionId: connectionId,
          name: updatedProfile.name,
          credentials: updatedCredentials,
          coreVersion: active!.coreVersion,
        );
      }
    } else {
      final nextApiKeyTrimmed = apiKey?.trim();
      final nextApiSecretTrimmed = apiSecret?.trim();
      final nextProxyAuthEnabled = proxyAuthEnabled ?? false;
      final hasKey = nextApiKeyTrimmed != null && nextApiKeyTrimmed.isNotEmpty;
      final hasSecret =
          nextApiSecretTrimmed != null && nextApiSecretTrimmed.isNotEmpty;
      final nextProxyAuthUsernameTrimmed = proxyAuthUsername?.trim();
      final nextProxyAuthPasswordTrimmed = proxyAuthPassword?.trim();
      final hasProxyAuthUsername =
          nextProxyAuthUsernameTrimmed != null &&
          nextProxyAuthUsernameTrimmed.isNotEmpty;
      final hasProxyAuthPassword =
          nextProxyAuthPasswordTrimmed != null &&
          nextProxyAuthPasswordTrimmed.isNotEmpty;
      final nextCustomHeaders = customHeaders == null
          ? const <CustomHeader>[]
          : sanitizeCustomHeaders(customHeaders);

      if (!(hasKey && hasSecret)) {
        state = AsyncValue.data(
          ConnectionsState(
            connections: await store.listConnections(),
            activeConnectionId: state.value?.activeConnectionId,
            sessionRevision: _revision,
          ),
        );
        return;
      }

      await store.saveCredentials(
        connectionId,
        ApiCredentials(
          baseUrl: nextBaseUrl,
          apiKey: nextApiKeyTrimmed,
          apiSecret: nextApiSecretTrimmed,
          proxyAuth: hasProxyAuthUsername && hasProxyAuthPassword
              ? ProxyAuthConfig(
                  scheme: ProxyAuthScheme.basic,
                  username: nextProxyAuthUsernameTrimmed,
                  password: nextProxyAuthPasswordTrimmed,
                  enabled: nextProxyAuthEnabled,
                )
              : null,
          customHeaders: nextCustomHeaders,
        ),
      );
      credentialsChanged = true;
    }

    final isActive = state.value?.activeConnectionId == connectionId;
    state = AsyncValue.data(
      ConnectionsState(
        connections: await store.listConnections(),
        activeConnectionId: state.value?.activeConnectionId,
        sessionRevision: _revision + (isActive && credentialsChanged ? 1 : 0),
      ),
    );
  }
}
