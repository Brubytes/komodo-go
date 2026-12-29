package com.brubytes.komodo_go.widgets

import android.content.Context
import android.os.Build
import androidx.glance.GlanceId
import androidx.glance.action.ActionParameters
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.action.ActionCallback
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.OutOfQuotaPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** Reads Komodo for all placed widgets: every half hour, and when asked to. */
class RefreshWorker(context: Context, params: WorkerParameters) :
  CoroutineWorker(context, params) {
  override suspend fun doWork(): Result {
    val manager = GlanceAppWidgetManager(applicationContext)
    val placed =
      WidgetKind.entries.flatMap { kind ->
        manager.getGlanceIds(KomodoWidget.of(kind).javaClass).map { kind to it }
      }
    if (placed.isEmpty()) {
      WorkManager.getInstance(applicationContext).cancelUniqueWork(PERIODIC)
      return Result.success()
    }

    val loader = WidgetLoader(applicationContext)
    val states =
      placed.map { (kind, id) ->
        Triple(kind, id, WidgetState.update(applicationContext, id) { it })
      }
    // Widgets with the same content share one read.
    val failed = coroutineScope {
      states
        .groupBy { (kind, _, state) -> kind to state.connectionId }
        .map { (key, group) ->
          async {
            if (key.first == WidgetKind.QUICK_RUN) {
              for ((_, id, state) in group) refreshRuns(loader, id, state)
              false
            } else {
              val previous = group.mapNotNull { it.third.loaded }.maxByOrNull { it.time ?: 0 }
              val loaded = loader.load(key.first, key.second, previous)
              for ((kind, id) in group.map { it.first to it.second }) {
                WidgetState.update(applicationContext, id) {
                  // The connection was changed in the meantime.
                  if (it.connectionId != key.second) it
                  else it.copy(loaded = loaded, retrying = false)
                }
                KomodoWidget.of(kind).update(applicationContext, id)
              }
              loaded.problem == Loaded.Problem.UNREACHABLE
            }
          }
        }
        .awaitAll()
        .any { it }
    }
    if (failed) start(applicationContext, delayMinutes = 15)
    return Result.success()
  }

  private suspend fun refreshRuns(loader: WidgetLoader, id: GlanceId, state: WidgetState) {
    for (runnable in state.actions) {
      val run = state.run(runnable.id)?.takeIf { it.phase == RunState.Phase.RUNNING } ?: continue
      val client = loader.client(runnable.connectionId) ?: continue
      val result = runCatching { client.runResult(run.updateId ?: return@runCatching null) }
      result.getOrNull()?.let { done ->
        WidgetState.update(applicationContext, id) { it.with(runnable.id, done) }
      }
    }
    QuickRunWidget().update(applicationContext, id)
  }

  companion object {
    private const val PERIODIC = "widgets-refresh"
    private const val NOW = "widgets-refresh-now"
    private const val LATER = "widgets-refresh-later"

    fun start(context: Context, delayMinutes: Long = 0) {
      val work = WorkManager.getInstance(context)
      if (delayMinutes > 0) {
        work.enqueueUniqueWork(
          LATER,
          ExistingWorkPolicy.REPLACE,
          OneTimeWorkRequestBuilder<RefreshWorker>()
            .setInitialDelay(delayMinutes, TimeUnit.MINUTES)
            .build(),
        )
        return
      }
      work.enqueueUniquePeriodicWork(
        PERIODIC,
        ExistingPeriodicWorkPolicy.KEEP,
        PeriodicWorkRequestBuilder<RefreshWorker>(30, TimeUnit.MINUTES)
          .setInitialDelay(30, TimeUnit.MINUTES)
          .build(),
      )
      // Replaced, not kept: the newest request knows the newest settings.
      work.enqueueUniqueWork(
        NOW,
        ExistingWorkPolicy.REPLACE,
        OneTimeWorkRequestBuilder<RefreshWorker>().apply { soon() }.build(),
      )
    }
  }
}

/** Before Android 12 this would need a notification; there it runs as normal work. */
private fun androidx.work.OneTimeWorkRequest.Builder.soon() {
  if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
    setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
  }
}

private suspend fun KomodoClient.runResult(updateId: String): RunState? =
  QuickRun.result(
    read("GetUpdate", JsonObject(mapOf("id" to JsonPrimitive(updateId)))),
    System.currentTimeMillis(),
  )

/** "Tap to retry". */
class RetryAction : ActionCallback {
  override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
    WidgetState.update(context, glanceId) { it.copy(retrying = true) }
    for (kind in WidgetKind.entries) {
      val widget = KomodoWidget.of(kind)
      if (glanceId in GlanceAppWidgetManager(context).getGlanceIds(widget.javaClass)) {
        widget.update(context, glanceId)
      }
    }
    RefreshWorker.start(context)
  }
}

/**
 * First tap asks, second tap runs. The button carries what it showed, so two quick taps on
 * "Restart" never run anything unconfirmed.
 */
