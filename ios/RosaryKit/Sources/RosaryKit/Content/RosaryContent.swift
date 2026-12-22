import Foundation

public struct Mystery: Decodable, Identifiable, Sendable {
  public let id: String
  public let set: MysterySet
  public let order: Int
  public let titles: [String: String]
  public let readings: [Reading]
  /// The passage read when nothing else decides.
  public let primary: String?

  public func title(in locale: PrayerLocale) -> String {
    titles[locale.rawValue] ?? id
  }
}

public struct ContentSource: Decodable, Hashable, Sendable {
  public let publisher: String
  public let title: String
  public let url: URL
}

public struct Prayer: Decodable, Identifiable, Sendable {
  public enum Category: String, Decodable, Sendable {
    case magisterium, liturgy
    case piousTradition = "pious-tradition"
  }

  public let id: String
  public let category: Category
  public let title: String
  public let lines: [String]
  /// Index of the first line said by those responding, when prayed in community.
  public let responseFrom: Int?
  public let source: ContentSource
}

public struct CallAndResponse: Decodable, Hashable, Sendable {
  public let call: String
  public let response: String
}

/// The prayers of one language, with every fallback already resolved by the generator.
public struct PrayerBook: Decodable, Sendable {
  public let locale: PrayerLocale
  public let openingForms: [OpeningForm]
  public let litany: [CallAndResponse]
  public let prayers: [Prayer]

  public func prayer(_ id: PrayerID) -> Prayer? {
    prayers.first { $0.id == id.rawValue }
  }

  /// The chosen form when this language has a sourced text for it, else the standard one.
  public func openingForm(_ chosen: OpeningForm) -> OpeningForm {
    openingForms.contains(chosen) ? chosen : .standard
  }
}

public struct Passage: Decodable, Sendable {
  public let displayRef: String
  public let text: String
  /// Time left to read it in silence when it has no recording.
  public let silenceMs: Int
}

/// What is prayed, read from the files `pnpm native:generate` writes in `shared/content`.
public struct RosaryContent: Sendable {
  private struct MysteriesFile: Decodable {
    struct Set: Decodable {
      let id: MysterySet
      let titles: [String: String]
    }
    let sets: [Set]
    let mysteries: [Mystery]
  }

  private struct PassagesFile: Decodable {
    let passages: [String: Passage]
  }

  private let directory: URL
  private let setTitles: [MysterySet: [String: String]]
  public let mysteries: [Mystery]

  public init(directory: URL) throws {
    self.directory = directory
    let file: MysteriesFile = try Self.read("mysteries", in: directory)
    setTitles = Dictionary(uniqueKeysWithValues: file.sets.map { ($0.id, $0.titles) })
    mysteries = file.mysteries
  }

  private static func read<File: Decodable>(_ name: String, in directory: URL) throws -> File {
    try JSONDecoder().decode(File.self, from: Data(contentsOf: directory.appending(path: "\(name).json")))
  }

  func read<File: Decodable>(_ name: String) throws -> File {
    try Self.read(name, in: directory)
  }

  public func mystery(_ id: String) -> Mystery? {
    mysteries.first { $0.id == id }
  }

  public func mysteries(of set: MysterySet) -> [Mystery] {
    mysteries.filter { $0.set == set }.sorted { $0.order < $1.order }
  }

  public func title(of set: MysterySet, in locale: PrayerLocale) -> String {
    setTitles[set]?[locale.rawValue] ?? set.rawValue
  }

  public func prayers(in locale: PrayerLocale) throws -> PrayerBook {
    try read("prayers-\(locale.rawValue)")
  }

  public func passages(in locale: PrayerLocale) throws -> [String: Passage] {
    let file: PassagesFile = try read("passages-\(locale.scriptureLanguage)")
    return file.passages
  }
}
