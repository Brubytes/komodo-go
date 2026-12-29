import AppIntents
import WidgetKit

// MARK: Connection

struct ConnectionEntity: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Connection"
  static let defaultQuery = ConnectionQuery()
  let id: String
  let name: String
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ConnectionQuery: EntityQuery {
  func entities(for identifiers: [String]) async throws -> [ConnectionEntity] {
    try await suggestedEntities().filter { identifiers.contains($0.id) }
  }

  func suggestedEntities() async throws -> [ConnectionEntity] {
    WidgetStore.shared.connections.map { ConnectionEntity(id: $0.id, name: $0.name) }
  }
}

struct ConnectionConfig: WidgetConfigurationIntent {
  static let title: LocalizedStringResource = "Connection"
  static let description = IntentDescription("Empty follows the connection open in the app.")

  @Parameter(title: "Connection") var connection: ConnectionEntity?
}

// MARK: Server

struct ServerEntity: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Server"
  static let defaultQuery = ServerQuery()
  /// The name is part of the id, so a saved choice shows without the server.
  let id: String
  var serverId: String { id.part(0) }
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id.part(1))") }
}

struct ServerQuery: EntityQuery {
  @IntentParameterDependency<ServerConfig>(\.$connection) var config

  func entities(for identifiers: [String]) async throws -> [ServerEntity] {
    identifiers.map(ServerEntity.init)
  }

  func suggestedEntities() async throws -> [ServerEntity] {
    let loaded = await WidgetLoader.servers(config?.connection.id)
    return (loaded.value?.servers ?? [])
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
      .map { ServerEntity(id: .parts($0.id, $0.name)) }
  }
}

struct ServerConfig: WidgetConfigurationIntent {
  static let title: LocalizedStringResource = "Server"
  static let description = IntentDescription("Empty shows the server with the fullest disk.")

  @Parameter(title: "Connection") var connection: ConnectionEntity?
  @Parameter(title: "Server") var server: ServerEntity?

  static var parameterSummary: some ParameterSummary {
    When(widgetFamily: .equalTo, .systemMedium) {
      Summary { \.$connection }
    } otherwise: {
      Summary {
        \.$connection
        \.$server
      }
    }
  }
}

// MARK: Schedule

struct ScheduleEntity: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Schedule"
  static let defaultQuery = ScheduleQuery()
  let id: String
  var scheduleId: String { id.part(0) }
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id.part(1))") }
}

struct ScheduleQuery: EntityQuery {
  @IntentParameterDependency<ScheduleConfig>(\.$connection) var config

  func entities(for identifiers: [String]) async throws -> [ScheduleEntity] {
    identifiers.map(ScheduleEntity.init)
  }

  func suggestedEntities() async throws -> [ScheduleEntity] {
    let loaded = await WidgetLoader.schedules(config?.connection.id)
    return (loaded.value?.schedules ?? [])
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
      .map { ScheduleEntity(id: .parts($0.id, $0.name)) }
  }
}

struct ScheduleConfig: WidgetConfigurationIntent {
  static let title: LocalizedStringResource = "Schedule"
  static let description = IntentDescription("Empty shows failures first, then what runs next.")

  @Parameter(title: "Connection") var connection: ConnectionEntity?
  @Parameter(title: "Schedule") var schedule: ScheduleEntity?

  static var parameterSummary: some ParameterSummary {
    When(widgetFamily: .equalTo, .systemMedium) {
      Summary { \.$connection }
    } otherwise: {
      Summary {
        \.$connection
        \.$schedule
      }
    }
  }
}

// MARK: Quick run

struct RunnableEntity: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Action"
  static let defaultQuery = RunnableQuery()
  let id: String
  var runnable: Runnable? { Runnable(id: id) }
  var displayRepresentation: DisplayRepresentation {
    guard let runnable else { return DisplayRepresentation(title: "Unknown") }
    return DisplayRepresentation(
      title: "\(runnable.title)", subtitle: "\(runnable.operation.type.rawValue)")
  }
}

