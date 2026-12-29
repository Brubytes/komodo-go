package com.brubytes.komodo_go.widgets

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.os.Build
import android.text.format.DateFormat
import android.text.format.DateUtils
import androidx.annotation.ColorRes
import androidx.annotation.DrawableRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalGlanceId
import androidx.glance.LocalSize
import androidx.glance.action.Action
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.LinearProgressIndicator
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ColumnScope
import androidx.glance.layout.Row
import androidx.glance.layout.RowScope
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.brubytes.komodo_go.R
import java.util.Calendar
import java.util.Date
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt

// Same content and wording as ios/KomodoWidgets/Views.

// region Building blocks

@DrawableRes
private fun iconRes(name: String): Int =
  when (name) {
    "server" -> R.drawable.widget_icon_server
    "layers" -> R.drawable.widget_icon_layers
    "rocket" -> R.drawable.widget_icon_rocket
    "hammer" -> R.drawable.widget_icon_hammer
    "folder-git" -> R.drawable.widget_icon_folder_git
    "folder-sync" -> R.drawable.widget_icon_folder_sync
    "route" -> R.drawable.widget_icon_route
    "clapperboard" -> R.drawable.widget_icon_clapperboard
    "refresh-ccw" -> R.drawable.widget_icon_refresh_ccw
    "octagon-alert" -> R.drawable.widget_icon_octagon_alert
    "circle-alert" -> R.drawable.widget_icon_circle_alert
    "circle-check" -> R.drawable.widget_icon_circle_check
    "circle-arrow-up" -> R.drawable.widget_icon_circle_arrow_up
    "circle-question-mark" -> R.drawable.widget_icon_circle_question_mark
    "calendar-days" -> R.drawable.widget_icon_calendar_days
    "clock" -> R.drawable.widget_icon_clock
    "loader" -> R.drawable.widget_icon_loader
    "lock" -> R.drawable.widget_icon_lock
    "unplug" -> R.drawable.widget_icon_unplug
    "zap" -> R.drawable.widget_icon_zap
    else -> R.drawable.widget_icon_triangle_alert
  }

/** For shapes and icons. */
@ColorRes
private fun Tone.accent(): Int =
  when (this) {
    Tone.GOOD -> R.color.widget_good
    Tone.WARNING -> R.color.widget_warning
    Tone.CRITICAL -> R.color.widget_critical
    Tone.NEUTRAL -> R.color.widget_neutral
    Tone.UNKNOWN -> R.color.widget_unknown
  }

/** For text, with enough contrast. */
@ColorRes
private fun Tone.label(): Int =
  when (this) {
    Tone.GOOD -> R.color.widget_good_text
    Tone.WARNING -> R.color.widget_warning_text
    Tone.CRITICAL -> R.color.widget_critical_text
    Tone.NEUTRAL -> R.color.widget_neutral_text
    Tone.UNKNOWN -> R.color.widget_unknown_text
  }

@Composable
private fun Label(
  text: String,
  size: Int,
  @ColorRes color: Int = R.color.widget_text,
  weight: FontWeight = FontWeight.Normal,
  modifier: GlanceModifier = GlanceModifier,
) =
  Text(
    text,
    modifier,
    TextStyle(color = ColorProvider(color), fontSize = size.sp, fontWeight = weight),
    maxLines = 1,
  )

@Composable
private fun Icon(name: String, size: Int, @ColorRes color: Int) =
  Image(
    ImageProvider(iconRes(name)),
    contentDescription = null,
    modifier = GlanceModifier.size(size.dp),
    colorFilter = ColorFilter.tint(ColorProvider(color)),
  )

@Composable
fun WidgetFrame(content: @Composable () -> Unit) {
  var modifier =
    GlanceModifier.fillMaxSize()
      .appWidgetBackground()
      .background(ImageProvider(R.drawable.widget_background))
  if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
    modifier = modifier.cornerRadius(android.R.dimen.system_app_widget_background_radius)
  }
  Box(modifier) { content() }
}

