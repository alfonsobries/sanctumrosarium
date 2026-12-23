import Foundation

/// Which decades count as prayed. The phone and the watch both compile this file.
public nonisolated enum DecadeRule {
  /// The decades completed by a move. Going on from the end of a decade completes it; jumping
  /// past one does not. `turning` is going through every step between, as with the crown or
  /// with quick swipes.
  public static func completed(from start: Int, to target: Int, turning: Bool, ending: (Int) -> Int?) -> Set<Int> {
    guard target == start + 1 || (turning && target > start) else {
      return []
    }
    return Set((start..<target).compactMap(ending))
  }

  /// The decades another device says were prayed. One that tells only how many means the first ones.
  public static func told(_ decades: [Int]?, count: Int) -> Set<Int> {
    let known = Set(decades ?? []).intersection(1...5)
    return known.count == count ? known : Set((1...5).prefix(max(0, count)))
  }

  /// The decade to go on with: the one after the last prayed, or the first one missing.
  public static func next(after prayed: Set<Int>) -> Int? {
    let last = prayed.max() ?? 0
    return last < 5 ? last + 1 : (1...5).first { !prayed.contains($0) }
  }
}
