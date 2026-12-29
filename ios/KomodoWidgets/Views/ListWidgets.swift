import SwiftUI
import WidgetKit

// MARK: Updates

struct UpdatesProvider: AppIntentTimelineProvider {
  typealias Entry = LoadedEntry<UpdatesSnapshot>
  func placeholder(in context: Context) -> Entry { .sample(Samples.updates) }
  func snapshot(for config: ConnectionConfig, in context: Context) async -> Entry {
    if context.isPreview { return .sample(Samples.updates) }
    return Entry(date: Date(), loaded: await WidgetLoader.updates(config.connection?.id))
  }
  func timeline(for config: ConnectionConfig, in context: Context) async -> Timeline<Entry> {
    await snapshot(for: config, in: context).timeline
  }
}

struct UpdatesWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: "Updates", intent: ConnectionConfig.self, provider: UpdatesProvider()
    ) { entry in
      UpdatesView(entry: entry).containerBackground(for: .widget) { WidgetBackground() }
    }
    .configurationDisplayName("Updates")
    .description("Stacks with newer images, ready to redeploy.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct UpdatesView: View {
  let entry: LoadedEntry<UpdatesSnapshot>
  @Environment(\.widgetFamily) private var family

  private var review: URL { AppLink.url("/resources/stacks?updates=1", entry.loaded.connection) }

  var body: some View {
    LoadedView(entry: entry, summary: { "\($0.stacks.count) with updates" }) { value, palette in
      if value.stacks.isEmpty {
        SmallCard(
          icon: "circle-check", iconColor: palette.accent(.good), title: "Up to date",
          line: value.total == 1 ? "1 stack" : "\(value.total) stacks",
          note: entry.loaded.date.map { "Checked \($0.short)" }, palette: palette)
      } else if family == .systemSmall {
        let names = value.stacks.map(\.name)
        SmallCard(
          icon: "circle-arrow-up", iconColor: palette.accent(.warning), count: names.count,
          title: names.count == 1 ? "Update" : "Updates",
          line: names.prefix(2).joined(separator: ", "), lineColor: palette.label(.warning),
          note: names.count > 2 ? "and \(names.count - 2) more" : nil, palette: palette)
      } else {
        medium(value, palette)
      }
    }
    .widgetURL(entry.loaded.value?.stacks.isEmpty == false ? review : AppLink.url("/resources/stacks", entry.loaded.connection))
  }

  private func medium(_ value: UpdatesSnapshot, _ palette: Palette) -> some View {
    let count = value.stacks.count
    // Three rows fit; the last one lists the rest when there are more.
    let shown = value.stacks.prefix(count > 3 ? 2 : 3)
    let rest = value.stacks.dropFirst(shown.count).map(\.name)
    return VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 8) {
        Icon("circle-arrow-up", 20, palette.accent(.warning))
        Text(count == 1 ? "1 stack has an update" : "\(count) stacks have updates")
          .font(.subheadline.bold()).minimumScaleFactor(0.85)
        Spacer(minLength: 4)
        Link(destination: review) {
          Text("Review").font(.footnote.weight(.semibold)).foregroundStyle(palette.onBrand)
            .padding(.horizontal, 14).frame(height: 32)
            .background(palette.mono ? palette.tile : palette.brand, in: Capsule())
        }
      }
      ForEach(shown) { stack in
        WidgetRow(
          icon: "layers", iconColor: palette.accent(.warning), title: stack.name,
          url: AppLink.url(
            ResourceType.stack.route(id: stack.id, name: stack.name) ?? "/", entry.loaded.connection)
        ) {
          Text(stack.services == 1 ? "1 service" : "\(stack.services) services")
            .font(.footnote).foregroundStyle(palette.secondary)
        }
      }
      if !rest.isEmpty {
        Text(rest.count > 2 ? "and \(rest.count) more" : rest.joined(separator: ", "))
          .font(.footnote).foregroundStyle(palette.secondary)
          .padding(.leading, 28).frame(maxHeight: .infinity)
      }
    }
  }
}

// MARK: Servers

struct ServersProvider: AppIntentTimelineProvider {
  typealias Entry = LoadedEntry<ServersSnapshot>
  func placeholder(in context: Context) -> Entry { .sample(Samples.servers) }
  func snapshot(for config: ServerConfig, in context: Context) async -> Entry {
    if context.isPreview { return .sample(Samples.servers) }
    return Entry(
      date: Date(), loaded: await WidgetLoader.servers(config.connection?.id),
      pick: config.server?.serverId)
  }
  func timeline(for config: ServerConfig, in context: Context) async -> Timeline<Entry> {
    await snapshot(for: config, in: context).timeline
  }
}

struct ServersWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: "Servers", intent: ServerConfig.self, provider: ServersProvider()
    ) { entry in
      ServersView(entry: entry).containerBackground(for: .widget) { WidgetBackground() }
    }
    .configurationDisplayName("Servers")
    .description("The fullest disk of each server.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
  }
}

struct ServersView: View {
  let entry: LoadedEntry<ServersSnapshot>
  @Environment(\.widgetFamily) private var family

