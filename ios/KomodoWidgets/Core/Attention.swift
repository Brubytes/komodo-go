import Foundation

/// One thing that needs attention, as on the app's dashboard.
struct AttentionItem: Codable, Hashable, Identifiable {
  var icon: String
  var title: String
  /// Full reason, the same words as on the dashboard ("Stack unhealthy").
  var reason: String
  /// Short form next to the title ("Unhealthy").
  var label: String
  var critical: Bool
  var since: Date?
  var route: String?

  var id: String { "\(route ?? title)|\(reason)|\(since?.timeIntervalSince1970 ?? 0)" }
}

/// Port of `buildHomeAttention` in
/// `lib/composition/home/home_attention_provider.dart`. Both are tested
/// against `test/fixtures/widgets/attention.json`; change them together.
enum Attention {
  struct Input {
    var servers: [JSON] = []
    var stacks: [JSON] = []
    var deployments: [JSON] = []
    var builds: [JSON] = []
    var repos: [JSON] = []
    var procedures: [JSON] = []
    var actions: [JSON] = []
    var syncs: [JSON] = []
    var alerts: [JSON] = []
    var updates: [JSON] = []
    var dismissedUpdateIds: Set<String> = []
  }

  private static let updateWindow: TimeInterval = 24 * 60 * 60

  /// Alerts that only repeat the state of their resource.
  private static let stateAlerts: Set<String> = [
    "ServerUnreachable", "ContainerStateChange", "ContainerUnhealthy", "StackStateChange",
    "StackUnhealthy", "BuildFailed", "RepoBuildFailed", "ProcedureFailed", "ActionFailed",
  ]

  static func build(_ input: Input, now: Date) -> [AttentionItem] {
    var items: [AttentionItem] = []

    func add(_ type: ResourceType, _ json: JSON, _ reason: String, _ label: String, _ critical: Bool = true) {
      let name = json["name"].string ?? ""
      items.append(
        AttentionItem(
          icon: type.icon, title: name, reason: reason, label: label, critical: critical,
          since: nil, route: type.route(id: json.id, name: name)))
    }

    for server in input.servers where server["info"]["state"].state == "notok" {
      add(.server, server, "Server unreachable", "Unreachable")
    }
    for (type, list) in [(ResourceType.stack, input.stacks), (.deployment, input.deployments)] {
      for item in list where !item["template"].bool {
        switch item["info"]["state"].state {
        case "unhealthy": add(type, item, "\(type.rawValue) unhealthy", "Unhealthy")
        case "dead": add(type, item, "\(type.rawValue) dead", "Dead")
        case "restarting": add(type, item, "\(type.rawValue) restarting", "Restarting", false)
        default: break
        }
      }
    }
    let runs: [(ResourceType, String, [JSON])] = [
      (.build, "Build", input.builds), (.repo, "Repo", input.repos),
      (.procedure, "Procedure", input.procedures), (.action, "Action", input.actions),
      (.resourceSync, "Sync", input.syncs),
    ]
    for (type, label, list) in runs {
      for item in list where !item["template"].bool && item["info"]["state"].state == "failed" {
        add(type, item, "\(label) failed", "Failed", false)
      }
    }

    var withAlert: Set<Int> = []
    for alert in input.alerts {
      let level = alert["level"].state
      if alert["resolved"].bool || level == "ok" { continue }
      let (variant, data) = payload(alert["data"])
      let target = ResourceRef(alert["target"]) ?? inferTarget(variant, data)
      let route = target?.type.route(id: target!.id)
      let since = alert["ts"].date
      if let route, stateAlerts.contains(variant),
        let known = items.firstIndex(where: { path($0.route) == route })
      {
        if items[known].since == nil { items[known].since = since }
        // The alert decides the severity, the highest one if there are several.
        let isFirst = withAlert.insert(known).inserted
        items[known].critical = level == "critical" || (!isFirst && items[known].critical)
        continue
      }
      let title = variant.isEmpty ? "Alert" : variant.humanizedVariant
      items.append(
        AttentionItem(
          icon: target?.type.icon ?? "triangle-alert",
          title: data["name"].nonEmpty ?? data["server_name"].nonEmpty ?? data["message"].nonEmpty
            ?? title,
          reason: title, label: shortLabel(variant, data) ?? title, critical: level == "critical",
          since: since, route: route))
    }

    addFailedUpdates(input, now, &items)

    return items.enumerated().sorted { a, b in
      if a.element.critical != b.element.critical { return a.element.critical }
      switch (a.element.since, b.element.since) {
      case (let x?, let y?) where x != y: return x > y
      case (_?, nil): return false
      case (nil, _?): return true
      default: return a.offset < b.offset
      }
    }.map(\.element)
  }