private val PADDING = 16.dp

private val isSmall: Boolean
  @Composable get() = LocalSize.current.width < 230.dp

/** How many rows of [height] fit next to [taken] by the rest. */
@Composable
private fun rowsThatFit(height: Dp, taken: Dp, most: Int): Int {
  val scale = LocalContext.current.resources.configuration.fontScale
  val space = LocalSize.current.height - PADDING * 2 - taken * scale
  return (space / (height * scale)).toInt().coerceIn(1, most)
}

@Composable
private fun open(route: String, connection: WidgetConnection?): Action =
  actionStartActivity(WidgetBridge.intent(LocalContext.current, route, connection))

/** Big symbol with an optional number, then up to three lines: every small widget. */
@Composable
private fun SmallCard(
  icon: String,
  @ColorRes iconColor: Int,
  title: String,
  line: String? = null,
  note: String? = null,
  count: Int? = null,
  @ColorRes lineColor: Int = R.color.widget_secondary,
  @ColorRes titleColor: Int = R.color.widget_text,
  action: Action? = null,
) =
  Column(
    GlanceModifier.fillMaxSize()
      .let { if (action == null) it else it.clickable(action) }
      .padding(PADDING)
  ) {
    Row(GlanceModifier.height(32.dp), verticalAlignment = Alignment.CenterVertically) {
      Icon(icon, if (count == null) 28 else 24, iconColor)
      if (count != null) {
        Spacer(GlanceModifier.width(7.dp))
        Label("$count", 26, lineColor, FontWeight.Bold)
      }
    }
    Spacer(GlanceModifier.defaultWeight())
    Label(title, 16, titleColor, FontWeight.Bold)
    if (line != null) Label(line, 13, lineColor, FontWeight.Medium)
    if (note != null) Label(note, 12, R.color.widget_secondary)
  }

/** Icon, name and something on the right: a row of the wide widgets. */
@Composable
private fun ColumnScope.WidgetRow(
  icon: String,
  @ColorRes iconColor: Int,
  title: String,
  action: Action,
  trailing: @Composable () -> Unit,
) =
  Row(
    GlanceModifier.fillMaxWidth().defaultWeight().clickable(action),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    Icon(icon, 18, iconColor)
    Spacer(GlanceModifier.width(10.dp))
    Label(title, 14, weight = FontWeight.Bold, modifier = GlanceModifier.defaultWeight())
    Spacer(GlanceModifier.width(8.dp))
    trailing()
  }

@Composable
private fun Header(title: String, loaded: Loaded) =
  Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
    Label(title, 14, weight = FontWeight.Bold, modifier = GlanceModifier.defaultWeight())
    Spacer(GlanceModifier.width(8.dp))
    val time = loaded.time?.short(LocalContext.current)
    Label(listOfNotNull(loaded.connection?.name, time).joinToString(), 12, R.color.widget_secondary)
  }

/**
 * Shows [content] when there is data, otherwise why not. Old data is never passed off as current:
 * it appears here as "last known", in the words of [summary].
 */
@Composable
private inline fun <reified T : Snapshot> LoadedView(
  state: WidgetState,
  summary: (T) -> String,
  content: @Composable (T, Loaded) -> Unit,
) {
  val loaded = state.loaded
  val context = LocalContext.current
  if (loaded == null) {
    SmallCard("loader", R.color.widget_secondary, "Loading", action = open("/", null))
    return
  }
  val name = loaded.connection?.name
  val value = loaded.value as? T
  when (loaded.problem) {
    Loaded.Problem.NOT_CONNECTED ->
      SmallCard(
        "unplug", R.color.widget_secondary, "Not connected", "Open Komodo Go", "to add a server",
        action = open("/", null),
      )
    Loaded.Problem.DENIED ->
      SmallCard(
        "lock", R.color.widget_secondary, "Access denied", "Check the API key", name,
        action = open("/", loaded.connection),
      )
    Loaded.Problem.UNREACHABLE -> {
      val time = loaded.time?.short(context)
      val known = if (value == null || time == null) null else "${summary(value)} at $time"
      Unreachable(name ?: "", known, loaded.tried.short(context), state.retrying)
    }
    null -> if (value != null) content(value, loaded)
  }
}

