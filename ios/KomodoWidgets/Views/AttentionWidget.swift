import SwiftUI
import WidgetKit

struct AttentionProvider: AppIntentTimelineProvider {
  typealias Entry = LoadedEntry<AttentionSnapshot>
  func placeholder(in context: Context) -> Entry { .sample(Samples.attention) }
  func snapshot(for config: ConnectionConfig, in context: Context) async -> Entry {
    if context.isPreview { return .sample(Samples.attention) }
    return Entry(date: Date(), loaded: await WidgetLoader.attention(config.connection?.id))
  }
  func timeline(for config: ConnectionConfig, in context: Context) async -> Timeline<Entry> {
    await snapshot(for: config, in: context).timeline
  }
}

struct AttentionWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: "Attention", intent: ConnectionConfig.self, provider: AttentionProvider()
    ) { entry in
      AttentionView(entry: entry).containerBackground(for: .widget) { WidgetBackground() }
    }
    .configurationDisplayName("Attention")
    .description("What is broken right now.")
    .supportedFamilies([
      .systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryCircular,
      .accessoryRectangular,
    ])
  }
}

struct AttentionView: View {
  let entry: LoadedEntry<AttentionSnapshot>
  @Environment(\.widgetFamily) private var family

  private var connection: WidgetConnection? { entry.loaded.connection }

  var body: some View {
    Group {
      switch family {
      case .accessoryInline, .accessoryCircular, .accessoryRectangular:
        AttentionAccessory(entry: entry)
      default:
        LoadedView(entry: entry, summary: { Self.issues($0.items.count) }) { value, palette in
          if family == .systemSmall {
            small(value, palette)
          } else if value.items.isEmpty, family == .systemMedium {
            small(value, palette)
          } else {
            list(value, palette)
          }
        }
      }
    }
    .widgetURL(url)
  }

  /// A single problem opens itself, several open the dashboard.
  private var url: URL {
    let items = entry.loaded.value?.items ?? []
    return AppLink.url(items.count == 1 ? items[0].route ?? "/" : "/", connection)
  }

  static func issues(_ count: Int) -> String {
    count == 0 ? "No issues" : count == 1 ? "1 issue" : "\(count) issues"
  }

  @ViewBuilder private func small(_ value: AttentionSnapshot, _ palette: Palette) -> some View {
    if let first = value.items.first {
      let tone: StateCount.Tone = first.critical ? .critical : .warning
      SmallCard(
        icon: first.critical ? "octagon-alert" : "circle-alert", iconColor: palette.accent(tone),
        count: value.items.count, title: first.title, line: first.label,
        lineColor: palette.label(tone),
        note: value.items.count > 1 ? "and \(value.items.count - 1) more" : first.since?.short,
        palette: palette)
    } else if value.incomplete {
      SmallCard(
        icon: "circle-question-mark", iconColor: palette.secondary, title: "Not all checked",
        line: "No access to alerts", note: entry.loaded.date.map { "Checked \($0.short)" },
        palette: palette)
    } else {
      SmallCard(
        icon: "circle-check", iconColor: palette.accent(.good), title: "No issues",
        line: value.counts.prefix(2).map { "\($0.total) \($0.label.lowercased())" }
          .joined(separator: ", "),
        note: entry.loaded.date.map { "Checked \($0.short)" }, palette: palette)
    }
  }

  private func list(_ value: AttentionSnapshot, _ palette: Palette) -> some View {
    let large = family == .systemLarge
    let limit = large ? 4 : 3
    let shown = value.items.prefix(limit)
    let count = value.items.count
    return VStack(spacing: 0) {
      Header(
        title: count == 0 ? "No issues" : count == 1 ? "1 needs attention" : "\(count) need attention",
        loaded: (connection, entry.loaded.date), palette: palette
      )
      .padding(.bottom, large ? 8 : 2)
      ForEach(shown) { item in
        if large { palette.line.frame(height: 1) }
        row(item, palette, large: large)
      }
      if large {
        if shown.isEmpty {
          Spacer(minLength: 0)
          Icon("circle-check", 44, palette.accent(.good))
          Spacer(minLength: 0)
        } else {
          // Rows keep their height; what is left goes above the donuts.
          Spacer(minLength: 0).layoutPriority(-1)
        }
        palette.line.frame(height: 1).padding(.bottom, 10)
        HStack(spacing: 0) {
          ForEach(value.counts, id: \.label) { count in
            Donut(count: count, palette: palette).frame(maxWidth: .infinity)
          }
        }
      }
    }
  }

