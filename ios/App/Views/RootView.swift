import RosaryKit
import SwiftUI

struct RootView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.scenePhase) private var phase

  private var scheme: ColorScheme? {
    switch app.settings.appearance {
    case .system: nil
    case .light: .light
    case .dark: .dark
    }
  }

  var body: some View {
    @Bindable var app = app
    Themed {
      if app.settings.onboarded {
        TabView(selection: $app.tab) {
          Tab(value: AppTab.pray) {
            TodayView()
          } label: {
            Label(.tabsPray, image: "Rosary")
          }
          Tab(value: AppTab.learn) {
            LearnView()
          } label: {
            Label(.tabsLearn, systemImage: "book")
          }
          Tab(value: AppTab.journal) {
            JournalView()
          } label: {
            Label(.tabsJournal, systemImage: "calendar")
          }
        }
        .transition(.opacity)
      } else {
        WelcomeView().transition(.opacity)
      }
    }
    .animation(.default, value: app.settings.onboarded)
    .fullScreenCover(isPresented: $app.isPraying) {
      if let prayer = app.prayer {
        Themed { PrayView(prayer: prayer) }
      }
    }
    .fullScreenCover(isPresented: $app.showsLesson) {
      Themed { LessonView() }
    }
    .preferredColorScheme(scheme)
    .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
      app.refreshDay()
    }
    .onOpenURL { app.open($0) }
    .onAppear { app.reminders.onOpen = { app.open($0) } }
    .onChange(of: phase) {
      if app.isPraying {
        app.prayer?.sceneBecameActive(phase == .active)
      }
      if phase == .active {
        app.becomeActive()
      }
    }
  }
}
