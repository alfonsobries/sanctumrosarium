import ActivityKit
import AppIntents
import RosaryKit

/// The Rosary prayed by hand, on the lock screen: its mystery, its beads and the next prayer.
/// With the voice on, the system's own player is already there.
nonisolated struct PrayerActivity: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    var mystery: String
    var mysteryID: String?
    var prayer: String
    var opening: Int?
    var ourFatherDone: Bool
    var prayed: Int
    var current: Int?

    var beads: BeadState {
      if let opening {
        return .opening(prayed: opening, current: current)
      }
      return .decade(
        ourFather: ourFatherDone ? .done : current == nil && prayed == 0 ? .current : .pending, prayed: prayed,
        current: current)
    }
  }

  let skin: SkinID
}

/// What the system asks of the app. The app answers; in the widgets nothing is set.
enum SystemRequests {
  static var pray: (@MainActor @Sendable (Scope?) async -> Void)?
  static var resume: (@MainActor @Sendable () -> Bool)?
  static var turn: (@MainActor @Sendable (Int) -> Void)?
}

struct TurnPageIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "pray.next"
  static let isDiscoverable = false

  @Parameter(title: "pray.next") var steps: Int

  init() {}

  init(_ steps: Int) {
    self.steps = steps
  }

  @MainActor func perform() async throws -> some IntentResult {
    SystemRequests.turn?(steps)
    return .result()
  }
}

struct PrayRosaryIntent: AppIntent {
  static let title: LocalizedStringResource = "home.pray"
  static let description = IntentDescription("system.prayDescription")
  static let supportedModes: IntentModes = .foreground(.immediate)

  @MainActor func perform() async throws -> some IntentResult {
    await SystemRequests.pray?(.full)
    return .result()
  }
}