@Composable
private fun Unreachable(name: String, known: String?, tried: String, retrying: Boolean) {
  val retry = actionRunCallback<RetryAction>()
  if (isSmall) {
    SmallCard(
      "unplug", R.color.widget_secondary, "No connection", known ?: name,
      if (retrying) "Trying…" else "Tap to retry", action = retry,
    )
    return
  }
  Column(GlanceModifier.fillMaxSize().clickable(retry).padding(PADDING)) {
    Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
      Icon("unplug", 18, R.color.widget_secondary)
      Spacer(GlanceModifier.width(8.dp))
      Label(
        "Can’t reach $name", 14, weight = FontWeight.Bold,
        modifier = GlanceModifier.defaultWeight(),
      )
      Label("Tried $tried", 12, R.color.widget_secondary)
    }
    Spacer(GlanceModifier.defaultWeight())
    if (known != null) {
      Label("Last known", 12, R.color.widget_secondary)
      Label(known, 14, R.color.widget_secondary, FontWeight.Medium)
      Spacer(GlanceModifier.defaultWeight())
    }
    Label(
      if (retrying) "Trying…" else "Is your VPN on? Tap to retry.", 13, weight = FontWeight.Medium,
    )
  }
}

/** "14:32" today, "Sun 04:00" within a week, else "1 Dec". */
private fun Long.short(context: Context): String {
  val time = DateFormat.getTimeFormat(context).format(Date(this))
  if (DateUtils.isToday(this)) return time
  fun day(time: Long): Long {
    val offset = Calendar.getInstance().timeZone.getOffset(time)
    return Math.floorDiv(time + offset, DateUtils.DAY_IN_MILLIS)
  }
  val near = abs(day(this) - day(System.currentTimeMillis())) < 7
  val locale = Locale.getDefault()
  val pattern = DateFormat.getBestDateTimePattern(locale, if (near) "EEE" else "dMMM")
  val date = DateFormat.format(pattern, this)
  return if (near) "$date $time" else "$date"
}

/** Gigabytes for people: "49 GB", "3.6 TB". */
private fun Double.gigabytes(): String =
  if (this >= 1000) "%.1f TB".format(Locale.getDefault(), this / 1000) else "${roundToInt()} GB"

// endregion

// region Attention

private fun issues(count: Int) =
  when (count) {
    0 -> "No issues"
    1 -> "1 issue"
    else -> "$count issues"
  }

@Composable
fun AttentionView(state: WidgetState) =
  LoadedView<Snapshot.Attention>(state, { issues(it.items.size) }) { value, loaded ->
    val large = LocalSize.current.height >= 280.dp
    if (isSmall || (value.items.isEmpty() && !large)) AttentionSmall(value, loaded)
    else AttentionList(value, loaded, large)
  }

@Composable
private fun AttentionSmall(value: Snapshot.Attention, loaded: Loaded) {
  val context = LocalContext.current
  val first = value.items.firstOrNull()
  val checked = loaded.time?.let { "Checked ${it.short(context)}" }
  if (first != null) {
    val tone = if (first.critical) Tone.CRITICAL else Tone.WARNING
    // A single problem opens itself, several open the dashboard.
    val route = if (value.items.size == 1) first.route else null
    SmallCard(
      if (first.critical) "octagon-alert" else "circle-alert", tone.accent(), first.title,
      first.label,
      if (value.items.size > 1) "and ${value.items.size - 1} more" else first.since?.short(context),
      value.items.size, tone.label(), action = open(route ?: "/", loaded.connection),
    )
  } else if (value.incomplete) {
    SmallCard(
      "circle-question-mark", R.color.widget_secondary, "Not all checked", "No access to alerts",
      checked, action = open("/", loaded.connection),
    )
  } else {
    val counts = value.counts.take(2).joinToString { "${it.total} ${it.label.lowercase()}" }
    SmallCard(
      "circle-check", Tone.GOOD.accent(), "No issues", counts, checked,
      action = open("/", loaded.connection),
    )
  }
}

