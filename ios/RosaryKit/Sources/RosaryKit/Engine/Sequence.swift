import Foundation

public struct RosaryOptions: Sendable {
  public var openingForm: OpeningForm
  /// Reading of each mystery by id; a mystery left out has no reading step.
  public var readings: [String: Reading]
  public var fatimaPrayer: Bool
  /// Our Father and Hail Mary for the intentions of the Pope, which conclude the prayer (RVM 37).
  public var prayerForThePope: Bool
  public var litany: Bool

  public init(
    openingForm: OpeningForm = .standard,
    readings: [String: Reading] = [:],
    fatimaPrayer: Bool = true,
    prayerForThePope: Bool = true,
    litany: Bool = false
  ) {
    self.openingForm = openingForm
    self.readings = readings
    self.fatimaPrayer = fatimaPrayer
    self.prayerForThePope = prayerForThePope
    self.litany = litany
  }
}

/// The ordered steps of one Rosary, or of one decade. The essential core - each mystery
/// announced, Our Father, ten Hail Marys and Glory Be - is always there; only the frame
/// around it is optional.
///
/// - Parameter mysteryIDs: the five mysteries of the set, in order.
public func buildSequence(mysteryIDs: [String], scope: Scope, options: RosaryOptions) -> [Step] {
  precondition(mysteryIDs.count == 5, "A set has five mysteries")

  let decades: [Int]
  switch scope {
  case .full: decades = Array(1...5)
  case let .decade(decade): decades = [min(max(decade, 1), 5)]
  }

  var steps = [Step("sign-of-the-cross", .prayer(.signOfTheCross), in: .opening, bead: .crucifix)]
  if scope == .full {
    steps += openingSteps(options.openingForm)
  }
  for decade in decades {
    steps += decadeSteps(decade, mysteryID: mysteryIDs[decade - 1], options: options)
  }
  if scope == .full {
    steps += closingSteps(options)
  }
  steps.append(
    Step("closing-sign-of-the-cross", .prayer(.signOfTheCross), in: .closing, bead: .crucifix)
  )
  return steps
}

private func openingSteps(_ form: OpeningForm) -> [Step] {
  let hailMarys: [PrayerID] =
    switch form {
    case .standard: [.hailMary, .hailMary, .hailMary]
    case .threeVirtues: [.hailMaryFaith, .hailMaryHope, .hailMaryCharity]
    }

  var steps = [
    Step("opening-creed", .prayer(.apostlesCreed), in: .opening, bead: .crucifix),
    Step("opening-our-father", .prayer(.ourFather), in: .opening, bead: .openingLarge),
  ]
  for (offset, prayer) in hailMarys.enumerated() {
    let index = offset + 1
    steps.append(
      Step(
        "opening-hail-mary-\(index)", .prayer(prayer), in: .opening,
        count: .init(index: index, total: 3), bead: .openingSmall(index)
      )
    )
  }
  if form == .threeVirtues {
    steps.append(Step("opening-trinity-salutation", .prayer(.trinitySalutation), in: .opening))
  }
  steps.append(Step("opening-glory-be", .prayer(.gloryBe), in: .opening))
  return steps
}

private func decadeSteps(_ decade: Int, mysteryID: String, options: RosaryOptions) -> [Step] {
  let large = Bead.decadeLarge(decade: decade)
  var steps = [
    Step("d\(decade)-announce", .announce(mysteryID: mysteryID), in: .decade, decade: decade, bead: large)
  ]
  if let reading = options.readings[mysteryID] {
    steps.append(
      Step(
        "d\(decade)-reading", .reading(mysteryID: mysteryID, reading), in: .decade,
        decade: decade, bead: large
      )
    )
  }
  steps.append(
    Step("d\(decade)-our-father", .prayer(.ourFather), in: .decade, decade: decade, bead: large)
  )
  for index in 1...10 {
    steps.append(
      Step(
        "d\(decade)-hail-mary-\(index)", .prayer(.hailMary), in: .decade, decade: decade,
        count: .init(index: index, total: 10), bead: .decadeSmall(decade: decade, index: index)
      )
    )
  }
  steps.append(Step("d\(decade)-glory-be", .prayer(.gloryBe), in: .decade, decade: decade))
  if options.fatimaPrayer {
    steps.append(Step("d\(decade)-fatima", .prayer(.fatimaPrayer), in: .decade, decade: decade))
  }
  return steps
}

private func closingSteps(_ options: RosaryOptions) -> [Step] {
  var steps: [Step] = []
  if options.prayerForThePope {
    for prayer in [PrayerID.ourFather, .hailMary] {
      steps.append(
        Step(
          "closing-pope-\(prayer.rawValue)", .prayer(prayer), in: .closing,
          isForThePope: true, bead: .centerpiece
        )
      )
    }
  }
  let prayers: [PrayerID] = [.hailHolyQueen] + (options.litany ? [.litanyOfLoreto] : []) + [.closingPrayer]
  return steps + prayers.map { prayer in
    Step("closing-\(prayer.rawValue)", .prayer(prayer), in: .closing, bead: .centerpiece)
  }
}
