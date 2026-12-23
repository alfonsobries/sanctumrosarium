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

  /// - Parameter removed: entries of the day deleted here, for the watch to forget.
  public static func today(_ day: LocalDate, entries: [JournalEntry], removed: [String] = []) -> [String: Any] {
    [
      "date": day.description,
      "removed": removed,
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
        message["prayed"] = entry.prayed?.sorted()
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
    // A watch that has not updated tells only how many.
    let prayed = (message["prayed"] as? [Int]).map { Set($0).intersection(1...5) }
    return JournalEntry(
      id: id, kind: kind, mysterySet: set, locale: locale, prayedOn: prayedOn, startedAt: startedAt,
      completedAt: completedAt, decades: decades, durationSeconds: Int(seconds.rounded()), readings: readings,
      prayed: prayed?.count == decades ? prayed : nil)
  }
}
