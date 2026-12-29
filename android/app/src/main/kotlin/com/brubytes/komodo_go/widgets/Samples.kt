package com.brubytes.komodo_go.widgets

import java.util.Calendar

/** Shown for the demo connection, and in the preview images of the widget picker. */
object Samples {
  private fun today(hour: Int, minute: Int, days: Int = 0): Long =
    Calendar.getInstance()
      .apply {
        add(Calendar.DAY_OF_YEAR, days)
        set(Calendar.HOUR_OF_DAY, hour)
        set(Calendar.MINUTE, minute)
        set(Calendar.SECOND, 0)
      }
      .timeInMillis

  fun of(kind: WidgetKind): Snapshot? =
    when (kind) {
      WidgetKind.ATTENTION -> attention()
      WidgetKind.UPDATES -> updates
      WidgetKind.SERVERS -> servers
      WidgetKind.SCHEDULES -> schedules()
      WidgetKind.QUICK_RUN -> null
    }

  private fun attention() =
    Snapshot.Attention(
      items =
        listOf(
          AttentionItem(
            "layers", "jellyfin", "Stack unhealthy", "Unhealthy", true,
            System.currentTimeMillis() - 14 * 60_000, "/resources/stacks",
          ),
          AttentionItem(
            "route", "Nightly backup", "Procedure failed", "Failed", false, today(3, 12),
            "/resources/procedures",
          ),
          AttentionItem(
            "server", "nas-01", "Server Disk", "Disk 91% full", false, today(1, 5),
            "/resources/servers",
          ),
        ),
      counts =
        listOf(
          StateCount("Servers", mapOf(Tone.GOOD to 3)),
          StateCount(
            "Stacks",
            mapOf(Tone.GOOD to 8, Tone.WARNING to 4, Tone.CRITICAL to 1, Tone.NEUTRAL to 1),
          ),
          StateCount("Deploys", mapOf(Tone.GOOD to 5, Tone.NEUTRAL to 1)),
          StateCount("Builds", mapOf(Tone.GOOD to 4)),
        ),
    )

  private val updates =
    Snapshot.Updates(
      listOf(
        Snapshot.Updates.Stack("1", "grafana", 1),
        Snapshot.Updates.Stack("2", "immich", 2),
        Snapshot.Updates.Stack("3", "paperless", 1),
        Snapshot.Updates.Stack("4", "traefik", 1),
      ),
      total = 14,
    )

  private val servers =
    Snapshot.Servers(
      listOf(
        Snapshot.Servers.Server(
          "1", "nas-01", "ok", disk = Snapshot.Servers.Disk("/mnt/media", 3720.0, 4088.0),
        ),
        Snapshot.Servers.Server(
          "2", "edge-01", "ok", disk = Snapshot.Servers.Disk("/", 30.0, 79.0),
        ),
        Snapshot.Servers.Server(
          "3", "pi-garage", "ok", disk = Snapshot.Servers.Disk("/", 7.0, 29.0),
        ),
      )
    )

  private fun schedules() =
    Snapshot.Schedules(
      listOf(
        Snapshot.Schedules.Schedule(
          ResourceType.PROCEDURE, "1", "Nightly backup", Snapshot.Schedules.Result.FAILED,
          today(3, 12), today(3, 0, days = 1),
        ),
        Snapshot.Schedules.Schedule(
          ResourceType.ACTION, "2", "Prune images", Snapshot.Schedules.Result.OK,
          today(4, 0), today(4, 0, days = 1),
        ),
        Snapshot.Schedules.Schedule(
          ResourceType.PROCEDURE, "3", "Renew certificates", Snapshot.Schedules.Result.OK,
          today(5, 0, days = -2), today(5, 0, days = 5),
        ),
      )
    )

  fun runnables(connectionId: String) =
    listOf(
      Runnable(connectionId, RunOperation.RESTART_STACK, "1", "jellyfin"),
      Runnable(connectionId, RunOperation.RUN_PROCEDURE, "2", "Nightly backup"),
      Runnable(connectionId, RunOperation.DEPLOY, "3", "website"),
      Runnable(connectionId, RunOperation.RUN_ACTION, "4", "Prune images"),
    )
}
