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

  /// The decades another device says were prayed. One that tells only how many means the ones
  /// already known and then the first ones missing.
  public static func told(_ decades: [Int]?, count: Int, known: Set<Int> = []) -> Set<Int> {
    let told = Set(decades ?? []).intersection(1...5)
    guard told.count != count else {
      return told
    }
    return known.union((1...5).filter { !known.contains($0) }.prefix(max(0, count - known.count)))
  }

  /// The decade to go on with: the one after the last prayed, or the first one missing.
  public static func next(after prayed: Set<Int>) -> Int? {
    let last = prayed.max() ?? 0
    return last < 5 ? last + 1 : (1...5).first { !prayed.contains($0) }
  }
}
