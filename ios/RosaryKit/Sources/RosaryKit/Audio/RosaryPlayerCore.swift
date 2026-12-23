#if !os(macOS)
import AVFoundation
import Foundation
import MediaPlayer
#if os(iOS)
import UIKit
#elseif os(watchOS)
import UIKit
import WatchKit
#endif

// Playback core shared by the iPhone and the watch.
// Every step becomes one AVPlayerItem whose timeline holds the voice parts and
// the silent gaps between them, so a gap is playback time the system sees as
// audio, never a timer that lets the process be suspended.
//
// A composition track must not mix audio formats: AVQueuePlayer loses its clock
// across items that do, and starts the next step seconds into its audio. Gaps
// between parts are empty edits, which carry no format; the gap that ends a step
// needs real samples (a trailing empty edit does not count towards the duration),
// so it comes from the queue's silence file, used only where its format matches.

public struct RosaryPart: Sendable {
  public let url: URL
  public let gapAfter: TimeInterval

  public init(url: URL, gapAfter: TimeInterval) {
    self.url = url
    self.gapAfter = max(0, gapAfter)
  }
}

public struct RosaryStep: Sendable {
  public let id: String
  public let title: String
  public let subtitle: String?
  public let parts: [RosaryPart]
  /** The cover Now Playing shows during this step, such as its mystery's image; else the queue's. */
  public let artworkURL: URL?

  public init(id: String, title: String, subtitle: String?, parts: [RosaryPart], artworkURL: URL? = nil) {
    self.id = id
    self.title = title
    self.subtitle = subtitle
    self.parts = parts
    self.artworkURL = artworkURL
  }
}

public struct RosaryNowPlaying: Sendable {
  public let album: String
  public let artist: String
  public let artworkURL: URL?

  public init(album: String, artist: String, artworkURL: URL?) {
    self.album = album
    self.artist = artist
    self.artworkURL = artworkURL
  }
}

public enum RosaryPlaybackStatus: String, Sendable {
  case idle
  case loading
  case playing
  case paused
  case interrupted
  case ended
}

public enum RosaryStatusReason: String, Sendable {
  case interruption
  case route
  case remote
  case user
  case error
  case ended
}

public struct RosaryPlaybackState: Sendable {
  public let index: Int
  public let status: RosaryPlaybackStatus
  public let positionMs: Double
  public let durationMs: Double
}

public enum RosaryPlayerError: LocalizedError {
  case emptyQueue
  case emptyStep(String)
  case missingAudioTrack(URL)
  case playbackFailed(String)

  public var errorDescription: String? {
    switch self {
    case .emptyQueue:
      return "The queue has no steps"
    case .emptyStep(let id):
      return "Step \(id) has no parts"
    case .missingAudioTrack(let url):
      return "No audio track in \(url.lastPathComponent)"
    case .playbackFailed(let id):
      return "Step \(id) failed to play"
    }
  }
}

@MainActor
public final class RosaryPlayerCore {
  public static let minRate: Float = 0.5
  public static let maxRate: Float = 2

  // An interruption shorter than this resumes even without `.shouldResume`:
  // apps that play short voice cues often deactivate without notifying others.
  private static let resumeWindow: TimeInterval = 180
  private static let lookahead = 2
  private static let progressInterval = CMTime(value: 1, timescale: 4)
  private static let timescale: CMTimeScale = 44_100

  public var onStepChange: ((Int, String) -> Void)?
  public var onStatusChange: ((RosaryPlaybackStatus, RosaryStatusReason?) -> Void)?
  public var onProgress: ((Int, Double, Double) -> Void)?
  public var onError: ((String) -> Void)?

  public var progressEnabled = false {
    didSet { updateProgressObserver() }
  }

  public private(set) var index = 0
  public private(set) var status: RosaryPlaybackStatus = .idle
  public private(set) var rate: Float = 1

