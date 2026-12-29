import AppIntents
import SwiftUI
import WidgetKit

struct LoadedEntry<Value: Codable & Sendable>: TimelineEntry {
  let date: Date
  let loaded: Loaded<Value>
  var pick: String?

  static func sample(_ value: Value, pick: String? = nil) -> Self {
    let now = Date()
    return Self(
      date: now,
      loaded: Loaded(
        connection: WidgetConnection(id: "", name: "Homelab", isDemo: true), value: value,
        date: now, tried: now),
      pick: pick)
  }

  /// iOS decides when exactly; half an hour stays inside its daily budget.
  var timeline: Timeline<Self> {
    let minutes: Double = loaded.problem == nil || loaded.problem == .notConnected ? 30 : 15
    return Timeline(entries: [self], policy: .after(date.addingTimeInterval(minutes * 60)))
  }
}

/// Big symbol with an optional number, then up to three lines: the layout of
/// every small widget.
struct SmallCard: View {
  let icon: String
  let iconColor: Color
  var count: Int?
  let title: String
  var line: String?
  var lineColor: Color?
  var note: String?
  var titleColor: Color?
  let palette: Palette

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      HStack(spacing: 7) {
        Icon(icon, count == nil ? 28 : 24, iconColor)
        if let count {
          Text("\(count)").font(.title.bold()).foregroundStyle(lineColor ?? palette.text)
            .widgetAccentable()
        }
      }
      .frame(height: 32)
      Spacer(minLength: 0)
      Text(title).font(.headline.bold()).foregroundStyle(titleColor ?? palette.text)
        .minimumScaleFactor(0.8)
      if let line {
        Text(line).font(.footnote.weight(.medium)).foregroundStyle(lineColor ?? palette.secondary)
          .minimumScaleFactor(0.8)
      }
      if let note {
        Text(note).font(.caption).foregroundStyle(palette.secondary).padding(.top, 3)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

/// Shows [content] when there is data, otherwise why not. Old data is never
/// passed off as current: it appears here as "last known".
struct LoadedView<Value: Codable & Sendable, Content: View>: View {
  let entry: LoadedEntry<Value>
  /// "3 issues", from the last known value.
  let summary: (Value) -> String
  @ViewBuilder let content: (Value, Palette) -> Content
  @Environment(\.widgetFamily) private var family

  var body: some View {
    Themed { palette in
      if let problem = entry.loaded.problem {
        switch problem {
        case .notConnected:
          SmallCard(
            icon: "unplug", iconColor: palette.secondary, title: "Not connected",
            line: "Open Komodo Go", note: "to add a server", palette: palette)
        case .denied:
          SmallCard(
            icon: "lock", iconColor: palette.secondary, title: "Access denied",
            line: "Check the API key", note: name, palette: palette)
        case .unreachable:
          Button(intent: RetryIntent()) { unreachable(palette) }.buttonStyle(.plain)
        }
      } else if let value = entry.loaded.value {
        content(value, palette)
      }
    }
  }

  private var name: String { entry.loaded.connection?.name ?? "" }

  private var lastKnown: String? {
    guard let value = entry.loaded.value, let date = entry.loaded.date else { return nil }
    return "\(summary(value)) at \(date.short)"
  }

  @ViewBuilder private func unreachable(_ palette: Palette) -> some View {
    if family == .systemSmall {
      SmallCard(
        icon: "unplug", iconColor: palette.secondary, title: "No connection",
        line: lastKnown ?? name, note: "Tap to retry", palette: palette)
    } else {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 8) {
          Icon("unplug", 18, palette.secondary)
          Text("Can’t reach \(name)").font(.subheadline.bold())
          Spacer(minLength: 8)
          Text("Tried \(entry.loaded.tried.short)").font(.caption)
            .foregroundStyle(palette.secondary).layoutPriority(1)
        }
        Spacer(minLength: 0)
        if let lastKnown {
          Text("Last known").font(.caption).foregroundStyle(palette.secondary)
          Text(lastKnown).font(.subheadline.weight(.medium)).foregroundStyle(palette.secondary)
        }
        Spacer(minLength: 0)
        Text("Is your VPN on? Tap to retry.").font(.footnote.weight(.medium))
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      .contentShape(Rectangle())
    }
  }
}

/// Icon, name and something on the right: a row of the medium widgets.
struct WidgetRow<Trailing: View>: View {
  let icon: String
  let iconColor: Color
  let title: String
  var url: URL
  @ViewBuilder let trailing: Trailing

  var body: some View {
    Link(destination: url) {
      HStack(spacing: 10) {
        Icon(icon, 18, iconColor)
        Text(title).font(.subheadline.weight(.semibold))
        Spacer(minLength: 6)
        trailing.layoutPriority(1)
      }
      .frame(maxHeight: .infinity)
      .contentShape(Rectangle())
    }
  }
}

struct Header: View {
  let title: String
  let loaded: (WidgetConnection?, Date?)
  let palette: Palette

  var body: some View {
    HStack {
      Text(title).font(.subheadline.bold()).layoutPriority(1)
      Spacer(minLength: 8)
      Text([loaded.0?.name, loaded.1?.short].compactMap(\.self).joined(separator: ", "))
        .font(.caption).foregroundStyle(palette.secondary)
    }
  }
}
