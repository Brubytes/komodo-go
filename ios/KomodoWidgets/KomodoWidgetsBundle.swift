import SwiftUI
import WidgetKit

@main
struct KomodoWidgetsBundle: WidgetBundle {
  var body: some Widget {
    AttentionWidget()
    QuickRunWidget()
    UpdatesWidget()
    ServersWidget()
    SchedulesWidget()
  }
}
