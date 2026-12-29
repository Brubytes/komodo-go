package com.brubytes.komodo_go.widgets

import android.content.Context
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** What a widget shows: fresh data, or the last known with the reason why. */
@Serializable
data class Loaded(
  val connection: WidgetConnection? = null,
  val value: Snapshot? = null,
  /** When [value] was read. */
  val time: Long? = null,
  /** When this was tried. */
  val tried: Long,
  val problem: Problem? = null,
) {
  enum class Problem { NOT_CONNECTED, UNREACHABLE, DENIED }
}

enum class WidgetKind { ATTENTION, QUICK_RUN, UPDATES, SERVERS, SCHEDULES }

class WidgetLoader(context: Context) {
  private val store = WidgetStore(context)

  fun client(connectionId: String): KomodoClient? =
    store.credentials(connectionId)?.let(::KomodoClient)

  /** [previous] is what the widget showed before, for "last known". */
  suspend fun load(kind: WidgetKind, connectionId: String?, previous: Loaded?): Loaded {
    val now = System.currentTimeMillis()
    val connection =
      store.connection(connectionId)
        ?: return Loaded(tried = now, problem = Loaded.Problem.NOT_CONNECTED)
    if (connection.isDemo) return Loaded(connection, Samples.of(kind), now, now)
    val client =
      client(connection.id)
        ?: return Loaded(connection, tried = now, problem = Loaded.Problem.NOT_CONNECTED)
    return try {
      Loaded(connection, fetch(kind, client), now, now)
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      val known = previous?.takeIf { it.connection?.id == connection.id }
      val problem =
        if (e is KomodoException.Denied) Loaded.Problem.DENIED else Loaded.Problem.UNREACHABLE
      Loaded(connection, known?.value, known?.time, now, problem)
    }
  }

  private suspend fun fetch(kind: WidgetKind, client: KomodoClient): Snapshot? =
    when (kind) {
      WidgetKind.ATTENTION -> attention(client)
      WidgetKind.UPDATES -> Snapshots.updates(client.read("ListStacks").list)
      WidgetKind.SERVERS -> servers(client)
      WidgetKind.SCHEDULES -> schedules(client)
      WidgetKind.QUICK_RUN -> null
    }

  private suspend fun attention(client: KomodoClient): Snapshot = coroutineScope {
    // The state lists must all answer. Alerts and updates may be off limits
    // for this API key; the widget then does not claim that all is well.
    val alerts = async { client.optional("ListAlerts", openAlerts) }
    val updates = async { client.optional("ListUpdates", firstPage) }
    val lists =
      listOf(
          "ListServers", "ListStacks", "ListDeployments", "ListBuilds", "ListRepos",
          "ListProcedures", "ListActions", "ListResourceSyncs",
        )
        .map { async { client.read(it).list } }
        .awaitAll()
    val input =
      Attention.Input(
        servers = lists[0],
        stacks = lists[1],
        deployments = lists[2],
        builds = lists[3],
        repos = lists[4],
        procedures = lists[5],
        actions = lists[6],
        syncs = lists[7],
        alerts = alerts.await()?.get("alerts")?.list ?: emptyList(),
        updates = updates.await()?.get("updates")?.list ?: emptyList(),
        dismissedUpdateIds = store.dismissedUpdateIds,
      )
    Snapshot.Attention(
      items = Attention.build(input, System.currentTimeMillis()),
      counts = Snapshots.counts(input),
      incomplete = alerts.await() == null || updates.await() == null,
    )
  }

  private suspend fun servers(client: KomodoClient): Snapshot = coroutineScope {
    val alerts = async { client.optional("ListAlerts", openAlerts) }
    val servers = client.read("ListServers").list
    val stats =
      servers
        .filter { it.resourceState == "ok" }
        .map { server ->
          async {
            val params = JsonObject(mapOf("server" to JsonPrimitive(server.id)))
            client.optional("GetSystemStats", params)?.let { server.id to it }
          }
        }
        .awaitAll()
        .filterNotNull()
        .toMap()
    Snapshots.servers(servers, stats, alerts.await()?.get("alerts")?.list ?: emptyList())
  }

  private suspend fun schedules(client: KomodoClient): Snapshot = coroutineScope {
    val (schedules, procedures, actions) =
      listOf("ListSchedules", "ListProcedures", "ListActions")
        .map { async { client.read(it).list } }
        .awaitAll()
    Snapshots.schedules(schedules, procedures, actions)
  }

  /** Everything the Quick run buttons can do on a connection. */
  suspend fun runnables(connection: WidgetConnection): List<Runnable> = coroutineScope {
    if (connection.isDemo) return@coroutineScope Samples.runnables(connection.id)
    val client = client(connection.id) ?: throw KomodoException.Unreachable()
    val (stacks, deployments, procedures, actions, builds) =
      listOf("ListStacks", "ListDeployments", "ListProcedures", "ListActions", "ListBuilds")
        .map { async { client.read(it).list } }
        .awaitAll()
    QuickRun.options(connection.id, stacks, deployments, procedures, actions, builds)
  }

  private companion object {
    val firstPage = JsonObject(mapOf("page" to JsonPrimitive(0)))
    val openAlerts =
      JsonObject(firstPage + ("query" to JsonObject(mapOf("resolved" to JsonPrimitive(false)))))

    suspend fun KomodoClient.optional(type: String, params: JsonObject): KomodoJson? =
      try {
        read(type, params)
      } catch (_: KomodoException) {
        null
      }
  }
}
