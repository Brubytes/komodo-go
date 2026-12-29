package com.brubytes.komodo_go.widgets

import android.content.Context
import android.content.Intent
import android.net.Uri
import com.brubytes.komodo_go.MainActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Connects the app with its widgets: hands them the connections and passes taps on them to Dart.
 * Channel `app.komodo_go/widgets`, see `lib/core/platform/home_widgets.dart`.
 */
class WidgetBridge(private val context: Context, messenger: BinaryMessenger) {
  private val channel = MethodChannel(messenger, "app.komodo_go/widgets")

  /** A tap that Dart did not ask for yet (cold start). */
  private var pendingLink: Map<String, String?>? = null

  init {
    channel.setMethodCallHandler { call, result ->
      when (call.method) {
        "sync" -> {
          sync(call.arguments as? Map<*, *> ?: emptyMap<String, Any>())
          result.success(null)
        }
        "reload" -> {
          RefreshWorker.start(context)
          result.success(null)
        }
        "takeLink" -> {
          result.success(pendingLink)
          pendingLink = null
        }
        else -> result.notImplemented()
      }
    }
  }

  fun open(intent: Intent?) {
    val uri = intent?.data ?: return
    if (uri.scheme != "komodogo" || uri.host != "open") return
    // Reopened from the recent apps, not tapped again.
    if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
    pendingLink = uri.queryParameterNames.associateWith { uri.getQueryParameter(it) }
    channel.invokeMethod("linkOpened", null)
  }

  private fun sync(arguments: Map<*, *>) {
    val connections = mutableListOf<WidgetConnection>()
    val credentials = mutableMapOf<String, WidgetCredentials>()
    for (item in arguments["connections"] as? List<*> ?: emptyList<Any>()) {
      val map = item as? Map<*, *> ?: continue
      val id = map["id"] as? String ?: continue
      val name = map["name"] as? String ?: continue
      connections += WidgetConnection(id, name, map["isDemo"] as? Boolean ?: false)
      val baseUrl = map["baseUrl"] as? String ?: continue
      val headers = map["headers"] as? Map<*, *> ?: continue
      credentials[id] =
        WidgetCredentials(baseUrl, headers.entries.associate { "${it.key}" to "${it.value}" })
    }
    val dismissed = arguments["dismissedUpdateIds"] as? List<*> ?: emptyList<Any>()
    WidgetStore(context)
      .save(
        connections,
        arguments["activeId"] as? String,
        dismissed.filterIsInstance<String>().toSet(),
        credentials,
      )
    RefreshWorker.start(context)
  }

  companion object {
    /** Opens [route] in the app, on [connection]. */
    fun intent(context: Context, route: String, connection: WidgetConnection?): Intent {
      val uri =
        Uri.Builder()
          .scheme("komodogo")
          .authority("open")
          .appendQueryParameter("route", route)
          .apply { connection?.let { appendQueryParameter("connection", it.id) } }
          .build()
      return Intent(Intent.ACTION_VIEW, uri, context, MainActivity::class.java)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
  }
}
