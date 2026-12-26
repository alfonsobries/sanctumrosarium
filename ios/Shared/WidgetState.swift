import Foundation
import RosaryKit

/// The few choices the widgets follow. What was prayed is never here.
nonisolated struct WidgetState: Codable, Equatable {
  static let group = "group.app.sanctamaria"
  private static let key = "widgets"

  var luminous = true
  var skin = SkinID.simple
  var prayerLocale = PrayerLocale.mexico

  static func load() -> WidgetState {
    guard let data = UserDefaults(suiteName: group)?.data(forKey: key) else {
      return WidgetState()
    }
    return (try? JSONDecoder().decode(WidgetState.self, from: data)) ?? WidgetState()
  }

  /// True when something the widgets show has changed.
  func save() -> Bool {
    guard self != Self.load(), let data = try? JSONEncoder().encode(self) else {
      return false
    }
    UserDefaults(suiteName: Self.group)?.set(data, forKey: Self.key)
    return true
  }
}

nonisolated enum Interface {
  /// Language of the interface: `es` or `en`.
  static var language: String { Bundle.main.preferredLocalizations.first == "en" ? "en" : "es" }

  /// Language for reading material, which follows the interface's.
  static func readingLocale(_ chosen: PrayerLocale) -> PrayerLocale {
    language == "en" ? .english : chosen == .spain ? .spain : .mexico
  }
}