  private var server: ServersSnapshot.Server? {
    let servers = entry.loaded.value?.servers ?? []
    guard let pick = entry.pick else { return servers.first }
    return servers.first { $0.id == pick }
  }

  private func url(_ server: ServersSnapshot.Server?) -> URL {
    AppLink.url(
      server.flatMap { ResourceType.server.route(id: $0.id, name: $0.name) } ?? "/resources/servers",
      entry.loaded.connection)
  }

  var body: some View {
    Group {
      if family == .accessoryCircular {
        gauge
      } else {
        LoadedView(entry: entry, summary: summary) { value, palette in
          if family == .systemSmall {
            small(palette)
          } else if value.servers.isEmpty {
            empty("No servers", palette)
          } else {
            VStack(spacing: 0) {
              ForEach(value.servers.prefix(3)) { row($0, palette) }
            }
          }
        }
      }
    }
    .widgetURL(url(family == .systemMedium ? nil : server))
  }

  private func summary(_ value: ServersSnapshot) -> String {
    guard let server, let disk = server.disk else { return "\(value.servers.count) servers" }
    return "\(server.name) \(Int(disk.percent.rounded()))%"
  }

  private func empty(_ title: String, _ palette: Palette) -> some View {
    SmallCard(
      icon: "server", iconColor: palette.secondary, title: title,
      line: entry.loaded.connection?.name, palette: palette)
  }

