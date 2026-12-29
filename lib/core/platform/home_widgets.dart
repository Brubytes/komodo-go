import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/utils/debug_log.dart';

/// A connection as the Home Screen widgets need it.
@immutable
class HomeWidgetConnection {
  const HomeWidgetConnection({
    required this.id,
    required this.name,
    required this.isDemo,
    this.baseUrl,
    this.headers = const {},
  });

  final String id;
  final String name;

  /// The demo server only runs inside the app, so its widgets show samples.
  final bool isDemo;
  final String? baseUrl;

  /// Everything to send along: API key, secret and custom headers.
  final Map<String, String> headers;

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'isDemo': isDemo,
    'baseUrl': ?baseUrl,
    'headers': headers,
  };
}

/// A tap on a widget: the page to open, and on which connection.
@immutable
class HomeWidgetLink {
  const HomeWidgetLink({required this.route, this.connectionId});

  final String route;
  final String? connectionId;

  /// Reads a link from the platform. Other apps can send one too, so only
  /// known pages pass; a link never runs anything.
  static HomeWidgetLink? tryParse(Map<Object?, Object?>? raw) {
    final route = raw?['route'];
    if (route is! String) return null;
    final uri = Uri.tryParse(route);
    if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
    final path = uri.path;
    final allowed =
        path == '/' ||
        const [
          '/resources',
          '/notifications',
          '/settings',
        ].any((root) => path == root || path.startsWith('$root/'));
    if (!allowed || path.endsWith('/terminal')) return null;
    final connection = raw?['connection'];
    return HomeWidgetLink(
      route: route,
      connectionId: connection is String && connection.isNotEmpty
          ? connection
          : null,
    );
  }
}

/// The native Home Screen widgets (`ios/KomodoWidgets`,
/// `android/app/src/main/kotlin/.../widgets`). They read Komodo on their own;
/// the app hands them the connections and opens what is tapped.
class HomeWidgets {
  HomeWidgets({
    this.channel = const MethodChannel('app.komodo_go/widgets'),
    bool? supported,
  }) : supported =
           supported ??
           (!kIsWeb &&
               (defaultTargetPlatform == TargetPlatform.iOS ||
                   defaultTargetPlatform == TargetPlatform.android));

  final MethodChannel channel;
  final bool supported;

  /// Replaces what the widgets know. An empty list removes all credentials.
  Future<void> sync({
    required List<HomeWidgetConnection> connections,
    required String? activeId,
    required Set<String> dismissedUpdateIds,
  }) => _invoke<void>('sync', {
    'connections': [for (final c in connections) c.toMap()],
    'activeId': ?activeId,
    'dismissedUpdateIds': dismissedUpdateIds.toList(),
  });

  /// Lets all widgets read Komodo again.
  Future<void> reload() => _invoke<void>('reload');

  /// The tapped link that was not handled yet, once.
  Future<HomeWidgetLink?> takeLink() async => HomeWidgetLink.tryParse(
    await _invoke<Map<Object?, Object?>>('takeLink'),
  );

  /// Calls [onLink] when a widget is tapped; read it with [takeLink].
  void listen(void Function() onLink) {
    if (!supported) return;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'linkOpened') onLink();
    });
  }

  void dispose() {
    if (supported) channel.setMethodCallHandler(null);
  }

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    if (!supported) return null;
    try {
      return await channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugLog('$method failed', name: 'Widgets', error: e);
      return null;
    }
  }
}

final homeWidgetsProvider = Provider<HomeWidgets>((ref) {
  final widgets = HomeWidgets();
  ref.onDispose(widgets.dispose);
  return widgets;
});
