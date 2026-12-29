import AppIntents
import SwiftUI
import WidgetKit

struct QuickRunEntry: TimelineEntry {
  let date: Date
  let runnables: [Runnable]
  let states: [String: RunState]
  let connections: [String: WidgetConnection]
}

struct QuickRunProvider: AppIntentTimelineProvider {
  private func sample(_ context: Context) -> QuickRunEntry {
    QuickRunEntry(
      date: Date(), runnables: Samples.runnables("sample"), states: [:], connections: [:])
  }

  func placeholder(in context: Context) -> QuickRunEntry { sample(context) }

  func snapshot(for config: QuickRunConfig, in context: Context) async -> QuickRunEntry {
    let chosen = (config.actions ?? []).compactMap(\.runnable)
    if context.isPreview, chosen.isEmpty { return sample(context) }
    let store = WidgetStore.shared
    var states: [String: RunState] = [:]
    for runnable in chosen {
      guard var state = store.runState(runnable.id), state.expires > Date() else { continue }
      if state.phase == .running, let client = WidgetLoader.client(runnable.connectionId) {
        state = await QuickRun.refresh(state, client: client)
        store.setRunState(state, runnable.id)
      }
      states[runnable.id] = state
    }
    return QuickRunEntry(
      date: Date(), runnables: chosen, states: states,
      connections: Dictionary(uniqueKeysWithValues: store.connections.map { ($0.id, $0) }))
  }

  func timeline(for config: QuickRunConfig, in context: Context) async -> Timeline<QuickRunEntry> {
    let entry = await snapshot(for: config, in: context)
    // One entry per moment a button falls back to normal.
    let changes = Set(entry.states.values.filter { $0.phase != .running }.map(\.expires)).sorted()
    let later = changes.map { date in
      QuickRunEntry(
        date: date, runnables: entry.runnables,
        states: entry.states.filter { $0.value.expires > date }, connections: entry.connections)
    }
    let running = entry.states.values.contains { $0.phase == .running }
    return Timeline(
      entries: [entry] + later, policy: running ? .after(Date().addingTimeInterval(20)) : .never)
  }
}

struct QuickRunWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: "QuickRun", intent: QuickRunConfig.self, provider: QuickRunProvider()
    ) { entry in
      QuickRunView(entry: entry)
    }
    .configurationDisplayName("Quick run")
    .description("Restart, deploy or run without opening the app. Tap twice to run.")
    .supportedFamilies([.systemSmall, .systemMedium])
    .contentMarginsDisabled()
  }
}

struct QuickRunView: View {
  let entry: QuickRunEntry
  @Environment(\.widgetFamily) private var family

  var body: some View {
    Themed { palette in
      if entry.runnables.isEmpty {
        SmallCard(
          icon: "zap", iconColor: palette.brand, title: "Choose actions", line: "Touch and hold,",
          note: "then Edit Widget", palette: palette
        )
        .padding(16)
      } else if family == .systemSmall {
        let runnable = entry.runnables[0]
        RunControl(
          runnable: runnable, state: entry.states[runnable.id],
          connection: entry.connections[runnable.connectionId]
        ) {
          SmallTile(runnable: runnable, state: entry.states[runnable.id], palette: palette)
        }
      } else {
        grid(palette).padding(10)
      }
    }
    .containerBackground(for: .widget) { WidgetBackground() }
  }

  private func grid(_ palette: Palette) -> some View {
    let runnables = Array(entry.runnables.prefix(4))
    // One or two actions get the full width.
    let columns = runnables.count > 2 ? 2 : 1
    return VStack(spacing: 8) {
      ForEach(Array(stride(from: 0, to: runnables.count, by: columns)), id: \.self) { start in
        HStack(spacing: 8) {
          ForEach(runnables[start..<min(start + columns, runnables.count)], id: \.id) { runnable in
            RunControl(
              runnable: runnable, state: entry.states[runnable.id],
              connection: entry.connections[runnable.connectionId]
            ) {
              MediumTile(runnable: runnable, state: entry.states[runnable.id], palette: palette)
            }
          }
        }
      }
    }
  }
}

/// A button, or a link to the log after a failure.
private struct RunControl<Content: View>: View {
  let runnable: Runnable
  let state: RunState?
  let connection: WidgetConnection?
  @ViewBuilder let label: Content

  var body: some View {
    if state?.phase == .failed, let id = state?.updateId, !id.isEmpty {
      Link(
        destination: AppLink.url("/notifications/updates/\(id.urlComponent)", connection)
      ) { label }
      // A small widget ignores Link and opens its widget URL.
      .widgetURL(AppLink.url("/notifications/updates/\(id.urlComponent)", connection))
    } else {
      Button(intent: QuickRunIntent(runnable, confirmed: state?.phase == .asking)) { label }
        .buttonStyle(.plain)
        .disabled(state?.phase == .running)
    }
  }
}

private struct RunLook {
  let icon: String
  let accent: Color
  let text: String
  let color: Color
  let title: Color
  let fill: Color?

  init(_ runnable: Runnable, _ state: RunState?, _ palette: Palette) {
    let asking = state?.phase == .asking
    title = asking ? palette.onBrand : palette.text
    fill = asking ? (palette.mono ? .primary.opacity(0.3) : palette.brand) : nil
    switch state?.phase {
    case nil:
      (icon, accent) = (runnable.operation.icon, palette.brand)
      (text, color) = (runnable.operation.type.rawValue, palette.secondary)
    case .asking:
      (icon, accent) = (runnable.operation.icon, palette.onBrand)
      (text, color) = ("Tap again to run", palette.onBrand)
    case .running:
      (icon, accent) = ("loader", palette.running)
      (text, color) = ("Started \(state!.date.short)", palette.running)
    case .done:
      (icon, accent) = ("circle-check", palette.accent(.good))
      (text, color) = ("Done \(state!.date.short)", palette.label(.good))
    case .failed:
      (icon, accent) = ("octagon-alert", palette.accent(.critical))
      let fallback = state?.updateId?.isEmpty == false ? "Failed, open log" : "Failed"
      (text, color) = (state?.message ?? fallback, palette.label(.critical))
    }
  }
}

private struct SmallTile: View {
  let runnable: Runnable
  let state: RunState?
  let palette: Palette

  var body: some View {
    let look = RunLook(runnable, state, palette)
    SmallCard(
      icon: look.icon, iconColor: look.accent, title: runnable.title, line: look.text,
      lineColor: look.color, titleColor: look.title, palette: palette
    )
    .padding(16)
    .background(look.fill ?? .clear)
    .contentShape(Rectangle())
    // A cross-fade while an intent runs can leave the old state on screen.
    .id(state?.phase)
    .transition(.identity)
  }
}

private struct MediumTile: View {
  let runnable: Runnable
  let state: RunState?
  let palette: Palette

  var body: some View {
    let look = RunLook(runnable, state, palette)
    HStack(spacing: 9) {
      Icon(look.icon, 20, look.accent)
      VStack(alignment: .leading, spacing: 0) {
        Text(runnable.title).font(.footnote.weight(.semibold)).foregroundStyle(look.title)
        Text(look.text).font(.caption).foregroundStyle(look.color)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 10)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(look.fill ?? palette.tile, in: RoundedRectangle(cornerRadius: 14))
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
    .id(state?.phase)
    .transition(.identity)
  }
}
