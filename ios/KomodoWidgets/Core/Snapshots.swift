import Foundation

/// How many resources are in which state, for one donut.
struct StateCount: Codable, Hashable {
  /// State colors of the app, see `PillTone` and `lib/core/theme/status_colors.dart`.
  enum Tone: String, Codable, CaseIterable { case warning, critical, unknown, neutral, good }

  var label: String
  var counts: [Tone: Int]
  var total: Int { counts.values.reduce(0, +) }

  init(label: String, tones: [Tone]) {
    self.label = label
    counts = tones.reduce(into: [:]) { $0[$1, default: 0] += 1 }
  }
}

struct AttentionSnapshot: Codable, Hashable {
  var items: [AttentionItem]
  var counts: [StateCount]
  /// Alerts or updates could not be read, so an empty list proves nothing.
  var incomplete: Bool
}

struct UpdatesSnapshot: Codable, Hashable {
  struct Stack: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var services: Int
  }
  var stacks: [Stack]
  var total: Int
}

struct ServersSnapshot: Codable, Hashable {
  struct Disk: Codable, Hashable {
    var mount: String
    var usedGb: Double
    var totalGb: Double
    var percent: Double { totalGb > 0 ? usedGb / totalGb * 100 : 0 }
    var freeGb: Double { max(0, totalGb - usedGb) }
  }
  struct Server: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var state: String
    var since: Date?
    var disk: Disk?
    var warning: Double
    var critical: Double

    var unreachable: Bool { state == "notok" }
    var tone: StateCount.Tone { Tones.server(state) }
    var diskTone: StateCount.Tone {
      guard let disk else { return .unknown }
      return disk.percent >= critical ? .critical : disk.percent >= warning ? .warning : .good
    }
  }
  /// Worst first.
  var servers: [Server]
}

struct SchedulesSnapshot: Codable, Hashable {
  struct Schedule: Codable, Hashable, Identifiable {
    enum Result: String, Codable { case ok, failed, running, never, unknown }
    var type: ResourceType
    var targetId: String
    var name: String
    var result: Result
    var lastRun: Date?
    var nextRun: Date?
    /// Komodo could not read the schedule, so it will not run.
    var broken: Bool
    var id: String { "\(type.rawValue):\(targetId)" }
    var failed: Bool { broken || result == .failed }
  }
  /// Failures first, then by next run.
  var schedules: [Schedule]
}

/// State colors, the same mapping as the `…StateTone` functions of the app.
enum Tones {
  static func server(_ state: String) -> StateCount.Tone {
    switch state {
    case "ok": .good
    case "notok": .critical
    case "disabled": .neutral
    default: .unknown
    }
  }

  static func stack(_ item: JSON) -> StateCount.Tone {
    switch item["info"]["state"].state {
    case "running": stackUpdates(item) > 0 ? .warning : .good
    case "deploying": .warning
    case "down": .neutral
    case "restarting", "removing", "unhealthy", "dead", "paused", "stopped", "created": .critical
    default: .unknown
    }
  }

  static func deployment(_ item: JSON) -> StateCount.Tone {
    switch item["info"]["state"].state {
    case "running": item["info"]["update_available"].bool ? .warning : .good
    case "deploying": .warning
    case "notdeployed": .neutral
    case "restarting", "stopping", "unhealthy", "removing", "dead", "created", "exited", "paused":
      .critical
    default: .unknown
    }
  }

  static func build(_ item: JSON) -> StateCount.Tone {
    switch item["info"]["state"].state {
    case "ok": .good
    case "building": .warning
    case "failed": .critical
    default: .unknown
    }
  }

  static func stackUpdates(_ item: JSON) -> Int {
    item["info"]["services"].array.count { $0["update_available"].bool }
  }
}