struct RunnableQuery: EntityStringQuery {
  @IntentParameterDependency<QuickRunConfig>(\.$connection) var config

  func entities(for identifiers: [String]) async throws -> [RunnableEntity] {
    identifiers.map(RunnableEntity.init)
  }

  func entities(matching string: String) async throws -> [RunnableEntity] {
    try await suggestedEntities().filter {
      $0.runnable?.title.localizedCaseInsensitiveContains(string) ?? false
    }
  }

  func suggestedEntities() async throws -> [RunnableEntity] {
    guard let connection = WidgetStore.shared.connection(config?.connection.id) else { return [] }
    if connection.isDemo { return Samples.runnables(connection.id).map { RunnableEntity(id: $0.id) } }
    guard let client = WidgetLoader.client(connection.id) else { return [] }
    async let stacks = try? client.read("ListStacks")
    async let deployments = try? client.read("ListDeployments")
    async let procedures = try? client.read("ListProcedures")
    async let actions = try? client.read("ListActions")
    async let builds = try? client.read("ListBuilds")
    return await QuickRun.options(
      connectionId: connection.id, stacks: stacks?.array ?? [],
      deployments: deployments?.array ?? [], procedures: procedures?.array ?? [],
      actions: actions?.array ?? [], builds: builds?.array ?? []
    ).map { RunnableEntity(id: $0.id) }
  }
}

struct QuickRunConfig: WidgetConfigurationIntent {
  static let title: LocalizedStringResource = "Quick run"
  static let description = IntentDescription("Choose what the buttons do.")

  @Parameter(title: "Connection") var connection: ConnectionEntity?
  @Parameter(title: "Actions", size: [.systemSmall: 1, .systemMedium: 4])
  var actions: [RunnableEntity]?
}

/// First tap asks, second tap runs. The button carries what it showed, so two
/// quick taps on "Restart" never run anything unconfirmed.
struct QuickRunIntent: AppIntent {
  static let title: LocalizedStringResource = "Run"
  static let isDiscoverable = false

  @Parameter(title: "Action") var runnableId: String
  @Parameter(title: "Confirmed") var confirmed: Bool

  init() {}
  init(_ runnable: Runnable, confirmed: Bool) {
    runnableId = runnable.id
    self.confirmed = confirmed
  }

  func perform() async throws -> some IntentResult {
    let store = WidgetStore.shared
    let state = store.runState(runnableId)
    let asked = state?.phase == .asking && state!.expires > Date()
    guard let runnable = Runnable(id: runnableId), confirmed, asked else {
      store.setRunState(RunState(phase: .asking, date: Date()), runnableId)
      return .result()
    }
    guard let connection = store.connection(runnable.connectionId) else {
      store.setRunState(
        RunState(phase: .failed, date: Date(), message: "Connection gone"), runnableId)
      return .result()
    }
    if connection.isDemo {
      store.setRunState(RunState(phase: .done, date: Date()), runnableId)
      return .result()
    }
    guard let client = WidgetLoader.client(connection.id) else { return .result() }
    // Consumed before the request goes out, so nothing can run it twice.
    store.setRunState(RunState(phase: .running, date: Date()), runnableId)
    store.setRunState(await QuickRun.run(runnable, client: client), runnableId)
    return .result()
  }
}

/// Reloads in place after "Can't reach". The others failed for the same
/// reason, so they try again as well.
struct RetryIntent: AppIntent {
  static let title: LocalizedStringResource = "Retry"
  static let isDiscoverable = false
  func perform() async throws -> some IntentResult {
    WidgetCenter.shared.reloadAllTimelines()
    return .result()
  }
}

extension String {
  /// Two values in one entity id.
  fileprivate static func parts(_ first: String, _ second: String) -> String {
    "\(first.urlComponent)/\(second.urlComponent)"
  }

  fileprivate func part(_ index: Int) -> String {
    let parts = split(separator: "/", omittingEmptySubsequences: false)
    return index < parts.count ? String(parts[index]).removingPercentEncoding ?? "" : ""
  }
}
