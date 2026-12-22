import Foundation

public struct AudioTrack: Codable, Hashable, Sendable {
  public let file: String
  public let durationMs: Int
}

/// The recordings of one language, as `pnpm audio:generate` describes them.
public struct AudioManifest: Decodable, Sendable {
  public let tracks: [String: AudioTrack]
  /// The track that answers each call of the litany, in order. Only the Rosary's packs have it.
  public let litanyResponses: [String]?
}

public struct QueuePart: Hashable, Sendable {
  /// Nil is silence.
  public let file: String?
  public let gapAfterMs: Int
  public let durationMs: Int

  init(_ track: AudioTrack, gapAfterMs: Int) {
    file = track.file
    self.gapAfterMs = gapAfterMs
    durationMs = track.durationMs
  }

  init(silenceMs: Int) {
    file = nil
    gapAfterMs = silenceMs
    durationMs = 0
  }
}

public struct QueueStep: Hashable, Sendable {
  public let id: String
  public let parts: [QueuePart]
}

public struct QueueTiming: Sendable {
  /// Silence after each prayer, chosen by the person.
  public var pauseMs: Int
  /// Breath between the leader's half and the response.
  public var responseGapMs = 450
  /// Silence after the mystery is announced (RVM 31).
  public var afterAnnounceMs = 4000

  public init(pauseSeconds: Int) {
    pauseMs = pauseSeconds * 1000
  }
}

/// Turns the steps of a session into what the player plays: one entry per step, so the
/// player and the screen always share the same index. A passage without a recording becomes
/// silence long enough to read it. Nil when a recording is missing.
public func buildQueue(
  steps: [Step],
  manifest: AudioManifest,
  timing: QueueTiming,
  scripture: [String: AudioTrack],
  silenceFor: (String) -> Int
) -> [QueueStep]? {
  var queue: [QueueStep] = []
  for step in steps {
    let parts: [QueuePart]?
    switch step.kind {
    case let .announce(mysteryID):
      parts = manifest.tracks["announce.\(mysteryID)"].map {
        [QueuePart($0, gapAfterMs: max(timing.afterAnnounceMs, timing.pauseMs))]
      }
    case let .reading(_, reading):
      if let track = scripture[reading.ref] {
        parts = [QueuePart(track, gapAfterMs: max(timing.pauseMs, 1500))]
      } else {
        parts = [QueuePart(silenceMs: silenceFor(reading.ref))]
      }
    case .prayer(.litanyOfLoreto):
      parts = litanyParts(manifest, timing)
    case let .prayer(prayer):
      parts = prayerParts(prayer.rawValue, manifest, timing)
    }
    guard let parts else {
      return nil
    }
    queue.append(QueueStep(id: step.id, parts: parts))
  }
  return queue
}

func prayerParts(_ id: String, _ manifest: AudioManifest, _ timing: QueueTiming) -> [QueuePart]? {
  guard let leader = manifest.tracks["\(id).leader"] else {
    return nil
  }
  guard let response = manifest.tracks["\(id).response"] else {
    return [QueuePart(leader, gapAfterMs: timing.pauseMs)]
  }
  return [
    QueuePart(leader, gapAfterMs: timing.responseGapMs),
    QueuePart(response, gapAfterMs: timing.pauseMs),
  ]
}

private func litanyParts(_ manifest: AudioManifest, _ timing: QueueTiming) -> [QueuePart]? {
  guard let responses = manifest.litanyResponses else {
    return nil
  }
  var parts: [QueuePart] = []
  for (index, key) in responses.enumerated() {
    guard let call = manifest.tracks["litany.\(index).call"], let response = manifest.tracks[key] else {
      return nil
    }
    let isLast = index == responses.count - 1
    parts.append(QueuePart(call, gapAfterMs: 250))
    parts.append(QueuePart(response, gapAfterMs: isLast ? timing.pauseMs : 400))
  }
  return parts
}
