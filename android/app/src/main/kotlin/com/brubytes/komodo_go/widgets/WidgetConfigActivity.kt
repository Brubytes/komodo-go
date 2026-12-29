package com.brubytes.komodo_go.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.glance.appwidget.GlanceAppWidgetManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.serialization.json.Json

/**
 * Settings of one widget. The page is Flutter (`lib/composition/widgets/widget_config_app.dart`),
 * what it shows comes from here over the channel `app.komodo_go/widget_config`.
 */
class WidgetConfigActivity : FlutterActivity() {
  private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
  private var widgetId = AppWidgetManager.INVALID_APPWIDGET_ID
  private var kind: WidgetKind? = null

  override fun onCreate(savedInstanceState: Bundle?) {
    widgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
    kind = kindOf(this, widgetId)
    super.onCreate(savedInstanceState)
    // Leaving without saving takes a new widget off the Home Screen again.
    setResult(RESULT_CANCELED, result())
    if (kind == null) finish()
  }

  override fun onDestroy() {
    scope.cancel()
    super.onDestroy()
  }

  override fun getDartEntrypointFunctionName() = "widgetConfigMain"

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.komodo_go/widget_config")
      .setMethodCallHandler { call, result ->
        val kind = kind ?: return@setMethodCallHandler result.error("gone", null, null)
        scope.launch {
          try {
            when (call.method) {
              "load" -> result.success(load(kind))
              "options" -> result.success(options(kind, call.argument("connectionId")))
              "save" -> {
                save(
                  call.argument("connectionId"),
                  call.argument("pick"),
                  call.argument<List<String>>("actions") ?: emptyList(),
                )
                result.success(null)
                setResult(RESULT_OK, result())
                finish()
              }
              else -> result.notImplemented()
            }
          } catch (_: KomodoException) {
            result.error("unreachable", null, null)
          }
        }
      }
  }

  private fun result() = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)

  private fun glanceId() = GlanceAppWidgetManager(this).getGlanceIdBy(widgetId)

  private suspend fun load(kind: WidgetKind): Map<String, Any?> {
    val state = WidgetState.update(this, glanceId()) { it }
    return mapOf(
      "kind" to kind.name,
      "connections" to WidgetStore(this).connections.map { mapOf("id" to it.id, "name" to it.name) },
      "connectionId" to state.connectionId,
      "pick" to state.pick,
      "actions" to state.actions.map(::option),
    )
  }

  /** What can be picked; `data` comes back unchanged with "save". */
  private suspend fun options(kind: WidgetKind, connectionId: String?): List<Map<String, String>> {
    val connection =
      WidgetStore(this).connection(connectionId) ?: throw KomodoException.Unreachable()
    val loader = WidgetLoader(this)
    if (kind == WidgetKind.QUICK_RUN) return loader.runnables(connection).map(::option)
    val loaded = loader.load(kind, connection.id, null)
    return when (val value = loaded.value) {
      is Snapshot.Servers ->
        value.servers.map { option(it.id, it.name, "", ResourceType.SERVER, it.id) }
      is Snapshot.Schedules ->
        value.schedules.map { option(it.id, it.name, it.type.wire, it.type, it.id) }
      else -> throw KomodoException.Unreachable()
    }.sortedBy { it["title"]?.lowercase() }
  }

  private fun option(runnable: Runnable) =
    option(
      runnable.id,
      runnable.title,
      runnable.operation.type.wire,
      runnable.operation.type,
      Json.encodeToString(runnable),
    )

  private fun option(id: String, title: String, subtitle: String, type: ResourceType, data: String) =
    mapOf("id" to id, "title" to title, "subtitle" to subtitle, "type" to type.wire, "data" to data)

  private suspend fun save(connectionId: String?, pick: String?, actions: List<String>) {
    WidgetState.update(this, glanceId()) { state ->
      state.copy(
        connectionId = connectionId,
        pick = pick,
        actions = actions.map { Json.decodeFromString<Runnable>(it) },
        // Old content of another connection would be wrong.
        loaded = state.loaded?.takeIf { state.connectionId == connectionId },
      )
    }
    kind?.let { KomodoWidget.of(it).update(this, glanceId()) }
    RefreshWorker.start(applicationContext)
  }

  companion object {
    fun kindOf(context: Context, widgetId: Int): WidgetKind? {
      val provider = AppWidgetManager.getInstance(context).getAppWidgetInfo(widgetId)?.provider
      if (provider?.packageName != context.packageName) return null
      return when (provider.className) {
        AttentionReceiver::class.java.name -> WidgetKind.ATTENTION
        QuickRunReceiver::class.java.name -> WidgetKind.QUICK_RUN
        UpdatesReceiver::class.java.name -> WidgetKind.UPDATES
        ServersReceiver::class.java.name -> WidgetKind.SERVERS
        SchedulesReceiver::class.java.name -> WidgetKind.SCHEDULES
        else -> null
      }
    }

    fun intent(context: Context, widgetId: Int): Intent =
      Intent(context, WidgetConfigActivity::class.java)
        .setAction(AppWidgetManager.ACTION_APPWIDGET_CONFIGURE)
        .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
  }
}