@Composable
private fun AttentionList(value: Snapshot.Attention, loaded: Loaded, large: Boolean) {
  val context = LocalContext.current
  val count = value.items.size
  val rows = if (large) rowsThatFit(46.dp, 110.dp, 6) else rowsThatFit(32.dp, 22.dp, 4)
  Column(GlanceModifier.fillMaxSize().clickable(open("/", loaded.connection)).padding(PADDING)) {
    Header(
      when (count) {
        0 -> if (value.incomplete) "Not all checked" else "No issues"
        1 -> "1 needs attention"
        else -> "$count need attention"
      },
      loaded,
    )
    Spacer(GlanceModifier.height(4.dp))
    Column(GlanceModifier.fillMaxWidth().defaultWeight()) {
      for (item in value.items.take(rows)) {
        val tone = if (item.critical) Tone.CRITICAL else Tone.WARNING
        val action = open(item.route ?: "/", loaded.connection)
        WidgetRow(item.icon, tone.accent(), item.title, action) {
          val since = item.since?.short(context)
          if (large && since != null) {
            Column(horizontalAlignment = Alignment.End) {
              Label(item.label, 13, tone.label(), FontWeight.Medium)
              Label("Since $since", 12, R.color.widget_secondary)
            }
          } else {
            Label(listOfNotNull(item.label, since).joinToString(" "), 13, tone.label(), FontWeight.Medium)
          }
        }
      }
      // Few rows keep their height instead of stretching over the widget.
      if (large) repeat(minOf(rows, 4) - count) { Spacer(GlanceModifier.defaultWeight()) }
    }
    if (large) {
      Spacer(
        GlanceModifier.fillMaxWidth().height(1.dp).background(ColorProvider(R.color.widget_line))
      )
      Spacer(GlanceModifier.height(10.dp))
      Row(GlanceModifier.fillMaxWidth()) {
        for (counts in value.counts) Donut(counts, GlanceModifier.defaultWeight())
      }
    }
  }
}

@Composable
private fun Donut(count: StateCount, modifier: GlanceModifier) =
  Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
    Box(GlanceModifier.size(46.dp), contentAlignment = Alignment.Center) {
      Image(
        ImageProvider(donut(LocalContext.current, count)),
        contentDescription = null,
        modifier = GlanceModifier.fillMaxSize(),
      )
      Label("${count.total}", 13, weight = FontWeight.Bold)
    }
    Label(count.label, 12, R.color.widget_secondary)
  }

/** RemoteViews cannot draw arcs. The accent colors are the same in light and dark. */
private fun donut(context: Context, count: StateCount): Bitmap {
  val density = context.resources.displayMetrics.density
  val size = (46 * density).roundToInt()
  val stroke = 6 * density
  val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
  val canvas = Canvas(bitmap)
  val paint =
    Paint(Paint.ANTI_ALIAS_FLAG).apply {
      style = Paint.Style.STROKE
      strokeWidth = stroke
    }
  val used = Tone.entries.filter { (count.counts[it] ?: 0) > 0 }
  if (used.isEmpty()) {
    paint.color = 0x40808080
    canvas.drawCircle(size / 2f, size / 2f, (size - stroke) / 2, paint)
  }
  val gap = if (used.size > 1) 8f else 0f
  var start = -90f
  for (tone in used) {
    val sweep = 360f * (count.counts[tone] ?: 0) / count.total
    paint.color = context.getColor(tone.accent())
    val edge = stroke / 2
    canvas.drawArc(
      edge, edge, size - edge, size - edge, start + gap / 2, maxOf(sweep - gap, 3f), false, paint,
    )
    start += sweep
  }
  return bitmap
}

