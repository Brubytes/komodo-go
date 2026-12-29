package com.brubytes.komodo_go.widgets

import android.content.Context
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.glance.GlanceId
import androidx.glance.appwidget.state.updateAppWidgetState
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** Everything one placed widget knows: how it is set up and what it shows. */
@Serializable
data class WidgetState(
  /** Null follows the connection open in the app. */
  val connectionId: String? = null,
  /** Id of the server or schedule to show; null picks the worst. */
  val pick: String? = null,
  val actions: List<Runnable> = emptyList(),
  /** Quick run buttons that are not idle, by [Runnable.id]. */
  val runs: Map<String, RunState> = emptyMap(),
  val loaded: Loaded? = null,
  /** "Tap to retry" was tapped. */
  val retrying: Boolean = false,
) {
  fun run(id: String, now: Long = System.currentTimeMillis()): RunState? =
    runs[id]?.takeIf { it.expires > now }

  fun with(id: String, run: RunState?): WidgetState =
    copy(runs = if (run == null) runs - id else runs + (id to run))

  companion object {
    private val key = stringPreferencesKey("state")
    private val json = Json { ignoreUnknownKeys = true }

    /** A state from an older version that no longer fits starts over. */
    fun from(prefs: Preferences): WidgetState =
      prefs[key]?.let { runCatching { json.decodeFromString<WidgetState>(it) }.getOrNull() }
        ?: WidgetState()

    /** Changes the state in one step and returns the new one. */
    suspend fun update(
      context: Context,
      id: GlanceId,
      change: (WidgetState) -> WidgetState,
    ): WidgetState {
      var result = WidgetState()
      updateAppWidgetState(context, id) { prefs ->
        result = change(from(prefs))
        prefs[key] = json.encodeToString(result)
      }
      return result
    }
  }
}
