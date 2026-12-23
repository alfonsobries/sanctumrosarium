import Foundation
import Testing

@testable import RosaryKit

/// A device as versions up to 1.x left it, rebuilt from what that code really wrote.
private struct Device {
  let documents = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  var legacy: StateStore.Legacy { .init(documents: documents) }
  var store: StateStore { .init(directory: documents.appending(path: "native"), legacy: legacy) }

  init(storage: [String: String] = [:]) throws {
    try FileManager.default.createDirectory(at: legacy.directory, withIntermediateDirectories: true)
    let database = try Database(legacy.storage)
    try database.execute("PRAGMA journal_mode = WAL")
    try database.execute("CREATE TABLE storage (key TEXT PRIMARY KEY NOT NULL, value TEXT)")
    for (key, value) in storage {
      try database.query("INSERT INTO storage VALUES (?, ?)", [.text(key), .text(value)])
    }
  }
}

private struct EntryCase: Decodable, Equatable {
  var id, kind, mysterySet, locale, prayedOn, startedAt: String
  var completedAt: String?
  var decades, durationSeconds: Int
  var readings: [String: String]?

  init(_ entry: JournalEntry) {
    id = entry.id
    kind = entry.kind.rawValue
    mysterySet = entry.mysterySet.rawValue
    locale = entry.locale.rawValue
    prayedOn = entry.prayedOn.description
    startedAt = Timestamp.format(entry.startedAt)
    completedAt = entry.completedAt.map(Timestamp.format)
    decades = entry.decades
    durationSeconds = entry.durationSeconds
    readings = entry.readings
  }
}

private struct JournalCase: Decodable {
  struct Row: Decodable {
    let id, kind, mystery_set, locale, prayed_on, started_at, client_updated_at: String
    let completed_at, readings, deleted_at: String?
    let decades, duration_seconds, dirty: Int
  }
  struct Day: Decodable {
    let prayedOn: String
    let decades: Int
    let sets: [MysterySet]
  }
  struct Totals: Decodable {
    let rosaries, decades, days: Int
  }
  let schema: [String]
  let rows: [Row]
  let october: [EntryCase]
  let days: [Day]
  let totals: Totals
  let readingCounts: [String: Int]
}

@Suite struct SettingsTests {
  private struct Case: Decodable {
    let stored: String
    let expected: Settings
  }

  @Test func publishedSettingsSurviveTheUpdate() throws {
    let cases: [Case] = try Shared.vectors("settings")
    #expect(cases.count == 10)
    for expected in cases {
      let device = try Device(storage: ["settings": expected.stored])
      #expect(try device.store.settings() == expected.expected)
    }
  }

  @Test func anUnknownChoiceKeepsTheRest() throws {
    let device = try Device(storage: [
      "settings": #"{"state":{"skin":"future","prayerLocale":"fr","gospel":"peter","litany":true},"version":1}"#
    ])
    let settings = try device.store.settings()
    #expect(settings.skin == .simple && settings.prayerLocale == .mexico && settings.gospel == .rotate)
    #expect(settings.litany)
  }

  @Test func laterChangesWinOverTheOldFile() throws {
    let device = try Device(storage: ["settings": #"{"state":{"litany":true},"version":1}"#])
    var settings = try device.store.settings()
    settings.litany = false
    settings.gospel = .fixed(.john)
    try device.store.save(settings)
    #expect(try device.store.settings() == settings)
  }

  @Test func aNewInstallStartsWithTheDefaults() throws {
    let empty = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let store = StateStore(directory: empty.appending(path: "native"), legacy: .init(documents: empty))
    #expect(try store.settings() == Settings())
    #expect(try store.session() == nil)
  }

  @Test func anUnreadableOldFileIsNotANewInstall() throws {
    let device = try Device()
    try Data("not a database, long enough to have a header".utf8).write(to: device.legacy.storage)
    #expect(throws: DatabaseError.self) { try device.store.settings() }
    let written = device.documents.appending(path: "native/settings.json").path(percentEncoded: false)
    #expect(!FileManager.default.fileExists(atPath: written))
  }
}

@Suite struct UnreadableStateTests {
  /// Before the first unlock the files are there and cannot be read.
  @Test func aLockedFileIsNotAnEmptyOne() throws {
    let device = try Device()
    var chosen = Settings()
    chosen.litany = true
    try device.store.save(chosen)
    try device.store.save(nil as SavedSession?)
    let files = ["settings", "session"].map {
      device.documents.appending(path: "native/\($0).json").path(percentEncoded: false)
    }
    for file in files {
      try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file)
    }
    #expect(throws: (any Error).self) { try device.store.settings() }
    #expect(throws: (any Error).self) { try device.store.session() }
    for file in files {
      try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file)
    }
    #expect(try device.store.settings() == chosen)
  }

