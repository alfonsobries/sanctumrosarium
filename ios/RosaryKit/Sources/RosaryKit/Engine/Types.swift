import Foundation

public enum MysterySet: String, Codable, CaseIterable, Sendable {
  case joyful, luminous, sorrowful, glorious
}

/// Language and region of what is prayed, independent of the interface's language.
public enum PrayerLocale: String, Codable, CaseIterable, Sendable {
  case mexico = "es-MX"
  case spain = "es-ES"
  case english = "en-US"
  case latin = "la"

  /// Both Spanish locales share one translation of the Gospel.
  public var scriptureLanguage: String {
    switch self {
    case .mexico, .spain: "es"
    case .english: "en"
    case .latin: "la"
    }
  }
}

public enum Evangelist: String, Codable, CaseIterable, Sendable {
  case matthew, mark, luke, john
}

/// A scripture passage that tells a mystery. `book` is the canonical English book name.
public struct Reading: Codable, Hashable, Sendable {
  public let book: String
  public let ref: String

  public init(book: String, ref: String) {
    self.book = book
    self.ref = ref
  }

  public var evangelist: Evangelist? {
    Evangelist(rawValue: book.lowercased())
  }
}

public enum PrayerID: String, Codable, Sendable {
  case signOfTheCross = "sign-of-the-cross"
  case apostlesCreed = "apostles-creed"
  case ourFather = "our-father"
  case hailMary = "hail-mary"
  case gloryBe = "glory-be"
  case fatimaPrayer = "fatima-prayer"
  case hailHolyQueen = "hail-holy-queen"
  case closingPrayer = "rosary-closing-prayer"
  case litanyOfLoreto = "litany-of-loreto"
  case hailMaryFaith = "hail-mary-faith"
  case hailMaryHope = "hail-mary-hope"
  case hailMaryCharity = "hail-mary-charity"
  case trinitySalutation = "trinity-salutation"
}

/// How the three Hail Marys before the first mystery are said. `threeVirtues` is the
/// Hispanic form that entrusts faith, hope and charity to Mary.
public enum OpeningForm: String, Codable, CaseIterable, Sendable {
  case standard
  case threeVirtues = "three-virtues"
}

/// Where on a physical rosary a step is prayed.
public enum Bead: Hashable, Sendable {
  case crucifix
  case openingLarge
  case openingSmall(Int)
  case centerpiece
  case decadeLarge(decade: Int)
  case decadeSmall(decade: Int, index: Int)
}

public struct Step: Identifiable, Hashable, Sendable {
  public enum Section: String, Sendable {
    case opening, decade, closing
  }

  public enum Kind: Hashable, Sendable {
    case prayer(PrayerID)
    case announce(mysteryID: String)
    case reading(mysteryID: String, Reading)
  }

  public struct Count: Hashable, Sendable {
    public let index: Int
    public let total: Int
  }

  /// Stable within one sequence, so a session can be resumed.
  public let id: String
  public let kind: Kind
  public let section: Section
  public let decade: Int?
  public let count: Count?
  public let isForThePope: Bool
  public let bead: Bead?

  init(
    _ id: String,
    _ kind: Kind,
    in section: Section,
    decade: Int? = nil,
    count: Count? = nil,
    isForThePope: Bool = false,
    bead: Bead? = nil
  ) {
    self.id = id
    self.kind = kind
    self.section = section
    self.decade = decade
    self.count = count
    self.isForThePope = isForThePope
    self.bead = bead
  }

  public var prayer: PrayerID? {
    if case let .prayer(prayer) = kind { prayer } else { nil }
  }

  public var mysteryID: String? {
    switch kind {
    case .prayer: nil
    case let .announce(mysteryID), let .reading(mysteryID, _): mysteryID
    }
  }

  public var reading: Reading? {
    if case let .reading(_, reading) = kind { reading } else { nil }
  }

  public var isAnnouncement: Bool {
    if case .announce = kind { true } else { false }
  }
}

public enum Scope: Hashable, Sendable {
  case full
  case decade(Int)
}