// endregion

// region Updates

@Composable
fun UpdatesView(state: WidgetState) =
  LoadedView<Snapshot.Updates>(state, { "${it.stacks.size} with updates" }) { value, loaded ->
    val names = value.stacks.map { it.name }
    val review = open("/resources/stacks?updates=1", loaded.connection)
    if (names.isEmpty()) {
      SmallCard(
        "circle-check", Tone.GOOD.accent(), "Up to date",
        if (value.total == 1) "1 stack" else "${value.total} stacks",
        loaded.time?.let { "Checked ${it.short(LocalContext.current)}" },
        action = open("/resources/stacks", loaded.connection),
      )
    } else if (isSmall) {
      SmallCard(
        "circle-arrow-up", Tone.WARNING.accent(), if (names.size == 1) "Update" else "Updates",
        names.take(2).joinToString(), if (names.size > 2) "and ${names.size - 2} more" else null,
        names.size, Tone.WARNING.label(), action = review,
      )
    } else {
      UpdatesList(value, loaded, review)
    }
  }

@Composable
private fun UpdatesList(value: Snapshot.Updates, loaded: Loaded, review: Action) {
  val count = value.stacks.size
  val fit = rowsThatFit(30.dp, 36.dp, 8)
  // The last row lists the rest when not all fit.
  val shown = value.stacks.take(if (count > fit) maxOf(fit - 1, 1) else fit)
  val rest = value.stacks.drop(shown.size).map { it.name }
  Column(GlanceModifier.fillMaxSize().clickable(review).padding(PADDING)) {
    Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
      Icon("circle-arrow-up", 20, Tone.WARNING.accent())
      Spacer(GlanceModifier.width(8.dp))
      Label(
        if (count == 1) "1 stack has an update" else "$count stacks have updates", 14,
        weight = FontWeight.Bold, modifier = GlanceModifier.defaultWeight(),
      )
      Box(
        GlanceModifier.background(ImageProvider(R.drawable.widget_button))
          .clickable(review)
          .padding(horizontal = 14.dp, vertical = 7.dp)
      ) {
        Label("Review", 13, R.color.widget_on_brand, FontWeight.Medium)
      }
    }
    Column(GlanceModifier.fillMaxWidth().defaultWeight()) {
      for (stack in shown) {
        WidgetRow(
          "layers", Tone.WARNING.accent(), stack.name,
          open(ResourceType.STACK.route(stack.id, stack.name), loaded.connection),
        ) {
          val services = if (stack.services == 1) "1 service" else "${stack.services} services"
          Label(services, 13, R.color.widget_secondary)
        }
      }
      if (rest.isNotEmpty()) {
        Box(
          GlanceModifier.fillMaxWidth().defaultWeight().padding(start = 28.dp),
          contentAlignment = Alignment.CenterStart,
        ) {
          val text = if (rest.size > 2) "and ${rest.size} more" else rest.joinToString()
          Label(text, 13, R.color.widget_secondary)
        }
      }
    }
  }
}

// endregion

// region Servers

@Composable
fun ServersView(state: WidgetState) {
  fun picked(value: Snapshot.Servers) =
    if (state.pick == null) value.servers.firstOrNull()
    else value.servers.firstOrNull { it.id == state.pick }

  LoadedView<Snapshot.Servers>(
    state,
    { value ->
      val server = picked(value)
      if (server?.disk == null) "${value.servers.size} servers"
      else "${server.name} ${server.disk.percent.roundToInt()}%"
    },
  ) { value, loaded ->
    val server = picked(value)
    if (value.servers.isEmpty() || (isSmall && server == null)) {
      SmallCard(
        "server", R.color.widget_secondary,
        if (value.servers.isEmpty()) "No servers" else "Server gone", loaded.connection?.name,
        action = open("/resources/servers", loaded.connection),
      )
    } else if (isSmall && server != null) {
      ServerSmall(server, loaded)
    } else {
      Column(
        GlanceModifier.fillMaxSize()
          .clickable(open("/resources/servers", loaded.connection))
          .padding(PADDING)
      ) {
        for (item in value.servers.take(rowsThatFit(40.dp, 0.dp, 8))) ServerRow(item, loaded)
      }
    }
  }
}

