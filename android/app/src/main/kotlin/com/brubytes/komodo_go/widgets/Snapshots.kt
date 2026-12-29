package com.brubytes.komodo_go.widgets

import java.text.Collator
import kotlinx.serialization.Serializable

/** State colors of the app, see `PillTone` and `lib/core/theme/status_colors.dart`. */
enum class Tone { WARNING, CRITICAL, UNKNOWN, NEUTRAL, GOOD }

/** How many resources are in which state, for one donut. */
@Serializable
data class StateCount(val label: String, val counts: Map<Tone, Int>) {
  val total: Int
    get() = counts.values.sum()

  companion object {
    fun of(label: String, tones: List<Tone>) =
      StateCount(label, tones.groupingBy { it }.eachCount())
  }
}

/** What a widget shows. One type per kind, stored with the widget. */
@Serializable
sealed interface Snapshot {
  @Serializable
  data class Attention(
    val items: List<AttentionItem>,
    val counts: List<StateCount>,
    /** Alerts or updates could not be read, so an empty list proves nothing. */
    val incomplete: Boolean = false,
  ) : Snapshot

  @Serializable
  data class Updates(val stacks: List<Stack>, val total: Int) : Snapshot {
    @Serializable data class Stack(val id: String, val name: String, val services: Int)
  }

  /** Worst first. */
  @Serializable
  data class Servers(val servers: List<Server>) : Snapshot {
    @Serializable
    data class Disk(val mount: String, val usedGb: Double, val totalGb: Double) {
      val percent: Double
        get() = if (totalGb > 0) usedGb / totalGb * 100 else 0.0

      val freeGb: Double
        get() = maxOf(0.0, totalGb - usedGb)
    }

    @Serializable
    data class Server(
      val id: String,
      val name: String,
      val state: String,
      val since: Long? = null,
      val disk: Disk? = null,
      val warning: Double = 75.0,
      val critical: Double = 95.0,
    ) {
      val unreachable: Boolean
        get() = state == "notok"

      val tone: Tone
        get() = Tones.server(state)

      val diskTone: Tone
        get() =
          when {
            disk == null -> Tone.UNKNOWN
            disk.percent >= critical -> Tone.CRITICAL
            disk.percent >= warning -> Tone.WARNING
            else -> Tone.GOOD
          }
    }
  }

  /** Failures first, then by next run. */
  @Serializable
  data class Schedules(val schedules: List<Schedule>) : Snapshot {
    enum class Result { OK, FAILED, RUNNING, NEVER, UNKNOWN }

    @Serializable
    data class Schedule(
      val type: ResourceType,
      val targetId: String,
      val name: String,
      val result: Result,
      val lastRun: Long? = null,
      val nextRun: Long? = null,
      /** Komodo could not read the schedule, so it will not run. */
      val broken: Boolean = false,
    ) {
      val id: String
        get() = "${type.wire}:$targetId"

      val failed: Boolean
        get() = broken || result == Result.FAILED
    }
  }
}

/** State colors, the same mapping as the `…StateTone` functions of the app. */
object Tones {
  fun server(state: String): Tone =
    when (state) {
      "ok" -> Tone.GOOD
      "notok" -> Tone.CRITICAL
      "disabled" -> Tone.NEUTRAL
      else -> Tone.UNKNOWN
    }

  fun stack(item: KomodoJson): Tone =
    when (item.resourceState) {
      "running" -> if (stackUpdates(item) > 0) Tone.WARNING else Tone.GOOD
      "deploying" -> Tone.WARNING
      "down" -> Tone.NEUTRAL
      "restarting", "removing", "unhealthy", "dead", "paused", "stopped", "created" -> Tone.CRITICAL
      else -> Tone.UNKNOWN
    }

  fun deployment(item: KomodoJson): Tone =
    when (item.resourceState) {
      "running" -> if (item["info"]["update_available"].bool) Tone.WARNING else Tone.GOOD
      "deploying" -> Tone.WARNING
      "notdeployed" -> Tone.NEUTRAL
      "restarting", "stopping", "unhealthy", "removing", "dead", "created", "exited", "paused" ->
        Tone.CRITICAL
      else -> Tone.UNKNOWN
    }

  fun build(item: KomodoJson): Tone =
    when (item.resourceState) {
      "ok" -> Tone.GOOD
      "building" -> Tone.WARNING
      "failed" -> Tone.CRITICAL
      else -> Tone.UNKNOWN
    }