  @ViewBuilder private func small(_ palette: Palette) -> some View {
    if let server {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 7) {
          Icon("server", 18, palette.accent(server.tone))
          Text(server.name).font(.subheadline.weight(.semibold))
        }
        Spacer(minLength: 0)
        if server.unreachable {
          Text("Unreachable").font(.headline.bold()).foregroundStyle(palette.label(.critical))
          if let since = server.since {
            Text("Since \(since.short)").font(.footnote).foregroundStyle(palette.secondary)
          }
        } else if let disk = server.disk {
          HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text("\(Int(disk.percent.rounded()))%").font(.title.bold())
              .foregroundStyle(server.diskTone == .good ? palette.text : palette.label(server.diskTone))
              .widgetAccentable()
            Text("disk").font(.footnote.weight(.medium)).foregroundStyle(palette.secondary)
          }
          Bar(share: disk.percent / 100, tone: server.diskTone, palette: palette)
            .padding(.vertical, 5)
          Text("\(disk.freeGb.gigabytes) free").font(.footnote.weight(.medium))
          Text(disk.mount).font(.caption).foregroundStyle(palette.secondary)
            .truncationMode(.head)
        } else {
          Text(server.state == "disabled" ? "Disabled" : "No disk data").font(.headline.bold())
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
    } else {
      empty(entry.pick == nil ? "No servers" : "Server gone", palette)
    }
  }

  private func row(_ server: ServersSnapshot.Server, _ palette: Palette) -> some View {
    Link(destination: url(server)) {
      HStack(spacing: 10) {
        Icon("server", 18, palette.accent(server.tone))
        VStack(alignment: .leading, spacing: 0) {
          Text(server.name).font(.footnote.weight(.semibold))
          Text(
            server.unreachable
              ? server.since.map { "since \($0.short)" } ?? "no answer" : server.disk?.mount ?? "")
            .font(.caption).foregroundStyle(palette.secondary).truncationMode(.head)
        }
        .frame(width: 92, alignment: .leading)
        if server.unreachable {
          Spacer(minLength: 0)
          Text("Unreachable").font(.footnote.weight(.semibold))
            .foregroundStyle(palette.label(.critical))
        } else if let disk = server.disk {
          Bar(share: disk.percent / 100, tone: server.diskTone, palette: palette)
          VStack(alignment: .trailing, spacing: 0) {
            Text("\(Int(disk.percent.rounded()))%").font(.footnote.weight(.semibold))
              .foregroundStyle(server.diskTone == .good ? palette.text : palette.label(server.diskTone))
            Text("\(disk.freeGb.gigabytes) free").font(.caption).foregroundStyle(palette.secondary)
          }
          .fixedSize()
          .frame(minWidth: 70, alignment: .trailing)
        } else {
          Spacer(minLength: 0)
          Text(server.state == "disabled" ? "Disabled" : "No disk data").font(.footnote)
            .foregroundStyle(palette.secondary)
        }
      }
      .frame(maxHeight: .infinity)
      .contentShape(Rectangle())
    }
  }

  @ViewBuilder private var gauge: some View {
    if entry.loaded.problem == nil, let server, let disk = server.disk, !server.unreachable {
      Gauge(value: min(disk.percent, 100), in: 0...100) {
        Image("hard-drive").resizable().frame(width: 12, height: 12)
      } currentValueLabel: {
        Text("\(Int(disk.percent.rounded()))")
      }
      .gaugeStyle(.accessoryCircular)
      .accessibilityLabel("\(server.name) disk \(Int(disk.percent.rounded())) percent")
    } else {
      ZStack {
        AccessoryWidgetBackground()
        if entry.loaded.problem == nil, server?.unreachable == true {
          VStack(spacing: 0) {
            Icon("server", 18, .primary)
            Text("Down").font(.caption.bold())
          }
        } else {
          Icon(entry.loaded.problem == nil ? "server" : "unplug", 26, .primary)
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(server.map { "\($0.name) \($0.unreachable ? "unreachable" : "disk unknown")" } ?? "No connection")
    }
  }
}

struct Bar: View {
  let share: Double
  let tone: StateCount.Tone
  let palette: Palette

  var body: some View {
    GeometryReader { box in
      ZStack(alignment: .leading) {
        Capsule().fill(palette.line)
        Capsule().fill(palette.accent(tone))
          .frame(width: max(6, box.size.width * min(max(share, 0), 1)))
          .widgetAccentable()
      }
    }
    .frame(height: 6)
    .accessibilityHidden(true)
  }
}

// MARK: Schedules

struct SchedulesProvider: AppIntentTimelineProvider {
  typealias Entry = LoadedEntry<SchedulesSnapshot>
  func placeholder(in context: Context) -> Entry { .sample(Samples.schedules) }
  func snapshot(for config: ScheduleConfig, in context: Context) async -> Entry {
    if context.isPreview { return .sample(Samples.schedules) }
    return Entry(
      date: Date(), loaded: await WidgetLoader.schedules(config.connection?.id),
      pick: config.schedule?.scheduleId)
  }
  func timeline(for config: ScheduleConfig, in context: Context) async -> Timeline<Entry> {
    await snapshot(for: config, in: context).timeline
  }
}

struct SchedulesWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: "Schedules", intent: ScheduleConfig.self, provider: SchedulesProvider()
    ) { entry in
      SchedulesView(entry: entry).containerBackground(for: .widget) { WidgetBackground() }
    }
    .configurationDisplayName("Schedules")
    .description("How the last run went and when the next one is.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct SchedulesView: View {
  let entry: LoadedEntry<SchedulesSnapshot>
  @Environment(\.widgetFamily) private var family

  private typealias Schedule = SchedulesSnapshot.Schedule

  private var schedule: SchedulesSnapshot.Schedule? {
    let schedules = entry.loaded.value?.schedules ?? []
    guard let pick = entry.pick else { return schedules.first }
    return schedules.first { $0.id == pick }
  }

  private func url(_ schedule: SchedulesSnapshot.Schedule?) -> URL {
    AppLink.url(
      schedule.flatMap { $0.type.route(id: $0.targetId, name: $0.name) } ?? "/resources/schedules",
      entry.loaded.connection)
  }

  var body: some View {
    LoadedView(entry: entry, summary: summary) { value, palette in
      if value.schedules.isEmpty || (family == .systemSmall && schedule == nil) {
        SmallCard(
          icon: "calendar-days", iconColor: palette.secondary,
          title: value.schedules.isEmpty ? "No schedules" : "Schedule gone",
          line: entry.loaded.connection?.name, palette: palette)
      } else if family == .systemSmall, let schedule {
        let look = Self.look(schedule, palette)
        SmallCard(
          icon: look.icon, iconColor: look.accent, title: schedule.name, line: look.text,
          lineColor: look.color, note: next(schedule), palette: palette)
      } else {
        VStack(spacing: 0) {
          ForEach(value.schedules.prefix(3)) { schedule in
            let look = Self.look(schedule, palette)
            WidgetRow(
              icon: look.icon, iconColor: look.accent, title: schedule.name, url: url(schedule)
            ) {
              VStack(alignment: .trailing, spacing: 0) {
                Text(look.text).font(.footnote.weight(.semibold)).foregroundStyle(look.color)
                if let next = next(schedule) {
                  Text(next).font(.caption).foregroundStyle(palette.secondary)
                }
              }
            }
          }
        }
      }
    }
    .widgetURL(url(family == .systemSmall ? schedule : nil))
  }

  private func summary(_ value: SchedulesSnapshot) -> String {
    let failed = value.schedules.count { $0.failed }
    return failed == 0 ? "All fine" : "\(failed) failed"
  }

  private func next(_ schedule: SchedulesSnapshot.Schedule) -> String? {
    schedule.broken ? "Won’t run" : schedule.nextRun.map { "Next \($0.short)" }
  }

  private static func look(_ schedule: SchedulesSnapshot.Schedule, _ palette: Palette)
    -> (icon: String, accent: Color, text: String, color: Color)
  {
    let last = schedule.lastRun?.short ?? ""
    if schedule.broken {
      return ("octagon-alert", palette.accent(.critical), "Invalid schedule", palette.label(.critical))
    }
    switch schedule.result {
    case .failed:
      return ("octagon-alert", palette.accent(.critical), "Failed \(last)", palette.label(.critical))
    case .running: return ("loader", palette.running, "Running", palette.running)
    case .ok: return ("circle-check", palette.accent(.good), "Ran \(last)", palette.label(.good))
    case .never: return ("clock", palette.secondary, "Not run yet", palette.secondary)
    case .unknown:
      return ("circle-question-mark", palette.secondary, "Ran \(last)", palette.secondary)
    }
  }
}