@Composable
private fun open(server: Snapshot.Servers.Server, loaded: Loaded) =
  open(ResourceType.SERVER.route(server.id, server.name), loaded.connection)

private fun noDisk(server: Snapshot.Servers.Server) =
  if (server.state == "disabled") "Disabled" else "No disk data"

@ColorRes
private fun diskColor(server: Snapshot.Servers.Server) =
  if (server.diskTone == Tone.GOOD) R.color.widget_text else server.diskTone.label()

@Composable
private fun Bar(server: Snapshot.Servers.Server, modifier: GlanceModifier) =
  LinearProgressIndicator(
    progress = ((server.disk?.percent ?: 0.0) / 100).toFloat().coerceIn(0f, 1f),
    modifier = modifier.height(6.dp),
    color = ColorProvider(server.diskTone.accent()),
    backgroundColor = ColorProvider(R.color.widget_line),
  )

@Composable
private fun ServerSmall(server: Snapshot.Servers.Server, loaded: Loaded) =
  Column(GlanceModifier.fillMaxSize().clickable(open(server, loaded)).padding(PADDING)) {
    Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
      Icon("server", 18, server.tone.accent())
      Spacer(GlanceModifier.width(7.dp))
      Label(server.name, 14, weight = FontWeight.Bold)
    }
    Spacer(GlanceModifier.defaultWeight())
    val disk = server.disk
    if (server.unreachable) {
      Label("Unreachable", 16, Tone.CRITICAL.label(), FontWeight.Bold)
      server.since?.let {
        Label("Since ${it.short(LocalContext.current)}", 13, R.color.widget_secondary)
      }
    } else if (disk != null) {
      Row(verticalAlignment = Alignment.Bottom) {
        Label("${disk.percent.roundToInt()}%", 26, diskColor(server), FontWeight.Bold)
        Spacer(GlanceModifier.width(5.dp))
        Label(
          "disk", 13, R.color.widget_secondary, FontWeight.Medium,
          GlanceModifier.padding(bottom = 4.dp),
        )
      }
      Bar(server, GlanceModifier.fillMaxWidth())
      Spacer(GlanceModifier.height(4.dp))
      Label("${disk.freeGb.gigabytes()} free", 13, weight = FontWeight.Medium)
      Label(disk.mount, 12, R.color.widget_secondary)
    } else {
      Label(noDisk(server), 16, weight = FontWeight.Bold)
    }
  }

@Composable
private fun ColumnScope.ServerRow(server: Snapshot.Servers.Server, loaded: Loaded) =
  Row(
    GlanceModifier.fillMaxWidth().defaultWeight().clickable(open(server, loaded)),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    val disk = server.disk
    val since = server.since?.let { "since ${it.short(LocalContext.current)}" } ?: "no answer"
    Icon("server", 18, server.tone.accent())
    Spacer(GlanceModifier.width(10.dp))
    Column(GlanceModifier.width(96.dp)) {
      Label(server.name, 13, weight = FontWeight.Bold)
      val detail = if (server.unreachable) since else disk?.mount
      if (!detail.isNullOrEmpty()) Label(detail, 12, R.color.widget_secondary)
    }
    Spacer(GlanceModifier.width(10.dp))
    if (server.unreachable || disk == null) {
      Spacer(GlanceModifier.defaultWeight())
      if (server.unreachable) Label("Unreachable", 13, Tone.CRITICAL.label(), FontWeight.Medium)
      else Label(noDisk(server), 13, R.color.widget_secondary)
    } else {
      Bar(server, GlanceModifier.defaultWeight())
      Column(GlanceModifier.width(84.dp), horizontalAlignment = Alignment.End) {
        Label("${disk.percent.roundToInt()}%", 13, diskColor(server), FontWeight.Bold)
        Label("${disk.freeGb.gigabytes()} free", 12, R.color.widget_secondary)
      }
    }
  }

