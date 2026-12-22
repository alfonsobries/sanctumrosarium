import Foundation

/// Everything needed to rebuild the same steps after the app restarts.
public struct SessionPlan: Codable, Hashable, Sendable {
  public let id: String
  public let set: MysterySet
  public let scope: Scope
  public let locale: PrayerLocale
  public let openingForm: OpeningForm
  public let fatimaPrayer: Bool
  public let litany: Bool
  public let prayerForThePope: Bool
  /// Reading chosen per mystery when the session began; nil when readings are off.
  public let readings: [String: Reading]?
  public let startedAt: Date
  /// Local calendar date the session belongs to.
  public let prayedOn: LocalDate

  /// - Parameter readingCounts: times each mystery has had a reading, to turn the Gospels.
  public init(
    id: String = UUID().uuidString.lowercased(),
    set: MysterySet,
    scope: Scope,
    settings: Settings,
    book: PrayerBook,
    mysteries: [Mystery],
    readingCounts: [String: Int],
    now: Date = Date()
  ) {
    self.id = id
    self.set = set
    self.scope = scope
    locale = settings.prayerLocale
    openingForm = book.openingForm(settings.openingForm)
    fatimaPrayer = settings.fatimaPrayer && book.prayer(.fatimaPrayer) != nil
    litany = settings.litany
    prayerForThePope = settings.prayerForThePope
    readings =
      settings.reading
      ? Dictionary(
        uniqueKeysWithValues: mysteries.compactMap { mystery in
          settings.gospel
            .choose(from: mystery.readings, timesPrayed: readingCounts[mystery.id] ?? 0)
            .map { (mystery.id, $0) }
        }) : nil
    startedAt = now
    prayedOn = LocalDate(now)
  }

  public func steps(mysteryIDs: [String]) -> [Step] {
    buildSequence(
      mysteryIDs: mysteryIDs,
      scope: scope,
      options: RosaryOptions(
        openingForm: openingForm,
        readings: readings ?? [:],
        fatimaPrayer: fatimaPrayer,
        prayerForThePope: prayerForThePope,
        litany: litany
      )
    )
  }

  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    id = try values.decode(String.self, forKey: .id)
    set = try values.decode(MysterySet.self, forKey: .set)
    scope = try values.decode(Scope.self, forKey: .scope)
    locale = try values.decode(PrayerLocale.self, forKey: .locale)
    // Absent in plans saved before the opening had forms.
    openingForm = try values.decodeIfPresent(OpeningForm.self, forKey: .openingForm) ?? .standard
    fatimaPrayer = try values.decode(Bool.self, forKey: .fatimaPrayer)
    litany = try values.decode(Bool.self, forKey: .litany)
    prayerForThePope = try values.decodeIfPresent(Bool.self, forKey: .prayerForThePope) ?? true
    readings = try values.decodeIfPresent([String: Reading].self, forKey: .readings)
    startedAt = try values.decode(Date.self, forKey: .startedAt)
    prayedOn = try values.decode(LocalDate.self, forKey: .prayedOn)
  }
}

/// A Rosary being prayed, with how far it has got.
public struct SavedSession: Codable, Hashable, Sendable {
  public var plan: SessionPlan
  public var position: Int
  /// Seconds spent with the prayer screen open, excluding time in the background.
  public var activeSeconds: Double

  public init(plan: SessionPlan, position: Int = 0, activeSeconds: Double = 0) {
    self.plan = plan
    self.position = position
    self.activeSeconds = activeSeconds
  }

  /// What goes into the journal if the session ends here, or nil if no decade was prayed.
  public func journalEntry(steps: [Step], now: Date = Date()) -> JournalEntry? {
    let isFinished = position >= steps.count - 1
    let decades = steps.decadesCompleted(at: isFinished ? steps.count : position)
    guard decades > 0 else {
      return nil
    }
    var heard: [String: String] = [:]
    for step in steps.prefix(position + 1) {
      if case let .reading(mysteryID, reading) = step.kind {
        heard[mysteryID] = reading.ref
      }
    }
    return JournalEntry(
      id: plan.id,
      kind: plan.scope == .full ? .rosary : .decade,
      mysterySet: plan.set,
      locale: plan.locale,
      prayedOn: plan.prayedOn,
      startedAt: plan.startedAt,
      completedAt: isFinished ? now : nil,
      decades: decades,
      durationSeconds: max(0, Int(activeSeconds.rounded())),
      readings: heard.isEmpty ? nil : heard
    )
  }
}

extension Scope: Codable {
  private enum CodingKeys: CodingKey {
    case kind, decade
  }

  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    switch try values.decode(String.self, forKey: .kind) {
    case "full": self = .full
    case "decade": self = .decade(try values.decode(Int.self, forKey: .decade))
    case let kind:
      throw DecodingError.dataCorruptedError(forKey: .kind, in: values, debugDescription: "Unknown scope \(kind)")
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var values = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .full:
      try values.encode("full", forKey: .kind)
    case let .decade(decade):
      try values.encode("decade", forKey: .kind)
      try values.encode(decade, forKey: .decade)
    }
  }
}

extension LocalDate: Codable {
  public init(from decoder: any Decoder) throws {
    let value = try decoder.singleValueContainer()
    let text = try value.decode(String.self)
    guard let date = LocalDate(text) else {
      throw DecodingError.dataCorruptedError(in: value, debugDescription: "Not a date: \(text)")
    }
    self = date
  }

  public func encode(to encoder: any Encoder) throws {
    var value = encoder.singleValueContainer()
    try value.encode(description)
  }
}