  private var player = AVQueuePlayer()
  private var steps: [RosaryStep] = []
  private var nowPlaying: RosaryNowPlaying?
  private var artworks: [URL: MPMediaItemArtwork] = [:]
  private var loadingArtworks: Set<URL> = []
  private var wantsToPlay = false
  private var generation = 0
  private var fillingGeneration: Int?
  private var compositions: [Int: AVComposition] = [:]
  private var itemIndexes: [ObjectIdentifier: Int] = [:]
  private var recoveredIndexes: Set<Int> = []
  private var interruption: (wasPlaying: Bool, startedAt: Date)?
  private var activationRetries = 0
  private var playerObservations: [NSKeyValueObservation] = []
  private var notificationTokens: [NSObjectProtocol] = []
  private var timeObserver: Any?
  private var remoteCommandsRegistered = false
  // The asset is kept with its track: a track only holds its asset weakly and
  // cannot be inserted once the asset is gone.
  private var silenceURL: URL?
  private var silence: Silence?
  private var reportedMismatch = false

  private struct Silence {
    let asset: AVURLAsset
    let track: AVAssetTrack
    let duration: CMTime
    let format: AudioFormat?
  }

  /// What a composition track needs to be uniform: codec, sample rate and channels.
  private struct AudioFormat: Equatable {
    let codec: AudioFormatID
    let sampleRate: Float64
    let channels: UInt32
  }

  public init() {
    preparePlayer()
    observeNotifications()
  }

  // MARK: - Commands

  public func load(steps: [RosaryStep], startIndex: Int, rate: Float, nowPlaying: RosaryNowPlaying, silence silenceURL: URL?) async throws {
    guard !steps.isEmpty else {
      throw RosaryPlayerError.emptyQueue
    }
    if let empty = steps.first(where: { $0.parts.isEmpty }) {
      throw RosaryPlayerError.emptyStep(empty.id)
    }

    resetQueue()
    // Compositions are cached by position; a new queue puts different audio at the same
    // positions (a Gospel reading where a Hail Mary was), so the cache starts over.
    compositions.removeAll()
    if self.silenceURL != silenceURL {
      self.silenceURL = silenceURL
      silence = nil
    }
    reportedMismatch = false
    self.steps = steps
    self.nowPlaying = nowPlaying
    artworks.removeAll()
    self.index = min(max(0, startIndex), steps.count - 1)
    self.rate = Self.clampRate(rate)
    player.defaultRate = self.rate
    wantsToPlay = false
    interruption = nil

    configureSession()
    registerRemoteCommands()
    setStatus(.loading, reason: nil)
    onStepChange?(index, steps[index].id)

    let loadGeneration = generation
    do {
      try await enqueue(from: index, at: .zero, generation: loadGeneration)
    } catch {
      guard loadGeneration == generation else {
        return
      }
      setStatus(.paused, reason: .error)
      throw error
    }
    guard loadGeneration == generation else {
      return
    }
    if wantsToPlay {
      resume(reason: .user)
    } else {
      setStatus(.paused, reason: nil)
    }
  }

  public func play(reason: RosaryStatusReason = .user) {
    guard !steps.isEmpty else {
      return
    }
    if status == .loading {
      wantsToPlay = true
      return
    }
    if status == .ended || player.currentItem == nil {
      wantsToPlay = true
      skipTo(index, reason: reason)
      return
    }
    resume(reason: reason)
  }

  public func pause(reason: RosaryStatusReason = .user) {
    wantsToPlay = false
    interruption = nil
    player.pause()
    if status != .idle && status != .ended {
      setStatus(.paused, reason: reason)
    }
    updateNowPlaying()
  }

  // Decides from the player itself, never from a cached flag, so a toggle after
  // an interruption that paused the player behind our back always plays.
  public func toggle(reason: RosaryStatusReason = .user) {
    if isAudible || (status == .loading && wantsToPlay) {
      pause(reason: reason)
    } else {
      play(reason: reason)
    }
  }

  public func next(reason: RosaryStatusReason = .user) {
    guard index + 1 < steps.count else {
      return
    }
    let queued = player.items()
    if queued.count > 1, itemIndexes[ObjectIdentifier(queued[1])] == index + 1 {
      player.advanceToNextItem()
      if wantsToPlay {
        resume(reason: reason)
      }
      return
    }
    skipTo(index + 1, reason: reason)
  }

  public func previous(reason: RosaryStatusReason = .user) {
    skipTo(max(0, index - 1), reason: reason)
  }