  @Test func damagedSettingsAreNotReplacedByTheDefaults() throws {
    let device = try Device()
    try device.store.save(Settings())
    try device.store.save(nil as SavedSession?)
    let file = device.documents.appending(path: "native/settings.json")
    let damaged = Data("{\"litany\": tr".utf8)
    try damaged.write(to: file)
    try damaged.write(to: device.documents.appending(path: "native/session.json"))
    #expect(throws: DecodingError.self) { try device.store.settings() }
    #expect(try Data(contentsOf: file) == damaged)
    #expect(try device.store.session() == nil)
  }

  @Test func aLateMessageFromTheWatchDoesNotUndoThePhone() async throws {
    let journal = try Journal(at: FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).db"))
    let start = Date(timeIntervalSince1970: 1_790_000_000)
    var entry = JournalEntry(
      id: "one", kind: .rosary, mysterySet: .joyful, locale: .mexico, prayedOn: LocalDate(start), startedAt: start,
      completedAt: start, decades: 5, durationSeconds: 1200, readings: nil)
    try await journal.save(entry)
    entry.decades = 2
    entry.completedAt = nil
    try await journal.save(entry)
    #expect(try await journal.find("one")?.decades == 5)
  }
}

@Suite struct SessionTests {
  private struct Case: Decodable {
    let stored: String
    let ids: String
    let endedAt: String
    let entry: EntryCase?
  }

  @Test func aHalfPrayedRosaryContinuesAfterTheUpdate() throws {
    let cases: [Case] = try Shared.vectors("sessions")
    #expect(cases.count == 20)
    for expected in cases {
      let store = try Device(storage: ["session": expected.stored]).store
      let session = try #require(try store.session())
      let steps = session.plan.steps(mysteryIDs: Shared.content.mysteries(of: session.plan.set).map(\.id))
      #expect(steps.map(\.id).joined(separator: " ") == expected.ids)
      let ended = try #require(Timestamp.parse(expected.endedAt))
      #expect(session.journalEntry(steps: steps, now: ended).map(EntryCase.init) == expected.entry)
      #expect(try store.session() == session)
    }
  }

  @Test func decadesJumpedOverAreNotCounted() throws {
    let cases: [Case] = try Shared.vectors("sessions")
    let plans = try cases.compactMap { try Device(storage: ["session": $0.stored]).store.session()?.plan }
    var session = SavedSession(plan: try #require(plans.first { $0.scope == .full }))
    let steps = session.plan.steps(mysteryIDs: Shared.content.mysteries(of: session.plan.set).map(\.id))
    let third = try #require(steps.firstIndex { $0.isAnnouncement && $0.decade == 3 })
    let fourth = try #require(steps.firstIndex { $0.isAnnouncement && $0.decade == 4 })

    session.move(to: third, in: steps)
    #expect(session.journalEntry(steps: steps) == nil)
    for target in (third + 1)...fourth {
      session.move(to: target, in: steps)
    }
    #expect(session.decadesPrayed(in: steps) == [3])

    // Going back to look does not take away what was prayed.
    session.move(to: 0, in: steps)
    session.move(to: steps.count - 1, in: steps)
    #expect(session.journalEntry(steps: steps)?.decades == 1)

    let stored = try JSONDecoder().decode(SavedSession.self, from: JSONEncoder().encode(session))
    #expect(stored == session)
  }

  private struct MoveCase: Decodable {
    struct Move: Decodable {
      let to: Int
      let turning: Bool
    }

    let stored, endedAt: String
    let moves: [Move]
    let prayed: [Int]
    let entry: EntryCase?
  }

  @Test func movesCountTheSameDecadesEverywhere() throws {
    let cases: [MoveCase] = try Shared.vectors("moves")
    #expect(cases.count == 7)
    for expected in cases {
      var session = try #require(try Device(storage: ["session": expected.stored]).store.session())
      let steps = session.plan.steps(mysteryIDs: Shared.content.mysteries(of: session.plan.set).map(\.id))
      for move in expected.moves {
        session.move(to: move.to, in: steps, turning: move.turning)
      }
      #expect(session.decadesPrayed(in: steps).sorted() == expected.prayed)
      let ended = try #require(Timestamp.parse(expected.endedAt))
      #expect(session.journalEntry(steps: steps, now: ended).map(EntryCase.init) == expected.entry)
    }
  }

  @Test func aFinishedSessionIsNotImportedAgain() throws {
    let cases: [Case] = try Shared.vectors("sessions")
    let store = try Device(storage: ["session": cases[1].stored]).store
    #expect(try store.session() != nil)
    try store.save(nil as SavedSession?)
    #expect(try store.session() == nil)
  }
}

@Suite struct JournalTests {
  private let expected: JournalCase
  private let ended = Timestamp.parse("2026-10-20T05:14:02.400Z")!

