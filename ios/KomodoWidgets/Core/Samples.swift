import Foundation

/// Shown in the widget gallery and for the demo connection.
enum Samples {
  private static func today(_ hour: Int, _ minute: Int, days: Int = 0) -> Date {
    let start = Calendar.current.startOfDay(for: Date())
    let day = Calendar.current.date(byAdding: .day, value: days, to: start) ?? start
    return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
  }

  static var attention: AttentionSnapshot {
    AttentionSnapshot(
      items: [
        AttentionItem(
          icon: "layers", title: "jellyfin", reason: "Stack unhealthy", label: "Unhealthy",
          critical: true, since: Date().addingTimeInterval(-14 * 60), route: "/resources/stacks"),
        AttentionItem(
          icon: "route", title: "Nightly backup", reason: "Procedure failed", label: "Failed",
          critical: false, since: today(3, 12), route: "/resources/procedures"),
        AttentionItem(
          icon: "server", title: "nas-01", reason: "Server Disk", label: "Disk 91% full",
          critical: false, since: today(1, 5), route: "/resources/servers"),
      ],
      counts: [
        StateCount(label: "Servers", tones: [.good, .good, .good]),
        StateCount(
          label: "Stacks",
          tones: Array(repeating: .good, count: 8) + Array(repeating: .warning, count: 4)
            + [.critical, .neutral]),
        StateCount(label: "Deploys", tones: Array(repeating: .good, count: 5) + [.neutral]),
        StateCount(label: "Builds", tones: Array(repeating: .good, count: 4)),
      ], incomplete: false)
  }

  static var updates: UpdatesSnapshot {
    UpdatesSnapshot(
      stacks: [
        .init(id: "1", name: "grafana", services: 1), .init(id: "2", name: "immich", services: 2),
        .init(id: "3", name: "paperless", services: 1), .init(id: "4", name: "traefik", services: 1),
      ], total: 14)
  }

  static var servers: ServersSnapshot {
    ServersSnapshot(servers: [
      .init(
        id: "1", name: "nas-01", state: "ok",
        disk: .init(mount: "/mnt/media", usedGb: 3720, totalGb: 4088), warning: 75, critical: 95),
      .init(
        id: "2", name: "edge-01", state: "ok", disk: .init(mount: "/", usedGb: 30, totalGb: 79),
        warning: 75, critical: 95),
      .init(
        id: "3", name: "pi-garage", state: "ok", disk: .init(mount: "/", usedGb: 7, totalGb: 29),
        warning: 75, critical: 95),
    ])
  }

  static var schedules: SchedulesSnapshot {
    SchedulesSnapshot(schedules: [
      .init(
        type: .procedure, targetId: "1", name: "Nightly backup", result: .failed,
        lastRun: today(3, 12), nextRun: today(3, 0, days: 1), broken: false),
      .init(
        type: .action, targetId: "2", name: "Prune images", result: .ok,
        lastRun: today(4, 0), nextRun: today(4, 0, days: 1), broken: false),
      .init(
        type: .procedure, targetId: "3", name: "Renew certificates", result: .ok,
        lastRun: today(5, 0, days: -2), nextRun: today(5, 0, days: 5), broken: false),
    ])
  }

  static func runnables(_ connectionId: String) -> [Runnable] {
    [
      .init(connectionId: connectionId, operation: .restartStack, targetId: "1", name: "jellyfin"),
      .init(connectionId: connectionId, operation: .runProcedure, targetId: "2", name: "Nightly backup"),
      .init(connectionId: connectionId, operation: .deploy, targetId: "3", name: "website"),
      .init(connectionId: connectionId, operation: .runAction, targetId: "4", name: "Prune images"),
    ]
  }
}