  fun stackUpdates(item: KomodoJson): Int =
    item["info"]["services"].list.count { it["update_available"].bool }
}

object Snapshots {
  private fun List<KomodoJson>.live() = filterNot { it.isTemplate }

  fun counts(input: Attention.Input): List<StateCount> =
    listOf(
      StateCount.of("Servers", input.servers.live().map { Tones.server(it.resourceState) }),
      StateCount.of("Stacks", input.stacks.live().map(Tones::stack)),
      StateCount.of("Deploys", input.deployments.live().map(Tones::deployment)),
      StateCount.of("Builds", input.builds.live().map(Tones::build)),
    )

  fun updates(stacks: List<KomodoJson>): Snapshot.Updates {
    val live = stacks.live()
    val pending =
      live
        .map { Snapshot.Updates.Stack(it.id, it["name"].string ?: "", Tones.stackUpdates(it)) }
        .filter { it.services > 0 }
    return Snapshot.Updates(pending.sortedWith(compareBy(Collator.getInstance()) { it.name }), live.size)
  }

  /** [stats] holds `GetSystemStats` by server id. */
  fun servers(
    servers: List<KomodoJson>,
    stats: Map<String, KomodoJson>,
    alerts: List<KomodoJson>,
  ): Snapshot.Servers {
    val unreachableSince =
      alerts
        .filter { !it["resolved"].bool && it["data"]["type"].text == "ServerUnreachable" }
        .mapNotNull { alert -> ResourceRef.parse(alert["target"])?.let { it.id to alert["ts"].time } }
        .toMap()
    val list =
      servers.live().map { item ->
        val limits = item["info"]["alerting_thresholds"]
        Snapshot.Servers.Server(
          id = item.id,
          name = item["name"].string ?: "",
          state = item.resourceState,
          since = unreachableSince[item.id],
          disk = fullestDisk(stats[item.id]),
          warning = limits["disk_warning"].double ?: 75.0,
          critical = limits["disk_critical"].double ?: 95.0,
        )
      }
    return Snapshot.Servers(
      list.sortedByDescending { if (it.unreachable) 1000.0 else it.disk?.percent ?: -1.0 }
    )
  }

  /** The fullest disk: a total over all disks hides a single full one. */
  fun fullestDisk(stats: KomodoJson?): Snapshot.Servers.Disk? =
    stats
      ?.get("disks")
      ?.list
      ?.mapNotNull { disk ->
        val total = disk["total_gb"].double?.takeIf { it > 0 } ?: return@mapNotNull null
        Snapshot.Servers.Disk(disk["mount"].string ?: "", disk["used_gb"].double ?: 0.0, total)
      }
      ?.maxByOrNull { it.percent }

  /**
   * `ListSchedules` does not know how the last run went; that is the state of the procedure or
   * action.
   */
  fun schedules(
    schedules: List<KomodoJson>,
    procedures: List<KomodoJson>,
    actions: List<KomodoJson>,
  ): Snapshot.Schedules {
    val states =
      procedures.associate { ResourceRef(ResourceType.PROCEDURE, it.id) to it.resourceState } +
        actions.associate { ResourceRef(ResourceType.ACTION, it.id) to it.resourceState }
    val list =
      schedules.mapNotNull { item ->
        val target = ResourceRef.parse(item["target"])
        if (!item["enabled"].bool || target == null) return@mapNotNull null
        val lastRun = item["last_run_at"].time
        val state = states[target]
        Snapshot.Schedules.Schedule(
          type = target.type,
          targetId = target.id,
          name = item["name"].string ?: "",
          result =
            when {
              state == "running" -> Snapshot.Schedules.Result.RUNNING
              state == "failed" -> Snapshot.Schedules.Result.FAILED
              lastRun == null -> Snapshot.Schedules.Result.NEVER
              state == "ok" -> Snapshot.Schedules.Result.OK
              else -> Snapshot.Schedules.Result.UNKNOWN
            },
          lastRun = lastRun,
          nextRun = item["next_scheduled_run"].time,
          broken = item["schedule_error"].text != null,
        )
      }
    return Snapshot.Schedules(
      list.sortedWith(compareByDescending<Snapshot.Schedules.Schedule> { it.failed }
        .thenBy { it.nextRun ?: Long.MAX_VALUE })
    )
  }
}
