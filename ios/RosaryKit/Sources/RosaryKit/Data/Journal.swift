import Foundation

/// One Rosary or one decade prayed, as the journal keeps it.
public struct JournalEntry: Hashable, Identifiable, Sendable {
  public enum Kind: String, Codable, Sendable {
    case rosary, decade
  }

  public let id: String
  public var kind: Kind
  public var mysterySet: MysterySet
  public var locale: PrayerLocale
  public var prayedOn: LocalDate
  public var startedAt: Date
  public var completedAt: Date?
  public var decades: Int
  public var durationSeconds: Int
  /// Passage read for each mystery, by mystery id.
  public var readings: [String: String]?
  /// Which decades. Nil when only how many is known, as in entries of earlier versions.
  public var prayed: Set<Int>?

  public init(
    id: String, kind: Kind, mysterySet: MysterySet, locale: PrayerLocale, prayedOn: LocalDate,
    startedAt: Date, completedAt: Date?, decades: Int, durationSeconds: Int, readings: [String: String]?,
    prayed: Set<Int>? = nil
  ) {
    self.id = id
    self.kind = kind
    self.mysterySet = mysterySet
    self.locale = locale
    self.prayedOn = prayedOn
    self.startedAt = startedAt
    self.completedAt = completedAt
    self.decades = decades
    self.durationSeconds = durationSeconds
    self.readings = readings
    self.prayed = prayed
  }

  /// The same session as two devices, or two moments, know it. Whatever either prayed counts,
  /// in whichever order they arrive.
  func adding(_ other: JournalEntry) -> JournalEntry {
    var both = other
    both.completedAt = other.completedAt ?? completedAt
    both.durationSeconds = max(durationSeconds, other.durationSeconds)
    both.readings = readings.map { $0.merging(other.readings ?? [:]) { $1 } } ?? other.readings
    if prayed == nil, other.prayed == nil {
      both.decades = max(decades, other.decades)
    } else {
      let known = prayed ?? DecadeRule.told(nil, count: decades, known: other.prayed ?? [])
      let all = known.union(other.prayed ?? DecadeRule.told(nil, count: other.decades, known: known))
      both.prayed = all
      both.decades = all.count
    }
    return both
  }
}

public struct DaySummary: Hashable, Sendable {
  public let prayedOn: LocalDate
  public var decades: Int
  public var sets: [MysterySet]
}

public struct JournalTotals: Hashable, Sendable {
  public var rosaries = 0
  public var decades = 0
  public var days = 0

  public init(rosaries: Int = 0, decades: Int = 0, days: Int = 0) {
    self.days = days
    self.rosaries = rosaries
    self.decades = decades
  }
}

