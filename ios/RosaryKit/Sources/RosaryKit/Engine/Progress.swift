import Foundation

/// What the beads on screen show while one step is prayed.
public enum BeadState: Hashable, Sendable {
  public enum OurFather: String, Sendable {
    case pending, current, done
  }

  case decade(ourFather: OurFather, prayed: Int, current: Int?)
  /// Positions: 0 the cross, 1 the Our Father bead, 2-4 the three Hail Marys.
  case opening(prayed: Int, current: Int?)
}

/// A place in the Rosary someone can jump to.
public struct SequenceSection: Hashable, Sendable {
  public enum Kind: Hashable, Sendable {
    case opening
    case decade(Int, mysteryID: String)
    case pope
    case closing(PrayerID)
  }

  public let kind: Kind
  /// First and last step it covers.
  public let start: Int
  public fileprivate(set) var end: Int
}

public enum GuideNote: String, CaseIterable, Sendable {
  case signOfTheCross, creed, openingOurFather, openingHailMary, openingVirtues, openingGlory
  case announce, reading, ourFather, hailMary, glory, fatima
  case hailHolyQueen, litany, closingPrayer, pope
}

extension Array where Element == Step {
  /// Decades whose Glory Be has been passed when `position` is the current step.
  public func decadesCompleted(at position: Int) -> Int {
    prefix(Swift.max(0, position)).count { $0.prayer == .gloryBe && $0.section == .decade }
  }

  /// The decade whose Glory Be is the step at `position`: going on from there completes it.
  public func decadeEnding(at position: Int) -> Int? {
    guard indices.contains(position), self[position].prayer == .gloryBe, self[position].section == .decade else {
      return nil
    }
    return self[position].decade
  }

  public func nextDecadeStart(after position: Int) -> Int? {
    indices.first { $0 > position && self[$0].isAnnouncement }
  }

  /// First step of the decade containing `position`, or of the previous one when already there.
  public func previousDecadeStart(before position: Int) -> Int? {
    indices.last { $0 < position && self[$0].isAnnouncement }
  }

  public func beads(at position: Int) -> BeadState {
    guard indices.contains(position) else {
      return .decade(ourFather: .done, prayed: 10, current: nil)
    }
    let step = self[position]
    switch step.section {
    case .opening:
      switch step.bead {
      case .openingLarge: return .opening(prayed: 0, current: 1)
      case let .openingSmall(index): return .opening(prayed: index, current: index + 1)
      default: return .opening(prayed: step.prayer == .gloryBe ? 4 : 0, current: step.prayer == .gloryBe ? nil : 0)
      }
    case .closing:
      return .decade(ourFather: .done, prayed: 10, current: nil)
    case .decade:
      guard step.prayer != nil else {
        return .decade(ourFather: .pending, prayed: 0, current: nil)
      }
      switch step.bead {
      case .decadeLarge: return .decade(ourFather: .current, prayed: 0, current: nil)
      case let .decadeSmall(_, index): return .decade(ourFather: .done, prayed: index - 1, current: index)
      default: return .decade(ourFather: .done, prayed: 10, current: nil)
      }
    }
  }

  /// How far through each of the five decades the person is, from 0 to 1.
  public func decadeFills(at position: Int) -> [Double] {
    (1...5).map { decade in
      let steps = indices.filter { self[$0].decade == decade }
      guard !steps.isEmpty else {
        return 0
      }
      return Double(steps.count { $0 < position }) / Double(steps.count)
    }
  }

  /// The mystery whose image is the cover for each step: its decade's, the first decade's
  /// before it begins and the last one's after it ends.
  public var coverMysteries: [String?] {
    let announced = compactMap { step in step.isAnnouncement ? (step.decade, step.mysteryID) : nil }
    var begun = false
    return map { step in
      if let decade = step.decade {
        begun = true
        return announced.first { $0.0 == decade }?.1
      }
      return (begun ? announced.last : announced.first)?.1
    }
  }

  /// The closing sign of the cross belongs to the section before it.
  public var sections: [SequenceSection] {
    var sections: [SequenceSection] = []
    for (index, step) in enumerated() {
      let kind: SequenceSection.Kind
      switch step.section {
      case .opening:
        kind = .opening
      case .decade:
        let mystery = first { $0.isAnnouncement && $0.decade == step.decade }?.mysteryID
        kind = .decade(step.decade ?? 0, mysteryID: mystery ?? "")
      case .closing:
        guard let prayer = step.prayer else {
          continue
        }
        kind = step.isForThePope ? .pope : .closing(prayer)
      }
      let isClosingCross = step.section == .closing && step.prayer == .signOfTheCross
      if let last = sections.last, last.kind == kind || isClosingCross {
        sections[sections.count - 1].end = index
      } else {
        sections.append(SequenceSection(kind: kind, start: index, end: index))
      }
    }
    return sections
  }

  /// The explanation shown with a step in guided mode: only the first time each part appears.
  public func guideNote(at position: Int) -> GuideNote? {
    guard indices.contains(position), let note = self[position].guideNote else {
      return nil
    }
    return prefix(position).contains { $0.guideNote == note } ? nil : note
  }
}

extension Step {
  fileprivate var guideNote: GuideNote? {
    let prayer: PrayerID
    switch kind {
    case .announce: return .announce
    case .reading: return .reading
    case let .prayer(id): prayer = id
    }
    if isForThePope {
      return prayer == .ourFather ? .pope : nil
    }
    let isOpening = section == .opening
    switch prayer {
    case .signOfTheCross: return section == .closing ? nil : .signOfTheCross
    case .apostlesCreed: return .creed
    case .ourFather: return isOpening ? .openingOurFather : .ourFather
    case .hailMary: return count?.index == 1 ? (isOpening ? .openingHailMary : .hailMary) : nil
    case .hailMaryFaith: return .openingVirtues
    case .hailMaryHope, .hailMaryCharity, .trinitySalutation: return nil
    case .gloryBe: return isOpening ? .openingGlory : .glory
    case .fatimaPrayer: return .fatima
    case .hailHolyQueen: return .hailHolyQueen
    case .litanyOfLoreto: return .litany
    case .closingPrayer: return .closingPrayer
    }
  }
}