  private static func addFailedUpdates(_ input: Input, _ now: Date, _ items: inout [AttentionItem]) {
    struct Key: Hashable {
      let operation: String
      let target: ResourceRef
    }
    func status(_ update: JSON) -> String {
      let status = update["status"].state
      return status == "complete" || status == "completed"
        ? (update["success"].bool ? "success" : "failed") : status
    }
    var lastSuccess: [Key: Date] = [:]
    for update in input.updates where status(update) == "success" {
      guard let target = ResourceRef(update["target"]), let date = update["start_ts"].date else {
        continue
      }
      let key = Key(operation: update["operation"].string ?? "", target: target)
      lastSuccess[key] = max(lastSuccess[key] ?? .distantPast, date)
    }
    let failedBuilds = Set(
      input.builds.filter { !$0["template"].bool && $0["info"]["state"].state == "failed" }.map(\.id))
    let names = resourceNames(input)

    for update in input.updates where status(update) == "failed" {
      guard let date = update["start_ts"].date, date >= now.addingTimeInterval(-updateWindow),
        !input.dismissedUpdateIds.contains(update.id)
      else { continue }
      let operation = update["operation"].string ?? ""
      let target = ResourceRef(update["target"])
      if let target {
        if target.type == .build, operation == "RunBuild", failedBuilds.contains(target.id) { continue }
        if let success = lastSuccess[Key(operation: operation, target: target)], success > date {
          continue
        }
      }
      let title = operation.isEmpty ? "Update" : operation
      items.append(
        AttentionItem(
          icon: target?.type.icon ?? "triangle-alert",
          title: target.map { names[$0] ?? $0.type.rawValue } ?? title,
          reason: "Failed update", label: "\(title.humanizedVariant) failed", critical: false,
          since: date,
          route: update.id.isEmpty ? nil : "/notifications/updates/\(update.id.urlComponent)"))
    }
  }

  private static func resourceNames(_ input: Input) -> [ResourceRef: String] {
    var names: [ResourceRef: String] = [:]
    let lists: [(ResourceType, [JSON])] = [
      (.server, input.servers), (.stack, input.stacks), (.deployment, input.deployments),
      (.build, input.builds), (.repo, input.repos), (.procedure, input.procedures),
      (.action, input.actions), (.resourceSync, input.syncs),
    ]
    for (type, list) in lists {
      for item in list { names[ResourceRef(type: type, id: item.id)] = item["name"].text }
    }
    return names
  }

  private static func path(_ route: String?) -> String? {
    route.map { String($0.prefix { $0 != "?" }) }
  }

  /// `{type, data}`, or `{Variant: {…}}`.
  private static func payload(_ json: JSON) -> (variant: String, data: JSON) {
    if let variant = json["type"].text ?? json["variant"].text {
      for key in ["data", "payload", "params", "value"] where json[key].object != nil {
        return (variant, json[key])
      }
      return (variant, json)
    }
    if let object = json.object, object.count == 1, let entry = object.first {
      return (entry.key, JSON(entry.value))
    }
    return ("Unknown", JSON(nil))
  }

  private static func inferTarget(_ variant: String, _ data: JSON) -> ResourceRef? {
    if variant == "ScheduleRun", let type = ResourceType(wire: data["resource_type"].text),
      let id = data["id"].text
    {
      return ResourceRef(type: type, id: id)
    }
    let type: ResourceType? =
      switch variant {
      case "ServerUnreachable", "ServerDockerUnavailable", "ServerCpu", "ServerMem", "ServerDisk",
        "ServerVersionMismatch":
        .server
      case "ContainerStateChange", "ContainerUnhealthy", "DeploymentImageUpdateAvailable",
        "DeploymentAutoUpdated":
        .deployment
      case "StackStateChange", "StackUnhealthy", "StackImageUpdateAvailable", "StackAutoUpdated":
        .stack
      case "ResourceSyncPendingUpdates": .resourceSync
      case "BuildFailed": .build
      case "RepoBuildFailed": .repo
      case "ProcedureFailed": .procedure
      case "ActionFailed": .action
      case "AwsBuilderTerminationFailed": .builder
      default: nil
      }
    let keys = [
      "id", "resource_id", "server_id", "deployment_id", "stack_id", "build_id", "repo_id",
      "procedure_id", "action_id", "sync_id", "alerter_id", "builder_id",
    ]
    guard let type, let id = keys.lazy.compactMap({ data[$0].text }).first else { return nil }
    return ResourceRef(type: type, id: id)
  }

  /// What a glance needs: "Disk 91% full" says more than "Server Disk".
  private static func shortLabel(_ variant: String, _ data: JSON) -> String? {
    func share(_ used: String, _ total: String) -> Int? {
      guard let used = data[used].double, let total = data[total].double, total > 0 else {
        return nil
      }
      return Int((used / total * 100).rounded())
    }
    switch variant {
    case "ServerDisk": return share("used_gb", "total_gb").map { "Disk \($0)% full" }
    case "ServerMem": return share("used_gb", "total_gb").map { "Memory \($0)%" }
    case "ServerCpu": return data["percentage"].double.map { "CPU \(Int($0.rounded()))%" }
    case "ServerUnreachable": return "Unreachable"
    case "ServerDockerUnavailable": return "Docker down"
    case "ServerVersionMismatch": return "Version mismatch"
    case "StackUnhealthy", "ContainerUnhealthy": return "Unhealthy"
    case "StackStateChange", "ContainerStateChange":
      return data["to"].text.map { $0.replacingOccurrences(of: "_", with: " ").capitalizedFirst }
    case "BuildFailed", "RepoBuildFailed", "ProcedureFailed", "ActionFailed": return "Failed"
    case "ResourceSyncPendingUpdates": return "Sync pending"
    case "StackImageUpdateAvailable", "DeploymentImageUpdateAvailable": return "Update available"
    case "StackAutoUpdated", "DeploymentAutoUpdated": return "Auto updated"
    default: return nil
    }
  }
}

extension JSON {
  /// Untrimmed, but nil when empty, like `AlertPayload.primaryName`.
  fileprivate var nonEmpty: String? { string.flatMap { $0.isEmpty ? nil : $0 } }
}

extension String {
  var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