  public func skipTo(_ target: Int, reason: RosaryStatusReason = .user) {
    guard steps.indices.contains(target) else {
      return
    }
    let shouldPlay = wantsToPlay
    resetQueue()
    index = target
    onStepChange?(target, steps[target].id)
    if compositions[target] == nil {
      setStatus(.loading, reason: reason)
    }

    let skipGeneration = generation
    Task { [weak self] in
      guard let self else {
        return
      }
      do {
        try await self.enqueue(from: target, at: .zero, generation: skipGeneration)
      } catch {
        guard skipGeneration == self.generation else {
          return
        }
        self.report(error)
        self.setStatus(.paused, reason: .error)
        return
      }
      guard skipGeneration == self.generation else {
        return
      }
      if shouldPlay || self.wantsToPlay {
        self.resume(reason: reason)
      } else {
        self.setStatus(.paused, reason: reason)
        self.updateNowPlaying()
      }
    }
  }

  /** The voice's level within the system volume; the watch turns it with the crown. */
  public var volume: Float = 1 {
    didSet {
      volume = min(max(volume, 0), 1)
      player.volume = volume
    }
  }

  public func setRate(_ newRate: Float) {
    rate = Self.clampRate(newRate)
    player.defaultRate = rate
    if player.rate > 0 {
      player.rate = rate
    }
    updateNowPlaying()
  }

  public func unload() {
    resetQueue()
    compositions.removeAll()
    steps = []
    nowPlaying = nil
    artworks.removeAll()
    wantsToPlay = false
    interruption = nil
    index = 0
    setStatus(.idle, reason: nil)
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    unregisterRemoteCommands()
    deactivateSession()
  }

  public func state() -> RosaryPlaybackState {
    RosaryPlaybackState(
      index: index,
      status: status,
      positionMs: Self.milliseconds(currentPosition),
      durationMs: Self.milliseconds(currentDuration)
    )
  }

  // MARK: - Queue

  private var isAudible: Bool {
    player.timeControlStatus != .paused
  }

  private var currentPosition: CMTime {
    guard let item = player.currentItem else {
      return .zero
    }
    let time = item.currentTime()
    return time.isValid ? time : .zero
  }

  private var currentDuration: CMTime {
    compositions[index]?.duration ?? .zero
  }