enum Snapshots {
  static func counts(_ input: Attention.Input) -> [StateCount] {
    func live(_ list: [JSON]) -> [JSON] { list.filter { !$0["template"].bool } }
    return [
      StateCount(
        label: "Servers", tones: live(input.servers).map { Tones.server($0["info"]["state"].state) }),
      StateCount(label: "Stacks", tones: live(input.stacks).map(Tones.stack)),
      StateCount(label: "Deploys", tones: live(input.deployments).map(Tones.deployment)),
      StateCount(label: "Builds", tones: live(input.builds).map(Tones.build)),
    ]
  }

  static func updates(stacks: [JSON]) -> UpdatesSnapshot {
    let live = stacks.filter { !$0["template"].bool }
    let pending = live.compactMap { item -> UpdatesSnapshot.Stack? in
      let count = Tones.stackUpdates(item)
      return count == 0
        ? nil : .init(id: item.id, name: item["name"].string ?? "", services: count)
    }
    return UpdatesSnapshot(
      stacks: pending.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending },
      total: live.count)
  }

  /// [stats] holds `GetSystemStats` by server id.
  static func servers(_ servers: [JSON], stats: [String: JSON], alerts: [JSON]) -> ServersSnapshot {
    let unreachableSince = alerts.reduce(into: [String: Date]()) { result, alert in
      guard !alert["resolved"].bool, alert["data"]["type"].text == "ServerUnreachable",
        let target = ResourceRef(alert["target"])
      else { return }
      result[target.id] = alert["ts"].date
    }
    let list = servers.filter { !$0["template"].bool }.map { item in
      let info = item["info"]
      let limits = info["alerting_thresholds"]
      return ServersSnapshot.Server(
        id: item.id, name: item["name"].string ?? "", state: info["state"].state,
        since: unreachableSince[item.id], disk: fullestDisk(stats[item.id]),
        warning: limits["disk_warning"].double ?? 75, critical: limits["disk_critical"].double ?? 95)
    }
    func rank(_ server: ServersSnapshot.Server) -> Double {
      server.unreachable ? 1000 : server.disk?.percent ?? -1
    }
    return ServersSnapshot(
      servers: list.enumerated().sorted {
        rank($0.element) == rank($1.element)
          ? $0.offset < $1.offset : rank($0.element) > rank($1.element)
      }.map(\.element))
  }

  /// The fullest disk: a total over all disks hides a single full one.
  static func fullestDisk(_ stats: JSON?) -> ServersSnapshot.Disk? {
    stats?["disks"].array.compactMap { disk -> ServersSnapshot.Disk? in
      guard let total = disk["total_gb"].double, total > 0 else { return nil }
      return .init(
        mount: disk["mount"].string ?? "", usedGb: disk["used_gb"].double ?? 0, totalGb: total)
    }.max { $0.percent < $1.percent }
  }

  /// `ListSchedules` does not know how the last run went; that is the state of
  /// the procedure or action.
  static func schedules(_ schedules: [JSON], procedures: [JSON], actions: [JSON]) -> SchedulesSnapshot {
    var states: [ResourceRef: String] = [:]
    for item in procedures {
      states[ResourceRef(type: .procedure, id: item.id)] = item["info"]["state"].state
    }
    for item in actions {
      states[ResourceRef(type: .action, id: item.id)] = item["info"]["state"].state
    }
    let list = schedules.compactMap { item -> SchedulesSnapshot.Schedule? in
      guard item["enabled"].bool, let target = ResourceRef(item["target"]) else { return nil }
      let lastRun = item["last_run_at"].date
      let result: SchedulesSnapshot.Schedule.Result =
        switch states[target] {
        case "running": .running
        case "failed": .failed
        case _ where lastRun == nil: .never
        case "ok": .ok
        default: .unknown
        }
      return .init(
        type: target.type, targetId: target.id, name: item["name"].string ?? "", result: result,
        lastRun: lastRun, nextRun: item["next_scheduled_run"].date,
        broken: item["schedule_error"].text != nil)
    }
    return SchedulesSnapshot(
      schedules: list.sorted {
        $0.failed != $1.failed
          ? $0.failed : ($0.nextRun ?? .distantFuture) < ($1.nextRun ?? .distantFuture)
      })
  }
}
