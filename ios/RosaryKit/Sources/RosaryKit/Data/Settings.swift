import Foundation

public enum SkinID: String, Codable, CaseIterable, Sendable {
  case silence, simple, mayores, trazo, manuscript, glass, maestros, guadalupana, kids
}

public struct Settings: Codable, Hashable, Sendable {
  public enum Appearance: String, Codable, CaseIterable, Sendable {
    case system, light, dark
  }

  public enum Mode: String, Codable, CaseIterable, Sendable {
    case listen, tap
  }

  public enum TextSize: String, Codable, CaseIterable, Sendable {
    case regular, large, larger
  }

  /// Voice speeds offered; the player stretches time without changing pitch.
  public static let rates: [Double] = [0.8, 1, 1.2, 1.5, 2]

  /// Language the prayers are said in; independent of the interface's language.
  public var prayerLocale = PrayerLocale.mexico
  public var skin = SkinID.simple
  public var appearance = Appearance.system
  public var mode = Mode.listen
  /// Short explanations before each part, for someone learning how to pray it.
  public var guided = false
  public var reading = true
  public var gospel = ReadingPreference.rotate
  /// Silence after each prayer, to meditate.
  public var pauseSeconds = 1
  public var rate = 1.0
  /// Form of the three opening Hail Marys; applied only when the prayer locale has it.
  public var openingForm = OpeningForm.standard
  /// Off follows the week's order from before the luminous mysteries and hides them.
  public var luminous = true
  public var fatimaPrayer = true
  public var prayerForThePope = true
  public var litany = false
  public var textSize = TextSize.regular
  /// A daily notification to pray the Rosary.
  public var rosaryReminder = false
  /// Local time of the reminder, in minutes after midnight.
  public var rosaryReminderAt = 20 * 60
  /// The Auxilium Christianorum prayers on Today, off until chosen.
  public var auxilium = false
  public var auxiliumReminder = false
  public var auxiliumReminderAt = 12 * 60
  public var onboarded = false

  public init() {}

  /// Each field stands alone: one that is missing or unreadable keeps its default and the
  /// rest of the person's choices survive.
  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    func read<Value: Decodable>(_ key: CodingKeys, _ field: WritableKeyPath<Settings, Value>) {
      if let value = try? values.decode(Value.self, forKey: key) {
        self[keyPath: field] = value
      }
    }
    read(.prayerLocale, \.prayerLocale)
    read(.skin, \.skin)
    read(.appearance, \.appearance)
    read(.mode, \.mode)
    read(.guided, \.guided)
    read(.reading, \.reading)
    read(.gospel, \.gospel)
    read(.pauseSeconds, \.pauseSeconds)
    read(.rate, \.rate)
    read(.openingForm, \.openingForm)
    read(.luminous, \.luminous)
    read(.fatimaPrayer, \.fatimaPrayer)
    read(.prayerForThePope, \.prayerForThePope)
    read(.litany, \.litany)
    read(.textSize, \.textSize)
    read(.rosaryReminder, \.rosaryReminder)
    read(.rosaryReminderAt, \.rosaryReminderAt)
    read(.auxilium, \.auxilium)
    read(.auxiliumReminder, \.auxiliumReminder)
    read(.auxiliumReminderAt, \.auxiliumReminderAt)
    read(.onboarded, \.onboarded)

    let day = 0..<(24 * 60)
    if !day.contains(rosaryReminderAt) {
      rosaryReminderAt = Settings().rosaryReminderAt
    }
    if !day.contains(auxiliumReminderAt) {
      auxiliumReminderAt = Settings().auxiliumReminderAt
    }
  }
}
