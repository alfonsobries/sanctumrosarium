import AppIntents
import RosaryKit

struct PrayDecadeIntent: AppIntent {
  static let title: LocalizedStringResource = "home.decade"
  static let description = IntentDescription("system.decadeDescription")
  static let supportedModes: IntentModes = .foreground(.immediate)

  @MainActor func perform() async throws -> some IntentResult {
    await SystemRequests.pray?(nil)
    return .result()
  }
}

struct ResumeRosaryIntent: AppIntent {
  static let title: LocalizedStringResource = "system.resume"
  static let description = IntentDescription("system.resumeDescription")
  static let supportedModes: IntentModes = .foreground(.immediate)

  @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
    let resumed = SystemRequests.resume?() ?? false
    return .result(dialog: resumed ? "system.resume" : "system.nothingToResume")
  }
}

struct RosaryShortcuts: AppShortcutsProvider {
  static let shortcutTileColor = ShortcutTileColor.navy

  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: PrayRosaryIntent(),
      phrases: ["Rezar el Rosario con \(.applicationName)", "Reza el Rosario en \(.applicationName)"],
      shortTitle: "home.pray", systemImageName: "book.closed")
    AppShortcut(
      intent: PrayDecadeIntent(), phrases: ["Rezar una decena con \(.applicationName)"], shortTitle: "home.decade",
      systemImageName: "circle.dotted")
    AppShortcut(
      intent: ResumeRosaryIntent(), phrases: ["Seguir el Rosario en \(.applicationName)"],
      shortTitle: "system.resume", systemImageName: "arrow.clockwise")
  }
}