class RunAction : ActionCallback {
  override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
    val id = parameters[RUNNABLE] ?: return
    val confirmed = parameters[CONFIRMED] ?: false
    val now = System.currentTimeMillis()
    var run = false
    WidgetState.update(context, glanceId) { state ->
      val phase = state.run(id, now)?.phase
      run = confirmed && phase == RunState.Phase.ASKING
      when {
        run -> state.with(id, RunState(RunState.Phase.RUNNING, now))
        phase == RunState.Phase.RUNNING -> state
        else -> state.with(id, RunState(RunState.Phase.ASKING, now))
      }
    }
    QuickRunWidget().update(context, glanceId)
    val widgetId = GlanceAppWidgetManager(context).getAppWidgetId(glanceId)
    if (run) QuickRunWorker.run(context, widgetId, id)
    else QuickRunWorker.reset(context, widgetId, id, 8)
  }

  companion object {
    val RUNNABLE = ActionParameters.Key<String>("runnable")
    val CONFIRMED = ActionParameters.Key<Boolean>("confirmed")
  }
}

/** Runs a Quick run action and follows it, or puts its button back to normal. */
class QuickRunWorker(context: Context, params: WorkerParameters) :
  CoroutineWorker(context, params) {
  private val widgetId = inputData.getInt(WIDGET, 0)
  private val runnableId = inputData.getString(RUNNABLE) ?: ""
  private lateinit var glanceId: GlanceId

  override suspend fun doWork(): Result {
    // The widget may be gone by now.
    glanceId =
      runCatching { GlanceAppWidgetManager(applicationContext).getGlanceIdBy(widgetId) }
        .getOrNull() ?: return Result.success()
    if (inputData.getBoolean(RESET, false)) {
      show { state -> if (state.run(runnableId) == null) state.with(runnableId, null) else state }
      return Result.success()
    }

    var known: RunState? = null
    var send = false
    val state =
      show { state ->
        known = state.run(runnableId)
        send = known?.let { it.phase == RunState.Phase.RUNNING && !it.sent } ?: false
        if (send) state.with(runnableId, known!!.copy(sent = true)) else state
      }
    val runnable = state.actions.firstOrNull { it.id == runnableId } ?: return Result.success()
    if (known?.phase != RunState.Phase.RUNNING) return Result.success()

    val done = follow(runnable, if (send) null else known?.updateId, send)
    if (done != null) {
      show { it.with(runnableId, done) }
      val seconds = (done.expires - System.currentTimeMillis()) / 1000
      reset(applicationContext, widgetId, runnableId, maxOf(seconds, 1))
    }
    return Result.success()
  }

  /** Null when it still runs after a while; the next refresh looks again. */
  private suspend fun follow(runnable: Runnable, known: String?, send: Boolean): RunState? {
    val started = System.currentTimeMillis()
    val connection = WidgetStore(applicationContext).connection(runnable.connectionId)
    if (connection == null) return failed("Connection gone")
    if (connection.isDemo) return RunState(RunState.Phase.DONE, started)
    val client =
      WidgetLoader(applicationContext).client(connection.id) ?: return failed("Not connected")

    var updateId = known
    if (send) {
      try {
        val update =
          client.execute(runnable.operation.wire, runnable.operation.params(runnable.targetId))
        QuickRun.result(update, started)?.let { return it }
        updateId = update.id
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        return QuickRun.failure(e, System.currentTimeMillis())
      }
      show { state ->
        state.with(runnableId, state.runs[runnableId]?.copy(updateId = updateId))
      }
    }
    // Android stopped the first try before it knew the update.
    if (updateId.isNullOrEmpty()) return failed("Result unknown")

    while (System.currentTimeMillis() - started < FOLLOW) {
      delay(if (System.currentTimeMillis() - started < 10_000) 1_000L else 4_000L)
      try {
        client.runResult(updateId)?.let { return it }
      } catch (_: KomodoException) {
        // Komodo may restart itself; keep asking.
      }
    }
    return null
  }

  private fun failed(message: String) =
    RunState(RunState.Phase.FAILED, System.currentTimeMillis(), message = message)

  private suspend fun show(change: (WidgetState) -> WidgetState): WidgetState {
    val state = WidgetState.update(applicationContext, glanceId, change)
    QuickRunWidget().update(applicationContext, glanceId)
    return state
  }

  companion object {
    private const val WIDGET = "widget"
    private const val RUNNABLE = "runnable"
    private const val RESET = "reset"

    /** Android stops work after ten minutes. */
    private const val FOLLOW = 9 * 60_000L

    fun run(context: Context, widgetId: Int, runnableId: String) {
      WorkManager.getInstance(context)
        .enqueueUniqueWork(
          "run|$widgetId|$runnableId",
          ExistingWorkPolicy.REPLACE,
          OneTimeWorkRequestBuilder<QuickRunWorker>()
            .setInputData(workDataOf(WIDGET to widgetId, RUNNABLE to runnableId))
            .apply { soon() }
            .build(),
        )
    }

    fun reset(context: Context, widgetId: Int, runnableId: String, seconds: Long) {
      WorkManager.getInstance(context)
        .enqueueUniqueWork(
          "reset|$widgetId|$runnableId",
          ExistingWorkPolicy.REPLACE,
          OneTimeWorkRequestBuilder<QuickRunWorker>()
            .setInputData(
              workDataOf(WIDGET to widgetId, RUNNABLE to runnableId, RESET to true)
            )
            .setInitialDelay(seconds, TimeUnit.SECONDS)
            .build(),
        )
    }
  }
}
