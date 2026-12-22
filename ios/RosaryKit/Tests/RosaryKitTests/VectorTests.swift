import Foundation
import Testing

@testable import RosaryKit

/// The cases `pnpm native:generate` exports from the TypeScript engine, which Android passes too.
enum Shared {
  static let root = URL(filePath: #filePath).appending(path: "../../../../..").standardized
  static let content = try! RosaryContent(directory: root.appending(path: "shared/content"))

  static func vectors<Value: Decodable>(_ name: String) throws -> Value {
    try JSONDecoder().decode(
      Value.self, from: Data(contentsOf: root.appending(path: "shared/vectors/\(name).json")))
  }

  static func manifest(_ name: String) throws -> AudioManifest {
    try JSONDecoder().decode(
      AudioManifest.self,
      from: Data(contentsOf: root.appending(path: "app/assets/audio/\(name)/manifest.json")))
  }

  static func sequence(_ set: MysterySet, scope: Scope = .full, readings: Bool = true, _ options: RosaryOptions) -> [Step] {
    let mysteries = content.mysteries(of: set)
    var options = options
    if readings {
      for mystery in mysteries {
        options.readings[mystery.id] = ReadingPreference.rotate.choose(from: mystery.readings, timesPrayed: 0)
      }
    }
    return buildSequence(mysteryIDs: mysteries.map(\.id), scope: scope, options: options)
  }
}

struct StepCase: Decodable, Equatable {
  struct Beads: Decodable, Equatable {
    var kind: String
    var ourFather: String?
    var prayed: Int
    var current: Int?
  }

  var id: String
  var kind: String
  var section: String
  var decade: Int?
  var prayer: String?
  var mystery: String?
  var reading: String?
  var count: String?
  var intention: String?
  var bead: String?
  var cover: String?
  var guide: String?
  var beads: Beads
  var decadesCompleted: Int
  var nextDecade: Int?
  var previousDecade: Int?

  static func describe(_ steps: [Step]) -> [StepCase] {
    let covers = steps.coverMysteries
    return steps.indices.map { index in
      let step = steps[index]
      let kind =
        switch step.kind {
        case .prayer: "prayer"
        case .announce: "announce"
        case .reading: "reading"
        }
      let bead: String? =
        switch step.bead {
        case nil: nil
        case .crucifix: "crucifix"
        case .openingLarge: "opening-large"
        case let .openingSmall(index): "opening-small:\(index)"
        case .centerpiece: "centerpiece"
        case let .decadeLarge(decade): "decade-large:\(decade)"
        case let .decadeSmall(decade, index): "decade-small:\(decade):\(index)"
        }
      let beads =
        switch steps.beads(at: index) {
        case let .opening(prayed, current):
          Beads(kind: "opening", ourFather: nil, prayed: prayed, current: current)
        case let .decade(ourFather, prayed, current):
          Beads(kind: "decade", ourFather: ourFather.rawValue, prayed: prayed, current: current)
        }
      return StepCase(
        id: step.id, kind: kind, section: step.section.rawValue, decade: step.decade,
        prayer: step.prayer?.rawValue, mystery: step.mysteryID, reading: step.reading?.ref,
        count: step.count.map { "\($0.index)/\($0.total)" }, intention: step.isForThePope ? "pope" : nil,
        bead: bead, cover: covers[index], guide: steps.guideNote(at: index)?.rawValue, beads: beads,
        decadesCompleted: steps.decadesCompleted(at: index), nextDecade: steps.nextDecadeStart(after: index),
        previousDecade: steps.previousDecadeStart(before: index))
    }
  }
}

struct SectionCase: Decodable, Equatable {
  var kind: String
  var decade: Int?
  var mysteryId: String?
  var prayer: String?
  var start: Int
  var end: Int

  init(_ section: SequenceSection) {
    start = section.start
    end = section.end
    switch section.kind {
    case .opening: kind = "opening"
    case .pope: kind = "pope"
    case let .decade(number, id): (kind, decade, mysteryId) = ("decade", number, id)
    case let .closing(id): (kind, prayer) = ("closing", id.rawValue)
    }
  }
}

@Suite struct VectorTests {
  @Test func everySetPraysTheSameSteps() throws {
    struct Case: Decodable {
      let set: MysterySet
      let openingForm: OpeningForm
      let steps: [StepCase]
      let sections: [SectionCase]
      let finalFills: [Double]
      let middleFills: [Double]
    }
    let cases: [Case] = try Shared.vectors("sequences")
    #expect(cases.count == 8)
    for expected in cases {
      let steps = Shared.sequence(expected.set, RosaryOptions(openingForm: expected.openingForm, litany: true))
      let actual = StepCase.describe(steps)
      #expect(actual.count == expected.steps.count)
      for (mine, theirs) in zip(actual, expected.steps) {
        #expect(mine == theirs)
      }
      #expect(steps.sections.map(SectionCase.init) == expected.sections)
      #expect(steps.decadeFills(at: steps.count) == expected.finalFills)
      #expect(steps.decadeFills(at: steps.count / 2) == expected.middleFills)
    }
  }

  @Test func everyOptionAndDecade() throws {
    struct Cases: Decodable {
      struct Full: Decodable {
        let openingForm: OpeningForm
        let reading, fatimaPrayer, prayerForThePope, litany: Bool
        let ids: String
      }
      struct Decade: Decodable {
        let set: MysterySet
        let decade: Int
        let steps: [StepCase]
      }
      let full: [Full]
      let decades: [Decade]
    }
    let cases: Cases = try Shared.vectors("sequence-options")
    #expect(cases.full.count == 32 && cases.decades.count == 20)
    for expected in cases.full {
      let options = RosaryOptions(
        openingForm: expected.openingForm, fatimaPrayer: expected.fatimaPrayer,
        prayerForThePope: expected.prayerForThePope, litany: expected.litany)
      let steps = Shared.sequence(.sorrowful, readings: expected.reading, options)
      #expect(steps.map(\.id).joined(separator: " ") == expected.ids)
    }
    for expected in cases.decades {
      let steps = Shared.sequence(expected.set, scope: .decade(expected.decade), RosaryOptions(litany: true))
      #expect(StepCase.describe(steps) == expected.steps)
    }
  }