  init() throws {
    expected = try Shared.vectors("journal")
  }

  private func check(_ journal: Journal) async throws {
    let (from, to) = (LocalDate("2026-10-01")!, LocalDate("2026-10-31")!)
    #expect(try await journal.entries(from: from, to: to).map(EntryCase.init) == expected.october)
    let days = try await journal.days(from: from, to: to)
    #expect(days.map(\.prayedOn.description) == expected.days.map(\.prayedOn))
    #expect(days.map(\.decades) == expected.days.map(\.decades))
    #expect(days.map(\.sets) == expected.days.map(\.sets))
    let totals = try await journal.totals()
    #expect(totals == JournalTotals(
      rosaries: expected.totals.rosaries, decades: expected.totals.decades, days: expected.totals.days))
    #expect(try await journal.readingCounts() == expected.readingCounts)
  }

  @Test func opensTheJournalOfThePublishedApp() async throws {
    let device = try Device()
    do {
      let database = try Database(device.legacy.journal)
      try database.execute("PRAGMA journal_mode = WAL")
      for sql in expected.schema {
        try database.execute(sql)
      }
      try database.execute("PRAGMA user_version = 1")
      for row in expected.rows {
        let optional = { (text: String?) in text.map { Database.Value.text($0) } ?? .null }
        try database.query(
          "INSERT INTO prayers VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
          [
            .text(row.id), .text(row.kind), .text(row.mystery_set), .text(row.locale), .text(row.prayed_on),
            .text(row.started_at), optional(row.completed_at), .integer(row.decades), .integer(row.duration_seconds),
            optional(row.readings), .text(row.client_updated_at), optional(row.deleted_at), .integer(row.dirty),
          ])
      }
    }
    try await check(Journal(at: device.legacy.journal))
  }

  @Test func writesWhatThePublishedAppWrote() async throws {
    let device = try Device()
    let journal = try Journal(at: device.legacy.journal, now: { [ended] in ended })
    for row in expected.rows {
      try await journal.save(
        JournalEntry(
          id: row.id, kind: .init(rawValue: row.kind)!, mysterySet: .init(rawValue: row.mystery_set)!,
          locale: .init(rawValue: row.locale)!, prayedOn: LocalDate(row.prayed_on)!,
          startedAt: Timestamp.parse(row.started_at)!, completedAt: row.completed_at.flatMap(Timestamp.parse),
          decades: row.decades, durationSeconds: row.duration_seconds,
          readings: row.readings.map { try! JSONDecoder().decode([String: String].self, from: Data($0.utf8)) }))
    }
    try await journal.remove("e")
    try await check(journal)
    let stored = try Database(device.legacy.journal).query("SELECT * FROM prayers ORDER BY id")
    #expect(stored.map { $0["started_at"]?.text } == expected.rows.map(\.started_at))
    #expect(stored.map { $0["readings"]?.text } == expected.rows.map(\.readings))
    #expect(stored.map { $0["client_updated_at"]?.text } == expected.rows.map(\.client_updated_at))
    #expect(stored.map { $0["deleted_at"]?.text } == expected.rows.map(\.deleted_at))
  }

  @Test func aRemovedEntryCanComeBack() async throws {
    let journal = try Journal(at: Device().legacy.journal)
    let entry = JournalEntry(
      id: "one", kind: .rosary, mysterySet: .joyful, locale: .latin, prayedOn: LocalDate("2026-12-22")!,
      startedAt: ended, completedAt: ended, decades: 5, durationSeconds: 900, readings: nil)
    try await journal.save(entry)
    try await journal.remove("one")
    #expect(try await journal.totals() == JournalTotals())
    try await journal.restore("one")
    #expect(try await journal.totals().rosaries == 1)
    #expect(try await journal.find("one") == entry)
  }

  private func rosary(_ prayed: Set<Int>, completed: Bool = false, seconds: Int = 300) -> JournalEntry {
    JournalEntry(
      id: "one", kind: .rosary, mysterySet: .joyful, locale: .latin, prayedOn: LocalDate("2026-12-22")!,
      startedAt: ended, completedAt: completed ? ended : nil, decades: prayed.count, durationSeconds: seconds,
      readings: nil, prayed: prayed)
  }

  @Test func aRemovedEntryStaysRemovedUnlessMoreIsPrayed() async throws {
    let journal = try Journal(at: Device().legacy.journal)
    let day = LocalDate("2026-12-22")!
    try await journal.save(rosary([1, 2]))
    try await journal.remove("one")
    try await journal.save(rosary([1, 2]))
    try await journal.save(rosary([1], completed: true))
    #expect(try await journal.totals() == JournalTotals())
    #expect(try await journal.removed(on: day) == ["one"])
    // Gone on with on the watch after deleting it here: that prayer is not lost.
    try await journal.save(rosary([1, 2, 3, 4, 5], completed: true))
    #expect(try await journal.totals().rosaries == 1)
    #expect(try await journal.removed(on: day).isEmpty)
  }

  @Test func whatEachDevicePrayedAddsUpInAnyOrder() async throws {
    let parts = [rosary([1]), rosary([1, 2, 3], seconds: 900), rosary([1, 4, 5], completed: true, seconds: 700)]
    for order in [[0, 1, 2], [0, 2, 1], [2, 1, 0], [1, 2, 0, 1]] {
      let journal = try Journal(at: Device().legacy.journal)
      for index in order {
        try await journal.save(parts[index])
      }
      let stored = try #require(try await journal.find("one"))
      #expect(stored.prayed == [1, 2, 3, 4, 5] && stored.decades == 5)
      #expect(stored.completedAt != nil && stored.durationSeconds == 900)
    }
  }

  @Test func aWatchThatTellsOnlyHowManyAddsNothingNotPrayed() async throws {
    let journal = try Journal(at: Device().legacy.journal)
    try await journal.save(rosary([3]))
    var old = rosary([1])
    old.prayed = nil
    #expect(try await journal.save(old).decades == 1)
    old.decades = 2
    #expect(try await journal.save(old).decades == 2)

    // The entry of an earlier version, and then the same session telling which.
    let updated = try Journal(at: Device().legacy.journal)
    old.decades = 1
    try await updated.save(old)
    #expect(try await updated.save(rosary([3])).prayed == [3])
    #expect(try await updated.save(rosary([3, 4])).prayed == [3, 4])
  }

  @Test func everyMillisecondSurvivesARewrite() {
    for millisecond in 0..<1000 {
      let digits = String(1000 + millisecond).dropFirst()
      let text = "2026-10-20T05:14:02.\(digits)Z"
      #expect(Timestamp.parse(text).map(Timestamp.format) == text)
    }
  }
}

