import Foundation

/// The recordings the watch should hold for a language, and how it plays them.
///
/// `version` changes with any recording, gap or passage, and it is the same one versions up
/// to 1.x computed: a watch that already has the pack keeps it through the update.
public struct WatchPack: Sendable {
  public struct Part: Codable, Hashable, Sendable {
    public let file: String
    public let minGapMs: Int
    /// The gap stretches to the person's pause when that is longer than `minGapMs`.
    public let pause: Bool
    /// On a reading, the passage it reads.
    public let ref: String?
  }

  /// Pads the end of each step on the watch; it shares the recordings' format.
  public static let silence = "silence.mp3"

  public let locale: PrayerLocale
  public let version: String
  public let parts: [String: [Part]]
  public let files: [String]

  /// The passage of every mystery the watch can pray, chosen as the phone would choose it now.
  public static func readings(
    of mysteries: [Mystery], gospel: ReadingPreference, counts: [String: Int]
  ) -> [String: String] {
    mysteries.reduce(into: [:]) { chosen, mystery in
      chosen[mystery.id] = gospel.choose(from: mystery.readings, timesPrayed: counts[mystery.id] ?? 0)?.ref
    }
  }

  /// Nil when a recording of the language is missing: the watch then prays it without audio.
  ///
  /// - Parameter readings: the passage each mystery reads, or nil when passages are off.
  public init?(
    book: PrayerBook, content: RosaryContent, manifest: AudioManifest, readings: [String: String]?,
    scripture: [String: AudioTrack], silenceFor: (String) -> Int
  ) {
    var keys: [String] = []
    var parts: [String: [Part]] = [:]

    func add(_ set: MysterySet, opening: OpeningForm, onlyNew: Bool = false) -> Bool {
      var options = RosaryOptions()
      options.openingForm = opening
      options.fatimaPrayer = book.prayer(.fatimaPrayer) != nil
      options.litany = true
      options.prayerForThePope = true
      let mysteries = content.mysteries(of: set)
      options.readings = readings.map { chosen in
        mysteries.reduce(into: [:]) { found, mystery in
          let ref = chosen[mystery.id] ?? mystery.primary
          found[mystery.id] = mystery.readings.first { $0.ref == ref } ?? mystery.readings.first
        }
      } ?? [:]
      let steps = buildSequence(mysteryIDs: mysteries.map(\.id), scope: .full, options: options)
      // The pause is chosen while praying, so the queue is built with none and with a huge
      // one: the gaps that change are the ones the pause controls.
      let huge = 10_000
      func queue(_ seconds: Int) -> [QueueStep]? {
        buildQueue(
          steps: steps, manifest: manifest, timing: QueueTiming(pauseSeconds: seconds), scripture: scripture,
          silenceFor: silenceFor)
      }
      guard let short = queue(0), let long = queue(huge) else {
        return false
      }
      for (index, step) in steps.enumerated() {
        let key = step.audioKey
        if parts[key] == nil {
          keys.append(key)
        } else if onlyNew {
          continue
        }
        parts[key] = zip(short[index].parts, long[index].parts).map { part, stretched in
          Part(
            file: part.file ?? Self.silence, minGapMs: part.gapAfterMs, pause: stretched.gapAfterMs >= huge * 1000,
            ref: step.readingRef)
        }
      }
      return true
    }

    for set in MysterySet.allCases where !add(set, opening: .standard) {
      return nil
    }
    // Another form of the opening is only a few recordings more; without them the watch
    // prays the standard one.
    for form in book.openingForms where form != .standard {
      _ = add(.joyful, opening: form, onlyNew: true)
    }

    locale = book.locale
    self.parts = parts
    files = Set(parts.values.joined().map(\.file)).union([Self.silence]).sorted()
    let plan = keys.map { key in
      let list = (parts[key] ?? []).map { part in
        let ref = part.ref.map { #","ref":"\#($0)""# } ?? ""
        return #"{"file":"\#(part.file)","minGapMs":\#(part.minGapMs),"pause":\#(part.pause)\#(ref)}"#
      }
      return #""\#(key)":[\#(list.joined(separator: ","))]"#
    }
    version = Self.fingerprint("\(book.locale.rawValue)\n{\(plan.joined(separator: ","))}\n\(files.joined(separator: ","))")
  }

  private static func fingerprint(_ text: String) -> String {
    let hash = text.utf16.reduce(UInt32(0x811c_9dc5)) { ($0 ^ UInt32($1)) &* 0x0100_0193 }
    let hex = String(hash, radix: 16)
    return String(repeating: "0", count: 8 - hex.count) + hex
  }
}

extension Step {
  /// Steps that sound the same share their audio: every Hail Mary, every Glory Be.
  fileprivate var audioKey: String {
    switch kind {
    case let .announce(id): "announce.\(id)"
    case let .reading(id, _): "reading.\(id)"
    case let .prayer(id): id.rawValue
    }
  }

  fileprivate var readingRef: String? {
    if case let .reading(_, reading) = kind { reading.ref } else { nil }
  }
}
