package com.brubytes.komodo_go.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import androidx.compose.runtime.Composable
import androidx.datastore.preferences.core.Preferences
import androidx.glance.GlanceId
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.provideContent
import androidx.glance.currentState

/** The five widgets. They only draw [WidgetState]; workers fill it. */
abstract class KomodoWidget(val kind: WidgetKind) : GlanceAppWidget() {
  override val sizeMode = SizeMode.Exact

  override suspend fun provideGlance(context: Context, id: GlanceId) = provideContent {
    Content(WidgetState.from(currentState<Preferences>()))
  }

  @Composable
  private fun Content(state: WidgetState) = WidgetFrame {
    when (kind) {
      WidgetKind.ATTENTION -> AttentionView(state)
      WidgetKind.QUICK_RUN -> QuickRunView(state)
      WidgetKind.UPDATES -> UpdatesView(state)
      WidgetKind.SERVERS -> ServersView(state)
      WidgetKind.SCHEDULES -> SchedulesView(state)
    }
  }

  companion object {
    fun of(kind: WidgetKind): KomodoWidget =
      when (kind) {
        WidgetKind.ATTENTION -> AttentionWidget()
        WidgetKind.QUICK_RUN -> QuickRunWidget()
        WidgetKind.UPDATES -> UpdatesWidget()
        WidgetKind.SERVERS -> ServersWidget()
        WidgetKind.SCHEDULES -> SchedulesWidget()
      }
  }
}

class AttentionWidget : KomodoWidget(WidgetKind.ATTENTION)

class QuickRunWidget : KomodoWidget(WidgetKind.QUICK_RUN)

class UpdatesWidget : KomodoWidget(WidgetKind.UPDATES)

class ServersWidget : KomodoWidget(WidgetKind.SERVERS)

class SchedulesWidget : KomodoWidget(WidgetKind.SCHEDULES)

abstract class KomodoWidgetReceiver(kind: WidgetKind) : GlanceAppWidgetReceiver() {
  override val glanceAppWidget: GlanceAppWidget = KomodoWidget.of(kind)

  /** After placing a widget, a reboot or an app update. */
  override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
    super.onUpdate(context, manager, ids)
    RefreshWorker.start(context)
  }

  override fun onRestored(context: Context, oldWidgetIds: IntArray?, newWidgetIds: IntArray?) {
    super.onRestored(context, oldWidgetIds, newWidgetIds)
    RefreshWorker.start(context)
  }
}

class AttentionReceiver : KomodoWidgetReceiver(WidgetKind.ATTENTION)

class QuickRunReceiver : KomodoWidgetReceiver(WidgetKind.QUICK_RUN)

class UpdatesReceiver : KomodoWidgetReceiver(WidgetKind.UPDATES)

class ServersReceiver : KomodoWidgetReceiver(WidgetKind.SERVERS)

class SchedulesReceiver : KomodoWidgetReceiver(WidgetKind.SCHEDULES)
