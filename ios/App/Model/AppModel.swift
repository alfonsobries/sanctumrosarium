import Foundation
import Observation
import OSLog
import RosaryKit
import SwiftUI

enum AppTab: String, Hashable {
  case pray, learn, journal
}

/// What the whole app shares: the choices, the journal and the Rosary in progress.
@Observable
final class AppModel {
  static let log = Logger(subsystem: "app.sanctamaria", category: "app")

  var settings: Settings {
    didSet {
      guard settings != oldValue else {
        return
      }
      persist { try store.save(settings) }
      prayer?.settingsChanged(from: oldValue)
      reminders.sync(settings)
    }
  }

  var tab = AppTab.pray
  var isPraying = false
  var showsLesson = false
  var showsAuxilium = false

  private(set) var prayer: PrayerModel?
  /// Changes each time the journal does, so the screens that read it read again.
  private(set) var journalRevision = 0

  let content: RosaryContent
  let player = Player()
  let reminders = Reminders()
  @ObservationIgnored let clock: () -> Date
  @ObservationIgnored private let store: StateStore
  private var journal: Journal?
  @ObservationIgnored private let openJournal: () throws -> Journal
  @ObservationIgnored private var books: [PrayerLocale: PrayerBook] = [:]
  @ObservationIgnored private var passages: [String: [String: Passage]] = [:]

  init(content: RosaryContent, store: StateStore, journal: @escaping () throws -> Journal, clock: @escaping () -> Date = { Date() }) {
    self.content = content
    self.store = store
    openJournal = journal
    self.clock = clock
    var known: Settings
    do {
      known = try store.settings()
    } catch {
      Self.log.error("Settings could not be read: \(error)")
      // Someone who already prayed here, not a new arrival. Nothing is written until they
      // choose something, so the next launch reads the old file again.
      known = Settings()
      known.onboarded = true
    }
    settings = known
    var saved: SavedSession?
    do {
      saved = try store.session()
    } catch {
      Self.log.error("The Rosary in progress could not be read: \(error)")
    }
    reopenJournal()
    if let saved, clock().timeIntervalSince(saved.plan.startedAt) < 12 * 60 * 60 {
      prayer = PrayerModel(saved, app: self)
    }
    reminders.sync(settings)
  }

  var today: LocalDate { LocalDate(clock()) }

  var todaySet: MysterySet { .of(today, luminous: settings.luminous) }

  /// Language for reading material, which follows the interface's.
  var readingLocale: PrayerLocale {
    guard Self.interfaceLanguage != "en" else {
      return .english
    }
    return settings.prayerLocale == .spain ? .spain : .mexico
  }

  static var interfaceLanguage: String {
    Bundle.main.preferredLocalizations.first == "en" ? "en" : "es"
  }

  func book(_ locale: PrayerLocale) -> PrayerBook {
    if let book = books[locale] {
      return book
    }
    // The files ship inside the app and the tests read every one of them.
    let book = try! content.prayers(in: locale)
    books[locale] = book
    return book
  }

  func passage(_ ref: String, in locale: PrayerLocale) -> Passage? {
    let language = locale.scriptureLanguage
    if passages[language] == nil {
      passages[language] = try? content.passages(in: locale)
    }
    return passages[language]?[ref]
  }

  // MARK: - Praying

  func begin(_ set: MysterySet, scope: Scope = .full) async {
    let counts = settings.reading ? await read([:]) { try await $0.readingCounts() } : [:]
    let plan = SessionPlan(
      set: set, scope: scope, settings: settings, book: book(settings.prayerLocale),
      mysteries: content.mysteries(of: set), readingCounts: counts, now: clock())
    prayer?.leave()
    prayer = PrayerModel(SavedSession(plan: plan), app: self)
    save(prayer?.session)
    isPraying = true
  }

  #if DEBUG
    func prepareDemo(_ set: MysterySet, scope: Scope, step: String?) {
      let plan = SessionPlan(
        set: set, scope: scope, settings: settings, book: book(settings.prayerLocale),
        mysteries: content.mysteries(of: set), readingCounts: [:], now: clock())
      let steps = plan.steps(mysteryIDs: content.mysteries(of: set).map(\.id))
      let position = steps.firstIndex { $0.id == step } ?? 0
      prayer = PrayerModel(SavedSession(plan: plan, position: position), app: self)
    }
  #endif

  /// One decade: the next one of today's, so praying them apart completes the Rosary.
  func beginDecade() async {
    let prayed = await entries(from: today, to: today).reduce(0) { $0 + $1.decades }
    await begin(todaySet, scope: .decade(prayed % 5 + 1))
  }

  func save(_ session: SavedSession?) {
    persist { try store.save(session) }
  }

  func endPrayer() {
    prayer?.leave()
    prayer = nil
    save(nil)
    isPraying = false
  }

  // MARK: - Journal

  func record(_ entry: JournalEntry) {
    write { try await $0.save(entry) }
  }

  func remove(_ entry: JournalEntry) {
    write { try await $0.remove(entry.id) }
  }

  func restore(_ entry: JournalEntry) {
    write { try await $0.restore(entry.id) }
  }

  func entries(from start: LocalDate, to end: LocalDate) async -> [JournalEntry] {
    await read([]) { try await $0.entries(from: start, to: end) }
  }

  func totals() async -> JournalTotals {
    await read(JournalTotals()) { try await $0.totals() }
  }

  var isJournalUnavailable: Bool { journal == nil }

  /// The file can be out of reach for a moment, for instance before the first unlock.
  func reopenJournal() {
    guard journal == nil else {
      return
    }
    do {
      journal = try openJournal()
      journalRevision += 1
    } catch {
      Self.log.fault("The journal could not be opened: \(error)")
    }
  }

  private func read<Value: Sendable>(_ fallback: Value, _ work: @Sendable (Journal) async throws -> Value) async -> Value {
    guard let journal else {
      return fallback
    }
    do {
      return try await work(journal)
    } catch {
      Self.log.error("The journal could not be read: \(error)")
      return fallback
    }
  }

  private func write(_ work: @escaping @Sendable (Journal) async throws -> Void) {
    reopenJournal()
    guard let journal else {
      return
    }
    Task {
      do {
        try await work(journal)
        journalRevision += 1
      } catch {
        Self.log.error("The journal could not be written: \(error)")
      }
    }
  }

  private func persist(_ work: () throws -> Void) {
    do {
      try work()
    } catch {
      Self.log.error("State could not be saved: \(error)")
    }
  }

  // MARK: - Links

  func open(_ url: URL) {
    guard url.scheme == "sanctamaria" else {
      return
    }
    switch url.host() ?? url.path() {
    case "auxilium": showsAuxilium = true
    case "pray":
      if prayer != nil {
        isPraying = true
      } else {
        Task { await begin(todaySet) }
      }
    default: tab = .pray
    }
  }
}
