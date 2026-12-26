import Foundation
import Observation
import OSLog
import RosaryKit
import SwiftUI
import WidgetKit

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
      isStateUnread = false
      persist { try store.save(settings) }
      prayer?.settingsChanged(from: oldValue)
      reminders.sync(settings)
      syncWatch()
      syncWidgets()
    }
  }

  var tab = AppTab.pray
  var isPraying = false
  var showsLesson = false
  var showsAuxilium = false

  private(set) var prayer: PrayerModel?
  private(set) var today: LocalDate
  /// What was chosen before is on disk but could not be read yet. Until it is, nothing that
  /// follows from the settings may change: not the reminders, the watch nor the widgets.
  @ObservationIgnored private var isStateUnread = false
  /// Changes each time the journal does, so the screens that read it read again.
  private(set) var journalRevision = 0 {
    didSet { syncWatch() }
  }

  let content: RosaryContent
  let player = Player()
  let reminders = Reminders()
  @ObservationIgnored let activity = PrayerActivityController()
  @ObservationIgnored let clock: () -> Date
  @ObservationIgnored private let store: StateStore
  @ObservationIgnored private var watch: WatchLink?
  @ObservationIgnored private var watchSync: Task<Void, Never>?
  private var journal: Journal?
  @ObservationIgnored private let openJournal: () throws -> Journal
  @ObservationIgnored private var books: [PrayerLocale: PrayerBook] = [:]
  @ObservationIgnored private var passages: [String: [String: Passage]] = [:]

  init(content: RosaryContent, store: StateStore, journal: @escaping () throws -> Journal, clock: @escaping () -> Date = { Date() }) {
    self.content = content
    self.store = store
    openJournal = journal
    self.clock = clock
    today = LocalDate(clock())
    var isUnread = false
    var known: Settings
    do {
      known = try store.settings()
    } catch {
      Self.log.error("Settings could not be read: \(error)")
      // Someone who already prayed here, not a new arrival. Nothing is written until they
      // choose something, so the next launch reads the old file again.
      known = Settings()
      known.onboarded = true
      isUnread = true
    }
    settings = known
    var saved: SavedSession?
    do {
      saved = try store.session()
    } catch {
      Self.log.error("The Rosary in progress could not be read: \(error)")
      isUnread = true
    }
    isStateUnread = isUnread
    reopenJournal()
    take(saved)
    syncReminders()
  }

  private func take(_ saved: SavedSession?) {
    if let saved, clock().timeIntervalSince(saved.plan.startedAt) < 12 * 60 * 60 {
      prayer = PrayerModel(saved, app: self)
    }
  }

  /// Back in front of the person: another day may have begun, and what the system kept
  /// locked can be read by now.
  func becomeActive() {
    refreshDay()
    reopenJournal()
    receiveFromWatch()
    if isStateUnread {
      do {
        let known = try store.settings()
        let saved = try store.session()
        isStateUnread = false
        settings = known
        if prayer == nil {
          take(saved)
        }
        syncWatch()
        syncWidgets()
      } catch {
        Self.log.error("What was chosen before still cannot be read: \(error)")
      }
    }
    syncReminders()
  }

  func refreshDay() {
    let day = LocalDate(clock())
    if day != today {
      today = day
      syncWatch()
    }
  }

  private func syncReminders() {
    if !isStateUnread {
      reminders.sync(settings)
    }
  }

  var todaySet: MysterySet { .of(today, luminous: settings.luminous) }

  /// Language for reading material, which follows the interface's.
  var readingLocale: PrayerLocale { Interface.readingLocale(settings.prayerLocale) }

  static var interfaceLanguage: String { Interface.language }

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
    player.stop()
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

    /// As if the watch had gone on with this Rosary and its message arrived now.
    func demoWatch(_ prayed: Set<Int>) async {
      guard let journal, let plan = prayer?.plan else {
        return
      }
      let entry = JournalEntry(
        id: plan.id, kind: .rosary, mysterySet: plan.set, locale: plan.locale, prayedOn: plan.prayedOn,
        startedAt: plan.startedAt, completedAt: prayed.contains(5) ? clock() : nil, decades: prayed.count,
        durationSeconds: 900, readings: nil, prayed: prayed)
      try? await receive(entry, in: journal)
      journalRevision += 1
    }
  #endif

  /// One decade: the next one of today's, so praying them apart completes the Rosary.
  func beginDecade() async {
    refreshDay()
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
    // Deleted halfway, it is not offered to go on with either.
    if prayer?.plan.id == entry.id, !isPraying {
      prayer = nil
      save(nil)
    }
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

  // MARK: - System

  /// Siri, the lock screen, the Control Center and the widgets.
  func connectSystem() {
    SystemRequests.pray = { [weak self] scope in
      // Asked for while already praying, the Rosary in hand goes on.
      guard let self, !isPraying else {
        return
      }
      guard let scope else {
        return await beginDecade()
      }
      refreshDay()
      await begin(todaySet, scope: scope)
    }
    SystemRequests.resume = { [weak self] in
      self?.isPraying = self?.prayer != nil
      return self?.prayer != nil
    }
    SystemRequests.turn = { [weak self] steps in
      guard let self, let prayer else {
        return
      }
      // The system may have closed the app since; the lock screen goes on from there.
      isPraying = true
      steps > 0 ? prayer.next() : prayer.previous()
    }
    syncWidgets()
  }

  private func syncWidgets() {
    guard !isStateUnread else {
      return
    }
    let state = WidgetState(luminous: settings.luminous, skin: settings.skin, prayerLocale: settings.prayerLocale)
    if state.save() {
      WidgetCenter.shared.reloadAllTimelines()
    }
  }

  // MARK: - Watch

  func connectWatch() {
    watch = WatchLink { [weak self] in
      Task { @MainActor in self?.receiveFromWatch() }
    }
    receiveFromWatch()
    syncWatch()
  }

  /// Everything the watch needs to pray by itself. Readings turn as they are prayed, so it
  /// follows the journal as well as the settings.
  private func syncWatch() {
    guard let watch, !isStateUnread else {
      return
    }
    watchSync?.cancel()
    watchSync = Task {
      let counts = await read([:]) { try await $0.readingCounts() }
      let entries = await entries(from: today, to: today)
      let removed = await read([]) { [today] in try await $0.removed(on: today) }
      guard !Task.isCancelled else {
        return
      }
      let locale = settings.prayerLocale
      let book = book(locale)
      let readings = WatchPack.readings(of: content.mysteries, gospel: settings.gospel, counts: counts)
      watch.send(
        settings: WatchMessages.settings(settings, book: book, readings: readings),
        today: WatchMessages.today(today, entries: entries, removed: removed))
      let pack = Media.Pack.rosary(locale)
      let scripture = Media.Pack.scripture(locale)
      let plan = pack.flatMap {
        WatchPack(
          book: book, content: content, manifest: $0.manifest, readings: settings.reading ? readings : nil,
          scripture: scripture?.manifest.tracks ?? [:], silenceFor: { passage($0, in: locale)?.silenceMs ?? 8000 })
      }
      watch.hold(plan, locale: locale) { name in
        name == WatchPack.silence ? Media.silence : pack?.url(name) ?? scripture?.url(name)
      }
    }
  }

  private func receive(_ entry: JournalEntry, in journal: Journal) async throws {
    let entry = try await journal.save(entry)
    guard let prayer, prayer.plan.id == entry.id else {
      return
    }
    prayer.catchUp(with: entry)
    // Finished there: on screen it says so, and otherwise nothing is left to resume.
    if prayer.isFinished, !isPraying {
      self.prayer = nil
    }
    save(prayer.isFinished ? nil : prayer.session)
  }

  private func receiveFromWatch() {
    reopenJournal()
    guard let watch, let journal else {
      return
    }
    Task {
      var received = false
      for (key, entry) in watch.pending() {
        do {
          if let entry {
            try await receive(entry, in: journal)
            received = true
          }
          watch.acknowledge(key)
        } catch {
          Self.log.error("A session from the watch could not be saved: \(error)")
        }
      }
      if received {
        journalRevision += 1
      }
    }
  }

  // MARK: - Links

  func open(_ url: URL) {
    guard url.scheme == "sanctamaria" else {
      return
    }
    switch url.host() ?? url.path() {
    case "auxilium":
      // The Rosary in hand stays where it was, to be continued.
      if isPraying {
        prayer?.leave()
        if prayer?.isFinished == true {
          prayer = nil
        }
        isPraying = false
      }
      showsLesson = false
      tab = .pray
      showsAuxilium = true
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
