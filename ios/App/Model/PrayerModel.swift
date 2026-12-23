import Foundation
import Observation
import RosaryKit

/// The Rosary being prayed: where it is, what sounds and what goes into the journal.
@Observable
final class PrayerModel {
  private(set) var session: SavedSession
  private(set) var isFinished = false

  let steps: [Step]
  let sections: [SequenceSection]
  let book: PrayerBook

  @ObservationIgnored private unowned let app: AppModel
  @ObservationIgnored private var savedDecades = -1
  @ObservationIgnored private var countingSince: Date?
  @ObservationIgnored private var isOnScreen = false
  @ObservationIgnored private var lastMove: Date?
  @ObservationIgnored private var audioQueue: UUID?

  init(_ session: SavedSession, app: AppModel) {
    self.app = app
    let ids = app.content.mysteries(of: session.plan.set).map(\.id)
    steps = session.plan.steps(mysteryIDs: ids)
    sections = steps.sections
    book = app.book(session.plan.locale)
    self.session = session
    self.session.position = min(max(0, session.position), steps.count - 1)
  }

  var plan: SessionPlan { session.plan }
  var position: Int { session.position }
  var step: Step { steps[position] }
  var isLast: Bool { position == steps.count - 1 }
  var decades: Int { session.decadesPrayed(in: steps).count }

  /// The voice loaded is this Rosary's, not that of another devotion.
  private var hasAudio: Bool { audioQueue != nil && app.player.queue == audioQueue }

  var isListening: Bool { app.settings.mode == .listen && hasAudio }

  /// Leaving now loses nothing worth asking about.
  var hasBarelyBegun: Bool { decades == 0 && position < 3 }

  func mysteryID(of step: Step) -> String? {
    step.decade.flatMap { decade in steps.first { $0.isAnnouncement && $0.decade == decade }?.mysteryID }
  }

  // MARK: - Moving

  func go(to target: Int, turning: Bool = false) {
    guard steps.indices.contains(target), target != position, !isFinished else {
      return
    }
    move(to: target, turning: turning)
    if app.settings.mode == .listen, hasAudio {
      app.player.skip(to: target)
    }
  }

  func next() {
    if isLast {
      finish()
    } else {
      go(to: position + 1)
    }
  }

  func previous() {
    go(to: position - 1)
  }

  /// The main action: pause or go on listening, or move on when praying by hand.
  func advance() {
    if isListening {
      app.player.toggle()
    } else {
      next()
    }
  }

  /// Pages turned by hand: two quick swipes arrive as one move, with every step in between seen.
  func turn(to target: Int) {
    go(to: target, turning: true)
  }

  private func move(to target: Int, turning: Bool = false) {
    count()
    lastMove = app.clock()
    session.move(to: target, in: steps, turning: turning)
    app.save(session)
    recordProgress()
    showActivity()
  }

  private func finish() {
    guard !isFinished else {
      return
    }
    count()
    session.move(to: isLast ? steps.count : steps.count - 1, in: steps)
    isFinished = true
    recordProgress()
    app.player.stop()
    app.activity.end()
    // In the journal already: nothing is left to resume.
    app.save(nil as SavedSession?)
  }

  /// Prayed on the watch too: what was prayed there counts here, and this one goes on from
  /// there. Not while the voice is praying here, just after moving, nor halfway through a decade
  /// that nobody finished: nothing should move someone who is praying.
  /// - Parameter entry: the session as the journal has it, with what both prayed.
  func catchUp(with entry: JournalEntry) {
    guard !isFinished else {
      return
    }
    let before = session.decadesPrayed(in: steps)
    session.add(entry.prayed ?? DecadeRule.told(nil, count: entry.decades, known: before), in: steps)
    session.activeSeconds = max(session.activeSeconds, Double(entry.durationSeconds))
    let justMoved = app.isPraying && lastMove.map { app.clock().timeIntervalSince($0) < 120 } ?? false
    guard !app.player.isPlaying, !justMoved, !session.isMidDecade(in: steps) else {
      return
    }
    if entry.completedAt != nil {
      isFinished = true
      app.player.stop()
      app.activity.end()
    } else if session.decadesPrayed(in: steps) != before {
      session.goOn(in: steps)
      if hasAudio {
        app.player.skip(to: position)
      }
      showActivity()
    }
  }

  // MARK: - On screen

  func appear() {
    isOnScreen = true
    countingSince = countingSince ?? app.clock()
    if app.settings.mode == .listen, !hasAudio, !isFinished {
      startAudio()
    }
    showActivity()
  }