  private func row(_ item: AttentionItem, _ palette: Palette, large: Bool) -> some View {
    let tone: StateCount.Tone = item.critical ? .critical : .warning
    return WidgetRow(
      icon: item.icon, iconColor: palette.accent(tone), title: item.title,
      url: AppLink.url(item.route ?? "/", connection)
    ) {
      VStack(alignment: .trailing, spacing: 0) {
        ViewThatFits(in: .horizontal) {
          if !large, let since = item.since { Text("\(item.label) \(since.short)") }
          Text(item.label)
        }
        .font(.footnote.weight(.medium)).foregroundStyle(palette.label(tone))
        if large, let since = item.since {
          Text("Since \(since.short)").font(.caption).foregroundStyle(palette.secondary)
        }
      }
    }
    .frame(maxHeight: large ? 48 : .infinity)
  }
}

struct Donut: View {
  let count: StateCount
  let palette: Palette

  private var arcs: [(tone: StateCount.Tone, from: Double, to: Double)] {
    var start = 0.0
    let used = StateCount.Tone.allCases.filter { count.counts[$0, default: 0] > 0 }
    let gap = used.count > 1 ? 0.012 : 0
    return used.map { tone in
      let share = Double(count.counts[tone, default: 0]) / Double(max(count.total, 1))
      defer { start += share }
      return (tone, start + gap, max(start + share - gap, start + gap + 0.01))
    }
  }

  var body: some View {
    VStack(spacing: 5) {
      ZStack {
        Circle().stroke(palette.line, lineWidth: count.total == 0 ? 6 : 0)
        ForEach(arcs, id: \.tone) { arc in
          Circle().trim(from: arc.from, to: arc.to)
            .stroke(palette.accent(arc.tone), lineWidth: 6)
            .opacity(palette.mono && arc.tone != .good ? 0.5 : 1)
            .rotationEffect(.degrees(-90))
        }
        Text("\(count.total)").font(.footnote.bold())
      }
      .frame(width: 42, height: 42)
      Text(count.label).font(.caption).foregroundStyle(palette.secondary)
    }
    .accessibilityElement(children: .combine)
  }
}

/// Lock Screen.
struct AttentionAccessory: View {
  let entry: LoadedEntry<AttentionSnapshot>
  @Environment(\.widgetFamily) private var family

  private var items: [AttentionItem]? {
    entry.loaded.problem == nil ? entry.loaded.value?.items : nil
  }
  private var icon: String {
    guard let items else { return "unplug" }
    if !items.isEmpty { return "octagon-alert" }
    return entry.loaded.value?.incomplete == true ? "circle-question-mark" : "circle-check"
  }
  private var title: String {
    guard let items else { return entry.loaded.problem == .notConnected ? "Not connected" : "No connection" }
    if items.isEmpty, entry.loaded.value?.incomplete == true { return "Not all checked" }
    return AttentionView.issues(items.count)
  }

  var body: some View {
    switch family {
    case .accessoryInline:
      Label { Text("Komodo: \(title.lowercased())") } icon: { Image(icon) }
    case .accessoryCircular:
      ZStack {
        AccessoryWidgetBackground()
        VStack(spacing: 0) {
          Icon(icon, items?.isEmpty == false ? 18 : 28, .primary)
          if let items, !items.isEmpty { Text("\(items.count)").font(.title3.bold()) }
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Komodo: \(title)")
    default:
      VStack(alignment: .leading, spacing: 1) {
        HStack(spacing: 5) {
          Icon(icon, 15, .primary)
          Text(title).font(.headline)
        }
        if let items, !items.isEmpty {
          ForEach(items.prefix(2)) { Text("\($0.title) \($0.label.lowercasedFirst)") }
        } else {
          Text(entry.loaded.connection?.name ?? "Open Komodo Go")
          if let date = entry.loaded.date { Text("Checked \(date.short)") }
        }
      }
      .font(.subheadline)
      .lineLimit(1)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

extension String {
  fileprivate var lowercasedFirst: String {
    // "CPU 97%" stays as it is.
    count > 1 && self[index(after: startIndex)].isUppercase
      ? self : prefix(1).lowercased() + dropFirst()
  }
}