  private func preparePlayer() {
    player.volume = volume
    player.automaticallyWaitsToMinimizeStalling = false
    player.actionAtItemEnd = .advance
    player.defaultRate = rate

    playerObservations = [
      player.observe(\.currentItem, options: [.new]) { [weak self] _, _ in
        Task { @MainActor in
          self?.handleCurrentItemChange()
        }
      },
      player.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
        Task { @MainActor in
          self?.handleTimeControlChange()
        }
      },
    ]
    updateProgressObserver()
  }

  private func teardownPlayer() {
    playerObservations.forEach { $0.invalidate() }
    playerObservations = []
    if let timeObserver {
      player.removeTimeObserver(timeObserver)
    }
    timeObserver = nil
    player.pause()
    player.removeAllItems()
  }

  private func resetQueue() {
    generation += 1
    player.removeAllItems()
    itemIndexes.removeAll()
  }

  private func enqueue(from start: Int, at position: CMTime, generation expected: Int) async throws {
    let composition = try await composition(for: start)
    guard expected == generation else {
      return
    }
    let item = makeItem(composition, index: start)
    player.insert(item, after: nil)
    if position > .zero {
      _ = await player.seek(to: position, toleranceBefore: .zero, toleranceAfter: .zero)
    }
    updateNowPlaying()
    fillQueue()
  }

  private func fillQueue() {
    guard fillingGeneration != generation else {
      return
    }
    let fillGeneration = generation
    fillingGeneration = fillGeneration
    Task { [weak self] in
      guard let self else {
        return
      }
      defer {
        if self.fillingGeneration == fillGeneration {
          self.fillingGeneration = nil
        }
      }
      while fillGeneration == self.generation {
        guard
          let last = self.player.items().last,
          let lastIndex = self.itemIndexes[ObjectIdentifier(last)],
          lastIndex + 1 < self.steps.count,
          lastIndex < self.index + Self.lookahead
        else {
          return
        }
        let nextIndex = lastIndex + 1
        do {
          let composition = try await self.composition(for: nextIndex)
          guard fillGeneration == self.generation, self.player.items().last === last else {
            return
          }
          self.player.insert(self.makeItem(composition, index: nextIndex), after: last)
        } catch {
          self.report(error)
          return
        }
      }
    }
  }

  private func makeItem(_ composition: AVComposition, index: Int) -> AVPlayerItem {
    let item = AVPlayerItem(asset: composition)
    item.audioTimePitchAlgorithm = .timeDomain
    itemIndexes[ObjectIdentifier(item)] = index
    return item
  }

  private func composition(for stepIndex: Int) async throws -> AVComposition {
    if let cached = compositions[stepIndex] {
      return cached
    }
    let step = steps[stepIndex]
    let composition = AVMutableComposition()
    guard let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
      throw RosaryPlayerError.emptyStep(step.id)
    }
    var cursor = CMTime.zero
    for (position, part) in step.parts.enumerated() {
      let asset = AVURLAsset(url: part.url)
      guard let source = try await asset.loadTracks(withMediaType: .audio).first else {
        throw RosaryPlayerError.missingAudioTrack(part.url)
      }
      let range = try await source.load(.timeRange)
      try withExtendedLifetime(asset) {
        try track.insertTimeRange(range, of: source, at: cursor)
      }
      cursor = cursor + range.duration
      guard part.gapAfter > 0 else {
        continue
      }
      let gap = CMTime(seconds: part.gapAfter, preferredTimescale: Self.timescale)
      if position < step.parts.count - 1 {
        track.insertEmptyTimeRange(CMTimeRange(start: cursor, duration: gap))
        cursor = cursor + gap
      } else {
        cursor = try await insertTrailingSilence(gap, after: source, into: track, at: cursor, stepID: step.id)
      }
    }
    if steps.indices.contains(stepIndex), steps[stepIndex].id == step.id {
      compositions[stepIndex] = composition
    }
    return composition
  }

  // The step's closing gap, in samples of the queue's silence file. A silence in another
  // format would break the queue's timing, so then the gap is left out and reported.
  private func insertTrailingSilence(
    _ gap: CMTime,
    after voice: AVAssetTrack,
    into track: AVMutableCompositionTrack,
    at start: CMTime,
    stepID: String
  ) async throws -> CMTime {
    guard let silence = try await silenceSource() else {
      reportMismatch("no silence file for the gap after \(stepID)")
      return start
    }
    let voiceFormat = try await Self.format(of: voice)
    guard silence.format != nil, silence.format == voiceFormat else {
      reportMismatch("the silence file does not match the audio of \(stepID)")
      return start
    }
    var cursor = start
    var remaining = gap
    while remaining > .zero {
      let chunk = CMTimeMinimum(remaining, silence.duration)
      try track.insertTimeRange(CMTimeRange(start: .zero, duration: chunk), of: silence.track, at: cursor)
      cursor = cursor + chunk
      remaining = remaining - chunk
    }
    return cursor
  }

  private func silenceSource() async throws -> Silence? {
    if let silence {
      return silence
    }
    guard let silenceURL else {
      return nil
    }
    let asset = AVURLAsset(url: silenceURL)
    guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
      throw RosaryPlayerError.missingAudioTrack(silenceURL)
    }
    let duration = try await track.load(.timeRange).duration
    let source = Silence(asset: asset, track: track, duration: duration, format: try await Self.format(of: track))
    silence = source
    return source
  }

  private static func format(of track: AVAssetTrack) async throws -> AudioFormat? {
    guard
      let description = try await track.load(.formatDescriptions).first,
      let basic = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee
    else {
      return nil
    }
    return AudioFormat(codec: basic.mFormatID, sampleRate: basic.mSampleRate, channels: basic.mChannelsPerFrame)
  }

  private func reportMismatch(_ message: String) {
    guard !reportedMismatch else {
      return
    }
    reportedMismatch = true
    onError?("Rosary audio gap skipped: \(message)")
  }

  // MARK: - Player observation

  private func handleCurrentItemChange() {
    guard let item = player.currentItem, let newIndex = itemIndexes[ObjectIdentifier(item)] else {
      return
    }
    let live = Set(player.items().map(ObjectIdentifier.init))
    itemIndexes = itemIndexes.filter { live.contains($0.key) }
    if newIndex != index {
      index = newIndex
      onStepChange?(newIndex, steps[newIndex].id)
    }
    updateNowPlaying()
    fillQueue()
  }

  private func handleTimeControlChange() {
    switch player.timeControlStatus {
    case .playing:
      if wantsToPlay {
        setStatus(.playing, reason: nil)
        updateNowPlaying()
      }
    case .paused:
      guard wantsToPlay, status == .playing, interruption == nil else {
        return
      }
      // The system paused us without a command. Give interruption and route
      // notifications a moment to explain it before reporting a pause.
      let checkGeneration = generation
      Task { [weak self] in
        try? await Task.sleep(nanoseconds: 400_000_000)
        guard let self, checkGeneration == self.generation else {
          return
        }
        guard self.wantsToPlay, self.interruption == nil, self.status == .playing,
              self.player.timeControlStatus == .paused, self.player.currentItem != nil
        else {
          return
        }
        // Nobody asked to pause (every pause command clears wantsToPlay first): another
        // app took the audio without an interruption notice, as notification sounds and
        // workout voice cues do. Treat it as an interruption so it comes back by itself.
        self.beginInterruption()
      }
    case .waitingToPlayAtSpecifiedRate:
      break
    @unknown default:
      break
    }
  }

  private func handleItemEnded(_ item: AVPlayerItem) {
    guard let ended = itemIndexes[ObjectIdentifier(item)], ended == steps.count - 1 else {
      return
    }
    wantsToPlay = false
    setStatus(.ended, reason: .ended)
    updateNowPlaying()
  }

  private func handleItemFailed(_ item: AVPlayerItem, error: Error?) {
    guard let failed = itemIndexes[ObjectIdentifier(item)] else {
      return
    }
    report(error ?? RosaryPlayerError.playbackFailed(steps[failed].id))
    guard !recoveredIndexes.contains(failed) else {
      wantsToPlay = false
      setStatus(.paused, reason: .error)
      return
    }
    recoveredIndexes.insert(failed)
    compositions[failed] = nil
    skipTo(failed, reason: .error)
  }

  private func updateProgressObserver() {
    if progressEnabled, timeObserver == nil {
      timeObserver = player.addPeriodicTimeObserver(forInterval: Self.progressInterval, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          self?.emitProgress()
        }
      }
    } else if !progressEnabled, let observer = timeObserver {
      player.removeTimeObserver(observer)
      timeObserver = nil
    }
  }

  private func emitProgress() {
    guard player.timeControlStatus == .playing, !steps.isEmpty else {
      return
    }
    onProgress?(index, Self.milliseconds(currentPosition), Self.milliseconds(currentDuration))
  }

  // MARK: - Session

  // Session calls are synchronous and can take hundreds of milliseconds on a device
  // (the audio server is another process), so they never run on the main thread.
  private nonisolated static let sessionQueue = DispatchQueue(label: "rosary-player.session", qos: .userInitiated)

  // Not `.spokenAudio`: that mode asks the system to pause the voice rather than lower it
  // when it hears speech, as AirPods do when the wearer talks, and praying aloud with it
  // would stop it at every bead.
  private nonisolated static func applyCategory() throws {
    try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, policy: .longFormAudio, options: [])
  }

  private func configureSession() {
    Self.sessionQueue.async { [weak self] in
      do {
        try Self.applyCategory()
      } catch {
        Task { @MainActor in
          self?.report(error)
        }
      }
    }
  }

  private func resume(reason: RosaryStatusReason) {
    wantsToPlay = true
    interruption = nil
    activateSession { [weak self] active in
      guard let self, self.wantsToPlay else {
        return
      }
      guard active else {
        self.retryActivation(reason: reason)
        return
      }
      self.activationRetries = 0
      self.player.play()
      self.setStatus(.playing, reason: reason)
      self.updateNowPlaying()
    }
  }

  // Reactivation fails while another app still holds a non-mixable session;
  // keep trying briefly, then wait for the next foreground or remote command.
  private func retryActivation(reason: RosaryStatusReason) {
    guard activationRetries < 3 else {
      activationRetries = 0
      interruption = (wasPlaying: true, startedAt: Date())
      setStatus(.interrupted, reason: .interruption)
      return
    }
    activationRetries += 1
    let retryGeneration = generation
    Task { [weak self] in
      try? await Task.sleep(nanoseconds: 1_000_000_000)
      guard let self, retryGeneration == self.generation, self.wantsToPlay else {
        return
      }
      self.resume(reason: reason)
    }
  }

  private func activateSession(_ completion: @escaping @MainActor (Bool) -> Void) {
    let session = AVAudioSession.sharedInstance()
    #if os(watchOS)
    configureSession()
    // Long-form audio on watchOS must activate asynchronously so the system can
    // route it to Bluetooth headphones.
    session.activate(options: []) { success, _ in
      Task { @MainActor in
        completion(success)
      }
    }
    #else
    Self.sessionQueue.async { [weak self] in
      do {
        try Self.applyCategory()
        try session.setActive(true)
        Task { @MainActor in
          completion(true)
        }
      } catch {
        Task { @MainActor in
          self?.report(error)
          completion(false)
        }
      }
    }
    #endif
  }

  private func deactivateSession() {
    Self.sessionQueue.async {
      #if !os(watchOS)
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      #else
      try? AVAudioSession.sharedInstance().setActive(false)
      #endif
    }
  }

  private func observeNotifications() {
    let center = NotificationCenter.default
    let session = AVAudioSession.sharedInstance()

    func on(_ name: Notification.Name, object: Any? = nil, _ handler: @escaping @MainActor (Notification) -> Void) {
      notificationTokens.append(center.addObserver(forName: name, object: object, queue: .main) { notification in
        // Delivered on the main queue, so the notification never leaves it.
        nonisolated(unsafe) let delivered = notification
        MainActor.assumeIsolated {
          handler(delivered)
        }
      })
    }

    on(AVAudioSession.interruptionNotification, object: session) { [weak self] notification in
      self?.handleInterruption(notification)
    }
    on(AVAudioSession.routeChangeNotification, object: session) { [weak self] notification in
      self?.handleRouteChange(notification)
    }
    on(AVAudioSession.mediaServicesWereResetNotification, object: session) { [weak self] _ in
      self?.handleMediaServicesReset()
    }
    on(AVPlayerItem.didPlayToEndTimeNotification) { [weak self] notification in
      guard let item = notification.object as? AVPlayerItem else {
        return
      }
      self?.handleItemEnded(item)
    }
    on(AVPlayerItem.failedToPlayToEndTimeNotification) { [weak self] notification in
      guard let item = notification.object as? AVPlayerItem else {
        return
      }
      let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
      self?.handleItemFailed(item, error: error)
    }
    #if os(iOS)
    on(UIApplication.didBecomeActiveNotification) { [weak self] _ in
      self?.recoverAfterSilentInterruption()
    }
    #elseif os(watchOS)
    on(WKApplication.didBecomeActiveNotification) { [weak self] _ in
      self?.recoverAfterSilentInterruption()
    }
    #endif
  }

  private func handleInterruption(_ notification: Notification) {
    guard
      let info = notification.userInfo,
      let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
      let type = AVAudioSession.InterruptionType(rawValue: rawType)
    else {
      return
    }

    switch type {
    case .began:
      guard wantsToPlay else {
        return
      }
      beginInterruption()
    case .ended:
      guard let pending = interruption else {
        return
      }
      let rawOptions = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
      let shouldResume = AVAudioSession.InterruptionOptions(rawValue: rawOptions).contains(.shouldResume)
      let wasShort = Date().timeIntervalSince(pending.startedAt) < Self.resumeWindow
      if pending.wasPlaying && (shouldResume || wasShort) {
        resume(reason: .interruption)
      } else {
        interruption = nil
        wantsToPlay = false
        setStatus(.paused, reason: .interruption)
        updateNowPlaying()
      }
    @unknown default:
      break
    }
  }

  private func beginInterruption() {
    interruption = (wasPlaying: true, startedAt: Date())
    setStatus(.interrupted, reason: .interruption)
    updateNowPlaying()
    watchForQuiet(generation: generation)
  }

  // Many interruptions never deliver an "ended" notification: a notification sound, a
  // workout app's voice cue. While the app is still awake, resume as soon as no other
  // audio is playing; music another app started keeps playing, since it is still heard.
  private func watchForQuiet(generation expected: Int) {
    Task { [weak self] in
      for _ in 0..<Int(Self.resumeWindow / 2) {
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        guard let self, expected == self.generation, let pending = self.interruption, pending.wasPlaying else {
          return
        }
        guard Date().timeIntervalSince(pending.startedAt) < Self.resumeWindow else {
          return
        }
        if !AVAudioSession.sharedInstance().isOtherAudioPlaying {
          self.resume(reason: .interruption)
          return
        }
      }
    }
  }

  // Some interruptions never deliver an "ended" notification. Coming back to the
  // foreground settles them: resume if it was short, otherwise rest paused.
  private func recoverAfterSilentInterruption() {
    if let pending = interruption, pending.wasPlaying {
      if Date().timeIntervalSince(pending.startedAt) < Self.resumeWindow {
        resume(reason: .interruption)
      } else {
        interruption = nil
        wantsToPlay = false
        setStatus(.paused, reason: .interruption)
        updateNowPlaying()
      }
      return
    }
    if wantsToPlay, player.currentItem != nil, player.timeControlStatus == .paused {
      resume(reason: .interruption)
    }
  }

  private func handleRouteChange(_ notification: Notification) {
    guard
      let rawReason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
      AVAudioSession.RouteChangeReason(rawValue: rawReason) == .oldDeviceUnavailable,
      wantsToPlay
    else {
      return
    }
    pause(reason: .route)
  }

  private func handleMediaServicesReset() {
    let restoreIndex = index
    let restorePosition = currentPosition
    let shouldPlay = wantsToPlay || interruption?.wasPlaying == true

    teardownPlayer()
    generation += 1
    itemIndexes.removeAll()
    compositions.removeAll()
    silence = nil
    player = AVQueuePlayer()
    preparePlayer()
    remoteCommandsRegistered = false
    interruption = nil

    guard !steps.isEmpty else {
      return
    }
    configureSession()
    registerRemoteCommands()
    wantsToPlay = shouldPlay
    setStatus(.loading, reason: .error)
    let resetGeneration = generation
    Task { [weak self] in
      guard let self else {
        return
      }
      do {
        try await self.enqueue(from: restoreIndex, at: restorePosition, generation: resetGeneration)
      } catch {
        self.report(error)
        self.setStatus(.paused, reason: .error)
        return
      }
      guard resetGeneration == self.generation else {
        return
      }
      if self.wantsToPlay {
        self.resume(reason: .error)
      } else {
        self.setStatus(.paused, reason: .error)
      }
    }
  }

  // MARK: - Remote commands and Now Playing

  private func registerRemoteCommands() {
    guard !remoteCommandsRegistered else {
      return
    }
    remoteCommandsRegistered = true
    let center = MPRemoteCommandCenter.shared()

    center.playCommand.addTarget { [weak self] _ in
      self?.play(reason: .remote)
      return .success
    }
    center.pauseCommand.addTarget { [weak self] _ in
      self?.pause(reason: .remote)
      return .success
    }
    center.togglePlayPauseCommand.addTarget { [weak self] _ in
      self?.toggle(reason: .remote)
      return .success
    }
    center.nextTrackCommand.addTarget { [weak self] _ in
      self?.next(reason: .remote)
      return .success
    }
    center.previousTrackCommand.addTarget { [weak self] _ in
      self?.previous(reason: .remote)
      return .success
    }
    for command in [center.playCommand, center.pauseCommand, center.togglePlayPauseCommand, center.nextTrackCommand, center.previousTrackCommand] {
      command.isEnabled = true
    }
    for command in disabledCommands(center) {
      command.isEnabled = false
    }
  }

  private func unregisterRemoteCommands() {
    guard remoteCommandsRegistered else {
      return
    }
    remoteCommandsRegistered = false
    let center = MPRemoteCommandCenter.shared()
    for command in [center.playCommand, center.pauseCommand, center.togglePlayPauseCommand, center.nextTrackCommand, center.previousTrackCommand] {
      command.removeTarget(nil)
      command.isEnabled = false
    }
  }

  private func disabledCommands(_ center: MPRemoteCommandCenter) -> [MPRemoteCommand] {
    [
      center.skipForwardCommand,
      center.skipBackwardCommand,
      center.seekForwardCommand,
      center.seekBackwardCommand,
      center.changePlaybackPositionCommand,
      center.changePlaybackRateCommand,
      center.changeRepeatModeCommand,
      center.changeShuffleModeCommand,
    ]
  }

  private func updateNowPlaying() {
    guard steps.indices.contains(index), let nowPlaying else {
      return
    }
    let step = steps[index]
    let playing = status == .playing && isAudible
    var info: [String: Any] = [
      MPMediaItemPropertyTitle: step.title,
      // The mystery reads under the prayer, as an artist under a song; the app outside decades.
      MPMediaItemPropertyArtist: step.subtitle ?? nowPlaying.artist,
      MPMediaItemPropertyAlbumTitle: nowPlaying.album,
      MPMediaItemPropertyPlaybackDuration: currentDuration.seconds.isFinite ? currentDuration.seconds : 0,
      MPNowPlayingInfoPropertyElapsedPlaybackTime: currentPosition.seconds.isFinite ? currentPosition.seconds : 0,
      MPNowPlayingInfoPropertyPlaybackRate: playing ? Double(rate) : 0,
      MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(rate),
      MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
      MPNowPlayingInfoPropertyPlaybackQueueIndex: index,
      MPNowPlayingInfoPropertyPlaybackQueueCount: steps.count,
    ]
    if let url = step.artworkURL ?? nowPlaying.artworkURL {
      if let artwork = artworks[url] {
        info[MPMediaItemPropertyArtwork] = artwork
      } else {
        loadArtwork(url)
      }
    }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }

  private func loadArtwork(_ url: URL) {
    guard !loadingArtworks.contains(url) else {
      return
    }
    loadingArtworks.insert(url)
    Task { [weak self] in
      let image = await Self.loadImage(from: url)
      guard let self else {
        return
      }
      self.loadingArtworks.remove(url)
      guard let image, self.nowPlaying != nil else {
        return
      }
      self.artworks[url] = Self.makeArtwork(image)
      guard self.steps.indices.contains(self.index) else {
        return
      }
      if (self.steps[self.index].artworkURL ?? self.nowPlaying?.artworkURL) == url {
        self.updateNowPlaying()
      }
    }
  }

  private nonisolated static func loadImage(from url: URL) async -> UIImage? {
    let data: Data?
    if url.isFileURL {
      data = try? Data(contentsOf: url)
    } else {
      data = try? await URLSession.shared.data(from: url).0
    }
    guard let data, let image = UIImage(data: data) else {
      return nil
    }
    return squared(image)
  }

  /**
   * A centred square, as album covers are, small enough to keep a few in memory. Images
   * that are already square and small are kept as they are.
   */
  private nonisolated static func squared(_ image: UIImage) -> UIImage {
    #if os(iOS)
    let side = min(image.size.width, image.size.height)
    let target = min(side, 600)
    guard image.size.width != image.size.height || side > target else {
      return image
    }
    let scale = target / side
    let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: target, height: target), format: format)
    return renderer.image { _ in
      image.draw(in: CGRect(
        x: (target - drawn.width) / 2,
        y: (target - drawn.height) / 2,
        width: drawn.width,
        height: drawn.height
      ))
    }
    #else
    return image
    #endif
  }

  // Nonisolated so the request handler is not bound to the main actor:
  // MediaPlayer calls it on a background queue.
  private nonisolated static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
    MPMediaItemArtwork(boundsSize: image.size) { _ in image }
  }

  // MARK: - Helpers

  private func setStatus(_ newStatus: RosaryPlaybackStatus, reason: RosaryStatusReason?) {
    guard newStatus != status else {
      return
    }
    status = newStatus
    onStatusChange?(newStatus, reason)
  }

  private func report(_ error: Error) {
    onError?(error.localizedDescription)
  }

  private static func clampRate(_ value: Float) -> Float {
    guard value.isFinite else {
      return 1
    }
    return min(max(value, minRate), maxRate)
  }

  private static func milliseconds(_ time: CMTime) -> Double {
    let seconds = time.seconds
    return seconds.isFinite ? (seconds * 1000).rounded() : 0
  }
}
#endif
