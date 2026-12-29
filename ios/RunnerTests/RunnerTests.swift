import XCTest


/// Rules of the Home Screen widgets, against the fixture shared with the Dart
/// dashboard and the Android widgets.
final class WidgetRulesTests: XCTestCase {
  private struct Expected: Decodable, Equatable {
    var title: String
    var reason: String
    var label: String
    var critical: Bool
    var since: Double?
    var route: String?
  }

  private func fixture() throws -> JSON {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../test/fixtures/widgets/attention.json")
    return try JSON(data: Data(contentsOf: file.standardized))
  }

  func testAttentionMatchesTheDashboard() throws {
    let fixture = try fixture()
    let raw = fixture["input"]
    let input = Attention.Input(
      servers: raw["ListServers"].array, stacks: raw["ListStacks"].array,
      deployments: raw["ListDeployments"].array, builds: raw["ListBuilds"].array,
      repos: raw["ListRepos"].array, procedures: raw["ListProcedures"].array,
      actions: raw["ListActions"].array, syncs: raw["ListResourceSyncs"].array,
      alerts: raw["alerts"].array, updates: raw["updates"].array,
      dismissedUpdateIds: Set(raw["dismissedUpdateIds"].array.compactMap(\.string)))
    let items = Attention.build(input, now: try XCTUnwrap(raw["now"].date)).map {
      Expected(
        title: $0.title, reason: $0.reason, label: $0.label, critical: $0.critical,
        since: $0.since.map { ($0.timeIntervalSince1970 * 1000).rounded() }, route: $0.route)
    }
    let data = try JSONSerialization.data(withJSONObject: XCTUnwrap(fixture["expected"].raw))
    XCTAssertEqual(items, try JSONDecoder().decode([Expected].self, from: data))
  }

  func testTheFullestDiskCounts() {
    let stats = JSON([
      "disks": [
        ["mount": "/", "used_gb": 10.0, "total_gb": 1000.0],
        ["mount": "/data", "used_gb": 95.0, "total_gb": 100.0],
      ]
    ])
    XCTAssertEqual(Snapshots.fullestDisk(stats)?.mount, "/data")
  }

  func testScheduleResultComesFromItsProcedure() {
    let schedules: [JSON] = [
      ("p1", "Backup"), ("p2", "Certs"),
    ].map { id, name in
      JSON([
        "target": ["type": "Procedure", "id": id], "name": name, "enabled": true,
        "last_run_at": 1_798_419_600_110.0, "next_scheduled_run": 1_798_506_000_000.0,
      ])
    }
    let procedures = [("p1", "Ok"), ("p2", "Failed")].map { id, state in
      JSON(["id": id, "info": ["state": state]])
    }
    let result = Snapshots.schedules(schedules, procedures: procedures, actions: []).schedules
    XCTAssertEqual(result.map(\.name), ["Certs", "Backup"])
    XCTAssertEqual(result.map(\.result), [.failed, .ok])
  }

  func testRunnableSurvivesItsId() {
    let runnable = Runnable(
      connectionId: "1-2", operation: .restartStack, targetId: "abc", name: "a/b & ü|%")
    XCTAssertEqual(Runnable(id: runnable.id), runnable)
  }

  func testBaseUrls() {
    XCTAssertEqual(
      KomodoClient.url(" komodo.example.com:9120/ ", "read")?.absoluteString,
      "https://komodo.example.com:9120/read")
    XCTAssertEqual(
      KomodoClient.url("http://10.0.0.2:9120/base", "read")?.absoluteString,
      "http://10.0.0.2:9120/base/read")
  }
}