  /// On the lock screen only when praying by hand: with the voice, the player is there.
  private func showActivity() {
    guard app.settings.mode == .tap, !isFinished, app.isPraying else {
      return app.activity.end()
    }
    let mysteryID = mysteryID(of: step)
    let mystery = mysteryID.flatMap { app.content.mystery($0)?.title(in: plan.locale) }
    var state = PrayerActivity.ContentState(
      mystery: mystery ?? Copy.set(plan.set), mysteryID: mysteryID,
      prayer: Copy.heading(step, book: app.book(app.readingLocale), content: app.content), ourFatherDone: true,
      prayed: 0)
    switch steps.beads(at: position) {
    case let .opening(prayed, current):
      state.opening = prayed
      state.current = current
    case let .decade(ourFather, prayed, current):
      state.ourFatherDone = ourFather == .done
      state.prayed = prayed
      state.current = current
    }
    app.activity.show(state, skin: app.settings.skin)
  }

  func sceneBecameActive(_ active: Bool) {
    count()
    isOnScreen = active
    app.save(isFinished ? nil : session)
  }

  func leave() {
    // Left over from an earlier launch and never opened in this one, there is nothing new to
    // write, and the journal may know more: the watch went on, or the entry was deleted.
    if countingSince != nil {
      count()
      countingSince = nil
      recordProgress(force: true)
    }
    app.player.stop()
    app.activity.end()
  }

  func settingsChanged(from old: Settings) {
    let new = app.settings
    guard app.isPraying, !isFinished else {
      return
    }
    if new.mode != old.mode || new.pauseSeconds != old.pauseSeconds {
      new.mode == .listen ? startAudio() : app.player.stop()
      showActivity()
    } else if new.rate != old.rate {
      app.player.setRate(new.rate)
    }
  }

  /// Time praying: with the prayer on screen, or with the voice going on while it is not.
  private func count() {
    let now = app.clock()
    if let since = countingSince, isOnScreen || app.player.isPlaying {
      session.activeSeconds += max(0, now.timeIntervalSince(since))
    }
    countingSince = countingSince == nil ? nil : now
  }

  /// Written each time a decade ends, so leaving at any moment never loses what was prayed.
  private func recordProgress(force: Bool = false) {
    guard force || decades != savedDecades else {
      return
    }
    savedDecades = decades
    if let entry = session.journalEntry(steps: steps, now: app.clock()) {
      app.record(entry)
    }
  }

  // MARK: - Audio

  private func startAudio() {
    let locale = plan.locale
    guard let pack = Media.Pack.rosary(locale) else {
      return app.player.stop()
    }
    let scripture = Media.Pack.scripture(locale)
    if scripture == nil {
      AppModel.log.error("No scripture recordings for \(locale.rawValue)")
    }
    let queue = buildQueue(
      steps: steps, manifest: pack.manifest, timing: QueueTiming(pauseSeconds: app.settings.pauseSeconds),
      scripture: scripture?.manifest.tracks ?? [:],
      silenceFor: { [app] in app.passage($0, in: locale)?.silenceMs ?? 8000 })
    guard let queue else {
      return app.player.stop()
    }

    let heading = app.readingLocale
    let covers = steps.coverMysteries
    // A skin that keeps to text on screen still gives Now Playing a cover.
    let style = Skin[app.settings.skin].artwork ?? .classic
    let entries = zip(steps.indices, queue).map { index, entry in
      let step = steps[index]
      let cover = covers[index]
      return RosaryStep(
        id: entry.id,
        title: Copy.heading(step, book: app.book(heading), content: app.content),
        subtitle: step.decade == nil ? nil : cover.flatMap { app.content.mystery($0)?.title(in: heading) },
        parts: entry.parts.map { part in
          let url = part.file.flatMap { pack.url($0) ?? scripture?.url($0) }
          return RosaryPart(url: url ?? Media.silence, gapAfter: Double(part.gapAfterMs) / 1000)
        },
        artworkURL: cover.flatMap { Artwork.of($0, style: style) }.map(Media.mystery))
    }
    app.player.onStep = { [weak self] index in
      guard let self, index != position else {
        return
      }
      move(to: index)
    }
    app.player.onEnd = { [weak self] in self?.finish() }
    audioQueue = app.player.start(
      entries, at: position, rate: app.settings.rate,
      nowPlaying: RosaryNowPlaying(album: Copy.set(plan.set), artist: "Sanctum Rosarium", artworkURL: nil))
  }
}