/// The files a real installation of the published app wrote: a decade prayed to the end, dark
/// mode chosen, and a Rosary left in its second decade.
@Suite struct PublishedAppTests {
  @Test func everythingIsStillThere() async throws {
    let documents = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.copyItem(at: Shared.root.appending(path: "shared/fixtures/published-app"), to: documents)
    defer { try? FileManager.default.removeItem(at: documents) }
    let legacy = StateStore.Legacy(documents: documents)
    let store = StateStore(directory: documents.appending(path: "State"), legacy: legacy)

    let settings = try store.settings()
    #expect(settings.appearance == .dark && settings.onboarded && settings.mode == .listen)

    let session = try #require(try store.session())
    let steps = session.plan.steps(mysteryIDs: Shared.content.mysteries(of: session.plan.set).map(\.id))
    #expect(session.position == 27 && steps[27].decade == 2)

    let entries = try await Journal(at: legacy.journal).entries(
      from: LocalDate(year: 2026, month: 12, day: 22), to: LocalDate(year: 2026, month: 12, day: 22))
    #expect(entries.map(\.kind).sorted { "\($0)" < "\($1)" } == [.decade, .rosary])
    #expect(entries.allSatisfy { $0.decades == 1 && $0.mysterySet == .sorrowful })
  }
}

