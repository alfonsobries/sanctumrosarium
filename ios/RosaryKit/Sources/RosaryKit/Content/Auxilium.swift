import Foundation

/// The daily prayers of Auxilium Christianorum, a private devotion apart from the Rosary.
public struct Auxilium: Decodable, Sendable {
  public struct Item: Decodable, Hashable, Sendable {
    public let call: String
    /// Items without a response are said by everyone, like the opening Kyrie.
    public let response: String?
  }

  public enum Block: Hashable, Sendable {
    case versicle(call: String, response: String)
    /// `isLead` marks a short spoken heading; `response` is what all answer after it.
    case text(String, isLead: Bool, response: String?)
    case litany([Item])
    /// A prayer of the Rosary, taken from the prayers of the same language.
    case prayer(PrayerID)
  }

  public struct Section: Decodable, Identifiable, Hashable, Sendable {
    public let id: String
    /// Said only on this weekday, 0 being Sunday.
    public let day: Int?
    public let blocks: [Block]
  }

  public struct Links: Decodable, Sendable {
    public let home, requirements, faq: URL
  }

  public let links: Links
  public let source: ContentSource
  private let sectionSources: [String: ContentSource]?
  public let sections: [Section]

  /// The booklet, and where the texts it only names were taken from.
  public var sources: [ContentSource] {
    [source] + (sectionSources ?? [:]).sorted { $0.key < $1.key }.map(\.value)
  }

  /// The prayers of one day in the order they are said: every day's, with that weekday's own.
  public func sections(on weekday: Int) -> [Section] {
    sections.filter { $0.day == nil || $0.day == weekday }
  }
}

extension Auxilium.Block: Decodable {
  private enum CodingKeys: CodingKey {
    case kind, call, response, text, lead, items, prayer
  }

  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    switch try values.decode(String.self, forKey: .kind) {
    case "versicle":
      self = .versicle(
        call: try values.decode(String.self, forKey: .call),
        response: try values.decode(String.self, forKey: .response)
      )
    case "text":
      self = .text(
        try values.decode(String.self, forKey: .text),
        isLead: try values.decodeIfPresent(Bool.self, forKey: .lead) ?? false,
        response: try values.decodeIfPresent(String.self, forKey: .response)
      )
    case "litany": self = .litany(try values.decode([Auxilium.Item].self, forKey: .items))
    case "prayer": self = .prayer(try values.decode(PrayerID.self, forKey: .prayer))
    case let kind:
      throw DecodingError.dataCorruptedError(forKey: .kind, in: values, debugDescription: "Unknown block \(kind)")
    }
  }
}

/// The day's prayers as the player plays them: one step per section, so the screen can
/// follow along and jump to a section. The Our Father, Hail Mary and Glory Be come from the
/// Rosary's own recordings. Nil when any recording is missing.
public func buildQueue(
  sections: [Auxilium.Section],
  manifest: AudioManifest,
  rosary: AudioManifest,
  timing: QueueTiming
) -> [QueueStep]? {
  var queue: [QueueStep] = []
  for section in sections {
    var parts: [QueuePart] = []
    for (index, block) in section.blocks.enumerated() {
      guard let found = block.parts(at: "\(section.id).\(index)", manifest, rosary, timing) else {
        return nil
      }
      parts += found
    }
    queue.append(QueueStep(id: "auxilium.\(section.id)", parts: parts))
  }
  return queue
}

extension Auxilium.Block {
  fileprivate func parts(
    at key: String, _ manifest: AudioManifest, _ rosary: AudioManifest, _ timing: QueueTiming
  ) -> [QueuePart]? {
    let tracks = manifest.tracks
    switch self {
    case let .prayer(prayer):
      return prayerParts(prayer.rawValue, rosary, timing)
    case .versicle:
      guard let call = tracks["\(key).call"], let response = tracks["\(key).response"] else {
        return nil
      }
      return [QueuePart(call, gapAfterMs: timing.responseGapMs), QueuePart(response, gapAfterMs: timing.pauseMs)]
    case let .text(_, isLead, response):
      guard let text = tracks["\(key).text"] else {
        return nil
      }
      guard response != nil else {
        return [QueuePart(text, gapAfterMs: isLead ? timing.responseGapMs : timing.pauseMs)]
      }
      return tracks["\(key).response"].map {
        [QueuePart(text, gapAfterMs: timing.responseGapMs), QueuePart($0, gapAfterMs: timing.pauseMs)]
      }
    case let .litany(items):
      var parts: [QueuePart] = []
      for (line, item) in items.enumerated() {
        let gap = line == items.count - 1 ? timing.pauseMs : 400
        guard let call = tracks["\(key).\(line).call"] else {
          return nil
        }
        guard item.response != nil else {
          parts.append(QueuePart(call, gapAfterMs: gap))
          continue
        }
        guard let response = tracks["\(key).\(line).response"] else {
          return nil
        }
        parts += [QueuePart(call, gapAfterMs: 250), QueuePart(response, gapAfterMs: gap)]
      }
      return parts
    }
  }
}
