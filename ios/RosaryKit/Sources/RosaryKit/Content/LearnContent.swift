import Foundation

public struct Lesson: Decodable, Sendable {
  public enum Figure: String, Decodable, Sendable {
    case cross, opening, decade, sets
  }

  /// A sentence quoted word for word, with the paragraph it comes from.
  public struct Quote: Decodable, Sendable {
    public let text: String
    public let cite: String
  }

  public struct Page: Decodable, Sendable {
    public let title: String
    public let body: String
    public let quote: Quote?
    public let figure: Figure?
  }

  public struct Source: Decodable, Sendable {
    public let title: String
    public let url: URL
  }

  public let title: String
  public let pages: [Page]
  public let source: Source
}

/// The fifteen promises tradition attributes to Our Lady, framed as pious tradition.
public struct Promises: Decodable, Sendable {
  public struct Promise: Decodable, Identifiable, Sendable {
    public let n: Int
    public let text: String
    public let source: ContentSource
    public var id: Int { n }
  }

  public struct Note: Decodable, Identifiable, Sendable {
    public let topic: String
    public let text: String
    public let sources: [ContentSource]
    public var id: String { topic }
  }

  public let intro: String
  public let promises: [Promise]
  public let understanding: [Note]

  /// Every source the promises are quoted from, once.
  public var sources: [ContentSource] {
    promises.reduce(into: []) { found, promise in
      if !found.contains(where: { $0.url == promise.source.url }) {
        found.append(promise.source)
      }
    }
  }
}

/// Reading material in the interface's language.
public struct LearnContent: Decodable, Sendable {
  public let howToPray: Lesson
  public let promises: Promises
}

extension RosaryContent {
  /// - Parameter language: `es` or `en`.
  public func learn(language: String) throws -> LearnContent {
    try read("learn-\(language)")
  }

  public func auxilium(in locale: PrayerLocale) throws -> Auxilium {
    try read("auxilium-\(locale.rawValue)")
  }
}
