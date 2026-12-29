import Foundation
import Security

/// A saved Komodo connection as the widgets see it.
struct WidgetConnection: Codable, Hashable {
  var id: String
  var name: String
  /// The bundled demo has no server outside the app, so its widgets show
  /// sample data.
  var isDemo: Bool
}

struct WidgetCredentials: Codable, Hashable {
  var baseUrl: String
  /// API key, secret and the user's own proxy headers.
  var headers: [String: String]
}

/// What the app hands to its widgets. Metadata and cached results live in the
/// App Group, credentials in a Keychain item of the same group. The app's own
/// Keychain items stay private to the app.
struct WidgetStore {
  static let group = "group.com.brubytes.komodoGo"
  static let shared = WidgetStore()

  private struct Config: Codable {
    var connections: [WidgetConnection]
    var activeId: String?
    var dismissedUpdateIds: [String]
  }

  private var defaults: UserDefaults? { UserDefaults(suiteName: Self.group) }
  private var config: Config? { read("config") }

  var connections: [WidgetConnection] { config?.connections ?? [] }
  var dismissedUpdateIds: Set<String> { Set(config?.dismissedUpdateIds ?? []) }

  /// The connection with [id], or the one open in the app when no id is set.
  func connection(_ id: String?) -> WidgetConnection? {
    guard let config else { return nil }
    guard let id = id ?? config.activeId else { return nil }
    return config.connections.first { $0.id == id }
  }

  /// Replaces everything. An empty list (logged out) leaves nothing behind.
  func save(
    connections: [WidgetConnection], activeId: String?, dismissedUpdateIds: [String],
    credentials: [String: WidgetCredentials]
  ) {
    let previous = Set(self.connections.map(\.id))
    for id in previous where credentials[id] == nil { Keychain.delete(id) }
    for (id, value) in credentials where Keychain.read(id) != value { Keychain.write(id, value) }
    write(
      "config",
      Config(connections: connections, activeId: activeId, dismissedUpdateIds: dismissedUpdateIds))
    guard let defaults else { return }
    let kept = Set(connections.map(\.id))
    // "cache|<connection>|<kind>" and "run|<connection>/<action>".
    for key in defaults.dictionaryRepresentation().keys
    where key.hasPrefix("cache|") || key.hasPrefix("run|") {
      let id = key.split(omittingEmptySubsequences: false) { $0 == "|" || $0 == "/" }[1]
      if !kept.contains(String(id)) { defaults.removeObject(forKey: key) }
    }
  }

  func credentials(_ connectionId: String) -> WidgetCredentials? { Keychain.read(connectionId) }

  // MARK: Last known results

  struct Cached<Value: Codable>: Codable {
    var value: Value
    var date: Date
  }

  func cached<Value: Codable>(_ kind: String, _ connectionId: String) -> Cached<Value>? {
    read("cache|\(connectionId)|\(kind)")
  }

  func cache<Value: Codable>(_ value: Value, _ kind: String, _ connectionId: String, date: Date) {
    write("cache|\(connectionId)|\(kind)", Cached(value: value, date: date))
  }

  // MARK: Quick run

  func runState(_ id: String) -> RunState? { read("run|\(id)") }

  func setRunState(_ state: RunState?, _ id: String) {
    guard let state else {
      defaults?.removeObject(forKey: "run|\(id)")
      return
    }
    write("run|\(id)", state)
  }

  private func read<Value: Decodable>(_ key: String) -> Value? {
    defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
  }

  private func write<Value: Encodable>(_ key: String, _ value: Value) {
    if let data = try? JSONEncoder().encode(value) { defaults?.set(data, forKey: key) }
  }
}

private enum Keychain {
  private static func query(_ id: String) -> [CFString: Any] {
    [
      kSecClass: kSecClassGenericPassword,
      kSecAttrService: "komodo_widgets",
      kSecAttrAccount: id,
      // An App Group doubles as a Keychain access group.
      kSecAttrAccessGroup: WidgetStore.group,
      kSecUseDataProtectionKeychain: true,
    ]
  }

  static func read(_ id: String) -> WidgetCredentials? {
    var query = query(id)
    query[kSecReturnData] = true
    var result: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
      let data = result as? Data
    else { return nil }
    return try? JSONDecoder().decode(WidgetCredentials.self, from: data)
  }

  static func write(_ id: String, _ value: WidgetCredentials) {
    guard let data = try? JSONEncoder().encode(value) else { return }
    delete(id)
    var item = query(id)
    item[kSecValueData] = data
    // Widgets refresh while the phone is locked; never leaves this device.
    item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    let status = SecItemAdd(item as CFDictionary, nil)
    if status != errSecSuccess { NSLog("Widgets: could not save credentials (%d)", status) }
  }

  static func delete(_ id: String) { SecItemDelete(query(id) as CFDictionary) }
}
