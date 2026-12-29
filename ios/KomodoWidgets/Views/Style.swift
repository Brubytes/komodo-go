import SwiftUI
import WidgetKit

/// Colors of the app (`app_theme.dart`, `status_colors.dart`).
struct Palette {
  let dark: Bool
  /// iOS tints the widget or shows it on the Lock Screen: one hue only, so
  /// shapes and words carry the state.
  let mono: Bool

  private func pick(_ light: UInt32, _ dark: UInt32) -> Color {
    mono ? .primary : Color(hex: self.dark ? dark : light)
  }

  var background: Color { Color(hex: dark ? 0x15171B : 0xFFFFFF) }
  var text: Color { mono ? .primary : Color(hex: dark ? 0xFFFFFF : 0x0B0C0E) }
  var secondary: Color { mono ? .secondary : Color(hex: dark ? 0xA0A4AA : 0x5C636A) }
  var line: Color { mono ? .primary.opacity(0.2) : Color(hex: dark ? 0x2B2E33 : 0xE4E6E8) }
  var tile: Color { mono ? .primary.opacity(0.14) : Color(hex: dark ? 0x22252A : 0xF1F3F5) }
  var brand: Color { pick(0x014226, 0x63CDA2) }
  var onBrand: Color { mono ? .primary : Color(hex: dark ? 0x00281A : 0xFFFFFF) }
  var running: Color { pick(0x1D5FD1, 0x6BA4FF) }

  func accent(_ tone: StateCount.Tone) -> Color {
    switch tone {
    case .good: pick(0x22C55E, 0x22C55E)
    case .warning: pick(0xEAB308, 0xEAB308)
    case .critical: pick(0xEF0044, 0xEF0044)
    case .neutral: pick(0x3B82F6, 0x3B82F6)
    case .unknown: pick(0xA855F7, 0xA855F7)
    }
  }

  func label(_ tone: StateCount.Tone) -> Color {
    switch tone {
    case .good: pick(0x136F36, 0x34D46F)
    case .warning: pick(0x855B00, 0xEAB308)
    case .critical: pick(0xBA0035, 0xFF5C86)
    case .neutral: pick(0x1D5FD1, 0x6BA4FF)
    case .unknown: pick(0x7E22CE, 0xC792FF)
    }
  }
}

extension Color {
  init(hex: UInt32) {
    self.init(
      red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255)
  }
}

/// Hands the palette of the current appearance to its content.
struct Themed<Content: View>: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.widgetRenderingMode) private var mode
  @ViewBuilder var content: (Palette) -> Content

  var body: some View {
    let palette = Palette(dark: scheme == .dark, mono: mode != .fullColor)
    content(palette)
      .foregroundStyle(palette.text)
      .lineLimit(1)
      // Fixed frames: larger text would push rows out of the widget.
      .dynamicTypeSize(...DynamicTypeSize.xLarge)
  }
}

struct WidgetBackground: View {
  @Environment(\.colorScheme) private var scheme
  var body: some View { Palette(dark: scheme == .dark, mono: false).background }
}

/// A Lucide icon from the asset catalog.
struct Icon: View {
  let name: String
  let size: CGFloat
  let color: Color

  init(_ name: String, _ size: CGFloat, _ color: Color) {
    self.name = name
    self.size = size
    self.color = color
  }

  var body: some View {
    Image(name)
      .renderingMode(.template)
      .resizable()
      .frame(width: size, height: size)
      .foregroundStyle(color)
      .widgetAccentable()
      .accessibilityHidden(true)
  }
}

extension Date {
  /// "14:32" today, "Sun 04:00" within a week, else "1 Dec".
  var short: String {
    let calendar = Calendar.current
    let time = formatted(date: .omitted, time: .shortened)
    if calendar.isDateInToday(self) { return time }
    let days = calendar.dateComponents(
      [.day], from: calendar.startOfDay(for: Date()), to: calendar.startOfDay(for: self)
    ).day ?? 0
    if abs(days) < 7 { return "\(formatted(.dateTime.weekday(.abbreviated))) \(time)" }
    return formatted(.dateTime.day().month(.abbreviated))
  }
}

extension Double {
  /// Gigabytes for people: "49 GB", "3.6 TB".
  var gigabytes: String {
    self >= 1000
      ? "\((self / 1000).formatted(.number.precision(.fractionLength(1)))) TB"
      : "\(Int(rounded())) GB"
  }
}

enum AppLink {
  /// Opens [route] in the app, on [connection]. See `widget_link_coordinator.dart`.
  static func url(_ route: String, _ connection: WidgetConnection?) -> URL {
    var parts = URLComponents()
    parts.scheme = "komodogo"
    parts.host = "open"
    parts.queryItems = [URLQueryItem(name: "route", value: route)]
    if let connection {
      parts.queryItems?.append(URLQueryItem(name: "connection", value: connection.id))
    }
    // "+" stays literal in URLComponents but means a space to Dart.
    parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
    return parts.url!
  }
}
