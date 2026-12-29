import Flutter
import WidgetKit

/// Connects the app with its widgets: hands them the connections and passes
/// taps on them to Dart. Channel `app.komodo_go/widgets`, see
/// `lib/core/platform/home_widgets.dart`.
final class WidgetBridge {
  static let shared = WidgetBridge()

  private var channel: FlutterMethodChannel?
  /// A tap that arrived before Dart asked for it (cold start).
  private var pendingLink: [String: String]?

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "app.komodo_go/widgets", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "sync":
        self?.sync(call.arguments as? [String: Any] ?? [:])
        result(nil)
      case "reload":
        WidgetCenter.shared.reloadAllTimelines()
        result(nil)
      case "takeLink":
        result(self?.pendingLink)
        self?.pendingLink = nil
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func open(_ url: URL) {
    guard url.scheme == "komodogo", url.host == "open",
      let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
    else { return }
    let link = items.reduce(into: [String: String]()) { $0[$1.name] = $1.value }
    pendingLink = link
    // Dart then takes the pending link; without a listener yet it waits.
    channel?.invokeMethod("linkOpened", arguments: nil)
  }

  private func sync(_ arguments: [String: Any]) {
    let list = arguments["connections"] as? [[String: Any]] ?? []
    var connections: [WidgetConnection] = []
    var credentials: [String: WidgetCredentials] = [:]
    for item in list {
      guard let id = item["id"] as? String, let name = item["name"] as? String else { continue }
      connections.append(
        WidgetConnection(id: id, name: name, isDemo: item["isDemo"] as? Bool ?? false))
      if let baseUrl = item["baseUrl"] as? String, let headers = item["headers"] as? [String: String] {
        credentials[id] = WidgetCredentials(baseUrl: baseUrl, headers: headers)
      }
    }
    WidgetStore.shared.save(
      connections: connections, activeId: arguments["activeId"] as? String,
      dismissedUpdateIds: arguments["dismissedUpdateIds"] as? [String] ?? [],
      credentials: credentials)
    WidgetCenter.shared.reloadAllTimelines()
  }
}