@Suite struct WatchMessageTests {
  private let message: [String: Any] = [
    "id": "w1", "kind": "rosary", "mysterySet": "joyful", "locale": "la", "prayedOn": "2026-12-21",
    "startedAt": "2026-12-22T03:00:00.000Z", "decades": 3, "durationSeconds": 700,
    "readings": ["joyful-2-visitation": "Lk 1:39-56"],
  ]

  @Test func aSessionFromTheWatchReachesTheJournal() async throws {
    let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).db")
    defer { try? FileManager.default.removeItem(at: url) }
    let journal = try Journal(at: url)
    var begun = try #require(WatchMessages.entry(message))
    begun.decades = 1
    begun.readings = ["joyful-1-annunciation": "Lk 1:26-38"]
    try await journal.save(begun)
    try await journal.save(#require(WatchMessages.entry(message)))
    let stored = try #require(try await journal.find("w1"))
    #expect(stored.decades == 3 && stored.completedAt == nil)
    #expect(stored.readings?.count == 2)
  }

  @Test func whatThePhoneKnowsLessOfDoesNotUndoTheWatch() async throws {
    let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).db")
    defer { try? FileManager.default.removeItem(at: url) }
    let journal = try Journal(at: url)
    let finished = message.merging(["decades": 5, "completedAt": "2026-12-22T03:20:00.000Z"]) { $1 }
    try await journal.save(#require(WatchMessages.entry(finished)))
    var behind = try #require(WatchMessages.entry(message))
    behind.decades = 1
    behind.readings = nil
    try await journal.save(behind)
    let stored = try #require(try await journal.find("w1"))
    #expect(stored.decades == 5 && stored.completedAt != nil && stored.readings?.count == 1)
    #expect(try await journal.totals().rosaries == 1)
  }

  @Test func theDecadesPrayedTravelNotJustHowMany() throws {
    let some = try #require(WatchMessages.entry(message.merging(["prayed": [1, 3, 4]]) { $1 }))
    #expect(some.prayed == [1, 3, 4])
    // A watch that has not updated tells only how many.
    #expect(try #require(WatchMessages.entry(message)).prayed == nil)
    #expect(DecadeRule.told(nil, count: 3) == [1, 2, 3])
    #expect(DecadeRule.told(nil, count: 1, known: [3]) == [3])
    #expect(DecadeRule.told(nil, count: 2, known: [3]) == [1, 3])
    #expect(DecadeRule.next(after: [3]) == 4)
    #expect(DecadeRule.next(after: [2, 5]) == 1)
    #expect(DecadeRule.next(after: [1, 2, 3, 4, 5]) == nil)

    let today = WatchMessages.today(some.prayedOn, entries: [some], removed: ["gone"])
    #expect(today["removed"] as? [String] == ["gone"])
    let sent = try #require((today["entries"] as? [[String: Any]])?.first)
    #expect(sent["prayed"] as? [Int] == [1, 3, 4])
    #expect(PropertyListSerialization.propertyList(today, isValidFor: .binary))
  }

  @Test(arguments: [
    ["kind": "novena"], ["decades": 0], ["decades": 6], ["prayedOn": "yesterday"], ["startedAt": "now"],
    ["locale": "fr"], ["durationSeconds": -1], ["completedAt": 5], ["readings": ["a": 1]], ["id": ""],
  ] as [[String: any Sendable]])
  func aMalformedSessionIsDropped(_ change: [String: any Sendable]) {
    #expect(WatchMessages.entry(message.merging(change) { $1 }) == nil)
  }

  @Test func whatGoesToTheWatchCanTravel() throws {
    let entry = try #require(WatchMessages.entry(message))
    let today = WatchMessages.today(entry.prayedOn, entries: [entry])
    let settings = WatchMessages.settings(
      Settings(), book: try Shared.content.prayers(in: .mexico), readings: ["a": "b"])
    #expect(PropertyListSerialization.propertyList(today, isValidFor: .binary))
    #expect(PropertyListSerialization.propertyList(settings, isValidFor: .binary))
  }
}
