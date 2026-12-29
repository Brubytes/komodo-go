package com.brubytes.komodo_go.widgets

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Rules of the Home Screen widgets, against the fixture shared with Dart and Swift. */
class WidgetRulesTest {
  private fun json(text: String) = KomodoJson.parse(text)

  /** The test runs in `android/app`. */
  private val fixture = json(File("../../test/fixtures/widgets/attention.json").readText())

  @Test
  fun `attention matches the dashboard`() {
    val raw = fixture["input"]
    val input =
      Attention.Input(
        servers = raw["ListServers"].list,
        stacks = raw["ListStacks"].list,
        deployments = raw["ListDeployments"].list,
        builds = raw["ListBuilds"].list,
        repos = raw["ListRepos"].list,
        procedures = raw["ListProcedures"].list,
        actions = raw["ListActions"].list,
        syncs = raw["ListResourceSyncs"].list,
        alerts = raw["alerts"].list,
        updates = raw["updates"].list,
        dismissedUpdateIds = raw["dismissedUpdateIds"].list.mapNotNull { it.string }.toSet(),
      )
    assertEquals(
      fixture["expected"].list.map {
        listOf(
          it["title"].string, it["reason"].string, it["label"].string, it["critical"].bool,
          it["since"].time, it["route"].string,
        )
      },
      Attention.build(input, raw["now"].time!!).map {
        listOf(it.title, it.reason, it.label, it.critical, it.since, it.route)
      },
    )
  }

  @Test
  fun `the fullest disk counts`() {
    val stats =
      json(
        """{"disks": [{"mount": "/", "used_gb": 10.0, "total_gb": 1000.0},
        {"mount": "/data", "used_gb": 95.0, "total_gb": 100.0}]}"""
      )
    assertEquals("/data", Snapshots.fullestDisk(stats)?.mount)
  }

  @Test
  fun `the result of a schedule comes from its procedure`() {
    val schedules =
      listOf("p1" to "Backup", "p2" to "Certs").map { (id, name) ->
        json(
          """{"target": {"type": "Procedure", "id": "$id"}, "name": "$name", "enabled": true,
          "last_run_at": 1798419600110, "next_scheduled_run": 1798506000000}"""
        )
      }
    val procedures =
      listOf("p1" to "Ok", "p2" to "Failed").map { (id, state) ->
        json("""{"id": "$id", "info": {"state": "$state"}}""")
      }
    val result = Snapshots.schedules(schedules, procedures, emptyList()).schedules
    assertEquals(
      listOf(
        "Certs" to Snapshot.Schedules.Result.FAILED,
        "Backup" to Snapshot.Schedules.Result.OK,
      ),
      result.map { it.name to it.result },
    )
  }

  @Test
  fun `a run ends with its update`() {
    assertNull(QuickRun.result(json("""{"status": "InProgress"}"""), 1))
    val failed = json("""{"_id": {"${'$'}oid": "u"}, "status": "Complete", "success": false}""")
    assertEquals(RunState(RunState.Phase.FAILED, 1, "u"), QuickRun.result(failed, 1))
  }

  @Test
  fun `base urls`() {
    assertEquals(
      "https://komodo.example.com:9120/read",
      KomodoClient.url(" komodo.example.com:9120/ ", "read").toString(),
    )
    assertEquals(
      "http://10.0.0.2:9120/base/read",
      KomodoClient.url("http://10.0.0.2:9120/base", "read").toString(),
    )
  }
}
