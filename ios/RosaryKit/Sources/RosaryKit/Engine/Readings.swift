import Foundation

public enum ReadingPreference: Hashable, Sendable, RawRepresentable, Codable {
  case rotate
  case fixed(Evangelist)

  public init?(rawValue: String) {
    if rawValue == "rotate" {
      self = .rotate
    } else if let evangelist = Evangelist(rawValue: rawValue) {
      self = .fixed(evangelist)
    } else {
      return nil
    }
  }

  public var rawValue: String {
    switch self {
    case .rotate: "rotate"
    case let .fixed(evangelist): evangelist.rawValue
    }
  }

  /// Picks the passage to read for a mystery. When several Gospels tell it, each time it is
  /// prayed the next one is read. A preferred evangelist wins whenever he tells the mystery.
  public func choose(from readings: [Reading], timesPrayed: Int) -> Reading? {
    guard !readings.isEmpty else {
      return nil
    }
    if case let .fixed(evangelist) = self,
      let preferred = readings.first(where: { $0.evangelist == evangelist })
    {
      return preferred
    }
    return readings[abs(timesPrayed) % readings.count]
  }
}
