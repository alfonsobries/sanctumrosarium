import Foundation
import Observation
import RosaryKit

/// The one voice of the app, whatever is being prayed. Playback belongs here and not to a
/// screen, so it goes on with the phone locked.
@Observable
final class Player {
  enum Availability {
    case unavailable, loading, ready
  }

  private(set) var availability = Availability.unavailable
  private(set) var status = RosaryPlaybackStatus.idle
  private(set) var index = 0
  /// Which queue is loaded. Whoever started it compares, to know the voice is still theirs.
  private(set) var queue: UUID?

  /// Called when the voice moves on by itself, from the lock screen or from headphones.
  @ObservationIgnored var onStep: ((Int) -> Void)?
  @ObservationIgnored var onEnd: (() -> Void)?

  @ObservationIgnored private let core = RosaryPlayerCore()
  @ObservationIgnored private var loading: Task<Void, Never>?
  /// Where to begin, if the person moved on while the recordings were loading.
  @ObservationIgnored private var target = 0

  var isPlaying: Bool { status == .playing }

  init() {
    core.onStepChange = { [weak self] index, _ in
      guard let self, availability == .ready else {
        return
      }
      self.index = index
      onStep?(index)
    }
    core.onStatusChange = { [weak self] status, _ in
      self?.status = status
      if status == .ended {
        self?.onEnd?()
      }
    }
  }

  @discardableResult
  func start(_ steps: [RosaryStep], at index: Int, rate: Double, nowPlaying: RosaryNowPlaying) -> UUID {
    loading?.cancel()
    let id = UUID()
    queue = id
    availability = .loading
    target = index
    self.index = index
    loading = Task {
      do {
        var loaded: Int
        repeat {
          loaded = target
          try await core.load(
            steps: steps, startIndex: loaded, rate: Float(rate), nowPlaying: nowPlaying, silence: Media.silence)
          guard !Task.isCancelled else {
            return
          }
        } while loaded != target
        availability = .ready
        core.play()
      } catch {
        guard !Task.isCancelled else {
          return
        }
        AppModel.log.error("The recordings could not be loaded: \(error)")
        // A recording that cannot be read leaves the prayer without audio: the person keeps
        // praying by tapping instead of facing an error.
        stop()
      }
    }
    return id
  }

  func stop() {
    loading?.cancel()
    loading = nil
    core.unload()
    availability = .unavailable
    queue = nil
  }

  func toggle() { core.toggle() }

  func skip(to index: Int) {
    if availability == .loading {
      target = index
      self.index = index
    } else {
      core.skipTo(index)
    }
  }

  func setRate(_ rate: Double) { core.setRate(Float(rate)) }
}