// endregion

// region Schedules

private class ScheduleLook(
  val icon: String,
  @ColorRes val accent: Int,
  val text: String,
  @ColorRes val color: Int,
)

private fun look(schedule: Snapshot.Schedules.Schedule, context: Context): ScheduleLook {
  val last = schedule.lastRun?.short(context) ?: ""
  val critical = Tone.CRITICAL
  val muted = R.color.widget_secondary
  if (schedule.broken) {
    return ScheduleLook("octagon-alert", critical.accent(), "Invalid schedule", critical.label())
  }
  return when (schedule.result) {
    Snapshot.Schedules.Result.FAILED ->
      ScheduleLook("octagon-alert", critical.accent(), "Failed $last", critical.label())
    Snapshot.Schedules.Result.RUNNING ->
      ScheduleLook("loader", R.color.widget_running, "Running", R.color.widget_running)
    Snapshot.Schedules.Result.OK ->
      ScheduleLook("circle-check", Tone.GOOD.accent(), "Ran $last", Tone.GOOD.label())
    Snapshot.Schedules.Result.NEVER -> ScheduleLook("clock", muted, "Not run yet", muted)
    Snapshot.Schedules.Result.UNKNOWN ->
      ScheduleLook("circle-question-mark", muted, "Ran $last", muted)
  }
}

private fun next(schedule: Snapshot.Schedules.Schedule, context: Context): String? =
  if (schedule.broken) "Won’t run" else schedule.nextRun?.let { "Next ${it.short(context)}" }

@Composable
fun SchedulesView(state: WidgetState) =
  LoadedView<Snapshot.Schedules>(
    state,
    { value ->
      val failed = value.schedules.count { it.failed }
      if (failed == 0) "All fine" else "$failed failed"
    },
  ) { value, loaded ->
    val context = LocalContext.current
    val all = open("/resources/schedules", loaded.connection)
    val schedule =
      if (state.pick == null) value.schedules.firstOrNull()
      else value.schedules.firstOrNull { it.id == state.pick }
    if (value.schedules.isEmpty() || (isSmall && schedule == null)) {
      SmallCard(
        "calendar-days", R.color.widget_secondary,
        if (value.schedules.isEmpty()) "No schedules" else "Schedule gone",
        loaded.connection?.name, action = all,
      )
    } else if (isSmall && schedule != null) {
      val look = look(schedule, context)
      SmallCard(
        look.icon, look.accent, schedule.name, look.text, next(schedule, context),
        lineColor = look.color,
        action = open(schedule.type.route(schedule.targetId, schedule.name), loaded.connection),
      )
    } else {
      Column(GlanceModifier.fillMaxSize().clickable(all).padding(PADDING)) {
        for (item in value.schedules.take(rowsThatFit(40.dp, 0.dp, 8))) {
          val look = look(item, context)
          WidgetRow(
            look.icon, look.accent, item.name,
            open(item.type.route(item.targetId, item.name), loaded.connection),
          ) {
            Column(horizontalAlignment = Alignment.End) {
              Label(look.text, 13, look.color, FontWeight.Medium)
              next(item, context)?.let { Label(it, 12, R.color.widget_secondary) }
            }
          }
        }
      }
    }
  }

// endregion

// region Quick run

