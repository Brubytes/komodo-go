package com.brubytes.komodo_go.widgets

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** Something a Quick run button can do. */
enum class RunOperation(val wire: String, val type: ResourceType) {
  RESTART_STACK("RestartStack", ResourceType.STACK),
  DEPLOY_STACK("DeployStack", ResourceType.STACK),
  RESTART_DEPLOYMENT("RestartDeployment", ResourceType.DEPLOYMENT),
  DEPLOY("Deploy", ResourceType.DEPLOYMENT),
  RUN_PROCEDURE("RunProcedure", ResourceType.PROCEDURE),
  RUN_ACTION("RunAction", ResourceType.ACTION),
  RUN_BUILD("RunBuild", ResourceType.BUILD);

  fun params(id: String) = JsonObject(mapOf(type.wire.lowercase() to JsonPrimitive(id)))

  fun title(name: String): String =
    when (this) {
      RESTART_STACK, RESTART_DEPLOYMENT -> "Restart $name"
      DEPLOY_STACK, DEPLOY -> "Deploy $name"
      RUN_BUILD -> "Build $name"
      RUN_PROCEDURE, RUN_ACTION -> name
    }

  val icon: String
    get() =
      when (this) {
        RESTART_STACK, RESTART_DEPLOYMENT -> "refresh-ccw"
        DEPLOY_STACK, DEPLOY -> "rocket"
        else -> type.icon
      }
}

/** A pinned action, with everything needed to show and run it. */
@Serializable
data class Runnable(
  val connectionId: String,
  val operation: RunOperation,
  val targetId: String,
  val name: String,
) {
  val title: String
    get() = operation.title(name)

  val id: String
    get() = "$connectionId/${operation.wire}/$targetId"
}

@Serializable
data class RunState(
  val phase: Phase,
  val time: Long,
  val updateId: String? = null,
  val message: String? = null,
  /** The request went out. It is never sent again, even if Android restarts the work. */
  val sent: Boolean = false,
) {
  enum class Phase { ASKING, RUNNING, DONE, FAILED }

  /** When the button is back to normal by itself. */
  val expires: Long
    get() =
      time +
        when (phase) {
          Phase.ASKING -> 8_000L
          Phase.RUNNING -> 30 * 60_000L
          Phase.DONE -> 2 * 60_000L
          Phase.FAILED -> 15 * 60_000L
        }
}

object QuickRun {
  /** What a finished update means, or null while it is still running. */
  fun result(update: KomodoJson, now: Long): RunState? {
    if (update["status"].state != "complete") return null
    return RunState(
      phase = if (update["success"].bool) RunState.Phase.DONE else RunState.Phase.FAILED,
      time = update["end_ts"].time ?: now,
      updateId = update.id.ifEmpty { null },
    )
  }

  fun failure(error: Throwable, now: Long) =
    RunState(
      RunState.Phase.FAILED,
      now,
      message =
        when (error) {
          is KomodoException.Unreachable -> "No connection"
          is KomodoException.Denied -> "Not allowed"
          else -> null
        },
    )

  fun options(
    connectionId: String,
    stacks: List<KomodoJson>,
    deployments: List<KomodoJson>,
    procedures: List<KomodoJson>,
    actions: List<KomodoJson>,
    builds: List<KomodoJson>,
  ): List<Runnable> =
    listOf(
        ResourceType.STACK to stacks,
        ResourceType.DEPLOYMENT to deployments,
        ResourceType.PROCEDURE to procedures,
        ResourceType.ACTION to actions,
        ResourceType.BUILD to builds,
      )
      .flatMap { (type, items) ->
        items
          .filterNot { it.isTemplate }
          .flatMap { item ->
            RunOperation.entries
              .filter { it.type == type }
              .map { Runnable(connectionId, it, item.id, item["name"].string ?: "") }
          }
      }
}