/// The record of what was prayed. It lives only on this device; nothing leaves it.
///
/// The file is the one every published version has written, in the same place, so an update
/// finds the journal where it was.
public actor Journal {
  /// Statement `n` takes the schema from version `n` to `n + 1`. Never edit one that shipped.
  private static let migrations = [
    """
    CREATE TABLE prayers (
      id TEXT PRIMARY KEY NOT NULL,
      kind TEXT NOT NULL,
      mystery_set TEXT NOT NULL,
      locale TEXT NOT NULL,
      prayed_on TEXT NOT NULL,
      started_at TEXT NOT NULL,
      completed_at TEXT,
      decades INTEGER NOT NULL,
      duration_seconds INTEGER NOT NULL,
      readings TEXT,
      client_updated_at TEXT NOT NULL,
      deleted_at TEXT,
      dirty INTEGER NOT NULL DEFAULT 1
    );
    CREATE INDEX prayers_prayed_on ON prayers (prayed_on);
    CREATE INDEX prayers_dirty ON prayers (dirty);
    """,
    "ALTER TABLE prayers ADD COLUMN prayed TEXT;",
  ]

  private let database: Database
  private let now: @Sendable () -> Date

  public init(at url: URL, now: @escaping @Sendable () -> Date = { Date() }) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let database = try Database(url)
    try database.execute("PRAGMA journal_mode = WAL")
    let version = try database.query("PRAGMA user_version").first?["user_version"]?.integer ?? 0
    for (index, migration) in Self.migrations.enumerated() where index >= version {
      try database.transaction {
        try database.execute(migration)
        try database.execute("PRAGMA user_version = \(index + 1)")
      }
    }
    self.database = database
    self.now = now
  }

  /// Writes an entry, or adds to what is known of the same session: what was prayed is never
  /// taken away. One that was removed stays removed, unless more was prayed of it since.
  /// - Returns: the session as the journal now has it.
  @discardableResult
  public func save(_ entry: JournalEntry) throws -> JournalEntry {
    let entry = try find(entry.id)?.adding(entry) ?? entry
    let readings = try entry.readings.map { readings in
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
      return String(decoding: try encoder.encode(readings), as: UTF8.self)
    }
    try database.query(
      """
      INSERT OR REPLACE INTO prayers
        (id, kind, mystery_set, locale, prayed_on, started_at, completed_at, decades,
         duration_seconds, readings, client_updated_at, prayed, deleted_at, dirty)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, (SELECT deleted_at FROM prayers WHERE id = ? AND decades >= ?), 1)
      """,
      [
        .text(entry.id), .text(entry.kind.rawValue), .text(entry.mysterySet.rawValue),
        .text(entry.locale.rawValue), .text(entry.prayedOn.description), .text(Timestamp.format(entry.startedAt)),
        entry.completedAt.map { .text(Timestamp.format($0)) } ?? .null, .integer(entry.decades),
        .integer(entry.durationSeconds), readings.map { .text($0) } ?? .null, .text(Timestamp.format(now())),
        entry.prayed.map { .text($0.sorted().map(String.init).joined(separator: ",")) } ?? .null, .text(entry.id),
        .integer(entry.decades),
      ]
    )
    return entry
  }

  /// Hides an entry without erasing it, so it can be brought back.
  public func remove(_ id: String) throws {
    let stamp = Database.Value.text(Timestamp.format(now()))
    try database.query(
      "UPDATE prayers SET deleted_at = ?, client_updated_at = ?, dirty = 1 WHERE id = ?",
      [stamp, stamp, .text(id)]
    )
  }

  public func restore(_ id: String) throws {
    try database.query(
      "UPDATE prayers SET deleted_at = NULL, client_updated_at = ?, dirty = 1 WHERE id = ?",
      [.text(Timestamp.format(now())), .text(id)]
    )
  }

  /// The entries of a day that were removed, so the watch forgets them too.
  public func removed(on day: LocalDate) throws -> [String] {
    try database.query(
      "SELECT id FROM prayers WHERE deleted_at IS NOT NULL AND prayed_on = ?", [.text(day.description)]
    ).compactMap { $0["id"]?.text }
  }

  public func find(_ id: String) throws -> JournalEntry? {
    try database.query("SELECT * FROM prayers WHERE id = ?", [.text(id)]).first.flatMap(Self.entry)
  }

  /// Entries prayed between two local dates, inclusive, newest first.
  public func entries(from start: LocalDate, to end: LocalDate) throws -> [JournalEntry] {
    try database.query(
      """
      SELECT * FROM prayers WHERE deleted_at IS NULL AND prayed_on BETWEEN ? AND ?
      ORDER BY started_at DESC
      """,
      [.text(start.description), .text(end.description)]
    ).compactMap(Self.entry)
  }

  public func days(from start: LocalDate, to end: LocalDate) throws -> [DaySummary] {
    var days: [LocalDate: DaySummary] = [:]
    for entry in try entries(from: start, to: end) {
      var day = days[entry.prayedOn] ?? DaySummary(prayedOn: entry.prayedOn, decades: 0, sets: [])
      day.decades += entry.decades
      if !day.sets.contains(entry.mysterySet) {
        day.sets.append(entry.mysterySet)
      }
      days[entry.prayedOn] = day
    }
    return days.values.sorted { $0.prayedOn < $1.prayedOn }
  }

  public func totals() throws -> JournalTotals {
    let row = try database.query(
      """
      SELECT
        COALESCE(SUM(CASE WHEN decades = 5 THEN 1 ELSE 0 END), 0) AS rosaries,
        COALESCE(SUM(decades), 0) AS decades,
        COUNT(DISTINCT prayed_on) AS days
      FROM prayers WHERE deleted_at IS NULL AND decades > 0
      """
    ).first
    return JournalTotals(
      rosaries: row?["rosaries"]?.integer ?? 0,
      decades: row?["decades"]?.integer ?? 0,
      days: row?["days"]?.integer ?? 0
    )
  }

  /// How many times each mystery has had a reading, to rotate the Gospels.
  public func readingCounts() throws -> [String: Int] {
    let rows = try database.query(
      "SELECT readings FROM prayers WHERE deleted_at IS NULL AND readings IS NOT NULL"
    )
    var counts: [String: Int] = [:]
    for row in rows {
      for mystery in Self.readings(row["readings"]?.text)?.keys ?? [:].keys {
        counts[mystery, default: 0] += 1
      }
    }
    return counts
  }

  private static func readings(_ text: String?) -> [String: String]? {
    text.flatMap { try? JSONDecoder().decode([String: String].self, from: Data($0.utf8)) }
  }

  private static func entry(_ row: Database.Row) -> JournalEntry? {
    guard let id = row["id"]?.text,
      let kind = row["kind"]?.text.flatMap(JournalEntry.Kind.init),
      let set = row["mystery_set"]?.text.flatMap(MysterySet.init),
      let locale = row["locale"]?.text.flatMap(PrayerLocale.init),
      let prayedOn = row["prayed_on"]?.text.flatMap({ LocalDate($0) }),
      let startedAt = row["started_at"]?.text.flatMap(Timestamp.parse),
      let decades = row["decades"]?.integer
    else {
      return nil
    }
    return JournalEntry(
      id: id, kind: kind, mysterySet: set, locale: locale, prayedOn: prayedOn, startedAt: startedAt,
      completedAt: row["completed_at"]?.text.flatMap(Timestamp.parse), decades: decades,
      durationSeconds: row["duration_seconds"]?.integer ?? 0, readings: readings(row["readings"]?.text),
      prayed: row["prayed"]?.text.map { Set($0.split(separator: ",").compactMap { Int($0) }) }
    )
  }
}

/// Instants as every version has stored them: ISO 8601 in UTC, with milliseconds. They sort as text.
public enum Timestamp {
  private static let style = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

  public static func format(_ date: Date) -> String {
    // Rounded first: the style truncates, which would lose a millisecond on every rewrite.
    let milliseconds = (date.timeIntervalSince1970 * 1000).rounded()
    return Date(timeIntervalSince1970: milliseconds / 1000 + 0.000_1).formatted(style)
  }

  public static func parse(_ text: String) -> Date? {
    (try? style.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text))
  }
}