@Composable
fun QuickRunView(state: WidgetState) {
  if (state.actions.isEmpty()) {
    val context = LocalContext.current
    val id = LocalGlanceId.current
    val widgetId = runCatching { GlanceAppWidgetManager(context).getAppWidgetId(id) }.getOrNull()
    SmallCard(
      "zap", R.color.widget_brand, "Choose actions", "Tap to set up",
      action =
        widgetId?.let { actionStartActivity(WidgetConfigActivity.intent(context, it)) },
    )
    return
  }
  if (isSmall) {
    val runnable = state.actions.first()
    val look = runLook(runnable, state)
    Box(if (look.asking) GlanceModifier.fillMaxSize().background(ColorProvider(R.color.widget_brand)) else GlanceModifier.fillMaxSize()) {
      SmallCard(
        look.icon, look.accent, runnable.title, look.text, lineColor = look.color,
        titleColor = look.title, action = look.action,
      )
    }
    return
  }
  val actions = state.actions.take(4)
  // One or two actions get the full width.
  val columns = if (actions.size > 2) 2 else 1
  Column(GlanceModifier.fillMaxSize().padding(10.dp)) {
    actions.chunked(columns).forEachIndexed { index, row ->
      if (index > 0) Spacer(GlanceModifier.height(8.dp))
      Row(GlanceModifier.fillMaxWidth().defaultWeight()) {
        row.forEachIndexed { column, runnable ->
          if (column > 0) Spacer(GlanceModifier.width(8.dp))
          Tile(runnable, runLook(runnable, state))
        }
      }
    }
  }
}

@Composable
private fun RowScope.Tile(runnable: Runnable, look: RunLook) =
  Row(
    GlanceModifier.defaultWeight()
      .fillMaxHeight()
      .background(
        ImageProvider(if (look.asking) R.drawable.widget_tile_asking else R.drawable.widget_tile)
      )
      .let { if (look.action == null) it else it.clickable(look.action) }
      .padding(horizontal = 12.dp),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    Icon(look.icon, 20, look.accent)
    Spacer(GlanceModifier.width(9.dp))
    Column(GlanceModifier.defaultWeight()) {
      Label(runnable.title, 13, look.title, FontWeight.Bold)
      Label(look.text, 12, look.color)
    }
  }

private class RunLook(
  val icon: String,
  @ColorRes val accent: Int,
  val text: String,
  @ColorRes val color: Int,
  val action: Action?,
  val asking: Boolean = false,
  @ColorRes val title: Int = if (asking) R.color.widget_on_brand else R.color.widget_text,
)

@Composable
private fun runLook(runnable: Runnable, state: WidgetState): RunLook {
  val context = LocalContext.current
  val run = state.run(runnable.id)
  val time = run?.time?.short(context)
  val tap =
    actionRunCallback<RunAction>(
      actionParametersOf(
        RunAction.RUNNABLE to runnable.id,
        RunAction.CONFIRMED to (run?.phase == RunState.Phase.ASKING),
      )
    )
  return when (run?.phase) {
    null ->
      RunLook(
        runnable.operation.icon, R.color.widget_brand, runnable.operation.type.wire,
        R.color.widget_secondary, tap,
      )
    RunState.Phase.ASKING ->
      RunLook(
        runnable.operation.icon, R.color.widget_on_brand, "Tap again to run",
        R.color.widget_on_brand, tap, asking = true,
      )
    RunState.Phase.RUNNING ->
      RunLook("loader", R.color.widget_running, "Started $time", R.color.widget_running, null)
    RunState.Phase.DONE ->
      RunLook("circle-check", Tone.GOOD.accent(), "Done $time", Tone.GOOD.label(), tap)
    RunState.Phase.FAILED -> {
      val log = run.updateId?.let { "/notifications/updates/${it.urlComponent()}" }
      val connection = WidgetConnection(runnable.connectionId, "")
      RunLook(
        "octagon-alert", Tone.CRITICAL.accent(),
        run.message ?: if (log == null) "Failed" else "Failed, open log", Tone.CRITICAL.label(),
        if (log == null) tap else open(log, connection),
      )
    }
  }
}

// endregion
