import Foundation

/// Something a Quick run button can do.
enum RunOperation: String, Codable, CaseIterable {
  case restartStack = "RestartStack"
  case deployStack = "DeployStack"
  case restartDeployment = "RestartDeployment"
  case deploy = "Deploy"
  case runProcedure = "RunProcedure"
  case runAction = "RunAction"
  case runBuild = "RunBuild"

  var type: ResourceType {
    switch self {
    case .restartStack, .deployStack: .stack
    case .restartDeployment, .deploy: .deployment
    case .runProcedure: .procedure
    case .runAction: .action
    case .runBuild: .build
    }
  }

  func params(id: String) -> [String: Any] { [type.rawValue.lowercased(): id] }

  func title(_ name: String) -> String {
    switch self {
    case .restartStack, .restartDeployment: "Restart \(name)"
    case .deployStack, .deploy: "Deploy \(name)"
    case .runBuild: "Build \(name)"
    case .runProcedure, .runAction: name
    }
  }

  var icon: String {
    switch self {
    case .restartStack, .restartDeployment: "refresh-ccw"
    case .deployStack, .deploy: "rocket"
    default: type.icon
    }
  }
}

/// A pinned action. The id holds everything needed to show and run it, so the
/// widget does not need the server to know its own buttons.
struct Runnable: Codable, Hashable {
  var connectionId: String
  var operation: RunOperation
  var targetId: String
  var name: String

  var title: String { operation.title(name) }
  var id: String {
    [connectionId, operation.rawValue, targetId, name].map(\.urlComponent).joined(separator: "/")
  }

  init(connectionId: String, operation: RunOperation, targetId: String, name: String) {
    self.connectionId = connectionId
    self.operation = operation
    self.targetId = targetId
    self.name = name
  }

  init?(id: String) {
    let parts = id.split(separator: "/", omittingEmptySubsequences: false)
      .compactMap { String($0).removingPercentEncoding }
    guard parts.count == 4, let operation = RunOperation(rawValue: parts[1]) else { return nil }
    self.init(connectionId: parts[0], operation: operation, targetId: parts[2], name: parts[3])
  }
}

struct RunState: Codable, Hashable {
  enum Phase: String, Codable { case asking, running, done, failed }
  var phase: Phase
  var date: Date
  var updateId: String?
  var message: String?

  /// When the button is back to normal by itself.
  var expires: Date {
    switch phase {
    case .asking: date.addingTimeInterval(8)
    case .running: date.addingTimeInterval(30 * 60)
    case .done: date.addingTimeInterval(2 * 60)
    case .failed: date.addingTimeInterval(15 * 60)
    }
  }
}

enum QuickRun {
  /// Komodo answers at once and works in the background; the update tells how
  /// it went. Waits a few seconds, so that quick actions end with a result.
  static func run(_ runnable: Runnable, client: KomodoClient, wait: TimeInterval = 6) async -> RunState {
    let started = Date()
    do {
      let update = try await client.execute(
        runnable.operation.rawValue, runnable.operation.params(id: runnable.targetId))
      var state = RunState(phase: .running, date: started, updateId: update.id)
      while state.phase == .running, Date().timeIntervalSince(started) < wait {
        try? await Task.sleep(for: .milliseconds(700))
        state = await refresh(state, client: client)
      }
      return state
    } catch KomodoError.unreachable {
      return RunState(phase: .failed, date: Date(), message: "No connection")
    } catch KomodoError.denied {
      return RunState(phase: .failed, date: Date(), message: "Not allowed")
    } catch {
      return RunState(phase: .failed, date: Date())
    }
  }

  static func refresh(_ state: RunState, client: KomodoClient) async -> RunState {
    guard state.phase == .running, let id = state.updateId, !id.isEmpty,
      let update = try? await client.read("GetUpdate", ["id": id])
    else { return state }
    guard update["status"].state == "complete" else { return state }
    return RunState(
      phase: update["success"].bool ? .done : .failed,
      date: update["end_ts"].date ?? Date(), updateId: id)
  }

  static func options(
    connectionId: String, stacks: [JSON], deployments: [JSON], procedures: [JSON], actions: [JSON],
    builds: [JSON]
  ) -> [Runnable] {
    let lists: [([RunOperation], [JSON])] = [
      ([.restartStack, .deployStack], stacks), ([.restartDeployment, .deploy], deployments),
      ([.runProcedure], procedures), ([.runAction], actions), ([.runBuild], builds),
    ]
    return lists.flatMap { operations, items in
      items.filter { !$0["template"].bool }.flatMap { item in
        operations.map {
          Runnable(
            connectionId: connectionId, operation: $0, targetId: item.id,
            name: item["name"].string ?? "")
        }
      }
    }
  }
}
