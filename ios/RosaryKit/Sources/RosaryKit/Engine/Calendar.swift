import Foundation

/// A calendar day as the person praying sees it, with no time zone attached.
public struct LocalDate: Hashable, Comparable, Sendable, CustomStringConvertible {
  public let year: Int
  public let month: Int
  public let day: Int

  public init(year: Int, month: Int, day: Int) {
    self.year = year
    self.month = month
    self.day = day
  }

  /// The day of an instant where the person is. Always Gregorian: the journal's dates mean
  /// the same whatever calendar the device shows.
  public init(_ instant: Date, timeZone: TimeZone = .current) {
    var calendar = Foundation.Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let parts = calendar.dateComponents([.year, .month, .day], from: instant)
    self.init(year: parts.year!, month: parts.month!, day: parts.day!)
  }

  /// Reads `2026-12-22`, the form the journal stores.
  public init?(_ text: String) {
    guard let match = text.wholeMatch(of: /(\d{4})-(\d{2})-(\d{2})/),
      let year = Int(match.1), let month = Int(match.2), let day = Int(match.3)
    else {
      return nil
    }
    self.init(year: year, month: month, day: day)
  }

  public var description: String {
    func padded(_ value: Int, _ width: Int) -> String {
      let digits = String(value)
      return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
    return "\(padded(year, 4))-\(padded(month, 2))-\(padded(day, 2))"
  }

  /// 0 is Sunday.
  public var weekday: Int {
    let offsets = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
    let y = month < 3 ? year - 1 : year
    return (y + y / 4 - y / 100 + y / 400 + offsets[month - 1] + day) % 7
  }

  public static func < (lhs: LocalDate, rhs: LocalDate) -> Bool {
    (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
  }
}

extension MysterySet {
  /// RVM 38: Monday and Saturday joyful, Tuesday and Friday sorrowful, Wednesday and
  /// Sunday glorious, Thursday luminous.
  private static let week: [MysterySet] = [
    .glorious, .joyful, .sorrowful, .glorious, .luminous, .sorrowful, .joyful,
  ]

  /// The order RVM 38 describes as the practice before the luminous mysteries.
  private static let weekWithoutLuminous: [MysterySet] = [
    .glorious, .joyful, .sorrowful, .glorious, .joyful, .sorrowful, .glorious,
  ]

  public static func of(_ date: LocalDate, luminous: Bool = true) -> MysterySet {
    (luminous ? week : weekWithoutLuminous)[date.weekday]
  }

  public static func offered(luminous: Bool) -> [MysterySet] {
    allCases.filter { luminous || $0 != .luminous }
  }
}
