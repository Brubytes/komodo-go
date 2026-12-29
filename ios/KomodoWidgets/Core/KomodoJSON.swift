import Foundation

/// Lenient readers for Komodo responses, matching the Dart models: a missing
/// or odd field never fails the whole widget.
struct JSON {
  let raw: Any?

  init(_ raw: Any?) { self.raw = raw is NSNull ? nil : raw }

  init(data: Data) throws {
    self.init(try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]))
  }

  subscript(key: String) -> JSON { JSON((raw as? [String: Any])?[key]) }

  var string: String? { raw as? String }
  /// Trimmed, and nil when empty.
  var text: String? {
    let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return trimmed.isEmpty ? nil : trimmed
  }
  var bool: Bool { raw as? Bool ?? false }
  var double: Double? { (raw as? NSNumber)?.doubleValue }
  var array: [JSON] { (raw as? [Any])?.map(JSON.init) ?? [] }
  var object: [String: Any]? { raw as? [String: Any] }

  /// States are compared without case and underscores (`NotOk`, `not_ok`).
  var state: String {
    (text ?? "").lowercased().replacingOccurrences(of: "_", with: "")
  }

  /// Unix time in milliseconds or seconds; nil for "never".
  var date: Date? {
    guard let value = double, value > 0 else { return nil }
    return Date(timeIntervalSince1970: value >= 1_000_000_000_000 ? value / 1000 : value)
  }

  /// `id`, or Mongo's `_id.$oid`.
  var id: String { self["id"].text ?? self["_id"]["$oid"].text ?? self["_id"].text ?? "" }
}

enum ResourceType: String, Codable, CaseIterable {
  case system = "System"
  case server = "Server"
  case stack = "Stack"
  case deployment = "Deployment"
  case build = "Build"
  case repo = "Repo"
  case procedure = "Procedure"
  case action = "Action"
  case builder = "Builder"
  case alerter = "Alerter"
  case resourceSync = "ResourceSync"

  init?(wire: String?) {
    let key = (wire ?? "").lowercased().replacingOccurrences(of: "_", with: "")
    guard let match = Self.allCases.first(where: { $0.rawValue.lowercased() == key }) else {
      return nil
    }
    self = match
  }

  /// Name of the icon in the asset catalog, the same Lucide icon as in the app.
  var icon: String {
    switch self {
    case .server: "server"
    case .stack: "layers"
    case .deployment: "rocket"
    case .build: "hammer"
    case .repo: "folder-git"
    case .procedure: "route"
    case .action: "clapperboard"
    case .resourceSync: "folder-sync"
    case .system, .builder, .alerter: "triangle-alert"
    }
  }

  /// In-app route of a resource, or nil when it has no page of its own.
  func route(id: String, name: String? = nil) -> String? {
    let path: String? =
      switch self {
      case .server: "/resources/servers"
      case .stack: "/resources/stacks"
      case .deployment: "/resources/deployments"
      case .build: "/resources/builds"
      case .repo: "/resources/repos"
      case .procedure: "/resources/procedures"
      case .action: "/resources/actions"
      case .resourceSync: "/resources/syncs"
      case .alerter: "/settings/komodo/alerters"
      case .builder: nil
      case .system: nil
      }
    guard let path else {
      return self == .builder ? "/settings/komodo/builders" : "/settings"
    }
    let query = name.map { "?name=\($0.urlComponent)" } ?? ""
    return "\(path)/\(id.urlComponent)\(self == .alerter ? "" : query)"
  }
}

struct ResourceRef: Hashable {
  let type: ResourceType
  let id: String

  /// Komodo sends `{"type": "Server", "id": "…"}` or `{"Server": "…"}`.
  init?(_ json: JSON) {
    if let object = json.object, object.count == 1, let entry = object.first,
      let id = entry.value as? String, let type = ResourceType(wire: entry.key)
    {
      self.init(type: type, id: id)
      return
    }
    guard let type = ResourceType(wire: json["type"].text), let id = json["id"].string else {
      return nil
    }
    self.init(type: type, id: id)
  }

  init(type: ResourceType, id: String) {
    self.type = type
    self.id = id
  }
}

extension String {
  /// Same characters as Dart's `Uri.encodeComponent`.
  var urlComponent: String {
    var allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
    allowed.insert(charactersIn: "0123456789-_.!~*'()")
    return addingPercentEncoding(withAllowedCharacters: allowed) ?? self
  }

  /// "ServerUnreachable" -> "Server Unreachable", as in the app.
  var humanizedVariant: String {
    replacingOccurrences(
      of: "(?<=[a-z0-9])(?=[A-Z])", with: " ", options: .regularExpression)
  }
}
