import SwiftUI
import WidgetKit

@main
struct RosaryWidgets: WidgetBundle {
  var body: some Widget {
    TodayWidget()
    PrayerLiveActivity()
    PrayControl()
  }
}

struct PrayControl: ControlWidget {
  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: "app.sanctamaria.pray") {
      ControlWidgetButton(action: PrayRosaryIntent()) {
        Label("home.pray", image: "Rosary")
      }
    }
    .displayName("home.pray")
    .description("system.prayDescription")
  }
}
