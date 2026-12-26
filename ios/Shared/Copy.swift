import Foundation
import RosaryKit

/// Copy whose key depends on a value. Fixed copy uses the symbols Xcode generates; the tests
/// check that every value here has its text in every language.
nonisolated enum Copy {
  static func text(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: nil, table: nil)
  }

  static func set(_ set: MysterySet) -> String { text("sets.\(set.rawValue)") }
  static func setShort(_ set: MysterySet) -> String { text("setShort.\(set.rawValue)") }
  static func locale(_ locale: PrayerLocale) -> String { text("locales.\(locale.rawValue)") }
  static func evangelist(_ evangelist: Evangelist) -> String { text("evangelists.\(evangelist.rawValue)") }
  static func guide(_ note: GuideNote) -> String { text("guide.\(note.rawValue)") }
  static func skin(_ skin: SkinID) -> String { text("settings.skins.\(skin.rawValue)") }
  static func theme(_ theme: Settings.Appearance) -> String { text("settings.themes.\(theme.rawValue)") }
  static func textSize(_ size: Settings.TextSize) -> String { text("settings.textSizes.\(size.rawValue)") }
  static func openingForm(_ form: OpeningForm) -> String { text("settings.openingForms.\(form.rawValue)") }
  static func openingFormHint(_ form: OpeningForm) -> String { text("settings.openingFormHints.\(form.rawValue)") }
  static func auxiliumSection(_ id: String) -> String { text("auxilium.sections.\(id)") }

  /// How a language of the prayers calls itself.
  static func ownName(_ locale: PrayerLocale) -> String {
    switch locale {
    case .mexico, .spain: "Español"
    case .english: "English"
    case .latin: "Latina"
    }
  }

  static func rate(_ rate: Double) -> String {
    "\(rate.formatted(.number.precision(.fractionLength(0...1))))×"
  }

  /// "Third sorrowful mystery".
  static func ordinal(of mystery: Mystery) -> String {
    String(
      localized: .prayMystery(
        text("ordinal.\(mystery.order - 1)"), text("setAdjective.\(mystery.set.rawValue)")))
  }

  /// Which prayer a step is, with the count for the Hail Marys.
  static func heading(_ step: Step, book: PrayerBook, content: RosaryContent) -> String {
    switch step.kind {
    case let .announce(id): return content.mystery(id).map(ordinal) ?? ""
    case .reading: return String(localized: .prayReading)
    case let .prayer(id):
      // Latin has no text of the Fatima prayer, but the heading is in the reader's language.
      let title = book.prayer(id)?.title ?? id.rawValue
      let whole = step.isForThePope ? "\(String(localized: .prayForThePope)) · \(title)" : title
      return step.count.map { "\(whole) · \(String(localized: .prayHailMaryCount($0.index, $0.total)))" } ?? whole
    }
  }
}

extension String {
  /// Dates in Spanish start in lower case, also at the start of a line.
  var capitalizedFirst: String { prefix(1).localizedUppercase + dropFirst() }
}

extension LocalDate {
  /// Noon of that day here, for formatting: no change of clocks moves it to another day.
  var noon: Date {
    Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
  }

  func adding(days: Int) -> LocalDate {
    LocalDate(Calendar(identifier: .gregorian).date(byAdding: .day, value: days, to: noon) ?? noon)
  }

  /// Monday to Sunday of its week.
  var week: [LocalDate] {
    let monday = adding(days: -((weekday + 6) % 7))
    return (0..<7).map(monday.adding(days:))
  }
}
