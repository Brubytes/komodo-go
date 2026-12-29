import Foundation

/// What a widget shows: fresh data, or the last known with the reason why.
struct Loaded<Value: Codable>: Sendable where Value: Sendable {
  enum Problem: Sendable { case notConnected, unreachable, denied }

  var connection: WidgetConnection?
  var value: Value?
  /// When `value` was read.
  var date: Date?
  /// When this was tried.
  var tried: Date
  var problem: Problem?
}

extension AttentionSnapshot: @unchecked Sendable {}
extension UpdatesSnapshot: @unchecked Sendable {}
extension ServersSnapshot: @unchecked Sendable {}
extension SchedulesSnapshot: @unchecked Sendable {}

enum WidgetLoader {
  static func attention(_ connectionId: String?) async -> Loaded<AttentionSnapshot> {
    await load("attention", connectionId, sample: Samples.attention) { client in
      // The state lists must all answer. Alerts and updates may be off limits
      // for this API key; the widget then does not claim that all is well.
      async let servers = client.read("ListServers")
      async let stacks = client.read("ListStacks")
      async let deployments = client.read("ListDeployments")
      async let builds = client.read("ListBuilds")
      async let repos = client.read("ListRepos")
      async let procedures = client.read("ListProcedures")
      async let actions = client.read("ListActions")
      async let syncs = client.read("ListResourceSyncs")
      async let alerts = try? client.read("ListAlerts", ["query": ["resolved": false], "page": 0])
      async let updates = try? client.read("ListUpdates", ["page": 0])

      var input = try await Attention.Input(
        servers: servers.array, stacks: stacks.array, deployments: deployments.array,
        builds: builds.array, repos: repos.array, procedures: procedures.array,
        actions: actions.array, syncs: syncs.array)
      let (alertPage, updatePage) = await (alerts, updates)
      input.alerts = alertPage?["alerts"].array ?? []
      input.updates = updatePage?["updates"].array ?? []
      input.dismissedUpdateIds = WidgetStore.shared.dismissedUpdateIds
      return AttentionSnapshot(
        items: Attention.build(input, now: Date()), counts: Snapshots.counts(input),
        incomplete: alertPage == nil || updatePage == nil)
    }
  }

  static func updates(_ connectionId: String?) async -> Loaded<UpdatesSnapshot> {
    await load("updates", connectionId, sample: Samples.updates) { client in
      Snapshots.updates(stacks: try await client.read("ListStacks").array)
    }
  }

  static func servers(_ connectionId: String?) async -> Loaded<ServersSnapshot> {
    await load("servers", connectionId, sample: Samples.servers) { client in
      async let alerts = try? client.read("ListAlerts", ["query": ["resolved": false], "page": 0])
      let servers = try await client.read("ListServers").array
      let stats = await withTaskGroup(of: (String, JSON?).self) { group in
        for server in servers where server["info"]["state"].state == "ok" {
          let id = server.id
          group.addTask { (id, try? await client.read("GetSystemStats", ["server": id])) }
        }
        var stats: [String: JSON] = [:]
        for await (id, value) in group { stats[id] = value }
        return stats
      }
      return Snapshots.servers(servers, stats: stats, alerts: await alerts?["alerts"].array ?? [])
    }
  }

  static func schedules(_ connectionId: String?) async -> Loaded<SchedulesSnapshot> {
    await load("schedules", connectionId, sample: Samples.schedules) { client in
      async let schedules = client.read("ListSchedules")
      async let procedures = client.read("ListProcedures")
      async let actions = client.read("ListActions")
      return try await Snapshots.schedules(
        schedules.array, procedures: procedures.array, actions: actions.array)
    }
  }

  static func client(_ connectionId: String?) -> KomodoClient? {
    WidgetStore.shared.connection(connectionId)
      .flatMap { WidgetStore.shared.credentials($0.id) }
      .map { KomodoClient(credentials: $0) }
  }

  private static func load<Value: Codable & Sendable>(
    _ kind: String, _ connectionId: String?, sample: Value,
    fetch: (KomodoClient) async throws -> Value
  ) async -> Loaded<Value> {
    let store = WidgetStore.shared
    let now = Date()
    guard let connection = store.connection(connectionId) else {
      return Loaded(tried: now, problem: .notConnected)
    }
    if connection.isDemo {
      return Loaded(connection: connection, value: sample, date: now, tried: now)
    }
    guard let client = client(connection.id) else {
      return Loaded(connection: connection, tried: now, problem: .notConnected)
    }
    do {
      let value = try await fetch(client)
      store.cache(value, kind, connection.id, date: now)
      return Loaded(connection: connection, value: value, date: now, tried: now)
    } catch {
      let cached: WidgetStore.Cached<Value>? = store.cached(kind, connection.id)
      return Loaded(
        connection: connection, value: cached?.value, date: cached?.date, tried: now,
        problem: error as? KomodoError == .denied ? .denied : .unreachable)
    }
  }
}