  @Test func everyDayHasItsMysteries() throws {
    let days: [String] = try Shared.vectors("calendar")
    #expect(days.count > 1400)
    for line in days {
      let parts = line.split(separator: " ").map(String.init)
      let date = try #require(LocalDate(parts[0]))
      #expect(date.description == parts[0])
      #expect(MysterySet.of(date).rawValue == parts[1])
      #expect(MysterySet.of(date, luminous: false).rawValue == parts[2])
    }
  }

  @Test func gospelsRotate() throws {
    struct Case: Decodable {
      let mystery: String
      let preference: String
      let byTimesPrayed: [String?]
    }
    let cases: [Case] = try Shared.vectors("readings")
    #expect(cases.count == 100)
    for expected in cases {
      let mystery = try #require(Shared.content.mysteries.first { $0.id == expected.mystery })
      let preference = try #require(ReadingPreference(rawValue: expected.preference))
      let actual = (0..<8).map { preference.choose(from: mystery.readings, timesPrayed: $0)?.ref }
      #expect(actual == expected.byTimesPrayed)
    }
  }

  @Test func queuesPlayTheSameRecordings() throws {
    struct Case: Decodable {
      let locale: PrayerLocale
      let pauseSeconds: Int
      let recordedReadings: Bool
      let steps: [String]
    }
    let cases: [Case] = try Shared.vectors("queues")
    #expect(cases.count == 24)
    for expected in cases {
      let book = try Shared.content.prayers(in: expected.locale)
      let passages = try Shared.content.passages(in: expected.locale)
      let scripture = try Shared.manifest("scripture-\(expected.locale.scriptureLanguage)").tracks
      let steps = Shared.sequence(
        .glorious, RosaryOptions(fatimaPrayer: book.prayer(.fatimaPrayer) != nil, litany: true))
      let queue = try #require(
        buildQueue(
          steps: steps, manifest: Shared.manifest(expected.locale.rawValue),
          timing: QueueTiming(pauseSeconds: expected.pauseSeconds),
          scripture: expected.recordedReadings ? scripture : [:],
          silenceFor: { passages[$0]?.silenceMs ?? 0 }))
      let actual = queue.map { step in
        let parts = step.parts.map { "\($0.file ?? "-")+\($0.gapAfterMs)/\($0.durationMs)" }
        return "\(step.id) \(parts.joined(separator: " "))"
      }
      #expect(actual == expected.steps)
    }
  }

  @Test func auxiliumPlaysTheSameRecordings() throws {
    struct Case: Decodable {
      let locale: PrayerLocale
      let weekday: Int
      let steps: [String]
    }
    let cases: [Case] = try Shared.vectors("auxilium")
    #expect(cases.count == 28)
    for expected in cases {
      let queue = try #require(
        buildQueue(
          sections: Shared.content.auxilium(in: expected.locale).sections(on: expected.weekday),
          manifest: Shared.manifest("auxilium-\(expected.locale.scriptureLanguage)"),
          rosary: Shared.manifest(expected.locale.rawValue), timing: QueueTiming(pauseSeconds: 3)))
      let actual = queue.map { step in
        "\(step.id) \(step.parts.map { "\($0.file ?? "-")+\($0.gapAfterMs)" }.joined(separator: " "))"
      }
      #expect(actual == expected.steps)
    }
  }

  /// The same fingerprint means a watch keeps the recordings it already has.
  @Test func watchPacksKeepTheirVersion() throws {
    struct Case: Decodable {
      let locale: PrayerLocale
      let counts: [String: Int]?
      let version: String
      let files: Int
    }
    let cases: [Case] = try Shared.vectors("watch-packs")
    #expect(cases.count == 12)
    for expected in cases {
      let content = Shared.content
      let passages = try content.passages(in: expected.locale)
      let pack = try #require(
        WatchPack(
          book: content.prayers(in: expected.locale), content: content,
          manifest: Shared.manifest(expected.locale.rawValue),
          readings: expected.counts.map {
            WatchPack.readings(of: content.mysteries, gospel: .rotate, counts: $0)
          },
          scripture: Shared.manifest("scripture-\(expected.locale.scriptureLanguage)").tracks,
          silenceFor: { passages[$0]?.silenceMs ?? 0 }))
      #expect(pack.version == expected.version && pack.files.count == expected.files)
    }
  }

  @Test func readingMaterialIsComplete() throws {
    for language in ["es", "en"] {
      let learn = try Shared.content.learn(language: language)
      #expect(learn.howToPray.pages.count == 5)
      #expect(learn.promises.promises.count == 15)
      #expect(learn.promises.understanding.allSatisfy { !$0.sources.isEmpty })
    }
    for skin in SkinID.allCases {
      #expect(Skin[skin].id == skin)
    }
  }

  @Test func midnightBelongsToThePersonsDay() throws {
    let instant = try Date("2027-01-01T05:30:00Z", strategy: .iso8601)
    let mexico = try #require(TimeZone(identifier: "America/Mexico_City"))
    let rome = try #require(TimeZone(identifier: "Europe/Rome"))
    #expect(LocalDate(instant, timeZone: mexico).description == "2026-12-31")
    #expect(LocalDate(instant, timeZone: rome).description == "2027-01-01")
  }
}
