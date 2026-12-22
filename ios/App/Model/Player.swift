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

  /// Called when the voice moves on by itself, from the lock screen or from headphones.
  @ObservationIgnored var onStep: ((Int) -> Void)?
  @ObservationIgnored var onEnd: (() -> Void)?

  @ObservationIgnored private let core = RosaryPlayerCore()
  @ObservationIgnored private var loading: Task<Void, Never>?

  var isPlaying: Bool { status == .playing }

  init() {
    core.onStepChange = { [weak self] index, _ in
      self?.index = index
      self?.onStep?(index)
    }
    core.onStatusChange = { [weak self] status, _ in
      self?.status = status
      if status == .ended {
        self?.onEnd?()
      }
    }
  }

  func start(_ steps: [RosaryStep], at index: Int, rate: Double, nowPlaying: RosaryNowPlaying) {
    loading?.cancel()
    availability = .loading
    loading = Task {
      do {
        try await core.load(
          steps: steps, startIndex: index, rate: Float(rate), nowPlaying: nowPlaying, silence: Media.silence)
        guard !Task.isCancelled else {
          return
        }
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
  }

  func stop() {
    loading?.cancel()
    loading = nil
    core.unload()
    availability = .unavailable
  }

  func toggle() { core.toggle() }
  func skip(to index: Int) { core.skipTo(index) }
  func setRate(_ rate: Double) { core.setRate(Float(rate)) }
}
