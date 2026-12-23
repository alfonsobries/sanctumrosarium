import Foundation

/// What the phone and the watch tell each other. The two update at different times, so these
/// keys and shapes stay readable by the version before.
public enum WatchMessages {
  /// The part of the settings the watch prays with.
  public static func settings(_ settings: Settings, book: PrayerBook, readings: [String: String]) -> [String: Any] {
    [
      "prayerLocale": settings.prayerLocale.rawValue,
      "luminous": settings.luminous,
      "fatimaPrayer": settings.fatimaPrayer,
      "litany": settings.litany,
      "prayerForThePope": settings.prayerForThePope,
      "pauseSeconds": settings.pauseSeconds,
      "rate": settings.rate,
      "mode": settings.mode.rawValue,
      "reading": settings.reading,
      "readings": settings.reading ? readings : [:],
      "openingForm": book.openingForm(settings.openingForm).rawValue,
    ]
  }

  /// - Parameter prayed: which decades, for the entries where it is known.
  public static func today(
    _ day: LocalDate, entries: [JournalEntry], prayed: [String: Set<Int>] = [:]
  ) -> [String: Any] {
    [
      "date": day.description,
      "entries": entries.map { entry in
        var message: [String: Any] = [
          "id": entry.id,
          "kind": entry.kind.rawValue,
          "mysterySet": entry.mysterySet.rawValue,
          "locale": entry.locale.rawValue,
          "prayedOn": entry.prayedOn.description,
          "startedAt": Timestamp.format(entry.startedAt),
          "decades": entry.decades,
          "durationSeconds": entry.durationSeconds,
        ]
        message["completedAt"] = entry.completedAt.map(Timestamp.format)
        message["prayed"] = prayed[entry.id]?.sorted()
        return message
      },
    ]
  }

  /// A session sent by the watch, checked before it touches the journal. Anything malformed
  /// is dropped rather than stored half right.
  public static func entry(_ message: [String: Any]) -> JournalEntry? {
    guard let id = message["id"] as? String, !id.isEmpty,
      let kind = (message["kind"] as? String).flatMap(JournalEntry.Kind.init),
      let set = (message["mysterySet"] as? String).flatMap(MysterySet.init),
      let locale = (message["locale"] as? String).flatMap(PrayerLocale.init),
      let prayedOn = (message["prayedOn"] as? String).flatMap(LocalDate.init),
      let startedAt = (message["startedAt"] as? String).flatMap(Timestamp.parse),
      let decades = message["decades"] as? Int, (1...5).contains(decades),
      let seconds = (message["durationSeconds"] as? NSNumber)?.doubleValue, seconds.isFinite, seconds >= 0
    else {
      return nil
    }
    var completedAt: Date?
    if let text = message["completedAt"] {
      guard let date = (text as? String).flatMap(Timestamp.parse) else {
        return nil
      }
      completedAt = date
    }
    var readings: [String: String]?
    if let value = message["readings"] {
      guard let heard = value as? [String: String] else {
        return nil
      }
      readings = heard
    }
    var entry = JournalEntry(
      id: id, kind: kind, mysterySet: set, locale: locale, prayedOn: prayedOn, startedAt: startedAt,
      completedAt: completedAt, decades: decades, durationSeconds: Int(seconds.rounded()), readings: readings)
    if kind == .rosary {
      entry.prayed = DecadeRule.told(message["prayed"] as? [Int], count: decades)
    }
    return entry
  }
}

extension Journal {
  /// Stores a session prayed on the watch. A Rosary continued there reports only the
  /// passages read there; the ones read before, on the phone, stay in the entry.
  public func save(fromWatch entry: JournalEntry) throws {
    var entry = entry
    if let earlier = try find(entry.id) {
      // It can arrive late, when the phone has already gone further.
      guard earlier.decades <= entry.decades else {
        return
      }
      if let readings = earlier.readings {
        entry.readings = readings.merging(entry.readings ?? [:]) { $1 }
      }
    }
    try save(entry)
  }
}
